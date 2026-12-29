CuSettings = {}

local customSettings = {}

local deleteFile = System.deleteFile
local doesFileExist = System.doesFileExist

local VALID_ORIENTATION = { Default = true, Horizontal = true, Vertical = true, Vertical270 = true }
local VALID_DIRECTION = { Default = true, RIGHT = true, LEFT = true, DOWN = true }
local VALID_ZOOM = { Default = true, Smart = true, Width = true, Height = true }
local VALID_TRISTATE = { Default = true, [true] = true, [false] = true }

local function getKey(manga)
	if not manga then
		return nil
	end
	return Storage.getMangaKey(manga)
end

local function getFilePath(key)
	return DATA_ROOT .. "cusettings/" .. key .. ".ini"
end

local function save(manga, key)
	key = key or getKey(manga)
	if key and customSettings[key] then
		Storage.saveTableAtomic(getFilePath(key), customSettings[key], "", false)
	end
end

local function resetToDefault(manga, key)
	key = key or getKey(manga)
	if not key or not customSettings[key] then
		return false
	end
	for _, v in pairs(customSettings[key]) do
		if v ~= "Default" then
			return true
		end
	end
	local path = getFilePath(key)
	if doesFileExist(path) then
		deleteFile(path)
	end
	return false
end

local function makeDefaults()
	return {
		Orientation = "Default",
		ReaderDirection = "Default",
		ZoomReader = "Default",
		WebtoonScroll = "Default",
		DoublePage = "Default",
		SplitWideSpreads = "Default"
	}
end

function CuSettings.load(manga)
	local key = getKey(manga)
	if not key then
		return makeDefaults()
	end
	if customSettings[key] then
		return customSettings[key]
	end
	local path = getFilePath(key)
	if not doesFileExist(path) then
		local legacyKey = Storage.getLegacyKey(manga)
		local legacyPath = getFilePath(legacyKey)
		if legacyKey ~= "" and doesFileExist(legacyPath) then
			path = legacyPath
		end
	end
	local loaded, ok = Storage.loadTableSafe(
		path,
		makeDefaults(),
		function(raw)
			if raw:find("^%s*return%s") then
				return raw
			end
			return "return " .. raw
		end
	)
	local settings = makeDefaults()
	if ok and type(loaded) == "table" then
		if VALID_ORIENTATION[loaded.Orientation] then
			settings.Orientation = loaded.Orientation
		end
		if VALID_DIRECTION[loaded.ReaderDirection] then
			settings.ReaderDirection = loaded.ReaderDirection
		end
		if VALID_ZOOM[loaded.ZoomReader] then
			settings.ZoomReader = loaded.ZoomReader
		end
		if VALID_TRISTATE[loaded.WebtoonScroll] then
			settings.WebtoonScroll = loaded.WebtoonScroll
		end
		if VALID_TRISTATE[loaded.DoublePage] then
			settings.DoublePage = loaded.DoublePage
		end
		if VALID_TRISTATE[loaded.SplitWideSpreads] then
			settings.SplitWideSpreads = loaded.SplitWideSpreads
		end
	end
	customSettings[key] = settings
	return settings
end

function CuSettings.remove(manga)
	local key = getKey(manga)
	if not key then
		return
	end
	customSettings[key] = nil
	local path = getFilePath(key)
	if doesFileExist(path) then
		deleteFile(path)
	end
end

function CuSettings.changeOrientation(manga)
	local s = CuSettings.load(manga)
	local key = getKey(manga)
	s.Orientation = table.next(s.Orientation, { "Vertical", "Vertical270", "Horizontal", "Default" })
	if resetToDefault(manga, key) then
		save(manga, key)
	end
end

function CuSettings.changeDirection(manga)
	local s = CuSettings.load(manga)
	local key = getKey(manga)
	s.ReaderDirection = table.next(s.ReaderDirection, { "RIGHT", "LEFT", "DOWN", "Default" })
	if resetToDefault(manga, key) then
		save(manga, key)
	end
end

function CuSettings.changeZoom(manga)
	local s = CuSettings.load(manga)
	local key = getKey(manga)
	s.ZoomReader = table.next(s.ZoomReader, { "Smart", "Width", "Height", "Default" })
	if resetToDefault(manga, key) then
		save(manga, key)
	end
end

function CuSettings.changeWebtoonScroll(manga)
	local s = CuSettings.load(manga)
	local key = getKey(manga)
	s.WebtoonScroll = table.next(s.WebtoonScroll, { true, false, "Default" })
	if resetToDefault(manga, key) then
		save(manga, key)
	end
end

function CuSettings.changeDoublePage(manga)
	local s = CuSettings.load(manga)
	local key = getKey(manga)
	s.DoublePage = table.next(s.DoublePage, { true, false, "Default" })
	if resetToDefault(manga, key) then
		save(manga, key)
	end
end

function CuSettings.changeSplitWideSpreads(manga)
	local s = CuSettings.load(manga)
	local key = getKey(manga)
	s.SplitWideSpreads = table.next(s.SplitWideSpreads, { true, false, "Default" })
	if resetToDefault(manga, key) then
		save(manga, key)
	end
end
