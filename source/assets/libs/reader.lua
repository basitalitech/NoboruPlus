Reader = {}

local getTime = System.getTime
local getBatteryPercentage = System.getBatteryPercentage

local CreatePoint = CreatePoint
local RV = ReaderViewport

local allPages = {
	Page = 0
}

local velX, velY = 0, 0

local TOUCH_IDLE = 0
local TOUCH_MULTI = 1
local TOUCH_MOVE = 2
local TOUCH_READ = 3
local TOUCH_SWIPE = 4
local TOUCH_LOCK = 5
local touchMode = TOUCH_IDLE

local PAGE_NONE = RV.PAGE_NONE
local PAGE_LEFT = RV.PAGE_LEFT
local PAGE_RIGHT = RV.PAGE_RIGHT
local pageMode = PAGE_NONE

local STATE_LOADING = 0
local STATE_READING = 1
local currentState = STATE_LOADING

local maxZoom = 3

local currentPageOffset = CreatePoint(0, 0)
local touchTemp = CreatePoint(0, 0)

local startPage

local orientation = Settings.Orientation or "Horizontal"
local readDirection = Settings.ReaderDirection or "RIGHT"
local is_down = (readDirection == "DOWN")
local autozoom = Settings.ZoomReader or "Smart"
local webtoonEnabled = Settings.WebtoonScroll ~= false
local doublePageEnabled = Settings.DoublePage == true
local splitWideEnabled = Settings.SplitWideSpreads == true

local vp = RV.create(orientation, readDirection)

-- Frame delta-time tracking for FPS-independent physics & easing
local frameTimer = Timer.new()
local lastDt = 1 / 60

-- Continuous Webtoon strip state
local stripPos = 0
local stripVel = 0
local stripZoom = 1
local stripPanCross = 0
local stripTotalH = 0
local stripBoundaryPull = 0
local stripGestureZoom = false

-- Double-page spread viewport state
local spreadState = nil

local hideCounterTimer = Timer.new()
local doubleClickTimer = Timer.new()
local lastClickPoint = {x = -100, y = -100}
local gestureZoom = false

local ContextMenu = false
local MenuFade = 0
local toggleContextMenu = false
local ToggleContextMenuTimer = Timer.new()
local OnTouchMenu = false
local CursorIndex = -1
local CursorFade = 0
local CursorPoint = CreatePoint(0, 0)
local CursorDestination = CreatePoint(0, 0)
local CursorPlaces = {
	CreatePoint(32 + 12, 40),
	CreatePoint(960 - 88 - 88 + 32 + 12, 40),
	CreatePoint(960 - 32 - 12, 40),
	CreatePoint(32 + 12, 544 - 40),
	CreatePoint(0, 0),
	CreatePoint(960 - 32 - 12, 544 - 40)
}

local mangaNameTickerTimer = Timer.new()
local chapterNameTickerTimer = Timer.new()

local leftArrowIcon = Image:new(Graphics.loadImage("app0:assets/icons/left.png"))
local rightArrowIcon = Image:new(Graphics.loadImage("app0:assets/icons/right.png"))

local Chapters = {}
local currentChapterNumber = 1
local zipTempSeq = 0
local buttonTimer = Timer.new()
local buttonTimeSpace = 800
local counterShift = 0

--------------------------------------------------------------------------------
-- Mode Predicates & Helpers
--------------------------------------------------------------------------------

local function isContinuousWebtoon()
	return readDirection == "DOWN" and webtoonEnabled == true
end

local function isDoublePageMode()
	return orientation == "Horizontal" and not isContinuousWebtoon() and doublePageEnabled == true
end

local function isAutoSplitActive(page)
	if isContinuousWebtoon() or isDoublePageMode() or not splitWideEnabled then
		return false
	end
	if not page or not page.Image or page.Image.Parts then
		return false
	end
	return RV.Spread.isWidePage(page.Image.Width, page.Image.Height)
end

local function getEffectiveDims(page)
	if not page or not page.Image then
		return 0, 0
	end
	if isAutoSplitActive(page) then
		return math.floor(page.Image.Width / 2), page.Image.Height
	end
	return page.Image.Width, page.Image.Height
end

local function getActiveSpread(idx)
	if not isDoublePageMode() then
		return nil
	end
	return RV.Spread.getSpreadForIndex(allPages, allPages.Count, idx or allPages.Page, readDirection, Settings.DoublePageCoverSolo ~= false)
end

local function updateMeasurements()
	for i = 1, #allPages do
		allPages[i].Zoom = nil
		allPages[i].stripMeasured = nil
	end
	spreadState = nil
	stripZoom = 1
	stripPanCross = 0
	stripVel = 0
	stripBoundaryPull = 0
	stripGestureZoom = false
	if isContinuousWebtoon() and allPages.Count and allPages.Count > 0 then
		stripTotalH = RV.Webtoon.recomputeStrip(allPages, allPages.Count, vp.viewW, vp.viewH, nil)
		local p = allPages[math.max(1, math.min(allPages.Page or 1, allPages.Count))]
		if p and p.stripTop then
			stripPos = p.stripTop + math.min((p.stripH or vp.viewH) / 2, vp.viewH / 2)
		end
	end
end

local function getActiveZoomTarget()
	if isDoublePageMode() and spreadState and spreadState.Zoom then
		return spreadState
	end
	return allPages[allPages.Page]
end

local function scaleTarget(dZoom, target)
	if not dZoom or dZoom ~= dZoom or dZoom <= 0 or dZoom == math.huge or math.abs(1 - dZoom) < 0.005 or not target or not target.Zoom then
		return
	end
	local oldZoom = target.Zoom
	local effMax = math.max(maxZoom, (target.min_Zoom or 1) * 3)
	target.Zoom = target.Zoom * dZoom
	if target.Zoom < target.min_Zoom then
		target.Zoom = target.min_Zoom
	elseif target.Zoom > effMax then
		target.Zoom = effMax
	end
	target.y = 272 + ((target.y - 272) / oldZoom) * target.Zoom
	target.x = 480 + ((target.x - 480) / oldZoom) * target.Zoom
end

local function deletePageImage(page)
	local p = allPages[page]
	if not p then
		return
	end
	if p.Image then
		if type(p.Image.e or p.Image) == "table" then
			Threads.remove(p)
			ParserManager.remove(p)
			if p.Image.Parts then
				for i = 1, p.Image.Parts do
					if p.Image[i] and p.Image[i].free then
						p.Image[i]:free()
					end
				end
			else
				for i = 1, #p.Image do
					if p.Image[i] and p.Image[i].Image and p.Image[i].Image.free then
						p.Image[i].Image:free()
					end
				end
			end
		else
			if p.Image and p.Image.free then
				p.Image:free()
			end
		end
		p.Image = nil
	else
		ParserManager.remove(p)
		Threads.remove(p)
	end
	p._loadAttempted = nil
end

local function loadPageImage(page, isPreload)
	local PageTable = allPages[page]
	if not PageTable then
		return
	end
	if not PageTable.Image and not (PageTable.Link == "LoadPrev" or PageTable.Link == "LoadNext") then
		PageTable._loadAttempted = true
		PageTable.LoadError = nil
		local addFn = isPreload and Threads.addTask or Threads.insertTask
		if PageTable.Extract then
			zipTempSeq = (zipTempSeq % 32) + 1
			local relTemp = "temp/task_zip_" .. zipTempSeq .. ".image"
			local absTemp = DATA_ROOT .. relTemp
			addFn(
				PageTable,
				{
					Type = "UnZipFile",
					Path = PageTable.Path,
					Extract = PageTable.Extract,
					DestPath = absTemp,
					OnComplete = function()
						Threads.insertTask(
							PageTable,
							{
								Type = "Image",
								Table = PageTable,
								Path = relTemp,
								Index = "Image",
								Animated = Settings.AnimatedGif
							}
						)
					end
				}
			)
		elseif PageTable.Path then
			addFn(
				PageTable,
				{
					Type = "Image",
					Path = PageTable.Path,
					Table = PageTable,
					Index = "Image",
					Animated = Settings.AnimatedGif
				}
			)
		elseif PageTable.Link then
			addFn(
				PageTable,
				{
					Type = "ImageDownload",
					Link = PageTable.Link,
					Table = PageTable,
					Index = "Image",
					Animated = Settings.AnimatedGif
				}
			)
		else
			ParserManager.loadPageImage(Chapters[currentChapterNumber].Manga.ParserID, PageTable[1], PageTable, not isPreload)
		end
	end
end

local function resetPageEntry(i)
	local entry = allPages[i]
	if not entry then
		return
	end
	local OldOne = entry[1]
	local OldLink = entry.Link
	local OldPath = entry.Path
	local OldExtr = entry.Extract
	local OldTop = entry.stripTop
	local OldH = entry.stripH
	local OldMeasured = entry.stripMeasured
	local OldBaseZoom = entry.stripBaseZoom
	for k, _ in pairs(entry) do
		entry[k] = nil
	end
	entry[1] = OldOne
	entry.Link = OldLink
	entry.Path = OldPath
	entry.Extract = OldExtr
	entry.stripTop = OldTop
	entry.stripH = OldH
	entry.stripMeasured = OldMeasured
	entry.stripBaseZoom = OldBaseZoom
	entry.x = 0
	entry.y = 0
end

local function evictOutsideWindow(minKeep, maxKeep)
	for i = 1, #allPages do
		if i < minKeep or i > maxKeep then
			if allPages[i] and (allPages[i].Image or allPages[i]._loadAttempted) then
				deletePageImage(i)
				resetPageEntry(i)
			end
		end
	end
end

