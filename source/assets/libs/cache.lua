Cache = {}

local CACHE_INFO_PATH = DATA_ROOT .. "cache/info.txt"

local data = {}
local history = {}
local historySet = {}
local bookmarks = {}
local cachedHistory = {}

local writeFile = System.writeFile
local closeFile = System.closeFile
local deleteFile = System.deleteFile
local openFile = System.openFile
local readFile = System.readFile
local sizeFile = System.sizeFile
local doesFileExist = System.doesFileExist
local doesDirExist = System.doesDirExist
local createDirectory = System.createDirectory
local listDirectory = System.listDirectory
local removeDirectory = RemoveDirectory

local is_history_updated = false

---@param manga table
---@return string
---Gives key for a given `manga`
local function getKey(manga)
	return Storage.getMangaKey(manga)
end

---@param manga table
---@return string
---Gives key for a given `manga`
Cache.getKey = getKey

---@return table
---Returns all manga in cache
function Cache.getManga()
	local mangaList = {}
	for key, value in pairs(data) do
		mangaList[key] = value
	end
	return mangaList
end

---@param manga table
---@param chapters table | nil
---Adds `Manga` to cache if it is not in cache
function Cache.addManga(manga, chapters)
	local key = getKey(manga)
	if not data[key] then
		data[key] = manga
		manga.Path = "cache/" .. key .. "/cover.image"
		if not doesDirExist(DATA_ROOT .. "cache/" .. key) then
			createDirectory(DATA_ROOT .. "cache/" .. key)
		end
		if doesFileExist(DATA_ROOT .. "cache/" .. key .. "/cover.image") then
			deleteFile(DATA_ROOT .. "cache/" .. key .. "/cover.image")
		end
		if chapters then
			Cache.saveChapters(manga, chapters)
		end
		if manga.ParserID ~= "IMPORTED" then
			Threads.insertTask(
				tostring(manga) .. "coverDownload",
				{
					Type = "FileDownload",
					Path = "cache/" .. key .. "/cover.image",
					Link = manga.ImageLink
				}
			)
		end
		Cache.save()
	end
end

---@param manga table
---Removes given `manga` from cache
function Cache.removeManga(manga)
	local mangaKey = getKey(manga)
	if data[mangaKey] then
		data[mangaKey] = nil
		manga.Path = nil
		removeDirectory(DATA_ROOT .. "cache/" .. mangaKey)
		if CustomCovers and CustomCovers.remove then
			CustomCovers.remove(manga)
		end
		if CuSettings and CuSettings.remove then
			CuSettings.remove(manga)
		end
		Cache.save()
	end
end

---@param chapter table
---@param mode integer | boolean
---Set's bookmark for given `Chapter`
function Cache.setBookmark(chapter, mode)
	Cache.addManga(chapter.Manga)
	local mangaKey = getKey(chapter.Manga)
	local chapterKey = chapter.Link:gsub("%p", "")
	if not bookmarks[mangaKey] then
		bookmarks[mangaKey] = {}
	end
	bookmarks[mangaKey][chapterKey] = mode
	bookmarks[mangaKey].LatestBookmark = chapterKey
	Storage.saveTableAtomic(DATA_ROOT .. "cache/" .. mangaKey .. "/bookmarks.dat", bookmarks[mangaKey], "return ", true)
end

---@param chapter table
---@return nil | boolean | number
---Gives latest readed page for `Chapter`
---`number` latest readed page, `true` if manga readed full, `nil` if no bookmark on this `Chapter`
function Cache.getBookmark(chapter)
	local mangaKey = getKey(chapter.Manga)
	local chapterKey = chapter.Link:gsub("%p", "")
	return bookmarks[mangaKey] and bookmarks[mangaKey][chapterKey]
end

---@param manga table
---@return string
---Gives key for latest closed chapter
function Cache.getLatestBookmark(manga)
	local mangaKey = getKey(manga)
	return bookmarks[mangaKey] and bookmarks[mangaKey].LatestBookmark
end

function Cache.getBookmarkKey(chapter)
	return chapter.Link:gsub("%p", "")
end

