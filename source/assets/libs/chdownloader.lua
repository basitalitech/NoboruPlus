---Focused Chapter Downloader, Task Queue, and Saved-Chapter Registry
ChapterDownloader = {}

local allKeys = {}
local orderList = {}
local currentTask = nil
local Downloading = {}

local FOLDER = DATA_ROOT .. "chapters/"
local CHAPTERSAV_PATH = DATA_ROOT .. "c.c"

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
local getFreeSpace = System.getFreeSpace
local statFile = System.statFile
local listZip = System.listZip
local getPictureResolution = System.getPictureResolution

local is_notifyied = false
local is_notify_needed = true
local are_saved_chapters_updated = false
local cached = {}

local function isJunkName(name)
	if not name or name == "" then
		return true
	end
	if name:find("^__MACOSX") or name:find("/__MACOSX") then
		return true
	end
	local base = name:match("([^/]+)$") or name
	return base:sub(1, 1) == "." or base:lower() == "thumbs.db"
end

local function isArchiveName(name)
	if not name or isJunkName(name) then
		return false
	end
	local lower = name:lower()
	return lower:find("%.cbz$") ~= nil or lower:find("%.zip$") ~= nil
end

local function isImageName(name)
	if not name or isJunkName(name) then
		return false
	end
	local lower = name:lower()
	return lower:find("%.jpe?g$") ~= nil or lower:find("%.png$") ~= nil or lower:find("%.bmp$") ~= nil or lower:find("%.gif$") ~= nil or lower:find("%.image$") ~= nil
end

local function isWebpName(name)
	return name ~= nil and not isJunkName(name) and name:lower():find("%.webp$") ~= nil
end

ChapterDownloader.FileTypes = {
	isJunkName = isJunkName,
	isArchiveName = isArchiveName,
	isImageName = isImageName,
	isWebpName = isWebpName
}

local function getKey(chapter)
	return Storage.getChapterKey(chapter)
end

ChapterDownloader.getKey = getKey

local function getDriveChaptersPath(drive)
	local d = (drive == true or not drive) and "ux0" or drive
	return d .. ":" .. DATA_SUBDIR .. "/chapters/"
end

