---Built-in Self-Hosted Server Connectors (Suwayomi/Tachidesk, Komga, Kavita, OPDS)
---Allows PS Vita users to bypass Cloudflare & WebP via LAN/self-hosted manga servers
SelfHosted = {}

local b64chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function base64Encode(data)
	return ((data:gsub(".", function(x)
		local r, b = "", x:byte()
		for i = 8, 1, -1 do
			r = r .. (b % 2 ^ i - b % 2 ^ (i - 1) > 0 and "1" or "0")
		end
		return r
	end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(x)
		if #x < 6 then
			return ""
		end
		local c = 0
		for i = 1, 6 do
			c = c + (x:sub(i, i) == "1" and 2 ^ (6 - i) or 0)
		end
		return b64chars:sub(c + 1, c + 1)
	end) .. ({ "", "==", "=" })[#data % 3 + 1])
end

local function makeAuthHeader()
	local auth = Settings.ServerAuth or ""
	if auth == "" then
		return ""
	end
	if auth:find(":") then
		return "Authorization: Basic " .. base64Encode(auth)
	end
	return "Authorization: Bearer " .. auth
end

local function fetchStringSync(url, extraHeader)
	local res = {}
	Threads.insertTask(
		res,
		{
			Type = "StringRequest",
			Link = url,
			Header1 = makeAuthHeader(),
			Header2 = extraHeader or "Accept: application/json",
			Table = res,
			Index = "string"
		}
	)
	while Threads.check(res) do
		coroutine.yield(false)
	end
	return res.string or ""
end

local function makeLinkObj(url)
	local authHdr = makeAuthHeader()
	if authHdr ~= "" then
		return { Link = url, Header1 = authHdr }
	end
	return url
end

local function registerKomga(baseUrl)
	local p = Parser:new("Komga (Self-Hosted)", baseUrl, "DIF", "SELFHOSTED_SERVER", 1)
	p.BuiltIn = true

	local function fetchSeries(url, dest)
		local body = fetchStringSync(url)
		local data = JSON.decode(body)
		if type(data) ~= "table" or type(data.content) ~= "table" then
			SetParserError(p.ID, "Komga connection/auth failed")
			dest.NoPages = true
			return
		end
		SetParserError(p.ID, nil)
		for i = 1, #data.content do
			local s = data.content[i]
			if s and s.id then
				local title = (s.metadata and s.metadata.title) or s.name or ("Series " .. s.id)
				local cover = makeLinkObj(baseUrl .. "/api/v1/series/" .. s.id .. "/thumbnail")
				dest[#dest + 1] = CreateManga(title, tostring(s.id), cover, p.ID, baseUrl .. "/series/" .. s.id)
			end
		end
		if data.last or #data.content == 0 then
			dest.NoPages = true
		end
	end

	function p:getPopularManga(page, dest)
		fetchSeries(baseUrl .. "/api/v1/series?page=" .. (page - 1) .. "&size=20&sort=metadata.titleSort,asc", dest)
	end

	function p:getLatestManga(page, dest)
		fetchSeries(baseUrl .. "/api/v1/series/updated?page=" .. (page - 1) .. "&size=20", dest)
	end

	function p:searchManga(data, page, dest)
		fetchSeries(baseUrl .. "/api/v1/series?search=" .. (data or "") .. "&page=" .. (page - 1) .. "&size=20", dest)
	end

	function p:getChapters(manga, dest)
		local body = fetchStringSync(baseUrl .. "/api/v1/series/" .. manga.Link .. "/books?size=500&sort=metadata.numberSort,asc")
		local data = JSON.decode(body)
		if type(data) == "table" and type(data.content) == "table" then
			for i = 1, #data.content do
				local b = data.content[i]
				if b and b.id then
					local name = (b.metadata and b.metadata.title) or b.name or ("Book " .. i)
					dest[#dest + 1] = {
						Name = name,
						Link = tostring(b.id),
						Pages = {},
						Manga = manga
					}
				end
			end
		end
	end

	function p:prepareChapter(chapter, dest)
		local body = fetchStringSync(baseUrl .. "/api/v1/books/" .. chapter.Link .. "/pages")
		local pages = JSON.decode(body)
		if type(pages) == "table" then
			for i = 1, #pages do
				local pg = pages[i]
				local num = (type(pg) == "table" and pg.number) or i
				-- Request PNG transcoding so WebP pages work natively on PS Vita!
				dest[#dest + 1] = baseUrl .. "/api/v1/books/" .. chapter.Link .. "/pages/" .. num .. "?convert=png"
			end
		end
	end

	function p:loadChapterPage(link, dest)
		dest.Link = makeLinkObj(link)
	end
end

local function registerSuwayomi(baseUrl)
	local p = Parser:new("Suwayomi (Self-Hosted)", baseUrl, "DIF", "SELFHOSTED_SERVER", 1)
	p.BuiltIn = true

	local function fetchList(url, dest)
		local body = fetchStringSync(url)
		local data = JSON.decode(body)
		local list = type(data) == "table" and (data.mangaList or data) or nil
		if type(list) ~= "table" then
			SetParserError(p.ID, "Suwayomi connection/auth failed")
			dest.NoPages = true
			return
		end
		SetParserError(p.ID, nil)
		for i = 1, #list do
			local m = list[i]
			if m and m.id then
				local thumb = m.thumbnailUrl and (m.thumbnailUrl:find("^http") and m.thumbnailUrl or (baseUrl .. m.thumbnailUrl)) or ""
				dest[#dest + 1] = CreateManga(m.title or ("Manga " .. m.id), tostring(m.id), makeLinkObj(thumb), p.ID, baseUrl .. "/manga/" .. m.id)
			end
		end
		dest.NoPages = true
	end

	function p:getPopularManga(page, dest)
		if page > 1 then
			dest.NoPages = true
			return
		end
		fetchList(baseUrl .. "/api/v1/category/0", dest)
	end

	function p:getLatestManga(page, dest)
		fetchList(baseUrl .. "/api/v1/update/recentChapters/" .. (page - 1), dest)
	end

	function p:getChapters(manga, dest)
		local body = fetchStringSync(baseUrl .. "/api/v1/manga/" .. manga.Link .. "/chapters?onlineFetch=false")
		local list = JSON.decode(body)
		if type(list) == "table" then
			for i = #list, 1, -1 do
				local c = list[i]
				if c and c.index then
					dest[#dest + 1] = {
						Name = c.name or ("Chapter " .. c.index),
						Link = manga.Link .. "/chapter/" .. c.index,
						Pages = {},
						Manga = manga
					}
				end
			end
		end
	end

	function p:prepareChapter(chapter, dest)
		local body = fetchStringSync(baseUrl .. "/api/v1/manga/" .. chapter.Link)
		local data = JSON.decode(body)
		local count = type(data) == "table" and tonumber(data.pageCount) or 0
		for i = 0, count - 1 do
			dest[#dest + 1] = baseUrl .. "/api/v1/manga/" .. chapter.Link .. "/page/" .. i
		end
	end

	function p:loadChapterPage(link, dest)
		dest.Link = makeLinkObj(link)
	end
end

local function registerOPDS(baseUrl, label)
	local p = Parser:new((label or "OPDS") .. " (Self-Hosted)", baseUrl, "DIF", "SELFHOSTED_SERVER", 1)
	p.BuiltIn = true

	function p:getPopularManga(page, dest)
		if page > 1 then
			dest.NoPages = true
			return
		end
		local xml = fetchStringSync(baseUrl, "Accept: application/atom+xml, application/xml")
		if xml == "" then
			SetParserError(p.ID, "OPDS feed unreachable")
			dest.NoPages = true
			return
		end
		SetParserError(p.ID, nil)
		for entry in xml:gmatch("<entry>(.-)</entry>") do
			local title = entry:match("<title[^>]*>(.-)</title>") or "Untitled"
			local href = entry:match('<link[^>]+href="([^"]+)"')
			local thumb = entry:match('<link[^>]+rel="http://opds%-spec%.org/image/thumbnail"[^>]+href="([^"]+)"') or ""
			if href then
				if not href:find("^https?://") then
					href = baseUrl:match("^(https?://[^/]+)") .. href
				end
				if thumb ~= "" and not thumb:find("^https?://") then
					thumb = baseUrl:match("^(https?://[^/]+)") .. thumb
				end
				dest[#dest + 1] = CreateManga(title, href, makeLinkObj(thumb), p.ID, href)
			end
		end
		dest.NoPages = true
	end

	function p:getChapters(manga, dest)
		dest[1] = {
			Name = manga.Name,
			Link = manga.Link,
			Pages = {},
			Manga = manga
		}
	end

	function p:prepareChapter(chapter, dest)
		local xml = fetchStringSync(chapter.Link, "Accept: application/atom+xml, application/xml")
		for href in xml:gmatch('<link[^>]+type="image/[^"]+"[^>]+href="([^"]+)"') do
			if not href:find("^https?://") then
				href = baseUrl:match("^(https?://[^/]+)") .. href
			end
			dest[#dest + 1] = href
		end
	end

	function p:loadChapterPage(link, dest)
		dest.Link = makeLinkObj(link)
	end
end

---Registers or disables the built-in self-hosted server parser based on Settings
function SelfHosted.register()
	local existing = GetParserByID("SELFHOSTED_SERVER")
	local stype = Settings.ServerType or "None"
	local url = (Settings.ServerURL or ""):gsub("/+$", "")
	if stype == "None" or url == "" then
		if existing then
			existing.Disabled = true
			ChangeNSFW()
		end
		return
	end
	if stype == "Komga" then
		registerKomga(url)
	elseif stype == "Suwayomi" then
		registerSuwayomi(url)
	elseif stype == "Kavita" then
		registerOPDS(url .. "/api/opds/" .. (Settings.ServerAuth or ""), "Kavita")
	elseif stype == "OPDS" then
		registerOPDS(url, "OPDS")
	end
	ChangeNSFW()
end