---@param page integer
local function changePage(page, enterSubHalf)
	if not allPages[page] then
		return false
	end
	allPages.PrevPage = allPages.Page
	allPages.Page = page
	gestureZoom = false
	spreadState = nil
	if allPages[allPages.Page].Link == "LoadNext" or allPages[allPages.Page].Link == "LoadPrev" then
		return true
	end
	if enterSubHalf then
		allPages[page].subHalf = enterSubHalf
		allPages[page].Zoom = nil
	else
		allPages[page].subHalf = nil
	end
	loadPageImage(page, false)
	if isDoublePageMode() then
		local sp = getActiveSpread(page)
		if sp and sp.isPair and sp.secondaryIdx then
			loadPageImage(sp.secondaryIdx, false)
		end
		local freeMem = Graphics.getFreeMemory and Graphics.getFreeMemory() or (40 * 1024 * 1024)
		local margin = (freeMem > 24 * 1024 * 1024) and 3 or 2
		evictOutsideWindow(page - margin, page + margin)
	else
		evictOutsideWindow(page - 2, page + 2)
	end
	return true
end

local function jumpToPage(targetPage)
	if not allPages.Count or allPages.Count < 1 then
		return
	end
	targetPage = math.max(1, math.min(targetPage, allPages.Count))
	if isContinuousWebtoon() then
		stripVel = 0
		stripBoundaryPull = 0
		stripTotalH = RV.Webtoon.recomputeStrip(allPages, allPages.Count, vp.viewW, vp.viewH, nil)
		local p = allPages[targetPage]
		if p and p.stripTop then
			stripPos = p.stripTop + math.min((p.stripH or vp.viewH) / 2, vp.viewH / 2)
		end
		allPages.PrevPage = allPages.Page
		allPages.Page = targetPage
		loadPageImage(targetPage, false)
		evictOutsideWindow(targetPage - 1, targetPage + 2)
		return
	end
	if targetPage == allPages.Page then
		return
	end
	currentPageOffset.x = 0
	currentPageOffset.y = 0
	velX, velY = 0, 0
	changePage(targetPage)
end

local function changeOrientation()
	orientation = table.next(orientation, {"Horizontal", "Vertical", "Vertical270"})
	vp = RV.create(orientation, readDirection)
	updateMeasurements()
end

--------------------------------------------------------------------------------
-- Unified Page Turn (Supports Single, Double-Page Spread, and Auto-Split)
--------------------------------------------------------------------------------

---Steps page index by delta (+1 = higher allPages index, -1 = lower allPages index)
local function stepIndex(delta)
	if delta == 0 then
		return
	end

	-- Continuous webtoon mode: jump smoothly by ~85% of viewport height
	if isContinuousWebtoon() then
		local stepDist = (vp.viewH * 0.85) / math.max(1, stripZoom)
		stripPos = stripPos + delta * stepDist
		stripVel = 0
		return
	end

	-- Auto-split wide spreads: advance subHalf 1 <-> 2 before changing page
	local curPage = allPages[allPages.Page]
	if isAutoSplitActive(curPage) then
		local readingForward = (readDirection == "LEFT") and (delta < 0) or (delta > 0)
		local curHalf = curPage.subHalf or 1
		if readingForward and curHalf == 1 then
			curPage.subHalf = 2
			curPage.Zoom = nil
			velX, velY = 0, 0
			return
		elseif not readingForward and curHalf == 2 then
			curPage.subHalf = 1
			curPage.Zoom = nil
			velX, velY = 0, 0
			return
		end
	end

	local targetIdx
	if isDoublePageMode() then
		local sp = getActiveSpread(allPages.Page)
		if sp then
			targetIdx = (delta > 0) and sp.stepPlusIdx or sp.stepMinusIdx
		else
			targetIdx = allPages.Page + delta
		end
	else
		targetIdx = allPages.Page + delta
	end

	if not allPages[targetIdx] then
		return
	end

	local prevIdx = allPages.Page
	local readingBackward = (readDirection == "LEFT") and (delta > 0) or (delta < 0)
	local enterHalf = readingBackward and 2 or 1

	if changePage(targetIdx, enterHalf) then
		local shift = delta * vp.pageStepSign * vp.pageStepSize
		currentPageOffset[vp.pageAxis] = currentPageOffset[vp.pageAxis] + shift
		local departing = allPages[prevIdx]
		if departing and departing.Zoom and not isDoublePageMode() then
			local effW, effH = getEffectiveDims(departing)
			local scrW, scrH = vp:screenSize(effW, effH, departing.Zoom)
			local len = (vp.pageAxis == "x") and scrW or scrH
			local view = vp.pageStepSize
			local halfLen = (len >= view) and (len / 2) or (view / 2)
			if (delta * vp.pageStepSign) > 0 then
				departing[vp.pageAxis] = -halfLen
			else
				departing[vp.pageAxis] = view + halfLen
			end
		end
	end
end

local function swipe(direction)
	if direction == "LEFT" then
		stepIndex(1)
	elseif direction == "RIGHT" then
		stepIndex(-1)
	end
end

--------------------------------------------------------------------------------
-- Double-Tap Gesture Zoom (Single, Double-Page, and Webtoon)
--------------------------------------------------------------------------------

local function gesture_touch_input(touch, oldtouch)
	if not Settings.DoubleTapReader then
		return
	end
	if touch.x == nil and oldtouch.x ~= nil and (not ContextMenu or (oldtouch.y >= 80 and oldtouch.y <= 544 - 80)) and not gestureZoom and not stripGestureZoom and touchMode == TOUCH_READ then
		local update_last = true
		if Timer.getTime(doubleClickTimer) < 300 then
			local dx = lastClickPoint.x - oldtouch.x
			local dy = lastClickPoint.y - oldtouch.y
			if math.sqrt(dx * dx + dy * dy) < 80 then
				toggleContextMenu = false
				if isContinuousWebtoon() then
					if stripZoom >= 1.35 then
						stripGestureZoom = { Zoom = 1.0, panCross = 0 }
					else
						local tapCross = (oldtouch.x - 480) * vp.uX + (oldtouch.y - 272) * vp.uY
						stripGestureZoom = { Zoom = 1.8, panCross = -tapCross * 0.8 }
					end
					touchMode = TOUCH_LOCK
					update_last = false
					lastClickPoint = {x = -100, y = -100}
				else
					local target = getActiveZoomTarget()
					if target and target.Zoom then
						local effMax = math.max(maxZoom, (target.min_Zoom or 1) * 2.5)
						local midZoom = target.min_Zoom + (effMax - target.min_Zoom) * 0.5
						if target.Zoom >= midZoom - 0.05 then
							gestureZoom = {
								Zoom = target.start_Zoom or target.min_Zoom,
								x = 480,
								y = 272
							}
						else
							gestureZoom = {
								Zoom = math.max(target.min_Zoom, midZoom),
								x = oldtouch.x,
								y = oldtouch.y
							}
						end
						touchMode = TOUCH_LOCK
						update_last = false
						lastClickPoint = {x = -100, y = -100}
					end
				end
			end
		end
		Timer.reset(doubleClickTimer)
		if update_last then
			lastClickPoint = {x = oldtouch.x, y = oldtouch.y}
		end
	end
end

local function gesture_touch_update(dt)
	if not Settings.DoubleTapReader then
		return
	end
	if stripGestureZoom and isContinuousWebtoon() and currentState == STATE_READING then
		stripZoom = RV.approach(stripZoom, stripGestureZoom.Zoom, 0.25, dt)
		stripPanCross = RV.approach(stripPanCross, stripGestureZoom.panCross, 0.25, dt)
		if math.abs(stripZoom - stripGestureZoom.Zoom) < 0.01 then
			stripZoom = stripGestureZoom.Zoom
			stripPanCross = stripGestureZoom.panCross
			stripGestureZoom = false
			if touchMode == TOUCH_LOCK then
				touchMode = TOUCH_IDLE
			end
		end
	elseif stripGestureZoom then
		stripGestureZoom = false
	end

	local target = getActiveZoomTarget()
	if gestureZoom and target and target.Zoom and currentState == STATE_READING then
		local stop = false
		local old_Zoom = target.Zoom
		local nextZoom = RV.approach(target.Zoom, gestureZoom.Zoom, 0.25, dt)
		if math.abs(nextZoom - gestureZoom.Zoom) < 0.01 then
			target.Zoom = gestureZoom.Zoom
			stop = true
		else
			target.Zoom = nextZoom
		end
		target.y = 272 + ((target.y - 272) / old_Zoom) * target.Zoom
		target.x = 480 + ((target.x - 480) / old_Zoom) * target.Zoom
		local n = target.Zoom / old_Zoom
		target.y = target.y - (gestureZoom.y - 272) * (n - 1)
		target.x = target.x - (gestureZoom.x - 480) * (n - 1)
		if stop then
			gestureZoom = false
			if touchMode == TOUCH_LOCK then
				touchMode = TOUCH_IDLE
			end
		end
	elseif gestureZoom then
		gestureZoom = false
	end
	if Timer.getTime(doubleClickTimer) > 300 then
		lastClickPoint = {x = -100, y = -100}
	end
end

