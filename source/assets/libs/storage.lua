---Centralized safe persistence, path constants, key hashing, and Noboru migration for NoboruPlus
Storage = {}

APP_NAME = "NoboruPlus"
APP_TITLE_ID = "NOBPL0001"
UPDATER_TITLE_ID = "NOBPLUPDT"
DATA_SUBDIR = "data/noboruplus"
DATA_ROOT = "ux0:data/noboruplus/"
UMA0_ROOT = "uma0:data/noboruplus/"
LEGACY_DATA_ROOT = "ux0:data/noboru/"

local openFile = System.openFile
local closeFile = System.closeFile
local readFile = System.readFile
local writeFile = System.writeFile
local sizeFile = System.sizeFile
local deleteFile = System.deleteFile
local doesFileExist = System.doesFileExist
local doesDirExist = System.doesDirExist
local createDirectory = System.createDirectory
local listDirectory = System.listDirectory
local renameFile = System.rename
local copyFile = CopyFile

local bxor = bit32.bxor
local band = bit32.band
local byte = string.byte
local format = string.format

---Deterministic 64-bit FNV-1a hash returned as 16-char lowercase hex
---@param str string
---@return string
function Storage.hashString(str)
	str = tostring(str or "")
	local h1 = 0x811c9dc5
	local h2 = 0x050c5d1f
	for i = 1, #str do
		local b = byte(str, i)
		h1 = bxor(h1, b)
		h1 = band(h1 * 0x01000193, 0xFFFFFFFF)
		h2 = bxor(h2, b)
		h2 = band(h2 * 0x01000193 + i, 0xFFFFFFFF)
	end
	return format("%08x%08x", h1, h2)
end

---Returns legacy unhashed key (used for backward compatibility with migrated Noboru data)
---@param manga table
---@return string
function Storage.getLegacyKey(manga)
	if not manga then
		return ""
	end
	return ((manga.ParserID or "") .. (manga.Link or "")):gsub("%p", "")
end

---Returns a FAT32-safe, collision-resistant key for a manga
---Prefers existing legacy cache directory if present so migrated Noboru data works seamlessly
---@param manga table
---@return string
function Storage.getMangaKey(manga)
	if not manga then
		return ""
	end
	local parserId = tostring(manga.ParserID or "UNKNOWN")
	local link = tostring(manga.Link or "")
	local legacy = (parserId .. link):gsub("%p", "")
	if #legacy > 0 and #legacy <= 120 and doesDirExist(DATA_ROOT .. "cache/" .. legacy) then
		return legacy
	end
	local safePrefix = parserId:gsub("[^%w]", ""):sub(1, 24)
	if safePrefix == "" then
		safePrefix = "M"
	end
	return safePrefix .. "_" .. Storage.hashString(parserId .. "\0" .. link)
end

---Returns a FAT32-safe key for a saved chapter
---@param chapter table
---@return string
function Storage.getChapterKey(chapter)
	if not chapter or not chapter.Manga then
		return ""
	end
	local mangaKey = Storage.getMangaKey(chapter.Manga)
	local link = tostring(chapter.Link or "")
	local legacy = Storage.getLegacyKey(chapter.Manga) .. "_" .. link:gsub("%p", "")
	if #legacy <= 120 and (doesDirExist(DATA_ROOT .. "chapters/" .. legacy) or doesDirExist(UMA0_ROOT .. "chapters/" .. legacy)) then
		return legacy
	end
	return mangaKey .. "_" .. Storage.hashString(link)
end

