Import = {}

local listDirectory = System.listDirectory
local doesDirExist = System.doesDirExist

local currentDrive = "ux0"
local relPath = ""
local directoryList = nil

local function isJunk(name)
	return not name or name == "__MACOSX" or name:sub(1, 1) == "."
end

local function isArchive(name)
	if not name then
		return false
	end
	local lower = name:lower()
	return lower:find("%.cbz$") ~= nil or lower:find("%.zip$") ~= nil
end

local function isImage(name)
	if not name then
		return false
	end
	local lower = name:lower()
	return lower:find("%.jpe?g$") ~= nil or lower:find("%.png$") ~= nil or lower:find("%.bmp$") ~= nil or lower:find("%.gif$") ~= nil
end

local function getCurrentDir()
	local base = currentDrive .. ":" .. DATA_SUBDIR .. "/import/"
	return relPath ~= "" and (base .. relPath .. "/") or base
end

function Import.refresh()
	directoryList = nil
end

---@return table
---Gives sorted folder list of opened directory
function Import.listDir()
	if directoryList == nil then
		local dirPath = getCurrentDir()
		local rawList = listDirectory(dirPath) or {}
		local folders = {}
		local files = {}
		local hasDirectImages = false

		for i = 1, #rawList do
			local f = rawList[i]
			if not isJunk(f.name) then
				if f.directory then
					f.active = true
					folders[#folders + 1] = f
				else
					if isImage(f.name) then
						hasDirectImages = true
					end
					f.active = isArchive(f.name)
					files[#files + 1] = f
				end
			end
		end

		table.sort(folders, function(a, b) return AlphanumCompare(a.name, b.name) end)
		table.sort(files, function(a, b) return AlphanumCompare(a.name, b.name) end)

		local newList = {}
		if currentDrive == "uma0" or relPath ~= "" then
			newList[#newList + 1] = {
				name = "...",
				directory = true,
				active = true,
				size = 0
			}
		elseif doesDirExist(UMA0_ROOT .. "import") then
			newList[#newList + 1] = {
				name = UMA0_ROOT .. "import",
				directory = true,
				active = false,
				isExternalDrive = true,
				size = 0
			}
		end

		if hasDirectImages and (relPath ~= "" or currentDrive == "uma0") then
			newList[#newList + 1] = {
				name = "[Read Folder]",
				directory = false,
				active = true,
				isReadFolder = true,
				size = 0
			}
		end

		for i = 1, #folders do
			newList[#newList + 1] = folders[i]
		end
		for i = 1, #files do
			newList[#newList + 1] = files[i]
		end
		directoryList = newList
	end
	return directoryList
end

local function openFastLoad(name, fullPath)
	local cleanName = name:match("(.*)%..-$") or name
	local uniqueLink = "LOCAL_" .. Storage.hashString(fullPath)
	Reader.load(
		{
			{
				FastLoad = true,
				Name = cleanName,
				Link = uniqueLink,
				Path = fullPath,
				Pages = {},
				Manga = {
					Name = cleanName,
					Link = uniqueLink,
					ImageLink = "",
					ParserID = "IMPORTED"
				}
			}
		},
		1
	)
	AppMode = READER
end

---@param item table
function Import.go(item)
	if not item then
		return
	end
	if item.name == "..." then
		Import.back()
	elseif item.isExternalDrive then
		currentDrive = "uma0"
		relPath = ""
		directoryList = nil
	elseif item.isReadFolder then
		local dirPath = getCurrentDir():gsub("/$", "")
		local folderName = dirPath:match(".*/(.-)$") or "Folder"
		openFastLoad(folderName, dirPath)
	elseif item.directory then
		relPath = relPath ~= "" and (relPath .. "/" .. item.name) or item.name
		directoryList = nil
	elseif isArchive(item.name) then
		openFastLoad(item.name, getCurrentDir() .. item.name)
	end
end

---@param item table
---@return boolean
function Import.canImport(item)
	return item ~= nil and item.name ~= "..." and not item.isReadFolder and not item.isExternalDrive and item.active == true
end

---@param item table
---@return string|nil
function Import.getPath(item)
	if not item or item.isExternalDrive or item.isReadFolder then
		return nil
	end
	return getCurrentDir() .. item.name
end

function Import.back()
	if relPath ~= "" then
		local parent = relPath:match("^(.+)/[^/]+$")
		relPath = parent or ""
		directoryList = nil
	elseif currentDrive == "uma0" then
		currentDrive = "ux0"
		relPath = ""
		directoryList = nil
	end
end

---@return boolean
function Import.canBack()
	return relPath ~= "" or currentDrive == "uma0"
end