local function saveBookmarkAndExit()
	if allPages.Page and allPages.Count and allPages.Count > 0 then
		local clampedPage = math.max(1, math.min(allPages.Page, allPages.Count))
		local bookmark
		if readDirection == "LEFT" then
			bookmark = allPages.Count - clampedPage + 1
		else
			bookmark = clampedPage
		end
		if allPages.Count == 1 or bookmark >= allPages.Count then
			bookmark = true
		elseif bookmark <= 1 then
			bookmark = nil
		end
		if Chapters[currentChapterNumber] and Cache.isCached(Chapters[currentChapterNumber].Manga) then
			Cache.setBookmark(Chapters[currentChapterNumber], bookmark)
		end
	end
	for i = 1, #allPages do
		deletePageImage(i)
	end
	allPages = {
		Page = 0
	}
	spreadState = nil
	ParserManager.remove((((Chapters or {})[currentChapterNumber or 0] or {}).Pages) or 0)
	collectgarbage("collect")
	AppMode = MENU
	ContextMenu = false
	MenuFade = 0
	toggleContextMenu = false
end

--------------------------------------------------------------------------------
-- Input Handling
--------------------------------------------------------------------------------

function Reader.input(oldPad, pad, oldTouch, touch, oldTouch2, touch2)
	local dtScale = lastDt * 60

	if (Controls.check(pad, SCE_CTRL_CIRCLE) and not Controls.check(oldPad, SCE_CTRL_CIRCLE)) or (ContextMenu and touch.x and touch.x < 88 and touch.y < 80 * MenuFade and not oldTouch.x) then
		saveBookmarkAndExit()
		return
	end

	if currentState == STATE_READING and allPages[allPages.Page] then
		if ContextMenu then
			if touch.x and touch.y < 80 * MenuFade and not oldTouch.x then
				if touch.x > 960 - 88 then
					if allPages[allPages.Page or -1] then
						Extra.setChapters(Chapters[currentChapterNumber].Manga, Chapters[currentChapterNumber], allPages[allPages.Page])
					end
				elseif touch.x > 960 - 88 - 88 then
					if allPages[allPages.Page or -1] then
						deletePageImage(allPages.Page)
						loadPageImage(allPages.Page, false)
						if isDoublePageMode() then
							local sp = getActiveSpread(allPages.Page)
							if sp and sp.secondaryIdx then
								deletePageImage(sp.secondaryIdx)
								loadPageImage(sp.secondaryIdx, false)
							end
						end
					end
				end
			end
		end

		if touch.x ~= nil or pad ~= 0 then
			Timer.reset(hideCounterTimer)
		end

		local page = allPages[allPages.Page]
		local zoomTarget = getActiveZoomTarget()
		gesture_touch_input(touch, oldTouch)

		-- Analog stick & D-pad pan / continuous webtoon scroll
		local lx, ly = Controls.readLeftAnalog()
		lx = lx - 127
		ly = ly - 127
		local panDx, panDy = 0, 0
		if math.abs(lx) > SCE_LEFT_STICK_DEADZONE then
			panDx = -SCE_LEFT_STICK_SENSITIVITY * 25 * dtScale * (lx - SCE_LEFT_STICK_DEADZONE * math.sign(lx)) / (128 - SCE_LEFT_STICK_DEADZONE)
		end
		if math.abs(ly) > SCE_LEFT_STICK_DEADZONE then
			panDy = -SCE_LEFT_STICK_SENSITIVITY * 25 * dtScale * (ly - SCE_LEFT_STICK_DEADZONE * math.sign(ly)) / (128 - SCE_LEFT_STICK_DEADZONE)
		end
		if not ContextMenu and Settings.ChangingPageButtons == "LR" then
			local dpadStep = 20 * dtScale
			if Controls.check(pad, SCE_CTRL_UP) then
				panDy = panDy + dpadStep
			elseif Controls.check(pad, SCE_CTRL_DOWN) then
				panDy = panDy - dpadStep
			end
			if Controls.check(pad, SCE_CTRL_LEFT) then
				panDx = panDx + dpadStep
			elseif Controls.check(pad, SCE_CTRL_RIGHT) then
				panDx = panDx - dpadStep
			end
		end

		if isContinuousWebtoon() then
			if panDx ~= 0 or panDy ~= 0 then
				stripPos = stripPos - (panDx * vp.vX + panDy * vp.vY) / math.max(1, stripZoom)
				stripPanCross = stripPanCross + (panDx * vp.uX + panDy * vp.uY)
				stripVel = 0
			end
		elseif zoomTarget and zoomTarget.Zoom then
			zoomTarget.x = zoomTarget.x + panDx
			zoomTarget.y = zoomTarget.y + panDy
		end

		-- Page turns, orientation cycling, and zoom buttons / right analog
		if math.abs(currentPageOffset.x) < 80 and math.abs(currentPageOffset.y) < 80 then
			if not ContextMenu then
				if not (Controls.check(pad, SCE_CTRL_RIGHTPAGE) or Controls.check(pad, SCE_CTRL_LEFTPAGE) or (Settings.ChangingPageButtons == "DPAD" and (Controls.check(pad, SCE_CTRL_DOWN) or Controls.check(pad, SCE_CTRL_UP) or Controls.check(pad, SCE_CTRL_LEFT) or Controls.check(pad, SCE_CTRL_RIGHT)))) then
					buttonTimeSpace = 800
				end
				local nextIdxBtn, prevIdxBtn
				if Settings.ChangingPageButtons == "DPAD" then
					nextIdxBtn, prevIdxBtn = vp:getDpadPageButtons(SCE_CTRL_LEFT, SCE_CTRL_RIGHT, SCE_CTRL_UP, SCE_CTRL_DOWN)
				else
					nextIdxBtn, prevIdxBtn = SCE_CTRL_RIGHTPAGE, SCE_CTRL_LEFTPAGE
				end
				if Controls.check(pad, nextIdxBtn) and (buttonTimeSpace < Timer.getTime(buttonTimer) or not Controls.check(oldPad, nextIdxBtn)) then
					stepIndex(1)
					buttonTimeSpace = math.max(buttonTimeSpace / 2, 10)
					Timer.reset(buttonTimer)
				elseif Controls.check(pad, prevIdxBtn) and (buttonTimeSpace < Timer.getTime(buttonTimer) or not Controls.check(oldPad, prevIdxBtn)) then
					stepIndex(-1)
					buttonTimeSpace = math.max(buttonTimeSpace / 2, 10)
					Timer.reset(buttonTimer)
				elseif Controls.check(pad, SCE_CTRL_SELECT) and not Controls.check(oldPad, SCE_CTRL_SELECT) then
					changeOrientation()
				elseif Controls.check(pad, SCE_CTRL_SQUARE) then
					local factor = 0.95 ^ dtScale
					if isContinuousWebtoon() then
						stripZoom = math.max(1.0, stripZoom * factor)
					else
						scaleTarget(factor, zoomTarget)
					end
				elseif Controls.check(pad, SCE_CTRL_TRIANGLE) then
					local factor = 1.05 ^ dtScale
					if isContinuousWebtoon() then
						stripZoom = math.min(maxZoom, stripZoom * factor)
					else
						scaleTarget(factor, zoomTarget)
					end
				end
			end

			local rx, ry = Controls.readRightAnalog()
			local axisVal
			if not vp.isVertical then
				axisVal = -(ry - 127)
			else
				axisVal = (rx - 127) * vp.vSign
			end
			if math.abs(axisVal) > SCE_RIGHT_STICK_DEADZONE then
				local norm = (axisVal - SCE_RIGHT_STICK_DEADZONE * math.sign(axisVal)) / (128 - SCE_RIGHT_STICK_DEADZONE)
				local factor = (1 + SCE_RIGHT_STICK_SENSITIVITY * norm * 0.05) ^ dtScale
				if isContinuousWebtoon() then
					stripZoom = math.max(1.0, math.min(maxZoom, stripZoom * factor))
				else
					scaleTarget(factor, zoomTarget)
				end
			end
		end

		-- Touch input (drag, pinch-to-zoom, swipe, edge taps)
		if touch.y and oldTouch.y and (not ContextMenu or (touch.y < 544 - 80 and touch.y > 80 and oldTouch.y < 544 - 80 and oldTouch.y > 80)) then
			if touchMode ~= TOUCH_MULTI then
				if touchMode == TOUCH_IDLE then
					touchTemp.x = touch.x
					touchTemp.y = touch.y
					touchMode = TOUCH_READ
					stripVel = 0
				end
				velX = touch.x - oldTouch.x
				velY = touch.y - oldTouch.y
			end
			if touch2.x and oldTouch2.x then
				touchMode = TOUCH_MULTI
				velX, velY = 0, 0
				stripVel = 0
				local center = {
					x = (touch.x + touch2.x) / 2,
					y = (touch.y + touch2.y) / 2
				}
				local oldDist = math.sqrt((oldTouch.x - oldTouch2.x) ^ 2 + (oldTouch.y - oldTouch2.y) ^ 2)
				if oldDist > 1 then
					local newDist = math.sqrt((touch.x - touch2.x) ^ 2 + (touch.y - touch2.y) ^ 2)
					local n = newDist / oldDist
					if isContinuousWebtoon() then
						local oldSz = stripZoom
						stripZoom = math.max(1.0, math.min(maxZoom, stripZoom * n))
						local ratio = stripZoom / oldSz
						local cCross = (center.x - 480) * vp.uX + (center.y - 272) * vp.uY
						stripPanCross = stripPanCross * ratio - cCross * (ratio - 1)
					elseif zoomTarget and zoomTarget.Zoom then
						local old_Zoom = zoomTarget.Zoom
						scaleTarget(n, zoomTarget)
						local ratio = zoomTarget.Zoom / old_Zoom
						zoomTarget.y = zoomTarget.y - (center.y - 272) * (ratio - 1)
						zoomTarget.x = zoomTarget.x - (center.x - 480) * (ratio - 1)
					end
				end
			end
		elseif ContextMenu and ((touch.y and (touch.y >= 544 - 80 or touch.y <= 80)) or (oldTouch.y and (oldTouch.y >= 544 - 80 or oldTouch.y <= 80))) then
			-- Handled by ContextMenu touch handler below
		else
			if touchMode == TOUCH_SWIPE then
				local step = vp:swipeThresholdStep(currentPageOffset.x, currentPageOffset.y, 90)
				if step ~= 0 then
					stepIndex(step)
				end
				velX, velY = 0, 0
				pageMode = PAGE_NONE
			end
			if touchMode ~= TOUCH_LOCK then
				if touchMode == TOUCH_READ then
					if Settings.PressEdgesToChangePage and not touch.x and oldTouch.x then
						local tapStep = vp:edgeTapStep(oldTouch.x, oldTouch.y)
						if tapStep ~= 0 then
							stepIndex(tapStep)
						else
							toggleContextMenu = true
							Timer.reset(ToggleContextMenuTimer)
						end
					else
						toggleContextMenu = true
						Timer.reset(ToggleContextMenuTimer)
					end
				end
				touchMode = TOUCH_IDLE
			end
		end

		if touchMode == TOUCH_READ and touchTemp.x and touch.x then
			local dx = touch.x - touchTemp.x
			local dy = touch.y - touchTemp.y
			if math.sqrt(dx * dx + dy * dy) > 10 then
				if isContinuousWebtoon() then
					touchMode = TOUCH_MOVE
				else
					local effW, effH
					if isDoublePageMode() and spreadState then
						effW, effH = spreadState.combinedW, spreadState.combinedH
					else
						effW, effH = getEffectiveDims(page)
					end
					if vp:shouldStartSwipe(dx, dy, zoomTarget, effW, effH, pageMode) then
						touchMode = TOUCH_SWIPE
					else
						touchMode = TOUCH_MOVE
					end
				end
			end
		end
	elseif currentState == STATE_LOADING then
		if touch.x == nil and oldTouch.x ~= nil and (not ContextMenu or (oldTouch.y <= 544 - 80 and oldTouch.y >= 80)) then
			toggleContextMenu = true
			Timer.reset(ToggleContextMenuTimer)
		end
	end

	-- ContextMenu bottom bar (seekbar + prev/next chapter touch)
	if ContextMenu and ((touch.y and (touch.y >= 544 - 80 or touch.y <= 80)) or (oldTouch.y and (oldTouch.y >= 544 - 80 or oldTouch.y <= 80))) then
		if (touch.y and touch.y >= 544 - 80 or oldTouch.y and oldTouch.y >= 544 - 80) and (touchMode == TOUCH_IDLE or touchMode == TOUCH_READ) then
			if touch.x and touch.x > 180 and touch.x < 780 and allPages.Count and allPages.Count > 1 then
				local newPage = math.min(math.max(1, math.floor((touch.x - 200) / (560 / (allPages.Count - 1)) + 1)), allPages.Count)
				if vp:isSeekbarReversed() and readDirection ~= "LEFT" then
					newPage = allPages.Count - newPage + 1
				end
				jumpToPage(newPage)
			elseif not oldTouch.x and touch.x then
				if vp:isSeekbarReversed() then
					if touch.x < 88 and currentChapterNumber < #Chapters then
						if Cache.isCached(Chapters[currentChapterNumber].Manga) then
							Cache.setBookmark(Chapters[currentChapterNumber], true)
						end
						Reader.loadChapter(currentChapterNumber + 1)
					elseif touch.x > 960 - 88 and currentChapterNumber > 1 then
						startPage = false
						Reader.loadChapter(currentChapterNumber - 1)
					end
				else
					if touch.x < 88 and currentChapterNumber > 1 then
						startPage = false
						Reader.loadChapter(currentChapterNumber - 1)
					elseif touch.x > 960 - 88 and currentChapterNumber < #Chapters then
						if Cache.isCached(Chapters[currentChapterNumber].Manga) then
							Cache.setBookmark(Chapters[currentChapterNumber], true)
						end
						Reader.loadChapter(currentChapterNumber + 1)
					end
				end
			end
		end
		OnTouchMenu = true
	else
		OnTouchMenu = false
	end

	-- ContextMenu D-pad navigation
	if ContextMenu then
		if CursorIndex == -1 and (Controls.check(pad, SCE_CTRL_LEFT) or Controls.check(pad, SCE_CTRL_RIGHT) or Controls.check(pad, SCE_CTRL_UP) or Controls.check(pad, SCE_CTRL_DOWN)) then
			CursorIndex = 0
			CursorPoint = CreatePoint(32 + 12, 35)
			CursorDestination = CreatePoint(32 + 12, 35)
		elseif CursorIndex >= 0 and CursorIndex < #CursorPlaces then
			if not Controls.check(pad, SCE_CTRL_CROSS) then
				if currentState == STATE_READING then
					if CursorIndex > 2 then
						if Controls.check(pad, SCE_CTRL_UP) and not Controls.check(oldPad, SCE_CTRL_UP) then
							CursorIndex = CursorIndex - 3
						elseif Controls.check(pad, SCE_CTRL_LEFT) and not Controls.check(oldPad, SCE_CTRL_LEFT) and CursorIndex > 3 then
							CursorIndex = CursorIndex - 1
						elseif Controls.check(pad, SCE_CTRL_RIGHT) and not Controls.check(oldPad, SCE_CTRL_RIGHT) and CursorIndex < 5 then
							CursorIndex = CursorIndex + 1
						end
					else
						if Controls.check(pad, SCE_CTRL_DOWN) and not Controls.check(oldPad, SCE_CTRL_DOWN) then
							CursorIndex = CursorIndex + 3
							if CursorIndex == 4 then
								CursorIndex = 5
							end
						elseif Controls.check(pad, SCE_CTRL_LEFT) and not Controls.check(oldPad, SCE_CTRL_LEFT) and CursorIndex > 0 then
							CursorIndex = CursorIndex - 1
						elseif Controls.check(pad, SCE_CTRL_RIGHT) and not Controls.check(oldPad, SCE_CTRL_RIGHT) and CursorIndex < 2 then
							CursorIndex = CursorIndex + 1
						end
					end
				elseif currentState == STATE_LOADING then
					if CursorIndex > 2 then
						if Controls.check(pad, SCE_CTRL_UP) and not Controls.check(oldPad, SCE_CTRL_UP) then
							CursorIndex = 0
						end
					else
						if Controls.check(pad, SCE_CTRL_DOWN) and not Controls.check(oldPad, SCE_CTRL_DOWN) then
							CursorIndex = 3
						elseif Controls.check(pad, SCE_CTRL_LEFT) and not Controls.check(oldPad, SCE_CTRL_LEFT) then
							CursorIndex = 3
						elseif Controls.check(pad, SCE_CTRL_RIGHT) and not Controls.check(oldPad, SCE_CTRL_RIGHT) then
							CursorIndex = 5
						end
					end
				end
			end
			if CursorIndex >= 0 then
				if Controls.check(pad, SCE_CTRL_CROSS) then
					if CursorIndex == 4 then
						if not (Controls.check(pad, SCE_CTRL_RIGHT) or Controls.check(pad, SCE_CTRL_LEFT)) then
							buttonTimeSpace = 400
						end
						local revSeek = vp:isSeekbarReversed() and readDirection ~= "LEFT"
						local leftBtn = revSeek and SCE_CTRL_RIGHT or SCE_CTRL_LEFT
						local rightBtn = revSeek and SCE_CTRL_LEFT or SCE_CTRL_RIGHT
						if allPages.Page < allPages.Count and Controls.check(pad, rightBtn) and (buttonTimeSpace < Timer.getTime(buttonTimer) or not Controls.check(oldPad, rightBtn)) then
							jumpToPage(allPages.Page + 1)
							buttonTimeSpace = math.max(buttonTimeSpace / 2, 10)
							Timer.reset(buttonTimer)
						elseif allPages.Page > 1 and Controls.check(pad, leftBtn) and (buttonTimeSpace < Timer.getTime(buttonTimer) or not Controls.check(oldPad, leftBtn)) then
							jumpToPage(allPages.Page - 1)
							buttonTimeSpace = math.max(buttonTimeSpace / 2, 10)
							Timer.reset(buttonTimer)
						end
					elseif not Controls.check(oldPad, SCE_CTRL_CROSS) then
						if CursorIndex == 0 then
							saveBookmarkAndExit()
							return
						elseif CursorIndex == 1 and currentState == STATE_READING then
							if allPages[allPages.Page or -1] then
								deletePageImage(allPages.Page)
								loadPageImage(allPages.Page, false)
							end
						elseif CursorIndex == 2 and currentState == STATE_READING then
							if allPages[allPages.Page or -1] then
								Extra.setChapters(Chapters[currentChapterNumber].Manga, Chapters[currentChapterNumber], allPages[allPages.Page])
							end
						else
							if vp:isSeekbarReversed() then
								if CursorIndex == 3 and currentChapterNumber < #Chapters then
									if Cache.isCached(Chapters[currentChapterNumber].Manga) then
										Cache.setBookmark(Chapters[currentChapterNumber], true)
									end
									Reader.loadChapter(currentChapterNumber + 1)
								elseif CursorIndex == 5 and currentChapterNumber > 1 then
									startPage = false
									Reader.loadChapter(currentChapterNumber - 1)
								end
							else
								if CursorIndex == 3 and currentChapterNumber > 1 then
									startPage = false
									Reader.loadChapter(currentChapterNumber - 1)
								elseif CursorIndex == 5 and currentChapterNumber < #Chapters then
									if Cache.isCached(Chapters[currentChapterNumber].Manga) then
										Cache.setBookmark(Chapters[currentChapterNumber], true)
									end
									Reader.loadChapter(currentChapterNumber + 1)
								end
							end
						end
					end
				end
				if CursorIndex == 4 and currentState == STATE_READING then
					local curP = math.max(1, math.min(allPages.Page, allPages.Count))
					local point = 560
					if allPages.Count > 1 then
						if vp:isSeekbarReversed() and readDirection ~= "LEFT" then
							point = ((allPages.Count - curP) * 560 / (allPages.Count - 1))
						else
							point = ((curP - 1) * 560 / (allPages.Count - 1))
						end
					end
					CursorDestination = CreatePoint(200 + point, 544 - 40)
				else
					CursorDestination = CursorPlaces[CursorIndex + 1]
				end
				CursorPoint.x = RV.approach(CursorPoint.x, CursorDestination.x, 0.25, lastDt)
				CursorPoint.y = RV.approach(CursorPoint.y, CursorDestination.y, 0.25, lastDt)
			end
		end
	end

	if touch.x or not ContextMenu then
		CursorIndex = -1
	end
	if Controls.check(pad, SCE_CTRL_START) and not Controls.check(oldPad, SCE_CTRL_START) then
		ContextMenu = not ContextMenu
	end
