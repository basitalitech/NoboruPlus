---MangaDex v5 API Parser for NoboruPlus
---Uses official api.mangadex.org JSON REST API (no brittle HTML scraping).
---Note: On legacy eboot.bin (pre-Phase 6), iTLS-enso is required on PS Vita for HTTPS.
local MangaDex = Parser:new("MangaDex", "https://mangadex.org", "DIF", "MANGADEX_V5", 1)

local API_BASE = "https://api.mangadex.org"
local COVER_BASE = "https://uploads.mangadex.org/covers"
local PAGE_LIMIT = 20

local LANG_MAP = {
	ENG = "en",
	RUS = "ru",
	ESP = "es",
	PRT = "pt",
	BRA = "pt-br",
	FRA = "fr",
	JAP = "ja",
	TUR = "tr",
	ITA = "it",
	VIE = "vi",
	DEU = "de",
	POL = "pl",
	IDN = "id",
	CHN = "zh",
	ROU = "ro",
	KOR = "ko"
}

local function fetchJson(url)
	local res = {}
	Threads.insertTask(
		res,
		{
			Type = "StringRequest",
			Link = url,
			Header1 = "Accept: application/json",
			Table = res,
			Index = "string"
		}
	)
	while Threads.check(res) do
		coroutine.yield(false)
	end
	if not res.string or res.string == "" then
		SetParserError(MangaDex.ID, "MangaDex request failed (check Wi-Fi / iTLS-enso)")
		return nil
	end
	local data, err = JSON.decode(res.string)
	if type(data) ~= "table" then
		SetParserError(MangaDex.ID, "MangaDex JSON parse error: " .. tostring(err))
		return nil
	end
	if data.result == "error" then
		local detail = (type(data.errors) == "table" and data.errors[1] and (data.errors[1].detail or data.errors[1].title)) or "API error"
		SetParserError(MangaDex.ID, "MangaDex: " .. tostring(detail))
		return nil
	end
	SetParserError(MangaDex.ID, nil)
	return data
end

local function pickLocalizedText(tbl, prefCode)
	if type(tbl) ~= "table" then
		return nil
	end
	if prefCode and tbl[prefCode] and tbl[prefCode] ~= "" then
		return tbl[prefCode]
	end
	if tbl.en and tbl.en ~= "" then
		return tbl.en
	end
	if tbl["ja-ro"] and tbl["ja-ro"] ~= "" then
		return tbl["ja-ro"]
	end
	for _, v in pairs(tbl) do
		if type(v) == "string" and v ~= "" then
			return v
		end
	end
	return nil
end

local function extractCoverUrl(mangaObj)
	if type(mangaObj.relationships) ~= "table" then
		return ""
	end
	for i = 1, #mangaObj.relationships do
		local rel = mangaObj.relationships[i]
		if rel and rel.type == "cover_art" and type(rel.attributes) == "table" and rel.attributes.fileName then
			-- 256px JPEG thumbnail is fast and PS Vita GPU friendly
			return COVER_BASE .. "/" .. mangaObj.id .. "/" .. rel.attributes.fileName .. ".256.jpg"
		end
	end
	return ""
end

local function contentRatingQuery()
	local q = "&contentRating[]=safe&contentRating[]=suggestive"
	if Settings and Settings.NSFW then
		q = q .. "&contentRating[]=erotica&contentRating[]=pornographic"
	end
	return q
end

