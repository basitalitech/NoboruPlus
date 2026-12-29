---Starter Template for Custom NoboruPlus Parsers
---Files prefixed with `_` are ignored by remote manifest sync.
---To keep a personal local parser on your PS Vita without remote sync overwriting it,
---name it `local_<yourname>.lua` inside `ux0:data/noboruplus/parsers/`.
local ExampleParser = Parser:new("Example Source", "https://example.com", "ENG", "LOCAL_EXAMPLE", 1)

local function requestString(url)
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
	return res.string or ""
end

function ExampleParser:getPopularManga(page, dest)
	-- Populate `dest[#dest + 1] = CreateManga(name, link, imageLink, self.ID, browserLink)`
	-- Set `dest.NoPages = true` when there are no more pages.
	local raw = requestString(self.Link .. "/api/popular?page=" .. page)
	local data = JSON.decode(raw)
	if type(data) ~= "table" then
		SetParserError(self.ID, "Failed to load popular manga")
		dest.NoPages = true
		return
	end
	SetParserError(self.ID, nil)
	dest.NoPages = true
end

function ExampleParser:getLatestManga(page, dest)
	self:getPopularManga(page, dest)
end

function ExampleParser:searchManga(query, page, dest)
	dest.NoPages = true
end

function ExampleParser:getChapters(manga, dest)
	-- Populate `dest[#dest + 1] = { Name = "Ch. 1", Link = "ch-1", Pages = {}, Manga = manga }`
end

function ExampleParser:prepareChapter(chapter, dest)
	-- Populate `dest[#dest + 1] = "https://cdn.example.com/page1.jpg"`
end

function ExampleParser:loadChapterPage(link, dest)
	dest.Link = link
end