end

--------------------------------------------------------------------------------
-- Update Loop
--------------------------------------------------------------------------------

local function updateWebtoonMode(dt)
	local count = allPages.Count or 0
	if count < 1 then
		return
	end

	local totalH, anchorDelta = RV.Webtoon.recomputeStrip(allPages, count, vp.viewW, vp.viewH, stripPos)
	stripTotalH = totalH
	if anchorDelta ~= 0 then
		stripPos = stripPos + anchorDelta
	end

	-- Apply touch drag / flick inertia along strip axis
	if touchMode == TOUCH_MOVE then
		local deltaAlongV = -(velX * vp.vX + velY * vp.vY) / math.max(1, stripZoom)
		local deltaCross = (velX * vp.uX + velY * vp.uY)
		stripPos = stripPos + deltaAlongV
		stripPanCross = stripPanCross + deltaCross
		stripVel = deltaAlongV / math.max(0.25, dt * 60)
	elseif touchMode == TOUCH_IDLE or OnTouchMenu then
		stripPos = stripPos + stripVel * (dt * 60)
		stripVel = RV.decay(stripVel, 0.90, dt)
		if math.abs(stripVel) < 0.05 then
			stripVel = 0
		end
	end

	-- Clamp cross-axis pan
	local maxPanCross = math.max(0, (vp.viewW * stripZoom - vp.viewW) / 2)
	if stripPanCross > maxPanCross then
		stripPanCross = maxPanCross
	elseif stripPanCross < -maxPanCross then
		stripPanCross = -maxPanCross
	end

	-- Clamp stripPos and detect chapter boundary overscroll pull
	local halfViewUnscaled = (vp.viewH / 2) / math.max(1, stripZoom)
	local minPos = math.min(stripTotalH / 2, halfViewUnscaled)
	local maxPos = math.max(minPos, stripTotalH - halfViewUnscaled)

	if stripPos < minPos then
		local overscroll = minPos - stripPos
		if touchMode == TOUCH_MOVE and currentChapterNumber > 1 then
			stripBoundaryPull = overscroll
			stripPos = minPos - math.min(overscroll, 160)
		else
			if stripBoundaryPull > 110 and currentChapterNumber > 1 then
				Cache.setBookmark(Chapters[currentChapterNumber], nil)
				startPage = false
				stripBoundaryPull = 0
				Reader.loadChapter(currentChapterNumber - 1)
				return
			end
			stripBoundaryPull = 0
			stripPos = minPos
			stripVel = 0
		end
	elseif stripPos > maxPos then
		local overscroll = stripPos - maxPos
		if touchMode == TOUCH_MOVE and currentChapterNumber < #Chapters then
			stripBoundaryPull = overscroll
			stripPos = maxPos + math.min(overscroll, 160)
		else
			if stripBoundaryPull > 110 and currentChapterNumber < #Chapters then
				Cache.setBookmark(Chapters[currentChapterNumber], true)
				stripBoundaryPull = 0
				Reader.loadChapter(currentChapterNumber + 1)
				return
			end
			stripBoundaryPull = 0
			stripPos = maxPos
			stripVel = 0
		end
	else
		stripBoundaryPull = 0
	end

	-- Determine visible pages and manage sliding VRAM window
	local firstIdx, lastIdx, centerIdx = RV.Webtoon.getVisibleRange(allPages, count, stripPos, vp.viewH, stripZoom, 96)
	allPages.Page = centerIdx

	for i = firstIdx, lastIdx do
		local pt = allPages[i]
		if pt and not pt.Image and not pt._loadAttempted then
			loadPageImage(i, false)
		end
	end
	-- Preload 1 page ahead and 1 page behind the visible strip window
	local preloads = { lastIdx + 1, firstIdx - 1 }
	for _, pIdx in ipairs(preloads) do
		local pt = allPages[pIdx]
		if pt and not pt.Image and not pt._loadAttempted and not (pt.Link == "LoadPrev" or pt.Link == "LoadNext") then
			loadPageImage(pIdx, true)
			break
		end
	end
	evictOutsideWindow(firstIdx - 1, lastIdx + 2)