---@param manga table
---Saves all bookmarks related to given `manga`
function Cache.saveBookmarks(manga)
	local mangaKey = getKey(manga)
	if doesDirExist(DATA_ROOT .. "cache/" .. mangaKey) then
		Storage.saveTableAtomic(DATA_ROOT .. "cache/" .. mangaKey .. "/bookmarks.dat", bookmarks[mangaKey] or {}, "return ", true)
	end
end

---@param manga table
---Loads all bookmarks in cache for given `manga`
function Cache.loadBookmarks(manga)
	local mangaKey = getKey(manga)
	local loaded, ok = Storage.loadTableSafe(DATA_ROOT .. "cache/" .. mangaKey .. "/bookmarks.dat", {})
	if ok then
		bookmarks[mangaKey] = loaded
	end
end

---@param manga table
---Checks if bookmarks is already loaded (in cache)
function Cache.BookmarksLoaded(manga)
	local mangaKey = getKey(manga)
	return bookmarks[mangaKey] ~= nil
end

---@param manga table
---Clears bookmarks for given `manga`
function Cache.clearBookmarks(manga)
	local mangaKey = getKey(manga)
	bookmarks[mangaKey] = {}
	Cache.saveBookmarks(manga)
end

---@param manga table
---Creates/Updates History record
function Cache.makeHistory(manga)
	local key = getKey(manga)
	for i = 1, #history do
		if history[i] == key then
			if i == 1 then
				historySet[key] = true
				return
			end
			table.remove(history, i)
			break
		end
	end
	table.insert(history, 1, key)
	historySet[key] = true
	Cache.saveHistory()
	is_history_updated = true
end

---@param Manga table
---Removes given `Manga` from history
function Cache.removeHistory(Manga)
	local key = getKey(Manga)
	for i = 1, #history do
		if history[i] == key then
			table.remove(history, i)
			historySet[key] = nil
			Cache.saveHistory()
			is_history_updated = true
			break
		end
	end
end

