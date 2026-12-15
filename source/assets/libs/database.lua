Database = {}

---@type table
---Local table that stores all mangas that is in database
local database = {}
local version = 0

local doesDirExist = System.doesDirExist

---@param Manga table
---@return string
---Gives key for a given `manga`
local function getKey(Manga)
	return Storage.getMangaKey(Manga)
end

---Returns monotonic revision counter so UI can avoid 60 FPS re-sorting
function Database.getVersion()
	return version
end

---@return table
---Gets Library manga list
function Database.getMangaList()
	local mangaList = {}
	local uma0_flag = doesDirExist(UMA0_ROOT)
	for i = 1, #database do
		local m = database[i]
		if m and (m.Location ~= "uma0" or uma0_flag) then
			mangaList[#mangaList + 1] = m
		end
	end
	if Settings.LibrarySorting == "A-Z" then
		table.sort(
			mangaList,
			function(a, b)
				return (a.Name or ""):lower() < (b.Name or ""):lower()
			end
		)
	elseif Settings.LibrarySorting == "Z-A" then
		table.sort(
			mangaList,
			function(a, b)
				return (a.Name or ""):lower() > (b.Name or ""):lower()
			end
		)
	elseif Settings.LibrarySorting == "Unread" then
		table.sort(
			mangaList,
			function(a, b)
				local ca, cb = a.Counter or 0, b.Counter or 0
				if ca ~= cb then
					return ca > cb
				end
				return (a.Name or ""):lower() < (b.Name or ""):lower()
			end
		)
	end
	return mangaList
end

---@param manga table
---Adds `manga` to database
function Database.addManga(manga)
	local key = getKey(manga)
	if not database[key] then
		database[#database + 1] = manga
		database[key] = #database
		version = version + 1
		Database.save()
	end
end

---@param manga table
---@return boolean
---Checks if `manga` is in library
function Database.check(manga)
	if not manga then
		return false
	end
	return database[getKey(manga)] ~= nil or database[Storage.getLegacyKey(manga)] ~= nil
end

---@param key string
---@return boolean
function Database.checkByKey(key)
	return database[key] ~= nil
end

---@param manga table
---Removes `manga` from library
function Database.removeManga(manga)
	local key = getKey(manga)
	if not database[key] then
		key = Storage.getLegacyKey(manga)
	end
	if database[key] then
		local n = database[key]
		table.remove(database, n)
		database[key] = nil
		for i = n, #database do
			local k = getKey(database[i])
			if database[k] then
				database[k] = i
			else
				local lk = Storage.getLegacyKey(database[i])
				if database[lk] then
					database[lk] = i
				end
			end
		end
		version = version + 1
		Database.save()
	end
end

---Saves library to `ux0:data/noboruplus/save.dat` atomically
function Database.save()
	local mangaTable = {}
	for k = 1, #database do
		local m = database[k]
		if m then
			local key = getKey(m)
			mangaTable[k] = CreateManga(m.Name, m.Link, m.ImageLink, m.ParserID, m.RawLink, m.BrowserLink)
			mangaTable[k].Data = m.Data
			mangaTable[k].Path = "cache/" .. key .. "/cover.image"
			mangaTable[k].Location = m.Location or "ux0"
			mangaTable[k].Counter = m.Counter
			mangaTable[k].Category = m.Category
			mangaTable[key] = k
		end
	end
	Storage.saveTableAtomic(DATA_ROOT .. "save.dat", mangaTable, "return ", true)
end

---Loads library from `ux0:data/noboruplus/save.dat` safely (never wipes on error)
function Database.load()
	local loaded, ok = Storage.loadTableSafe(DATA_ROOT .. "save.dat", {})
	if ok then
		database = loaded
		-- Rebuild index keys for current hashed keys
		for i = 1, #database do
			if database[i] then
				database[getKey(database[i])] = i
			end
		end
		version = version + 1
	end
end

---Resets library
function Database.clear()
	database = {}
	version = version + 1
	Database.save()
end
