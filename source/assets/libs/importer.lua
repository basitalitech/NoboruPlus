---Focused Local Manga Importer (folders, chapter subfolders, CBZ/ZIP archives)
MangaImporter = {}

local doesFileExist = System.doesFileExist
local doesDirExist = System.doesDirExist
local listDirectory = System.listDirectory
local getTime = System.getTime
local getDate = System.getDate
local copyFile = CopyFile
local listZip = System.listZip
local extractFromZip = System.extractFromZip

local importSeq = 0

local function makeUniqueImportId(prefix)
	importSeq = importSeq + 1
	local h, mn, s = getTime()
	local _, d, mo, y = getDate()
	return string.format("%s%04d%02d%02d%02d%02d%02d_%d", prefix or "I", y, mo, d, h, mn, s, importSeq)
end

---@param path string
---Queues a local folder or archive import task onto ChapterDownloader
function MangaImporter.importManga(path)
	if not path then
		return
	end
	local ft = ChapterDownloader.FileTypes
	local isDir = doesDirExist(path)
	local rawBaseName = path:match(".*/(.-)$") or path
	-- Only strip extension for files; preserve dots in folder names (e.g. "Dr. Stone")
	local mangaName = isDir and rawBaseName or (rawBaseName:match("(.*)%..-$") or rawBaseName)
	local Manga = CreateManga(mangaName, makeUniqueImportId("M"), "", "IMPORTED", "local:book")
	Manga.Location = path:find("^uma0:") and "uma0" or "ux0"

	local this = {
		Type = "Import",
		Key = path,
		MangaName = Manga.Name,
		Drive = "ux0",
		ChapterName = "Importing"
	}
	this.F = function()
		if doesDirExist(path) then
			local rawEntries = listDirectory(path) or {}
			local folders, packages, images = {}, {}, {}
			local rootCoverPath = nil

			for idx = 1, #rawEntries do
				local f = rawEntries[idx]
				if not ft.isJunkName(f.name) then
					if f.directory then
						folders[#folders + 1] = f
					elseif ft.isArchiveName(f.name) then
						packages[#packages + 1] = f
					elseif ft.isImageName(f.name) then
						images[#images + 1] = f
						if f.name:lower():find("^cover%.") then
							rootCoverPath = path .. "/" .. f.name
						end
					end
				end
				if idx % 10 == 0 then
					coroutine.yield("update_count", idx, #rawEntries)
				end
			end

			table.sort(folders, function(a, b) return AlphanumCompare(a.name, b.name) end)
			table.sort(packages, function(a, b) return AlphanumCompare(a.name, b.name) end)
			table.sort(images, function(a, b) return AlphanumCompare(a.name, b.name) end)

			local importType
			if #folders > 0 then
				importType = "folder"
			elseif #packages > 0 then
				importType = "package"
			elseif #images > 0 then
				importType = "image"
			else
				Notifications.push(path .. "\nerror: no supported chapters or images found")
				this.Fail = true
				return
			end

			if importType == "folder" then
				local Chapters = {}
				Cache.addManga(Manga)
				local mk = Cache.getKey(Manga)
				local coverLoaded = false
				if rootCoverPath then
					copyFile(rootCoverPath, DATA_ROOT .. "cache/" .. mk .. "/cover.image")
					coverLoaded = true
				end
				for idx, folder in ipairs(folders) do
					if this.Destroy then
						Cache.removeManga(Manga)
						return
					end
					coroutine.yield("update_count", idx - 1, #folders)
					local subPath = path .. "/" .. folder.name
					local subDir = listDirectory(subPath) or {}
					table.sort(subDir, function(a, b) return AlphanumCompare(a.name, b.name) end)
					local imageLinks = {}
					for j = 1, #subDir do
						local f = subDir[j]
						if not f.directory and ft.isImageName(f.name) then
							imageLinks[#imageLinks + 1] = subPath .. "/" .. f.name
						end
					end
					if #imageLinks > 0 then
						local Chapter = {
							Name = folder.name,
							Link = makeUniqueImportId("C"),
							Pages = {},
							Manga = Manga
						}
						Chapters[#Chapters + 1] = Chapter
						if not coverLoaded then
							copyFile(imageLinks[1], DATA_ROOT .. "cache/" .. mk .. "/cover.image")
							coverLoaded = true
						end
						ChapterDownloader.registerCustomChapter(Chapter, table.concat(imageLinks, "\n"))
					end
				end
				if #Chapters > 0 then
					Cache.saveChapters(Manga, Chapters)
					Database.addManga(Manga)
					ChapterDownloader.save()
				else
					Cache.removeManga(Manga)
					Notifications.push(path .. "\nerror: no supported chapters found")
					this.Fail = true
				end
			elseif importType == "image" then
				local imageLinks = {}
				for i = 1, #images do
					imageLinks[#imageLinks + 1] = path .. "/" .. images[i].name
				end
				local Chapter = {
					Name = Manga.Name,
					Link = makeUniqueImportId("C"),
					Pages = {},
					Manga = Manga
				}
				Cache.addManga(Manga, { Chapter })
				copyFile(rootCoverPath or imageLinks[1], DATA_ROOT .. "cache/" .. Cache.getKey(Manga) .. "/cover.image")
				ChapterDownloader.registerCustomChapter(Chapter, table.concat(imageLinks, "\n"))
				Database.addManga(Manga)
				ChapterDownloader.save()
			elseif importType == "package" then
				Cache.addManga(Manga)
				local mk = Cache.getKey(Manga)
				local Chapters = {}
				local coverLoaded = false
				if rootCoverPath then
					copyFile(rootCoverPath, DATA_ROOT .. "cache/" .. mk .. "/cover.image")
					coverLoaded = true
				end
				for idx, pack in ipairs(packages) do
					if this.Destroy then
						Cache.removeManga(Manga)
						return
					end
					coroutine.yield("update_count", idx - 1, #packages)
					local packPath = path .. "/" .. pack.name
					local zipDir = listZip(packPath) or {}
					table.sort(zipDir, function(a, b) return AlphanumCompare(a.name, b.name) end)
					local firstImage = nil
					for _, file in ipairs(zipDir) do
						if not file.directory and ft.isImageName(file.name) then
							firstImage = file.name
							break
						end
					end
					if firstImage then
						local Chapter = {
							Name = pack.name:match("(.*)%..-$") or pack.name,
							Link = makeUniqueImportId("C"),
							Pages = {},
							Manga = Manga
						}
						if not coverLoaded then
							extractFromZip(packPath, firstImage, DATA_ROOT .. "cache/" .. mk .. "/cover.image")
							coverLoaded = true
						end
						Chapters[#Chapters + 1] = Chapter
						ChapterDownloader.registerCustomChapter(Chapter, packPath)
					else
						Notifications.push(pack.name .. "\nerror: no supported images found")
					end
				end
				if #Chapters > 0 then
					Cache.saveChapters(Manga, Chapters)
					Database.addManga(Manga)
					ChapterDownloader.save()
				else
					Cache.removeManga(Manga)
					Notifications.push(Manga.Name .. "\nerror: no supported chapters found")
					this.Fail = true
				end
			end
		elseif doesFileExist(path) then
			if ft.isArchiveName(path) then
				Cache.addManga(Manga)
				local mk = Cache.getKey(Manga)
				local Chapter = {
					Name = mangaName,
					Link = makeUniqueImportId("C"),
					Pages = {},
					Manga = Manga
				}
				local zipDir = listZip(path) or {}
				table.sort(zipDir, function(a, b) return AlphanumCompare(a.name, b.name) end)
				local firstImage = nil
				local hasWebp = false
				for _, file in ipairs(zipDir) do
					if not file.directory then
						if ft.isImageName(file.name) then
							firstImage = file.name
							break
						elseif ft.isWebpName(file.name) then
							hasWebp = true
						end
					end
				end
				if firstImage then
					extractFromZip(path, firstImage, DATA_ROOT .. "cache/" .. mk .. "/cover.image")
					ChapterDownloader.registerCustomChapter(Chapter, path)
					Cache.saveChapters(Manga, { Chapter })
					Database.addManga(Manga)
					ChapterDownloader.save()
				else
					Cache.removeManga(Manga)
					if hasWebp then
						Notifications.push("WebP images inside CBZ are not supported yet (convert to JPG/PNG)", 3000)
					else
						Notifications.push(path .. "\nerror: no supported images found")
					end
					this.Fail = true
				end
			else
				Notifications.push(path .. "\nerror: this format not supported")
				this.Fail = true
			end
		else
			Notifications.push(path .. "\nerror: file or folder not found")
			this.Fail = true
		end
	end
	ChapterDownloader.enqueueTask(this)
end