---@return table
---Gives list of all History records
function Cache.getHistory()
	if is_history_updated then
		local newHistoryList = {}
		local uma0Flag = doesDirExist(UMA0_ROOT)
		for i = 1, #history do
			local file = history[i]
			if data[file] then
				if data[file].Location ~= "uma0" or uma0Flag then
					newHistoryList[#newHistoryList + 1] = data[file]
				end
			end
		end
		is_history_updated = false
		cachedHistory = newHistoryList
	end
	return cachedHistory
end

---Saves all History records atomically
function Cache.saveHistory()
	Storage.saveTableAtomic(DATA_ROOT .. "cache/history.dat", history, "return ", true)
end

---Loads History records from `history.dat` file safely
function Cache.loadHistory()
	local loaded, ok = Storage.loadTableSafe(DATA_ROOT .. "cache/history.dat", {})
	if ok then
		history = loaded
	end
	historySet = {}
	for i = 1, #history do
		historySet[history[i]] = true
	end
	is_history_updated = true
end

---@param manga table
---@return boolean
---Gives is manga in history
function Cache.inHistory(manga)
	return manga ~= nil and historySet[getKey(manga)] == true
end

---@param manga table
---Checks if `manga` is cached
function Cache.isCached(manga)
	return manga and data[getKey(manga)] ~= nil or false
end

---@param manga table
---@param chapters table
---Updates `chapter` List for given `manga`
function Cache.saveChapters(manga, chapters)
	local key = getKey(manga)
	local path = DATA_ROOT .. "cache/" .. key .. "/chapters.dat"
	local chaptersList = {}
	for i = 1, #chapters do
		chaptersList[i] = {}
		for k, v in pairs(chapters[i]) do
			chaptersList[i][k] = k == "Manga" and "10101010101010" or v
		end
	end
	chaptersList.Description = chapters.Description or ""
	Storage.saveTableAtomic(path, chaptersList, "return ", true)
end

---@param manga table
---@return table
---Gives chapter list for given `manga`
function Cache.loadChapters(manga, skipHiding)
	local key = getKey(manga)
	if data[key] then
		local path = DATA_ROOT .. "cache/" .. key .. "/chapters.dat"
		if doesFileExist(path) then
			local fh = openFile(path, FREAD)
			local sz = fh and sizeFile(fh) or 0
			local content = (fh and sz > 0) and readFile(fh, sz) or nil
			if fh then
				closeFile(fh)
			end
			if content then
				local chunk, err = load(content:gsub('"10101010101010"', "..."), path, "t", {})
				if chunk then
					local success, newChaptersList = pcall(chunk, data[key])
					if success and type(newChaptersList) == "table" then
						if skipHiding then
							newChaptersList.Description = newChaptersList.Description or ""
							return newChaptersList
						end
						if Settings.HideInOffline then
							local t = {}
							for i = 1, #newChaptersList do
								local chapter = newChaptersList[i]
								if ChapterSaver.check(chapter) then
									t[#t + 1] = chapter
								end
							end
							t.Description = newChaptersList.Description or ""
							return t
						else
							newChaptersList.Description = newChaptersList.Description or ""
							return newChaptersList
						end
					else
						Console.error(tostring(newChaptersList))
					end
				else
					Console.error(tostring(err))
				end
			end
		end
	end
	return {}
end

---Loads Cache safely (never wipes on corrupt info.txt)
function Cache.load()
	data = {}
	local newData, ok = Storage.loadTableSafe(CACHE_INFO_PATH, {})
	if ok then
		local count = 0
		for _ in pairs(newData) do
			count = count + 1
		end
		local i = 1
		for k, v in pairs(newData) do
			local path = DATA_ROOT .. "cache/" .. k
			coroutine.yield("Cache: Checking " .. path, count > 0 and (i / count) or 1)
			if not Settings.SkipCacheChapterChecking then
				if doesDirExist(path) then
					if v.Path and doesFileExist(DATA_ROOT .. v.Path) then
						coroutine.yield("Cache: Checking " .. DATA_ROOT .. v.Path, count > 0 and (i / count) or 1)
						local imageSize = System.getPictureResolution(DATA_ROOT .. v.Path)
						if not imageSize or imageSize <= 0 then
							deleteFile(DATA_ROOT .. v.Path)
						end
					end
					data[k] = v
				else
					Notifications.push("cache_error\n" .. k)
				end
			else
				data[k] = v
			end
			i = i + 1
		end
	end
end

---Saves Cache atomically (preserves BrowserLink)
function Cache.save()
	local saveData = {}
	for k, v in pairs(data) do
		saveData[k] = CreateManga(v.Name, v.Link, v.ImageLink, v.ParserID, v.RawLink, v.BrowserLink)
		if saveData[k] then
			saveData[k].Data = v.Data
			saveData[k].Path = "cache/" .. k .. "/cover.image"
			saveData[k].Location = v.Location or "ux0"
		end
	end
	Storage.saveTableAtomic(CACHE_INFO_PATH, saveData, "return ", true)
end

---@param mode string | '"notlibrary"' | '"all"'
---Clears cache in specific `mode`
function Cache.clear(mode)
	mode = mode or "notlibrary"
	if mode == "notlibrary" then
		local d = listDirectory(DATA_ROOT .. "cache") or {}
		for i = 1, #d do
			local f = d[i]
			if not Database.checkByKey(f.name) and f.directory then
				removeDirectory(DATA_ROOT .. "cache/" .. f.name)
				data[f.name] = nil
			end
		end
	elseif mode == "all" then
		local directory = listDirectory(DATA_ROOT .. "cache") or {}
		for i = 1, #directory do
			local file = directory[i]
			if file.directory and (not file.name:find("^IMPORTED") or not Database.checkByKey(file.name)) then
				removeDirectory(DATA_ROOT .. "cache/" .. file.name)
				data[file.name] = nil
			end
		end
		bookmarks = {}
		if CustomCovers and CustomCovers.clear then
			CustomCovers.clear()
		end
	end
	local newHistory = {}
	historySet = {}
	for i = 1, #history do
		if data[history[i]] then
			newHistory[#newHistory + 1] = history[i]
			historySet[history[i]] = true
		end
	end
	history = newHistory
	Cache.saveHistory()
	is_history_updated = true
	Cache.save()
end
