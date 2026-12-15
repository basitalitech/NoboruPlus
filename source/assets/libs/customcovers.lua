CustomCovers = {}

local covers = {}
local COVERS_PATH = DATA_ROOT .. "cusettings/_covers.ini"

local function getKey(manga)
	if not manga then
		return nil
	end
	return Storage.getMangaKey(manga)
end

local function save()
	Storage.saveTableAtomic(COVERS_PATH, covers, "", false)
end

function CustomCovers.load()
	local loaded, ok = Storage.loadTableSafe(
		COVERS_PATH,
		{},
		function(raw)
			if raw:find("^%s*return%s") then
				return raw
			end
			return "return " .. raw
		end
	)
	if ok and type(loaded) == "table" then
		covers = loaded
	else
		covers = {}
	end
end

function CustomCovers.setMangaCover(manga, link)
	local key = getKey(manga)
	if not key then
		return
	end
	covers[key] = link
	save()
end

function CustomCovers.remove(manga)
	local key = getKey(manga)
	if key and covers[key] ~= nil then
		covers[key] = nil
		save()
	end
end

function CustomCovers.clear()
	covers = {}
	save()
end

function CustomCovers.hasCustomCover(manga)
	local key = getKey(manga)
	if not key then
		return false
	end
	if covers[key] ~= nil then
		return true
	end
	local legacy = Storage.getLegacyKey(manga)
	return legacy ~= "" and covers[legacy] ~= nil
end

function CustomCovers.getCustomCover(manga)
	local key = getKey(manga)
	if not key then
		return nil
	end
	if covers[key] ~= nil then
		return covers[key]
	end
	local legacy = Storage.getLegacyKey(manga)
	return legacy ~= "" and covers[legacy] or nil
end