local function parseMangaList(url, dest)
	local data = fetchJson(url)
	if not data or type(data.data) ~= "table" then
		dest.NoPages = true
		return
	end
	local prefCode = Settings and LANG_MAP[Settings.ParserLanguage] or "en"
	for i = 1, #data.data do
		local item = data.data[i]
		if item and item.id and type(item.attributes) == "table" then
			local title = pickLocalizedText(item.attributes.title, prefCode) or ("Manga " .. item.id)
			local cover = extractCoverUrl(item)
			local m = CreateManga(title, item.id, cover, MangaDex.ID, "https://mangadex.org/title/" .. item.id)
			m.Data = {
				Summary = pickLocalizedText(item.attributes.description, prefCode) or ""
			}
			dest[#dest + 1] = m
		end
	end
	local total = tonumber(data.total) or 0
	local offset = tonumber(data.offset) or 0
	if #data.data < PAGE_LIMIT or (offset + #data.data) >= total then
		dest.NoPages = true
	end
end

function MangaDex:getPopularManga(page, dest)
	local offset = math.max(0, (page - 1) * PAGE_LIMIT)
	local url = API_BASE .. "/manga?limit=" .. PAGE_LIMIT .. "&offset=" .. offset .. "&includes[]=cover_art&order[followedCount]=desc" .. contentRatingQuery()
	parseMangaList(url, dest)
end

function MangaDex:getLatestManga(page, dest)
	local offset = math.max(0, (page - 1) * PAGE_LIMIT)
	local url = API_BASE .. "/manga?limit=" .. PAGE_LIMIT .. "&offset=" .. offset .. "&includes[]=cover_art&order[latestUploadedChapter]=desc" .. contentRatingQuery()
	parseMangaList(url, dest)
end

function MangaDex:searchManga(data, page, dest)
	local offset = math.max(0, (page - 1) * PAGE_LIMIT)
	local url = API_BASE .. "/manga?limit=" .. PAGE_LIMIT .. "&offset=" .. offset .. "&includes[]=cover_art&title=" .. tostring(data or "") .. contentRatingQuery()
	parseMangaList(url, dest)
end

function MangaDex:getChapters(manga, dest)
	local prefCode = Settings and LANG_MAP[Settings.ParserLanguage] or nil
	local langParam = prefCode and ("&translatedLanguage[]=" .. prefCode) or "&translatedLanguage[]=en"
	local offset = 0
	local limit = 100
	local total = 1
	local fetched = 0

	while offset < total and fetched < 500 do
		local url = API_BASE .. "/manga/" .. manga.Link .. "/feed?limit=" .. limit .. "&offset=" .. offset .. "&order[volume]=asc&order[chapter]=asc" .. langParam .. contentRatingQuery()
		local data = fetchJson(url)
		if not data or type(data.data) ~= "table" then
			break
		end
		total = tonumber(data.total) or 0
		if #data.data == 0 then
			break
		end
		for i = 1, #data.data do
			local ch = data.data[i]
			if ch and ch.id and type(ch.attributes) == "table" then
				local pagesCount = tonumber(ch.attributes.pages) or 0
				-- Skip external-only chapters with 0 hosted pages
				if pagesCount > 0 and not ch.attributes.externalUrl then
					local vol = ch.attributes.volume
					local num = ch.attributes.chapter
					local title = ch.attributes.title
					local label = ""
					if vol and vol ~= "" then
						label = "Vol." .. vol .. " "
					end
					if num and num ~= "" then
						label = label .. "Ch." .. num
					else
						label = label .. "Oneshot"
					end
					if title and title ~= "" then
						label = label .. " - " .. title
					end
					dest[#dest + 1] = {
						Name = label,
						Link = ch.id,
						Pages = {},
						Manga = manga
					}
					fetched = fetched + 1
				end
			end
		end
		offset = offset + limit
		coroutine.yield(false)
	end
end

function MangaDex:prepareChapter(chapter, dest)
	local data = fetchJson(API_BASE .. "/at-home/server/" .. chapter.Link)
	if not data or type(data.chapter) ~= "table" or not data.baseUrl then
		return
	end
	local baseUrl = tostring(data.baseUrl):gsub("/+$", "")
	local hash = tostring(data.chapter.hash or "")
	local origList = type(data.chapter.data) == "table" and data.chapter.data or {}
	local saverList = type(data.chapter.dataSaver) == "table" and data.chapter.dataSaver or {}

	-- Prefer data-saver JPEG when non-WebP (faster & lower VRAM on PS Vita), fallback to original data channel
	local count = math.max(#origList, #saverList)
	for i = 1, count do
		local sFile = saverList[i]
		local oFile = origList[i]
		if type(sFile) == "string" and not sFile:lower():find("%.webp$") then
			dest[#dest + 1] = baseUrl .. "/data-saver/" .. hash .. "/" .. sFile
		elseif type(oFile) == "string" and not oFile:lower():find("%.webp$") then
			dest[#dest + 1] = baseUrl .. "/data/" .. hash .. "/" .. oFile
		elseif type(sFile) == "string" then
			dest[#dest + 1] = baseUrl .. "/data-saver/" .. hash .. "/" .. sFile
		elseif type(oFile) == "string" then
			dest[#dest + 1] = baseUrl .. "/data/" .. hash .. "/" .. oFile
		end
	end
end

function MangaDex:loadChapterPage(link, dest)
	dest.Link = link
end

function MangaDex:getMangaUrl(manga)
	return "https://mangadex.org/title/" .. tostring(manga.Link or "")
end