---Enqueues a download or import coroutine task onto the shared worker queue
---@param task table { Type, Key, MangaName, ChapterName, Drive, F }
---@return boolean
function ChapterDownloader.enqueueTask(task)
	if not task or not task.Key or Downloading[task.Key] then
		return false
	end
	Downloading[task.Key] = task
	are_saved_chapters_updated = false
	orderList[#orderList + 1] = task
	return true
end

---Registers a local custom chapter pointer (folder image list or CBZ/ZIP archive path)
function ChapterDownloader.registerCustomChapter(chapter, content)
	local k = getKey(chapter)
	removeDirectory(FOLDER .. k)
	createDirectory(FOLDER .. k)
	local fh = openFile(FOLDER .. k .. "/custom.txt", FCREATE)
	if fh then
		writeFile(fh, content, #content)
		closeFile(fh)
	end
	allKeys[k] = true
end

---Updates active download & import coroutine tasks safely
function ChapterDownloader.update()
	if #orderList == 0 and currentTask == nil then
		is_notifyied = false
		return
	end
	if not currentTask then
		currentTask = table.remove(orderList, 1)
		are_saved_chapters_updated = false
		if not currentTask then
			return
		end
		if currentTask.Destroy then
			Downloading[currentTask.Key] = nil
			currentTask = nil
			return
		end
		local driveRoot = (currentTask.Drive or "ux0") .. ":"
		if currentTask.Type == "Download" and getFreeSpace(driveRoot) < 40 * 1024 * 1024 then
			if not is_notifyied then
				Notifications.push(Language[Settings.Language].NOTIFICATIONS.NO_SPACE_LEFT)
				is_notifyied = true
			end
			Downloading[currentTask.Key] = nil
			currentTask = nil
			return
		end
		currentTask.Co = coroutine.create(currentTask.F)
	else
		if coroutine.status(currentTask.Co) ~= "dead" then
			local ok, msg, var1, var2 = coroutine.resume(currentTask.Co)
			if ok then
				if currentTask.Destroy then
					if currentTask.Notify and not Settings.SilentDownloads then
						Notifications.push(string.format(Language[Settings.Language].NOTIFICATIONS.CANCEL_DOWNLOAD, currentTask.MangaName, currentTask.ChapterName))
					end
					Downloading[currentTask.Key] = nil
					are_saved_chapters_updated = false
					currentTask = nil
				elseif msg == "update_count" or msg == "update_count+false" then
					currentTask.page = var1
					currentTask.page_count = var2
				end
			else
				Console.error("ChapterDownloader error: " .. tostring(msg))
				Downloading[currentTask.Key] = nil
				are_saved_chapters_updated = false
				currentTask = nil
			end
		else
			if not currentTask.Fail and not currentTask.Destroy then
				if currentTask.Type == "Download" and not Settings.SilentDownloads then
					Notifications.push(string.format(Language[Settings.Language].NOTIFICATIONS.END_DOWNLOAD, currentTask.MangaName, currentTask.ChapterName))
				elseif currentTask.Type == "Import" then
					Notifications.push(Language[Settings.Language].NOTIFICATIONS.IMPORT_COMPLETED)
				end
			end
			Downloading[currentTask.Key] = nil
			are_saved_chapters_updated = false
			currentTask = nil
		end
	end
end

---@param chapter table
---@param silent boolean|nil
---Queues a resumable chapter download task
function ChapterDownloader.downloadChapter(chapter, silent)
	if not chapter or not chapter.Manga then
		return
	end
	local k = getKey(chapter)
	if Downloading[k] then
		return
	end
	local task = {
		Type = "Download",
		Key = k,
		MangaName = chapter.Manga.Name or "Manga",
		ChapterName = chapter.Name or "Chapter",
		Drive = Settings.getSaveDrivePath()
	}
	task.F = function()
		local FolderPath = getDriveChaptersPath(task.Drive)
		local chapterDir = FolderPath .. k
		if not doesDirExist(chapterDir) then
			createDirectory(chapterDir)
		end
		local t = {}
		local retry_get_chptrs = 0
		while retry_get_chptrs < 3 do
			if task.Destroy then
				return
			end
			ParserManager.prepareChapter(chapter, t)
			while ParserManager.check(t) do
				if task.Destroy then
					ParserManager.remove(t)
					return
				end
				coroutine.yield("update_count", 0, 0)
			end
			if #t < 1 then
				Console.error("error getting pages for " .. task.ChapterName)
				retry_get_chptrs = retry_get_chptrs + 1
				if retry_get_chptrs < 3 then
					if not Threads.netActionUnSafe(Network.isWifiEnabled) then
						ConnectMessage.show()
					end
					while ConnectMessage.isActive() do
						if task.Destroy then
							return
						end
						coroutine.yield(true)
					end
				end
			else
				break
			end
			coroutine.yield(true)
		end
		if #t < 1 then
			Notifications.pushUnique(Language[Settings.Language].NOTIFICATIONS.NET_PROBLEM .. "\nMaybe chapter has 0 pages")
			removeDirectory(chapterDir)
			task.Fail = true
			return
		end
		local parser = GetParserByID(chapter.Manga.ParserID)
		if not parser then
			Notifications.pushUnique("Parser not found: " .. tostring(chapter.Manga.ParserID))
			task.Fail = true
			return
		end
		for i = 1, #t do
			if task.Destroy then
				return
			end
			coroutine.yield("update_count", i - 1, #t)
			local pageFile = chapterDir .. "/" .. i .. ".image"
			if doesFileExist(pageFile) and (getPictureResolution(pageFile) or -1) > 0 then
				coroutine.yield("update_count", i, #t)
			else
				local retry = 0
				while retry < 3 do
					if task.Destroy then
						return
					end
					local result = {}
					local okPage, errPage = pcall(parser.loadChapterPage, parser, t[i], result)
					if not okPage then
						Console.error("loadChapterPage error: " .. tostring(errPage))
					end
					coroutine.yield(false)
					if task.Destroy then
						return
					end
					if result.Link then
						Threads.insertTask(
							result,
							{
								Type = "FileDownload",
								Link = result.Link,
								Path = pageFile
							}
						)
						while Threads.check(result) do
							if task.Destroy then
								Threads.remove(result)
								return
							end
							local progress = Threads.getProgress(result)
							coroutine.yield("update_count+false", i - 1 + progress, #t)
						end
					end
					if doesFileExist(pageFile) and (getPictureResolution(pageFile) or -1) > 0 then
						break
					else
						if doesFileExist(pageFile) then
							deleteFile(pageFile)
						end
						Console.error("download/image failed for " .. k .. "/" .. i .. ".image")
						retry = retry + 1
						if retry < 3 then
							if not Threads.netActionUnSafe(Network.isWifiEnabled) then
								ConnectMessage.show()
							end
							while ConnectMessage.isActive() do
								if task.Destroy then
									return
								end
								coroutine.yield(true)
							end
						end
					end
					coroutine.yield(true)
				end
				if retry >= 3 then
					Notifications.pushUnique(Language[Settings.Language].NOTIFICATIONS.NET_PROBLEM)
					task.Fail = true
					return
				end
			end
		end
		local countStr = tostring(#t)
		local fh = openFile(chapterDir .. "/done.txt", FCREATE)
		if fh then
			writeFile(fh, countStr, #countStr)
			closeFile(fh)
		end
		allKeys[k] = task.Drive
		ChapterDownloader.save()
	end
	ChapterDownloader.enqueueTask(task)
	if not silent and not Settings.SilentDownloads then
		Notifications.push(string.format(Language[Settings.Language].NOTIFICATIONS.START_DOWNLOAD, task.MangaName, task.ChapterName))
	end
end

function ChapterDownloader.is_download_running()
	return currentTask ~= nil or #orderList > 0
end

local function stop(key, silent)
	local task = Downloading[key]
	if not task then
		return
	end
	if task == currentTask then
		task.Destroy = true
		task.Notify = silent == nil
		if task.Type == "Download" then
			Network.stopCurrentDownload()
		end
	else
		local newOrder = {}
		for i = 1, #orderList do
			local v = orderList[i]
			if v == task then
				if is_notify_needed and silent == nil and not Settings.SilentDownloads then
					Notifications.push(string.format(Language[Settings.Language].NOTIFICATIONS.CANCEL_DOWNLOAD, v.MangaName, v.ChapterName))
				end
			else
				newOrder[#newOrder + 1] = v
			end
		end
		orderList = newOrder
		Downloading[key] = nil
	end
	are_saved_chapters_updated = false
end

function ChapterDownloader.stopList(chapters, silent)
	local newOrder = {}
	local toRemove = {}
	for _, v in ipairs(chapters) do
		local key = getKey(v)
		local d = Downloading[key]
		if d then
			if d == currentTask then
				d.Destroy = true
				d.Notify = silent == nil
				if d.Type == "Download" then
					Network.stopCurrentDownload()
				end
			else
				toRemove[d] = true
				Downloading[key] = nil
			end
		end
	end
	for i = 1, #orderList do
		if not toRemove[orderList[i]] then
			newOrder[#newOrder + 1] = orderList[i]
		end
	end
	orderList = newOrder
	are_saved_chapters_updated = false
end

function ChapterDownloader.stop(chapter, silent)
	if chapter then
		stop(getKey(chapter), silent)
	end
end

function ChapterDownloader.stopByListItem(item)
	if item then
		stop(item.Key)
	end
end

function ChapterDownloader.delete(chapter, silent)
	if not chapter then
		return
	end
	local k = getKey(chapter)
	if allKeys[k] then
		local FolderPath = getDriveChaptersPath(allKeys[k])
		removeDirectory(FolderPath .. k)
		allKeys[k] = nil
		ChapterDownloader.save()
		if not silent and not Settings.SilentDownloads then
			Notifications.push(string.format(Language[Settings.Language].NOTIFICATIONS.CHAPTER_REMOVE, chapter.Name or k))
		end
	end
end

function ChapterDownloader.removeByKeyUnsafe(key)
	allKeys[key] = nil
	ChapterDownloader.save()
end

function ChapterDownloader.getDownloadingList()
	if are_saved_chapters_updated then
		return cached
	end
	local list = {}
	if currentTask then
		list[1] = currentTask
	end
	for i = 1, #orderList do
		list[#list + 1] = orderList[i]
	end
	are_saved_chapters_updated = true
	cached = list
	return cached
end

function ChapterDownloader.clearDownloadingList()
	if currentTask then
		stop(currentTask.Key, true)
	end
	for i = 1, #orderList do
		local t = orderList[i]
		if t and t.Key then
			Downloading[t.Key] = nil
		end
	end
	orderList = {}
	are_saved_chapters_updated = false
end

function ChapterDownloader.check(chapter)
	if not chapter then
		return false
	end
	if chapter.FastLoad then
		return true
	end
	if not chapter.Manga then
		return false
	end
	local key = allKeys[getKey(chapter)]
	return key == true or key == "ux0" or (key == "uma0" and doesDirExist(UMA0_ROOT))
end

function ChapterDownloader.is_downloading(chapter)
	if not chapter or not chapter.Manga then
		return nil
	end
	return Downloading[getKey(chapter)]
end

function ChapterDownloader.getChapter(chapter)
	if not chapter then
		return { Done = true }
	end
	if chapter.FastLoad then
		local _table_ = { Done = true }
		local info = statFile(chapter.Path)
		if info and info.directory then
			local dir = listDirectory(chapter.Path) or {}
			table.sort(dir, function(a, b) return AlphanumCompare(a.name, b.name) end)
			for _, file in ipairs(dir) do
				if not file.directory and isImageName(file.name) then
					_table_[#_table_ + 1] = { Path = chapter.Path .. "/" .. file.name }
				end
			end
		else
			local zip = listZip(chapter.Path) or {}
			table.sort(zip, function(a, b) return AlphanumCompare(a.name, b.name) end)
			for _, file in ipairs(zip) do
				if not file.directory and isImageName(file.name) then
					_table_[#_table_ + 1] = { Extract = file.name, Path = chapter.Path }
				end
			end
		end
		return _table_
	end
	local k = getKey(chapter)
	local _table_ = { Done = true }
	if allKeys[k] then
		local FolderPath = getDriveChaptersPath(allKeys[k])
		local customPath = FolderPath .. k .. "/custom.txt"
		if doesFileExist(customPath) then
			local fh_2 = openFile(customPath, FREAD)
			local pathes = fh_2 and readFile(fh_2, sizeFile(fh_2)) or ""
			if fh_2 then
				closeFile(fh_2)
			end
			local lines = ToLines(pathes)
			if #lines == 1 and isArchiveName(lines[1]) then
				local zip = listZip(lines[1]) or {}
				table.sort(zip, function(a, b) return AlphanumCompare(a.name, b.name) end)
				for _, file in ipairs(zip) do
					if not file.directory and isImageName(file.name) then
						_table_[#_table_ + 1] = { Extract = file.name, Path = lines[1] }
					end
				end
			else
				for i = 1, #lines do
					if lines[i] ~= "" then
						_table_[#_table_ + 1] = { Path = lines[i] }
					end
				end
			end
		else
			local pages = 0
			local donePath = FolderPath .. k .. "/done.txt"
			if doesFileExist(donePath) then
				local fh_2 = openFile(donePath, FREAD)
				if fh_2 then
					pages = tonumber(readFile(fh_2, sizeFile(fh_2))) or 0
					closeFile(fh_2)
				end
			end
			if pages <= 0 then
				pages = math.max(0, #(listDirectory(FolderPath .. k) or {}) - 1)
			end
			for i = 1, pages do
				_table_[i] = { Path = FolderPath .. k .. "/" .. i .. ".image" }
			end
		end
	end
	return _table_
end

function ChapterDownloader.save()
	Storage.saveTableAtomic(CHAPTERSAV_PATH, allKeys, "Keys = ", true)
end

function ChapterDownloader.load()
	allKeys = {}
	local keys, ok = Storage.loadTableSafe(
		CHAPTERSAV_PATH,
		{},
		function(raw)
			if raw:find("^%s*return%s") then
				return raw
			end
			return "local " .. raw .. " return Keys"
		end
	)
	if not ok then
		return
	end
	local cnt = 0
	for _ in pairs(keys) do
		cnt = cnt + 1
	end
	local uma0Mounted = doesDirExist(UMA0_ROOT)
	local cntr = 1
	for k, drive in pairs(keys) do
		local FolderPath = getDriveChaptersPath(drive)
		coroutine.yield("ChapterDownloader: Checking " .. FolderPath .. k, cnt > 0 and (cntr / cnt) or 1)
		if drive == "uma0" and not uma0Mounted then
			allKeys[k] = drive
		elseif not Settings.SkipCacheChapterChecking then
			if doesFileExist(FolderPath .. k .. "/custom.txt") then
				local fh_2 = openFile(FolderPath .. k .. "/custom.txt", FREAD)
				local pathes = fh_2 and readFile(fh_2, sizeFile(fh_2)) or ""
				if fh_2 then
					closeFile(fh_2)
				end
				local valid = true
				for _, p in ipairs(ToLines(pathes)) do
					if p ~= "" and not doesFileExist(p) then
						if not (p:find("^uma0:") and not uma0Mounted) then
							valid = false
							break
						end
					end
				end
				if valid then
					allKeys[k] = drive
				else
					removeDirectory(FolderPath .. k)
					Notifications.push("chapters_error\n" .. k)
				end
			elseif doesFileExist(FolderPath .. k .. "/done.txt") then
				local fh_2 = openFile(FolderPath .. k .. "/done.txt", FREAD)
				local pages = fh_2 and readFile(fh_2, sizeFile(fh_2)) or "0"
				if fh_2 then
					closeFile(fh_2)
				end
				local lDir = listDirectory(FolderPath .. k) or {}
				if tonumber(pages) == #lDir - 1 then
					allKeys[k] = drive
				else
					removeDirectory(FolderPath .. k)
					Notifications.push("chapters_error\n" .. k)
				end
			else
				removeDirectory(FolderPath .. k)
				Notifications.push("chapters_error\n" .. k)
			end
		else
			allKeys[k] = drive
		end
		cntr = cntr + 1
	end
	local dirList = listDirectory(DATA_ROOT .. "chapters") or {}
	for _, v in ipairs(dirList) do
		if not allKeys[v.name] and v.directory then
			removeDirectory(DATA_ROOT .. "chapters/" .. v.name)
		end
	end
	if uma0Mounted then
		dirList = listDirectory(UMA0_ROOT .. "chapters") or {}
		for _, v in ipairs(dirList) do
			if not allKeys[v.name] and v.directory then
				removeDirectory(UMA0_ROOT .. "chapters/" .. v.name)
			end
		end
	end
end

function ChapterDownloader.setKey(key)
	allKeys[key] = true
	ChapterDownloader.save()
end

function ChapterDownloader.clear()
	is_notify_needed = false
	ChapterDownloader.clearDownloadingList()
	is_notify_needed = true
	removeDirectory(DATA_ROOT .. "chapters")
	createDirectory(DATA_ROOT .. "chapters")
	if doesDirExist(UMA0_ROOT) then
		removeDirectory(UMA0_ROOT .. "chapters")
		createDirectory(UMA0_ROOT .. "chapters")
	end
	allKeys = {}
	ChapterDownloader.save()
	Notifications.push(Language[Settings.Language].NOTIFICATIONS.CHAPTERS_CLEARED)
end