end

local function updatePagedMode(dt)
	local dtScale = dt * 60
	local curPageObj = allPages[allPages.Page]

	-- Preload partner page (double-page) and neighbor pages once current page is ready
	if curPageObj and math.abs(currentPageOffset.x) < 10 and math.abs(currentPageOffset.y) < 10 then
		if isDoublePageMode() then
			local sp = getActiveSpread(allPages.Page)
			if sp and sp.isPair and sp.secondaryIdx then
				local partner = allPages[sp.secondaryIdx]
				if partner and not partner.Image and not partner._loadAttempted then
					loadPageImage(sp.secondaryIdx, false)
				end
			end
			if curPageObj.Image and sp then
				local preloadOrder = { sp.stepPlusIdx, sp.stepMinusIdx }
				for _, pIdx in ipairs(preloadOrder) do
					local pt = allPages[pIdx]
					if pt and not pt.Image and not pt._loadAttempted and not (pt.Link == "LoadPrev" or pt.Link == "LoadNext") then
						loadPageImage(pIdx, true)
						break
					end
				end
			end
		elseif curPageObj.Image then
			local dir = (allPages.PrevPage and allPages.PrevPage ~= allPages.Page) and math.sign(allPages.Page - allPages.PrevPage) or (readDirection == "LEFT" and -1 or 1)
			local preloadOrder = { allPages.Page + dir, allPages.Page - dir }
			for _, pIdx in ipairs(preloadOrder) do
				local pt = allPages[pIdx]
				if pt and not pt.Image and not pt._loadAttempted and not (pt.Link == "LoadPrev" or pt.Link == "LoadNext") then
					loadPageImage(pIdx, true)
					break
				end
			end
		end
	end

	-- Compute page measurements via unified viewport transform
	local isSpreadPair = false
	local activeSp = isDoublePageMode() and getActiveSpread(allPages.Page) or nil
	if activeSp and activeSp.isPair then
		local lp = allPages[activeSp.leftIdx]
		local rp = allPages[activeSp.rightIdx]
		if lp and rp and lp.Image and rp.Image then
			isSpreadPair = true
			if not spreadState or spreadState.leftIdx ~= activeSp.leftIdx or spreadState.rightIdx ~= activeSp.rightIdx then
				local layout = RV.Spread.computePairLayout(lp.Image.Width, lp.Image.Height, rp.Image.Width, rp.Image.Height, vp.viewW, vp.viewH)
				spreadState = {
					leftIdx = activeSp.leftIdx,
					rightIdx = activeSp.rightIdx,
					combinedW = layout.combinedW,
					combinedH = layout.combinedH,
					leftZoomFactor = layout.leftZoomFactor,
					rightZoomFactor = layout.rightZoomFactor,
					leftNormW = layout.leftNormW,
					rightNormW = layout.rightNormW,
					Zoom = layout.Zoom,
					min_Zoom = layout.min_Zoom,
					start_Zoom = layout.start_Zoom,
					x = 480,
					y = 272
				}
			end
		else
			spreadState = nil
		end
	else
		spreadState = nil
	end

	local offsets = readDirection == "LEFT" and {1, -1, 0} or {-1, 1, 0}
	for k = 1, #offsets do
		local slot = offsets[k]
		local page = allPages[allPages.Page + slot]
		if page and not page.Zoom and page.Image then
			page.Width = page.Image.Width
			page.Height = page.Image.Height
			local effW, effH = getEffectiveDims(page)
			local enterDir = 0
			if slot == 0 and allPages.PrevPage then
				enterDir = (allPages.PrevPage > allPages.Page) and -1 or 1
			end
			local layout = vp:computePageLayout(effW, effH, autozoom, slot, enterDir)
			page.Zoom = layout.Zoom
			page.min_Zoom = layout.min_Zoom
			page.start_Zoom = layout.start_Zoom
			page.x = layout.x
			page.y = layout.y
		end
	end

	-- Apply pan / swipe inertia (dt-normalized)
	local target = isSpreadPair and spreadState or curPageObj
	if touchMode == TOUCH_IDLE or touchMode == TOUCH_MOVE then
		if target and target.Zoom then
			if touchMode == TOUCH_MOVE then
				target.x = target.x + velX
				target.y = target.y + velY
			else
				target.x = target.x + velX * dtScale
				target.y = target.y + velY * dtScale
			end
		end
		if touchMode == TOUCH_IDLE or OnTouchMenu then
			velX = RV.decay(velX, 0.90, dt)
			velY = RV.decay(velY, 0.90, dt)
			if math.abs(velX) < 0.05 then velX = 0 end
			if math.abs(velY) < 0.05 then velY = 0 end
		end
	elseif touchMode == TOUCH_SWIPE then
		local axis = vp.pageAxis
		local deltaV = (axis == "x") and velX or velY
		currentPageOffset[axis] = currentPageOffset[axis] + deltaV
		local hasPrev = allPages[allPages.Page - 1] ~= nil
		local hasNext = allPages.Page ~= #allPages
		local projected = currentPageOffset[axis] * vp.pageStepSign
		if projected > 0 and not hasPrev then
			currentPageOffset[axis] = 0
		elseif projected < 0 and not hasNext then
			currentPageOffset[axis] = 0
		end
	end

	-- Snap page offset smoothly back to 0 (dt-normalized)
	if touchMode ~= TOUCH_SWIPE then
		local axis = vp.pageAxis
		currentPageOffset[axis] = RV.decay(currentPageOffset[axis], 1 / 1.3, dt)
		if math.abs(currentPageOffset[axis]) < 1 then
			currentPageOffset[axis] = 0
			if allPages[allPages.Page] and allPages[allPages.Page].Link == "LoadNext" then
				Cache.setBookmark(Chapters[currentChapterNumber], true)
				Reader.loadChapter(currentChapterNumber + 1)
				return
			end
			if allPages[allPages.Page] and allPages[allPages.Page].Link == "LoadPrev" then
				Cache.setBookmark(Chapters[currentChapterNumber], nil)
				startPage = false
				Reader.loadChapter(currentChapterNumber - 1)
				return
			end
		end
	end

	-- Clamp active page / spread bounds
	local hasPrev = allPages[allPages.Page - 1] ~= nil
	local hasNext = allPages.Page ~= #allPages
	if isSpreadPair and spreadState then
		pageMode = vp:clampPage(spreadState, spreadState.combinedW, spreadState.combinedH, hasPrev, hasNext)
	else
		local effW, effH = getEffectiveDims(curPageObj)
		pageMode = vp:clampPage(curPageObj, effW, effH, hasPrev, hasNext)
	end
