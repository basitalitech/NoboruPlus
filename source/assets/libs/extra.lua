Extra = {}

local status = "END"
local selectedManga
local chaptersList = {}
local selectedExtraMenu = {}
local selectedPage = nil
local customSettings = {}

local writeFile = System.writeFile
local closeFile = System.closeFile
local deleteFile = System.deleteFile
local openFile = System.openFile
local doesFileExist = System.doesFileExist
local callUri = System.executeUri
local extractZip = System.extractFromZip
local copyFile = CopyFile

local slider = CreateSlider()

local TOUCH_MODES = TOUCH_MODES
local DEFAULT_MAX_EXTRA_MENU_WIDTH = 512
local EXTRA_MENU_NORMAL = {"DownloadAll", "DownloadUnread", "MarkAllRead", "RemoveAll", "CancelAll", "ClearBookmarks", "ResetCover"}
local EXTRA_MENU_NORMAL_WITH_BROWSER = {"OpenMangaInBrowser", "DownloadAll", "DownloadUnread", "MarkAllRead", "RemoveAll", "CancelAll", "ClearBookmarks", "ResetCover"}
local EXTRA_MENU_IMPORTED = {"MarkAllRead", "ClearBookmarks"}
local EXTRA_MENU_READER = {"OpenInBrowser", "ReaderOrientation", "ReaderDirection", "ZoomReader", "WebtoonScroll", "DoublePage", "SplitWideSpreads", "SetPageAsCover", "DownloadImageToMemory"}
local EXTRA_MENU_READER_IMPORTED = {"ReaderOrientation", "ReaderDirection", "ZoomReader", "WebtoonScroll", "DoublePage", "SplitWideSpreads", "SetPageAsCover", "DownloadImageToMemory"}

local fade = 0
local oldFade = 1
local maxExtraMenuWidth = 0
local extraMenuYDrawStart = 0

local fadeAnimationTimer = Timer.new()

local was_bookmarks_updated = false

local extraSelector =
	Selector:new(
	-1,
	1,
	0,
	0,
	function()
		return math.floor((slider.Y + extraMenuYDrawStart) / 80)
	end
)