---Atomically writes a Lua table file via temp file + rename so crashes never leave 0-byte files
---@param path string
---@param tbl table
---@param prefix string|nil Defaults to "return "
---@param fast boolean|nil
---@return boolean
function Storage.saveTableAtomic(path, tbl, prefix, fast)
	prefix = prefix == nil and "return " or prefix
	local ok, serialized = pcall(table.serialize, tbl, fast)
	if not ok or type(serialized) ~= "string" then
		if Console then
			Console.error("Storage.saveTableAtomic serialize failed: " .. tostring(serialized))
		end
		return false
	end
	local content = prefix .. serialized
	local tmpPath = path .. ".tmp"
	if doesFileExist(tmpPath) then
		deleteFile(tmpPath)
	end
	local fh = openFile(tmpPath, FCREATE)
	if not fh then
		if Console then
			Console.error("Storage.saveTableAtomic failed to open: " .. tmpPath)
		end
		return false
	end
	writeFile(fh, content, #content)
	closeFile(fh)
	if not doesFileExist(tmpPath) then
		return false
	end
	if doesFileExist(path) then
		deleteFile(path)
	end
	if renameFile then
		renameFile(tmpPath, path)
	else
		copyFile(tmpPath, path)
		deleteFile(tmpPath)
	end
	return doesFileExist(path)
end

---Safely loads a serialized Lua table in a sandboxed empty environment
---If the file is corrupted, preserves a `.bak` copy instead of wiping it
---@param path string
---@param fallback table|nil
---@param wrapperFn function|nil Optional transform `(rawContent) -> luaCode`
---@return table, boolean
function Storage.loadTableSafe(path, fallback, wrapperFn)
	fallback = fallback or {}
	if not doesFileExist(path) then
		return fallback, false
	end
	local fh = openFile(path, FREAD)
	if not fh then
		return fallback, false
	end
	local sz = sizeFile(fh) or 0
	if sz <= 0 then
		closeFile(fh)
		return fallback, false
	end
	local raw = readFile(fh, sz)
	closeFile(fh)
	if not raw or raw == "" then
		return fallback, false
	end
	local code = wrapperFn and wrapperFn(raw) or raw
	local chunk, loadErr = load(code, path, "t", {})
	if not chunk then
		if Console then
			Console.error("Storage.loadTableSafe syntax error in " .. path .. ": " .. tostring(loadErr))
		end
		local bakPath = path .. ".bak"
		if not doesFileExist(bakPath) then
			pcall(copyFile, path, bakPath)
		end
		return fallback, false
	end
	local ok, result = pcall(chunk)
	if not ok or type(result) ~= "table" then
		if Console then
			Console.error("Storage.loadTableSafe runtime error in " .. path .. ": " .. tostring(result))
		end
		local bakPath = path .. ".bak"
		if not doesFileExist(bakPath) then
			pcall(copyFile, path, bakPath)
		end
		return fallback, false
	end
	return result, true
end

---Recursively copies a directory using chunked CopyFile (non-destructive)
---@param src string
---@param dst string
local function copyDirRecursive(src, dst)
	if not doesDirExist(src) then
		return 0
	end
	if not doesDirExist(dst) then
		createDirectory(dst)
	end
	local copied = 0
	local items = listDirectory(src) or {}
	for i = 1, #items do
		local item = items[i]
		local s = src .. "/" .. item.name
		local d = dst .. "/" .. item.name
		if item.directory then
			copied = copied + copyDirRecursive(s, d)
		else
			if not doesFileExist(d) then
				pcall(copyFile, s, d)
				copied = copied + 1
			end
		end
	end
	return copied
end

---Checks if legacy original Noboru data exists on ux0:
---@return boolean
function Storage.hasLegacyNoboruData()
	return doesDirExist(LEGACY_DATA_ROOT) and (
		doesFileExist(LEGACY_DATA_ROOT .. "save.dat") or
		doesFileExist(LEGACY_DATA_ROOT .. "cache/info.txt") or
		doesFileExist(LEGACY_DATA_ROOT .. "c.c")
	)
end

---One-click non-destructive migration from ux0:data/noboru/ to ux0:data/noboruplus/
---@return boolean, string
function Storage.migrateFromNoboru()
	if not Storage.hasLegacyNoboruData() then
		return false, "No original Noboru data found at ux0:data/noboru/"
	end
	local count = 0
	local singleFiles = { "save.dat", "c.c" }
	for i = 1, #singleFiles do
		local f = singleFiles[i]
		if doesFileExist(LEGACY_DATA_ROOT .. f) then
			pcall(copyFile, LEGACY_DATA_ROOT .. f, DATA_ROOT .. f)
			count = count + 1
		end
	end
	count = count + copyDirRecursive(LEGACY_DATA_ROOT .. "cache", DATA_ROOT .. "cache")
	count = count + copyDirRecursive(LEGACY_DATA_ROOT .. "cusettings", DATA_ROOT .. "cusettings")
	count = count + copyDirRecursive(LEGACY_DATA_ROOT .. "chapters", DATA_ROOT .. "chapters")
	if doesDirExist("uma0:data/noboru/chapters") and doesDirExist("uma0:") then
		if not doesDirExist("uma0:data") then
			createDirectory("uma0:data")
		end
		if not doesDirExist("uma0:data/noboruplus") then
			createDirectory("uma0:data/noboruplus")
		end
		count = count + copyDirRecursive("uma0:data/noboru/chapters", "uma0:data/noboruplus/chapters")
	end
	-- Reload in-memory stores if loaded
	if Cache and Cache.load then
		pcall(Cache.load)
		pcall(Cache.loadHistory)
	end
	if Database and Database.load then
		pcall(Database.load)
	end
	if ChapterSaver and ChapterSaver.load then
		pcall(ChapterSaver.load)
	end
	if CustomCovers and CustomCovers.load then
		pcall(CustomCovers.load)
	end
	return true, "Migrated " .. count .. " files from Noboru"
end