end

function Reader.update()
	local dt = RV.clampDt(Timer.getTime(frameTimer))
	Timer.reset(frameTimer)
	lastDt = dt

	if toggleContextMenu and Timer.getTime(ToggleContextMenuTimer) > 300 then
		Timer.reset(chapterNameTickerTimer)
		Timer.reset(mangaNameTickerTimer)
		ContextMenu = not ContextMenu
		toggleContextMenu = false
	end

	if currentState == STATE_LOADING then
		if Chapters[currentChapterNumber].Pages.Done then
			if #Chapters[currentChapterNumber].Pages == 0 then
				Console.error("Error loading chapter")
				ParserManager.remove((((Chapters or {})[currentChapterNumber or 0] or {}).Pages) or 0)
				collectgarbage("collect")
				if Threads.netActionUnSafe(Network.isWifiEnabled) then
					Notifications.push("Unknown error (Parser's)")
				else
					Notifications.push("Unknown error (No Connection?)")
				end
				AppMode = MENU
				return
			end
			currentState = STATE_READING
			local chapter = Chapters[currentChapterNumber]
			allPages.Count = #chapter.Pages
			if readDirection == "RIGHT" or is_down then
				for i = 1, #chapter.Pages do
					allPages[#allPages + 1] = {
						chapter.Pages[i],
						Path = chapter.Pages[i].Path,
						Extract = chapter.Pages[i].Extract,
						x = 0,
						y = 0
					}
				end
			elseif readDirection == "LEFT" then
				for i = #chapter.Pages, 1, -1 do
					allPages[#allPages + 1] = {
						chapter.Pages[i],
						Path = chapter.Pages[i].Path,
						Extract = chapter.Pages[i].Extract,
						x = 0,
						y = 0
					}
				end
			end

			if readDirection == "RIGHT" or is_down then
				startPage = startPage and startPage > 0 and startPage <= allPages.Count and startPage or startPage == false and -1 or nil
				if startPage == -1 then
					startPage = false
				end
				if currentChapterNumber ~= 1 then
					allPages[0] = { Link = "LoadPrev", x = 0, y = 0 }
				end
				if currentChapterNumber < #Chapters then
					allPages[#allPages + 1] = { Link = "LoadNext", x = 0, y = 0 }
				end
				local initIdx = startPage and startPage or (startPage == false and allPages.Count or 1)
				allPages.Page = (startPage == false) and (allPages.Count + 1) or (initIdx - 1)
				changePage(initIdx)
				if isContinuousWebtoon() then
					stripTotalH = RV.Webtoon.recomputeStrip(allPages, allPages.Count, vp.viewW, vp.viewH, nil)
					local p = allPages[initIdx]
					if p and p.stripTop then
						if startPage == false then
							stripPos = math.max(vp.viewH / 2, stripTotalH - vp.viewH / 2)
						else
							stripPos = p.stripTop + math.min((p.stripH or vp.viewH) / 2, vp.viewH / 2)
						end
					end
				end
				startPage = nil
			elseif readDirection == "LEFT" then
				startPage = startPage and startPage > 0 and startPage <= allPages.Count and startPage or startPage == false and -1 or nil
				if startPage == -1 then
					startPage = false
				end
				if currentChapterNumber < #Chapters then
					allPages[0] = { Link = "LoadNext", x = 0, y = 0 }
				end
				if currentChapterNumber ~= 1 then
					allPages[#allPages + 1] = { Link = "LoadPrev", x = 0, y = 0 }
				end
				if startPage then
					allPages.Page = allPages.Count - startPage + 2
					changePage(allPages.Count + 1 - startPage)
				elseif startPage == false then
					allPages.Page = 0
					changePage(1)
				else
					allPages.Page = allPages.Count + 1
					changePage(allPages.Count)
				end
				startPage = nil
			end
			Timer.reset(hideCounterTimer)
		end
	elseif currentState == STATE_READING then
		if not allPages[allPages.Page] then
			return
		end
		gesture_touch_update(dt)
		if isContinuousWebtoon() then
			updateWebtoonMode(dt)
		else
			updatePagedMode(dt)
		end
		if Timer.getTime(hideCounterTimer) > 1500 or MenuFade > 0 then
			counterShift = RV.stepLinear(counterShift, -30, 90, dt)
		else
			counterShift = RV.stepLinear(counterShift, 0, 90, dt)
		end
	end

	MenuFade = RV.stepLinear(MenuFade, ContextMenu and 1 or 0, 6, dt)
	CursorFade = RV.stepLinear(CursorFade, CursorIndex >= 0 and 1 or 0, 6, dt)
end

--------------------------------------------------------------------------------
-- Rendering Helpers
--------------------------------------------------------------------------------

local function drawPageTexture(page, drawX, drawY, zoom, angle, offsetX, offsetY, splitCrop)
	offsetX = offsetX or 0
	offsetY = offsetY or 0
	if type(page.Image.e or page.Image) == "table" and page.Image.Parts then
		local imgW = page.Image.Width
		local imgH = page.Image.Height
		local sliceH = page.Image.SliceHeight or 4096
		for k = 1, page.Image.Parts do
			if page.Image[k] and page.Image[k].e then
				local actualH = page.Image[k].Height or Graphics.getImageHeight(page.Image[k].e)
				local sliceW = page.Image[k].Width or imgW
				local cx, cy, visible = vp:computeSlicePos(drawX, drawY, imgW, imgH, zoom, k, sliceH, actualH, offsetX, offsetY)
				if visible then
					local halfScrW, halfScrH = vp:screenSize(sliceW / 2, actualH / 2, zoom)
					Graphics.fillRect(cx - halfScrW, cx + halfScrW, cy - halfScrH, cy + halfScrH, COLOR_BLACK)
					Graphics.drawImageExtended(cx, cy, page.Image[k].e, 0, 0, sliceW, actualH, angle, zoom, zoom)
				end
			else
				local cx, cy, visible = vp:computeSlicePos(drawX, drawY, imgW, imgH, zoom, k, sliceH, sliceH, offsetX, offsetY)
				if visible then
					local loading = Language[Settings.Language].READER.LOADING_SEGMENT .. string.sub("...", 1, math.ceil(Timer.getTime(GlobalTimer) / 250) % 4)
					local w = Font.getTextWidth(FONT16, loading)
					Font.print(FONT16, cx - w / 2, cy - 10, loading, COLOR_FONT)
				end
			end
		end
	elseif type(page.Image.e or page.Image) == "table" then
		-- Animated GIF
		local all_delay = 0
		for k = 1, #page.Image do
			all_delay = all_delay + (page.Image[k].Delay or 0)
		end
		local frame = 1
		if all_delay > 0 then
			local anim_timer = Timer.getTime(GlobalTimer) % all_delay
			for k = 1, #page.Image do
				if anim_timer > (page.Image[k].Delay or 0) then
					frame = frame + 1
					anim_timer = anim_timer - (page.Image[k].Delay or 0)
				else
					break
				end
			end
		end
		if page.Image[frame] and page.Image[frame].Image and page.Image[frame].Image.e then
			local cx = math.ceil((offsetX + drawX) * 4) / 4
			local cy = math.ceil((offsetY + drawY) * 4) / 4
			local srcX = splitCrop and splitCrop.srcX or 0
			local srcW = splitCrop and splitCrop.srcW or page.Image.Width
			local srcH = splitCrop and splitCrop.srcH or page.Image.Height
			local halfScrW, halfScrH = vp:screenSize(srcW / 2, srcH / 2, zoom)
			Graphics.fillRect(cx - halfScrW, cx + halfScrW, cy - halfScrH, cy + halfScrH, COLOR_BLACK)
			Graphics.drawImageExtended(cx, cy, page.Image[frame].Image.e, srcX, 0, srcW, srcH, angle, zoom, zoom)
		end
	elseif page.Image.e then
		local cx = math.ceil((offsetX + drawX) * 4) / 4
		local cy = math.ceil((offsetY + drawY) * 4) / 4
		local srcX = splitCrop and splitCrop.srcX or 0
		local srcW = splitCrop and splitCrop.srcW or page.Image.Width
		local srcH = splitCrop and splitCrop.srcH or page.Image.Height
		local halfScrW, halfScrH = vp:screenSize(srcW / 2, srcH / 2, zoom)
		Graphics.fillRect(cx - halfScrW, cx + halfScrW, cy - halfScrH, cy + halfScrH, COLOR_BLACK)
		Graphics.drawImageExtended(cx, cy, page.Image.e, srcX, 0, srcW, srcH, angle, zoom, zoom)
	end
end

local function drawPagePlaceholder(page, cx, cy)
	if page.LoadError then
		local errText = "Error: " .. tostring(page.LoadError)
		local hintText = "Tap top-right Refresh to retry"
		Font.print(FONT16, cx - Font.getTextWidth(FONT16, errText) / 2, cy - 16, errText, COLOR_CRIMSON)
		Font.print(FONT16, cx - Font.getTextWidth(FONT16, hintText) / 2, cy + 10, hintText, COLOR_SUBFONT)
	else
		local pct = Threads.getProgress(page)
		local loading = Language[Settings.Language].READER.LOADING_PAGE .. string.sub("...", 1, math.ceil(Timer.getTime(GlobalTimer) / 250) % 4)
		Font.print(FONT16, cx - Font.getTextWidth(FONT16, loading) / 2, cy - 10, loading, COLOR_FONT)
		Graphics.fillEmptyRect(cx - 52, cx + 53, cy + 20, cy + 32, COLOR_FONT)
		Graphics.fillRect(cx - 50, cx - 50 + 100 * pct, cy + 22, cy + 29, COLOR_FONT)
	end
end

function Reader.draw()
	Screen.clear(COLOR_BACK)
	if currentState == STATE_LOADING then
		local manga_name = Chapters[currentChapterNumber].Manga.Name
		local prepare_message = Language[Settings.Language].READER.PREPARING_PAGES .. string.sub("...", 1, math.ceil(Timer.getTime(GlobalTimer) / 250) % 4)
		local chapter_name = Chapters[currentChapterNumber].Name
		if Font.getTextWidth(BONT30, manga_name) > 960 then
			Font.print(FONT16, 480 - Font.getTextWidth(FONT16, manga_name) / 2, 242, manga_name, COLOR_FONT)
		else
			Font.print(BONT30, 480 - Font.getTextWidth(BONT30, manga_name) / 2, 232, manga_name, COLOR_FONT)
		end
		Font.print(FONT16, 480 - Font.getTextWidth(FONT16, chapter_name) / 2, 264, chapter_name, COLOR_FONT)
		Font.print(FONT16, 480 - Font.getTextWidth(FONT16, prepare_message) / 2, 284, prepare_message, COLOR_FONT)
	elseif currentState == STATE_READING then
		if isContinuousWebtoon() then
			local firstIdx, lastIdx = RV.Webtoon.getVisibleRange(allPages, allPages.Count, stripPos, vp.viewH, stripZoom, 96)
			for i = firstIdx, lastIdx do
				local page = allPages[i]
				if page and page.stripTop ~= nil and page.stripH ~= nil then
					local pageMid = page.stripTop + page.stripH / 2
					local relS = (pageMid - stripPos) * stripZoom
					local cx = 480 + vp.vX * relS + vp.uX * stripPanCross
					local cy = 272 + vp.vY * relS + vp.uY * stripPanCross
					if page.Image then
						local effZoom = (page.stripBaseZoom or 1) * stripZoom
						drawPageTexture(page, cx, cy, effZoom, vp.angle, 0, 0, nil)
					else
						drawPagePlaceholder(page, cx, cy)
					end
				end
			end
		elseif isDoublePageMode() and spreadState then
			local lp = allPages[spreadState.leftIdx]
			local rp = allPages[spreadState.rightIdx]
			if lp and rp and lp.Image and rp.Image then
				local z = spreadState.Zoom
				local leftCenterX = spreadState.x - (spreadState.combinedW / 2 - spreadState.leftNormW / 2) * z
				local rightCenterX = spreadState.x + (spreadState.combinedW / 2 - spreadState.rightNormW / 2) * z
				drawPageTexture(lp, leftCenterX, spreadState.y, z * spreadState.leftZoomFactor, 0, currentPageOffset.x, currentPageOffset.y, nil)
				drawPageTexture(rp, rightCenterX, spreadState.y, z * spreadState.rightZoomFactor, 0, currentPageOffset.x, currentPageOffset.y, nil)
			end
		else
			local drawOrder = readDirection == "LEFT" and {1, -1, 0} or {-1, 1, 0}
			for j = 1, #drawOrder do
				local slot = drawOrder[j]
				local page = allPages[allPages.Page + slot]
				if page and page.Image and page.Zoom then
					local splitCrop = nil
					if slot == 0 and isAutoSplitActive(page) then
						splitCrop = RV.Spread.computeSplitHalf(page.Image.Width, page.Image.Height, page.subHalf or 1, readDirection)
					end
					drawPageTexture(page, page.x, page.y, page.Zoom, vp.angle, currentPageOffset.x, currentPageOffset.y, splitCrop)
				elseif page then
					local cx = 480 + currentPageOffset.x + (vp.pageAxis == "x" and (slot * vp.pageStepSign * 960) or 0)
					local cy = 272 + currentPageOffset.y + (vp.pageAxis == "y" and (slot * vp.pageStepSign * 544) or 0)
					drawPagePlaceholder(page, cx, cy)
				end
			end
		end

		-- Visual comfort filter overlay (Dim / Sepia / Invert tint)
		if Settings.ReaderFilter == "Dim" then
			Graphics.fillRect(0, 960, 0, 544, Color.new(0, 0, 0, 90))
		elseif Settings.ReaderFilter == "Sepia" then
			Graphics.fillRect(0, 960, 0, 544, Color.new(112, 66, 20, 55))
		elseif Settings.ReaderFilter == "Invert" then
			Graphics.fillRect(0, 960, 0, 544, Color.new(15, 18, 28, 120))
		end

		-- Reader HUD counter
		if allPages.Page <= (allPages.Count or 0) and allPages.Page > 0 then
			local Counter
			if isDoublePageMode() then
				local sp = getActiveSpread(allPages.Page)
				if sp and sp.isPair then
					Counter = sp.logicalStart .. "-" .. sp.logicalEnd .. "/" .. allPages.Count
				elseif sp then
					Counter = sp.logicalStart .. "/" .. allPages.Count
				end
			end
			if not Counter then
				local logicalNum = (readDirection == "LEFT") and (allPages.Count - allPages.Page + 1) or allPages.Page
				Counter = logicalNum .. "/" .. allPages.Count
				local curP = allPages[allPages.Page]
				if isAutoSplitActive(curP) then
					Counter = Counter .. " (" .. (curP.subHalf or 1) .. "/2)"
				end
			end
			if Settings.ShowStatusBar and getTime then
				local hh, mm = getTime()
				local bat = getBatteryPercentage and (getBatteryPercentage() .. "%") or ""
				Counter = string.format("%02d:%02d  %s  %s", hh or 0, mm or 0, bat, Counter)
			end
			local Width = Font.getTextWidth(FONT16, Counter) + 20
			Graphics.fillRect(960 - Width, 960, counterShift, counterShift + Font.getTextHeight(FONT16, Counter) + 4, Color.new(0, 0, 0, 140))
			Font.print(FONT16, 970 - Width, counterShift, Counter, COLOR_WHITE)
		end
	end

	-- Reader ContextMenu overlay
	if MenuFade > 0 then
		local BACK_COLOR = Color.new(0, 0, 0, 255 * MenuFade)
		local GRAY_COLOR = Color.new(128, 128, 128, 255 * MenuFade)
		local BLUE_COLOR = CloneColorWithNewAlpha(COLOR_ROYAL_BLUE, 255 * MenuFade)
		Graphics.fillRect(88, 960 - 88 - 32 - 24 - 32, 0, 80 * MenuFade, BACK_COLOR)
		Graphics.fillRect(0, 960, 544 - 80 * MenuFade, 544, BACK_COLOR)
		if currentState == STATE_READING then
			local curP = math.max(1, math.min(allPages.Page, allPages.Count))
			local point = allPages.Count == 1 and 560 or ((curP - 1) * 560 / (allPages.Count - 1))
			local revSeek = vp:isSeekbarReversed()
			if revSeek then
				if readDirection ~= "LEFT" and allPages.Count > 1 then
					point = ((allPages.Count - curP) * 560 / (allPages.Count - 1))
				end
				Graphics.fillRect(200, 760, 544 - 80 * MenuFade + 39, 544 - 80 * MenuFade + 41, BLUE_COLOR)
				Graphics.fillRect(200, 200 + point, 544 - 80 * MenuFade + 39, 544 - 80 * MenuFade + 41, GRAY_COLOR)
				Graphics.drawImage(200 + point - 6, 544 - 80 * MenuFade + 40 - 6, CircleIcon.e, BLUE_COLOR)
				local dispPage = readDirection == "LEFT" and math.max(1, math.min(allPages.Count - allPages.Page + 1, allPages.Count)) or curP
				Font.print(FONT26, 180 - Font.getTextWidth(FONT26, allPages.Count), 544 - 80 * MenuFade + 23, allPages.Count, COLOR_WHITE)
				Font.print(FONT26, 780, 544 - 80 * MenuFade + 23, dispPage, COLOR_WHITE)
			else
				Graphics.fillRect(200, 760, 544 - 80 * MenuFade + 39, 544 - 80 * MenuFade + 41, GRAY_COLOR)
				Graphics.fillRect(200, 200 + point, 544 - 80 * MenuFade + 39, 544 - 80 * MenuFade + 41, BLUE_COLOR)
				Graphics.drawImage(200 + point - 6, 544 - 80 * MenuFade + 40 - 6, CircleIcon.e, BLUE_COLOR)
				Font.print(FONT26, 180 - Font.getTextWidth(FONT26, curP), 544 - 80 * MenuFade + 23, curP, COLOR_WHITE)
				Font.print(FONT26, 780, 544 - 80 * MenuFade + 23, allPages.Count, COLOR_WHITE)
			end
		end
		local revCh = vp:isSeekbarReversed()
		local leftEnabled = revCh and (currentChapterNumber < #Chapters) or (currentChapterNumber > 1)
		local rightEnabled = revCh and (currentChapterNumber > 1) or (currentChapterNumber < #Chapters)
		Graphics.drawImage(32, 544 - 80 * MenuFade + 40 - 12, leftArrowIcon.e, leftEnabled and COLOR_WHITE or COLOR_GRAY)
		Graphics.drawImage(960 - 32 - 24, 544 - 80 * MenuFade + 40 - 12, rightArrowIcon.e, rightEnabled and COLOR_WHITE or COLOR_GRAY)
		if Chapters[currentChapterNumber] then
			local manga_name = Chapters[currentChapterNumber].Manga.Name or ""
			local chapter_name = Chapters[currentChapterNumber].Name or ""
			local dif = math.max(Font.getTextWidth(BONT30, manga_name) - 960 + 88 + 32 + 24 + 32 + 24 + 32 + 32, 0)
			local dif_ch = math.max(Font.getTextWidth(FONT16, chapter_name) - 960 + 88 + 32 + 24 + 32 + 24 + 32 + 32, 0)
			local ms = math.max(1, 50 * string.len(manga_name))
			local ms_ch = math.max(1, 50 * string.len(chapter_name))
			local t = math.min(math.max(0, Timer.getTime(mangaNameTickerTimer) - 1500), ms)
			local t_ch = math.min(math.max(0, Timer.getTime(chapterNameTickerTimer) - 1500), ms_ch)
			Font.print(BONT30, 88 - dif * t / ms, 80 * MenuFade - 73, manga_name, COLOR_WHITE)
			Font.print(FONT16, 88 - dif_ch * t_ch / ms_ch, 80 * MenuFade - 32, chapter_name, COLOR_WHITE)
			Graphics.fillRect(0, 88, 0, 80 * MenuFade, BACK_COLOR)
			Graphics.drawImage(32, 80 * MenuFade - 40 - 12, BackIcon.e, COLOR_WHITE)
			Graphics.fillRect(960 - 88 - 32 - 24 - 32, 960, 0, 80 * MenuFade, BACK_COLOR)
			if currentState == STATE_READING then
				Graphics.drawImage(960 - 32 - 24 - 32 - 32 - 24, 80 * MenuFade - 40 - 12, RefreshIcon.e, COLOR_WHITE)
				Graphics.drawImage(960 - 32 - 24, 80 * MenuFade - 40 - 12, OptionsIcon.e, COLOR_WHITE)
			end
			if Timer.getTime(mangaNameTickerTimer) > 3500 + ms then
				Timer.reset(mangaNameTickerTimer)
			end
			if Timer.getTime(chapterNameTickerTimer) > 3500 + ms_ch then
				Timer.reset(chapterNameTickerTimer)
			end
		else
			Graphics.fillRect(0, 88, 0, 80 * MenuFade, BACK_COLOR)
			Graphics.fillRect(960 - 88 - 32 - 24 - 32, 960, 0, 80 * MenuFade, BACK_COLOR)
		end
		if CursorFade > 0 then
			local ks = math.ceil(2 * math.sin(Timer.getTime(GlobalTimer) / 100))
			local shift = 80 * (1 - MenuFade)
			for i = ks, ks + 1 do
				if CursorPoint.y > 272 then
					Graphics.fillEmptyRect(CursorPoint.x - 20 - i, CursorPoint.x + 20 + i + 2, CursorPoint.y - 20 - i + shift, CursorPoint.y + 20 + i + 2 + shift, Color.new(255, 0, 51, 255 * CursorFade))
				else
					Graphics.fillEmptyRect(CursorPoint.x - 20 - i, CursorPoint.x + 20 + i + 2, CursorPoint.y - 20 - i - shift, CursorPoint.y + 20 + i + 2 - shift, Color.new(255, 0, 51, 255 * CursorFade))
				end
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Chapter & Settings Lifecycle
--------------------------------------------------------------------------------

local function applyEffectiveSettings(manga)
	local cs = manga and CuSettings.load(manga) or nil
	readDirection = (cs and cs.ReaderDirection ~= "Default") and cs.ReaderDirection or Settings.ReaderDirection
	is_down = (readDirection == "DOWN")
	orientation = (cs and cs.Orientation ~= "Default") and cs.Orientation or Settings.Orientation
	autozoom = (cs and cs.ZoomReader ~= "Default") and cs.ZoomReader or Settings.ZoomReader
	webtoonEnabled = (cs and cs.WebtoonScroll ~= "Default") and cs.WebtoonScroll or (Settings.WebtoonScroll ~= false)
	doublePageEnabled = (cs and cs.DoublePage ~= "Default") and cs.DoublePage or (Settings.DoublePage == true)
	splitWideEnabled = (cs and cs.SplitWideSpreads ~= "Default") and cs.SplitWideSpreads or (Settings.SplitWideSpreads == true)
	vp = RV.create(orientation, readDirection)
end

function Reader.loadChapter(chapter)
	currentState = STATE_LOADING
	gestureZoom = false
	stripGestureZoom = false
	spreadState = nil
	currentPageOffset.x = 0
	currentPageOffset.y = 0
	velX, velY = 0, 0
	stripVel = 0
	stripZoom = 1
	stripPanCross = 0
	stripBoundaryPull = 0
	for i = 1, #allPages do
		deletePageImage(i)
	end
	if not Chapters[chapter] then
		Console.error("Error loading chapter")
		saveBookmarkAndExit()
		return
	end
	if Chapters and Chapters[currentChapterNumber] then
		ParserManager.remove(Chapters[currentChapterNumber].Pages)
	end
	currentChapterNumber = chapter
	Chapters[chapter].Pages = {}
	allPages = {
		Page = 0
	}
	collectgarbage("collect")
	if ChapterSaver.check(Chapters[chapter]) then
		Chapters[chapter].Pages = ChapterSaver.getChapter(Chapters[chapter])
	else
		ParserManager.prepareChapter(Chapters[chapter], Chapters[chapter].Pages)
	end
	Timer.reset(chapterNameTickerTimer)
	Timer.reset(mangaNameTickerTimer)
	Timer.reset(frameTimer)
end

function Reader.updateSettings()
	gestureZoom = false
	stripGestureZoom = false
	spreadState = nil
	currentPageOffset.x = 0
	currentPageOffset.y = 0
	velX, velY = 0, 0
	local old_read_dir = readDirection
	if Chapters[1] then
		applyEffectiveSettings(Chapters[1].Manga)
	end
	if (old_read_dir == "LEFT" and readDirection ~= old_read_dir) or ((old_read_dir == "RIGHT" or old_read_dir == "DOWN") and readDirection == "LEFT") then
		if allPages and allPages.Count and allPages.Page and allPages.PrevPage then
			local i, j = 1, allPages.Count
			while i < j do
				allPages[i], allPages[j] = allPages[j], allPages[i]
				i = i + 1
				j = j - 1
			end
			local zpage = allPages[0]
			if allPages[#allPages] and (allPages[#allPages].Link == "LoadNext" or allPages[#allPages].Link == "LoadPrev") then
				allPages[0] = allPages[#allPages]
				allPages[#allPages] = nil
			end
			if zpage then
				allPages[#allPages + 1] = zpage
				if allPages[0] == zpage then
					allPages[0] = nil
				end
			end
			allPages.Page = allPages.Count - allPages.Page + 1
			allPages.PrevPage = allPages.Count - allPages.PrevPage + 1
		end
	end
	updateMeasurements()
end

function Reader.load(chapters, num)
	if not chapters or not chapters[num] then
		Console.error("Error loading chapter")
		AppMode = MENU
		return
	end
	applyEffectiveSettings(chapters[num].Manga)
	Chapters = chapters
	startPage = Cache.getBookmark(chapters[num])
	if startPage == true or startPage == nil then
		startPage = 1
	end
	Reader.loadChapter(num)
end

function Reader.getCurrentPageImageLink()
	local page = allPages[allPages.Page]
	if page then
		if page.Extract then
			return {
				Path = page.Path,
				Extract = page.Extract
			}
		elseif page.Path then
			return {
				Path = page.Path
			}
		elseif page.Link then
			return {
				Link = page.Link
			}
		else
			return {
				ParserID = Chapters[currentChapterNumber].Manga.ParserID,
				Link = page[1]
			}
		end
	end
end