---Updates scrolling movement
local function updateScrolling()
	local selectedItem = extraSelector.getSelected()
	if selectedItem ~= 0 then
		slider.Y = slider.Y + (selectedItem * 80 - 272 - slider.Y) / 8
	end
	slider.Y = slider.Y + slider.V
	slider.V = slider.V / 1.12
	if math.abs(slider.V) < 0.1 then
		slider.V = 0
	end
	if slider.Y < 0 then
		slider.Y = 0
		slider.V = 0
	elseif slider.Y > #selectedExtraMenu * 80 - 544 then
		slider.Y = math.max(0, #selectedExtraMenu * 80 - 544)
		slider.V = 0
	end
end

local easingFunction = EaseInOutCubic

---Updates animation of fade in or out
local function animationUpdate()
	if status == "START" then
		fade = easingFunction(math.min((Timer.getTime(fadeAnimationTimer) / 500), 1))
	elseif status == "WAIT" then
		if fade == 0 then
			status = "END"
		end
		fade = 1 - easingFunction(math.min((Timer.getTime(fadeAnimationTimer) / 500), 1))
	end
end

local mode = ""

function Extra.setChapters(manga, chapters, page)
	if manga then
		mode = "setChapters"
		selectedManga = manga
		chaptersList = chapters
		status = "START"
		oldFade = 1
		was_bookmarks_updated = false

		slider.Y = -50
		if page then
			if manga.ParserID == "IMPORTED" then
				selectedExtraMenu = EXTRA_MENU_READER_IMPORTED
			else
				selectedExtraMenu = EXTRA_MENU_READER
			end
			selectedPage = page
			customSettings = CuSettings.load(selectedManga)
		elseif manga.ParserID == "IMPORTED" then
			selectedExtraMenu = EXTRA_MENU_IMPORTED
		else
			if selectedManga.BrowserLink then
				selectedExtraMenu = EXTRA_MENU_NORMAL_WITH_BROWSER
			else
				selectedExtraMenu = EXTRA_MENU_NORMAL
			end
		end
		extraSelector:resetSelected()
		Timer.reset(fadeAnimationTimer)
		extraMenuYDrawStart = math.max(0, 272 - #selectedExtraMenu * 80 / 2)
		maxExtraMenuWidth = DEFAULT_MAX_EXTRA_MENU_WIDTH
		for i = 1, #selectedExtraMenu do
			local extraOptionTextWidth = Font.getTextWidth(BONT16, Language[Settings.Language].EXTRA[selectedExtraMenu[i]] or selectedExtraMenu[i]) + 40
			if extraOptionTextWidth > maxExtraMenuWidth then
				maxExtraMenuWidth = extraOptionTextWidth
			end
		end
	end
end

local langToCode = {}

function updateLanguagePick()
	selectedExtraMenu = {}
	langToCode = {}
	local langNames = {}
	for k, _ in pairs(Language) do
		if k ~= "Default" then
			langNames[#langNames + 1] = k
		end
	end
	table.sort(langNames)
	table.insert(langNames, 1, "Default")
	for _, k in ipairs(langNames) do
		if LanguageNames.English[k] then
			langToCode[#langToCode + 1] = k
			if k == Settings.Language then
				selectedExtraMenu[#selectedExtraMenu + 1] = ">> " .. LanguageNames[k][k] .. " (" .. LanguageNames.English[k] .. ") <<"
			else
				selectedExtraMenu[#selectedExtraMenu + 1] = LanguageNames[k][k] .. " (" .. LanguageNames.English[k] .. ")"
			end
		end
	end
end

function Extra.setLanguage()
	mode = "setLanguage"
	selectedExtraMenu = {}
	langToCode = {}
	status = "START"
	oldFade = 1
	slider.Y = -50
	updateLanguagePick()
	extraSelector:resetSelected()
	Timer.reset(fadeAnimationTimer)
	extraMenuYDrawStart = 0
	maxExtraMenuWidth = DEFAULT_MAX_EXTRA_MENU_WIDTH
end

local getTime = System.getTime
local getDate = System.getDate
local getImageFormat = System.getImageFormat
local rename = System.rename
local last_unique = nil

local function pressOption(id)
	if mode == "setChapters" then
		if selectedExtraMenu[id] == "DownloadAll" then
			Cache.addManga(selectedManga)
			Cache.makeHistory(selectedManga)
			for i = 1, #chaptersList do
				local chapter = chaptersList[i]
				if not ChapterSaver.is_downloading(chapter) and not ChapterSaver.check(chapter) then
					ChapterSaver.downloadChapter(chapter, true)
				end
			end
		elseif selectedExtraMenu[id] == "DownloadUnread" then
			Cache.addManga(selectedManga)
			Cache.makeHistory(selectedManga)
			local queued = 0
			for i = 1, #chaptersList do
				local chapter = chaptersList[i]
				if Cache.getBookmark(chapter) ~= true and not ChapterSaver.is_downloading(chapter) and not ChapterSaver.check(chapter) then
					ChapterSaver.downloadChapter(chapter, true)
					queued = queued + 1
				end
			end
			Notifications.push("Queued " .. queued .. " unread chapters")
		elseif selectedExtraMenu[id] == "MarkAllRead" then
			if #chaptersList > 0 then
				Cache.addManga(selectedManga)
				for i = 1, #chaptersList do
					Cache.setBookmark(chaptersList[i], true)
				end
				was_bookmarks_updated = true
				Notifications.push("Marked all chapters as read")
			end
		elseif selectedExtraMenu[id] == "RemoveAll" then
			local listCopy = chaptersList
			local cLang = Language[Settings.Language].CONFIRM
			ConfirmModal.show(
				cLang.REMOVE_ALL_CHAPTERS_TITLE,
				cLang.REMOVE_ALL_CHAPTERS_MSG,
				function()
					ChapterSaver.stopList(listCopy, true)
					for i = 1, #listCopy do
						ChapterSaver.delete(listCopy[i], true)
					end
				end
			)
		elseif selectedExtraMenu[id] == "CancelAll" then
			ChapterSaver.stopList(chaptersList, true)
		elseif selectedExtraMenu[id] == "ClearBookmarks" then
			local mangaCopy = selectedManga
			local cLang = Language[Settings.Language].CONFIRM
			ConfirmModal.show(
				cLang.CLEAR_BOOKMARKS_TITLE,
				cLang.CLEAR_BOOKMARKS_MSG,
				function()
					Cache.clearBookmarks(mangaCopy)
					was_bookmarks_updated = true
				end
			)
		elseif selectedExtraMenu[id] == "OpenInBrowser" then
			local htmlPath = DATA_ROOT .. "temp/image.html"
			local imgSrc = nil
			if type(selectedPage) == "table" then
				if selectedPage.Extract and selectedPage.Path then
					local zipPath = selectedPage.Path:find("^...?0:") and selectedPage.Path or (DATA_ROOT .. selectedPage.Path)
					extractZip(zipPath, selectedPage.Extract, DATA_ROOT .. "temp/page.image")
					imgSrc = "file:///" .. DATA_ROOT .. "temp/page.image"
				elseif selectedPage.Path then
					local fullP = selectedPage.Path:find("^...?0:") and selectedPage.Path or (DATA_ROOT .. selectedPage.Path)
					imgSrc = "file:///" .. fullP
				elseif type(selectedPage.Link) == "string" then
					imgSrc = selectedPage.Link:find("^http") and selectedPage.Link or ("http://" .. selectedPage.Link)
				end
			elseif type(selectedPage) == "string" then
				imgSrc = selectedPage
			end
			if not imgSrc then
				return
			end
			if doesFileExist(htmlPath) then
				deleteFile(htmlPath)
			end
			local file = openFile(htmlPath, FCREATE)
			if file then
				local content = ([[<html><head><title>%s</title></head><body style="background-color: black;"><div style="text-align: center;"><img src="%s" width="100%%"></div></body></html>]]):format("NoboruPlus: " .. (selectedManga.Name or "") .. " | " .. (chaptersList.Name or ""), imgSrc)
				writeFile(file, content, #content)
				closeFile(file)
				callUri("webmodal: file:///" .. htmlPath)
			end
		elseif selectedExtraMenu[id] == "ReaderOrientation" then
			CuSettings.changeOrientation(selectedManga)
			Reader.updateSettings()
			customSettings = CuSettings.load(selectedManga)
		elseif selectedExtraMenu[id] == "ReaderDirection" then
			CuSettings.changeDirection(selectedManga)
			Reader.updateSettings()
			customSettings = CuSettings.load(selectedManga)
		elseif selectedExtraMenu[id] == "ZoomReader" then
			CuSettings.changeZoom(selectedManga)
			Reader.updateSettings()
			customSettings = CuSettings.load(selectedManga)
		elseif selectedExtraMenu[id] == "WebtoonScroll" then
			CuSettings.changeWebtoonScroll(selectedManga)
			Reader.updateSettings()
			customSettings = CuSettings.load(selectedManga)
		elseif selectedExtraMenu[id] == "DoublePage" then
			CuSettings.changeDoublePage(selectedManga)
			Reader.updateSettings()
			customSettings = CuSettings.load(selectedManga)
		elseif selectedExtraMenu[id] == "SplitWideSpreads" then
			CuSettings.changeSplitWideSpreads(selectedManga)
			Reader.updateSettings()
			customSettings = CuSettings.load(selectedManga)
		elseif selectedExtraMenu[id] == "OpenMangaInBrowser" then
			callUri("webmodal: " .. selectedManga.BrowserLink)
		elseif selectedExtraMenu[id] == "ResetCover" then
			if selectedManga and selectedManga.ParserID ~= "IMPORTED" then
				local coverPath = DATA_ROOT .. "cache/" .. Cache.getKey(selectedManga) .. "/cover.image"
				if doesFileExist(coverPath) then
					deleteFile(coverPath)
				end
				local customCoverPath = DATA_ROOT .. "cache/" .. Cache.getKey(selectedManga) .. "/custom_cover.image"
				if doesFileExist(customCoverPath) then
					deleteFile(customCoverPath)
				end
				CustomCovers.setMangaCover(selectedManga, nil)
				selectedManga.ImageDownload = nil
				collectgarbage("collect")
				Notifications.push(Language[Settings.Language].NOTIFICATIONS.COVER_SET_COMPLETED)
			end
		elseif selectedExtraMenu[id] == "SetPageAsCover" then
			local page = Reader.getCurrentPageImageLink()
			if page then
				if not Cache.isCached(selectedManga) then
					Cache.addManga(selectedManga)
				end
				local cacheKey = Cache.getKey(selectedManga)
				local destCover = DATA_ROOT .. "cache/" .. cacheKey .. "/custom_cover.image"
				if page.Extract and page.Path then
					local zipPath = page.Path:find("^...?0:") and page.Path or (DATA_ROOT .. page.Path)
					extractZip(zipPath, page.Extract, destCover)
					CustomCovers.setMangaCover(selectedManga, { Path = destCover })
					selectedManga.ImageDownload = nil
					Notifications.push(Language[Settings.Language].NOTIFICATIONS.COVER_SET_COMPLETED)
				elseif page.Path then
					local srcPath = page.Path:find("^...?0:") and page.Path or (DATA_ROOT .. page.Path)
					CustomCovers.setMangaCover(selectedManga, page)
					copyFile(srcPath, destCover)
					selectedManga.ImageDownload = nil
					Notifications.push(Language[Settings.Language].NOTIFICATIONS.COVER_SET_COMPLETED)
				elseif page.ParserID then
					CustomCovers.setMangaCover(selectedManga, page)
					ParserManager.resolvePageAndDownload(page.ParserID, page.Link, destCover, function()
						selectedManga.ImageDownload = nil
						Notifications.push(Language[Settings.Language].NOTIFICATIONS.COVER_SET_COMPLETED)
					end)
				elseif page.Link then
					CustomCovers.setMangaCover(selectedManga, page)
					local tempTable = {}
					Threads.insertTask(
						tempTable,
						{
							Type = "FileDownload",
							Link = page.Link,
							Path = destCover,
							OnComplete = function()
								selectedManga.ImageDownload = nil
								Notifications.push(Language[Settings.Language].NOTIFICATIONS.COVER_SET_COMPLETED)
							end
						}
					)
				end
			end
		elseif selectedExtraMenu[id] == "DownloadImageToMemory" then
			local page = Reader.getCurrentPageImageLink()
			if page then
				local drive = Settings.getSaveDrivePath()
				local h, mn, s = getTime()
				local _, d, mo, y = getDate()
				local unique_name = string.format("%04d.%02d.%02d-%02d.%02d.%02d", y, mo, d, h, mn, s)
				if unique_name ~= last_unique then
					last_unique = unique_name
					local picBase = drive .. ":" .. DATA_SUBDIR .. "/pictures/" .. unique_name
					local tmpPic = picBase .. ".image"
					local function finalizeSavedPic()
						if doesFileExist(tmpPic) then
							local f = getImageFormat(tmpPic)
							local finalPath = tmpPic
							if f ~= nil and f ~= "" then
								finalPath = picBase .. "." .. f
								rename(tmpPic, finalPath)
							end
							Notifications.push(string.format(Language[Settings.Language].NOTIFICATIONS.END_DOWNLOAD, "image", finalPath), 1000)
						end
					end
					if page.Extract and page.Path then
						local zipPath = page.Path:find("^...?0:") and page.Path or (DATA_ROOT .. page.Path)
						extractZip(zipPath, page.Extract, tmpPic)
						finalizeSavedPic()
					elseif page.Path then
						local srcPath = page.Path:find("^...?0:") and page.Path or (DATA_ROOT .. page.Path)
						copyFile(srcPath, tmpPic)
						finalizeSavedPic()
					elseif page.ParserID then
						ParserManager.resolvePageAndDownload(page.ParserID, page.Link, tmpPic, finalizeSavedPic)
					elseif page.Link then
						local tempTable = {}
						Threads.insertTask(
							tempTable,
							{
								Type = "FileDownload",
								Link = page.Link,
								Path = tmpPic,
								OnComplete = finalizeSavedPic
							}
						)
					end
				end
			end
		end
	elseif mode == "setLanguage" then
		if langToCode[id] then
			Settings.Language = langToCode[id]
			GenPanels()
			Settings.save()
		end
	end
end

function Extra.doesBookmarksUpdate()
	local a = was_bookmarks_updated
	was_bookmarks_updated = false
	return a
end

function Extra.input(oldPad, pad, oldTouch, touch)
	if status == "START" then
		if TOUCH_MODES.MODE == TOUCH_MODES.NONE and oldTouch.x and touch.x and touch.x > 240 then
			TOUCH_MODES.MODE = TOUCH_MODES.READ
			slider.TouchY = touch.y
		elseif TOUCH_MODES.MODE ~= TOUCH_MODES.NONE and not touch.x then
			if TOUCH_MODES.MODE == TOUCH_MODES.READ and oldTouch.x then
				if oldTouch.x > 480 - maxExtraMenuWidth / 2 and oldTouch.x < 480 + maxExtraMenuWidth / 2 and oldTouch.y > extraMenuYDrawStart and oldTouch.y < extraMenuYDrawStart + #selectedExtraMenu * 80 then
					local id = math.floor((slider.Y + oldTouch.y - extraMenuYDrawStart) / 80) + 1
					pressOption(id)
					if mode == "setLanguage" then
						updateLanguagePick()
					end
				end
			end
			TOUCH_MODES.MODE = TOUCH_MODES.NONE
		end
		extraSelector:input(#selectedExtraMenu, oldPad, pad, touch.x)
		if Controls.check(pad, SCE_CTRL_CROSS) and not Controls.check(oldPad, SCE_CTRL_CROSS) then
			local id = extraSelector.getSelected()
			pressOption(id)
			if mode == "setLanguage" then
				updateLanguagePick()
			end
		elseif Controls.check(pad, SCE_CTRL_CIRCLE) and not Controls.check(oldPad, SCE_CTRL_CIRCLE) then
			status = "WAIT"
			Timer.reset(fadeAnimationTimer)
			oldFade = fade
		elseif Controls.check(pad, SCE_CTRL_START) and not Controls.check(oldPad, SCE_CTRL_START) then
			status = "WAIT"
			Timer.reset(fadeAnimationTimer)
			oldFade = fade
		elseif touch.x ~= nil and oldTouch.x == nil then
			if touch.x > 480 - maxExtraMenuWidth / 2 and touch.x < 480 + maxExtraMenuWidth / 2 and touch.y > extraMenuYDrawStart and touch.y < extraMenuYDrawStart + 80 * #selectedExtraMenu then
			else
				status = "WAIT"
				Timer.reset(fadeAnimationTimer)
				oldFade = fade
			end
		end
		local newItemID = 0
		if TOUCH_MODES.MODE == TOUCH_MODES.READ then
			if math.abs(slider.V) > 0.1 or math.abs(touch.y - slider.TouchY) > 10 then
				TOUCH_MODES.MODE = TOUCH_MODES.SLIDE
			else
				if oldTouch.x > 480 - maxExtraMenuWidth / 2 and oldTouch.x < 480 + maxExtraMenuWidth / 2 then
					local id = math.floor((slider.Y + oldTouch.y - extraMenuYDrawStart) / 80) + 1
					if selectedExtraMenu[id] then
						newItemID = id
					end
				end
			end
		elseif TOUCH_MODES.MODE == TOUCH_MODES.SLIDE then
			if touch.x and oldTouch.x then
				slider.V = oldTouch.y - touch.y
			end
		end
		if slider.ItemID > 0 and newItemID > 0 and slider.ItemID ~= newItemID then
			TOUCH_MODES.MODE = TOUCH_MODES.SLIDE
		else
			slider.ItemID = newItemID
		end
	end
end

function Extra.update()
	if status ~= "END" then
		animationUpdate()
		updateScrolling()
	end
end

function Extra.draw()
	if status ~= "END" then
		local M = oldFade * fade
		local Alpha = 255 * M
		local start = math.max(1, math.floor(slider.Y / 80) + 1)
		local shift = (1 - M) * 544
		local bgBase = (Themes[Settings.Theme] and Themes[Settings.Theme].COLOR_MODAL_BG) or COLOR_BACK
		local textBase = (Themes[Settings.Theme] and Themes[Settings.Theme].COLOR_MODAL_TEXT) or COLOR_FONT
		local modalBgColor = CloneColorWithNewAlpha(bgBase, Alpha)
		local modalTextColor = CloneColorWithNewAlpha(textBase, Alpha)
		local y = shift - slider.Y + start * 80 + extraMenuYDrawStart
		local optionsListCount = #selectedExtraMenu
		Graphics.fillRect(0, 960, 0, 544, Color.new(0, 0, 0, 150 * M))
		Graphics.fillRect(480 - maxExtraMenuWidth / 2, 480 + maxExtraMenuWidth / 2, extraMenuYDrawStart + shift, extraMenuYDrawStart + 80 * optionsListCount + shift - 1, modalBgColor)
		for i = start, math.min(optionsListCount, start + 8) do
			local optionText = Language[Settings.Language].SETTINGS[selectedExtraMenu[i]] or Language[Settings.Language].EXTRA[selectedExtraMenu[i]] or selectedExtraMenu[i]
			if selectedExtraMenu[i] == "ReaderOrientation" then
				optionText = optionText .. ": " .. (Language[Settings.Language].READER[customSettings.Orientation] or customSettings.Orientation)
			elseif selectedExtraMenu[i] == "ReaderDirection" then
				optionText = optionText .. ": " .. (Language[Settings.Language].READER[customSettings.ReaderDirection] or customSettings.ReaderDirection)
			elseif selectedExtraMenu[i] == "ZoomReader" then
				optionText = optionText .. ": " .. (Language[Settings.Language].READER[customSettings.ZoomReader] or customSettings.ZoomReader)
			elseif selectedExtraMenu[i] == "WebtoonScroll" then
				local val = customSettings.WebtoonScroll
				local valStr = val == "Default" and Language[Settings.Language].READER.Default or Language[Settings.Language].YORN[val]
				optionText = optionText .. ": " .. tostring(valStr)
			elseif selectedExtraMenu[i] == "DoublePage" then
				local val = customSettings.DoublePage
				local valStr = val == "Default" and Language[Settings.Language].READER.Default or Language[Settings.Language].YORN[val]
				optionText = optionText .. ": " .. tostring(valStr)
			elseif selectedExtraMenu[i] == "SplitWideSpreads" then
				local val = customSettings.SplitWideSpreads
				local valStr = val == "Default" and Language[Settings.Language].READER.Default or Language[Settings.Language].YORN[val]
				optionText = optionText .. ": " .. tostring(valStr)
			end
			Font.print(BONT16, 480 - Font.getTextWidth(BONT16, optionText) / 2, y + 28 - 79, optionText, modalTextColor)
			if i == slider.ItemID then
				Graphics.fillRect(480 - maxExtraMenuWidth / 2, 480 + maxExtraMenuWidth / 2, y - 79, y, Color.new(128, 128, 128, 48 * M))
			end
			y = y + 80
		end
		local item = extraSelector.getSelected()
		if item ~= 0 then
			y = shift - slider.Y + (item - 1) * 80 + extraMenuYDrawStart
			local selectedRedColor = Color.new(255, 255, 255, 100 * M * math.abs(math.sin(Timer.getTime(GlobalTimer) / 500)))
			local ks = math.ceil(2 * math.sin(Timer.getTime(GlobalTimer) / 100))
			for i = ks, ks + 1 do
				Graphics.fillEmptyRect(480 - maxExtraMenuWidth / 2 + i + 3, 480 + maxExtraMenuWidth / 2 - i - 2, y + i + 3, y + 75 - i + 2, Themes[Settings.Theme].COLOR_SELECTOR)
				Graphics.fillEmptyRect(480 - maxExtraMenuWidth / 2 + i + 3, 480 + maxExtraMenuWidth / 2 - i - 2, y + i + 3, y + 75 - i + 2, selectedRedColor)
			end
		end
		if #selectedExtraMenu > 6 then
			Graphics.fillRect(480 + maxExtraMenuWidth / 2, 480 + maxExtraMenuWidth / 2 + 10, 0 + shift, 544 + shift, modalBgColor)
			local h = #selectedExtraMenu * 80 / 540
			Graphics.fillRect(480 + maxExtraMenuWidth / 2 + 2, 480 + maxExtraMenuWidth / 2 + 8, 2 + (slider.Y) / h + shift, 2 + (slider.Y + 544) / h + shift, modalTextColor)
		end
	end
end

function Extra.getStatus()
	return status
end

function Extra.getFade()
	return fade * oldFade
end
