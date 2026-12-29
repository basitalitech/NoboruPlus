---Unified Reader Viewport Transform, dt-Normalized Physics, Webtoon Strip & Double-Page Spread Math
---Pure Lua module (no Vita Graphics/System dependencies) for deterministic unit testing
ReaderViewport = {}

ReaderViewport.SCREEN_W = 960
ReaderViewport.SCREEN_H = 544
ReaderViewport.HALF_W = 480
ReaderViewport.HALF_H = 272

ReaderViewport.PAGE_NONE = 0
ReaderViewport.PAGE_LEFT = 1
ReaderViewport.PAGE_RIGHT = 2

local PI_HALF = math.pi / 2

--------------------------------------------------------------------------------
-- dt-Normalized Physics Helpers
--------------------------------------------------------------------------------

---Clamps raw frame delta in milliseconds to safe seconds [1/120, 1/15]
function ReaderViewport.clampDt(ms)
	local sec = (ms or 16.6667) / 1000
	if sec < (1 / 120) then
		return 1 / 120
	elseif sec > (1 / 15) then
		return 1 / 15
	end
	return sec
end

---Frame-rate-independent exponential decay: equivalent to `val = val * base60` at 60 FPS
function ReaderViewport.decay(val, base60, dt)
	return val * (base60 ^ (dt * 60))
end

---Frame-rate-independent exponential approach: equivalent to `cur + (target - cur) * factor60` at 60 FPS
function ReaderViewport.approach(current, target, factor60, dt)
	local remain = (1 - factor60) ^ (dt * 60)
	return target + (current - target) * remain
end

---Frame-rate-independent linear step toward target
function ReaderViewport.stepLinear(current, target, ratePerSec, dt)
	local delta = ratePerSec * dt
	if current < target then
		return math.min(target, current + delta)
	elseif current > target then
		return math.max(target, current - delta)
	end
	return target
end

--------------------------------------------------------------------------------
-- Unified Viewport Transform (Horizontal / Vertical +90 / Vertical270 -90)
--------------------------------------------------------------------------------

---Creates a viewport descriptor unifying all 9 (orientation x readDirection) combinations
---@param orientation string "Horizontal" | "Vertical" | "Vertical270"
---@param readDirection string "RIGHT" | "LEFT" | "DOWN"
function ReaderViewport.create(orientation, readDirection)
	local isVertical = (orientation == "Vertical" or orientation == "Vertical270")
	local is270 = (orientation == "Vertical270")
	local isDown = (readDirection == "DOWN")

	-- Screen basis vectors for image "right" (u) and image "down" (v)
	local uX, uY, vX, vY, angle, vSign
	if not isVertical then
		uX, uY = 1, 0
		vX, vY = 0, 1
		angle = 0
		vSign = 1
	elseif not is270 then
		-- Vertical (+90° CW): image right -> screen +Y, image down -> screen -X
		uX, uY = 0, 1
		vX, vY = -1, 0
		angle = PI_HALF
		vSign = 1
	else
		-- Vertical270 (-90° CW): image right -> screen -Y, image down -> screen +X
		uX, uY = 0, -1
		vX, vY = 1, 0
		angle = -PI_HALF
		vSign = -1
	end

	-- Primary page-turn vector in screen coordinates (from allPages[i] to allPages[i+1])
	local pageVecX = isDown and vX or uX
	local pageVecY = isDown and vY or uY
	local pageAxis = (pageVecX ~= 0) and "x" or "y"
	local pageStepSign = (pageAxis == "x") and pageVecX or pageVecY
	local pageStepSize = (pageAxis == "x") and ReaderViewport.SCREEN_W or ReaderViewport.SCREEN_H

	local crossAxis = (pageAxis == "x") and "y" or "x"
	local crossSize = (crossAxis == "x") and ReaderViewport.SCREEN_W or ReaderViewport.SCREEN_H

	local viewW = isVertical and ReaderViewport.SCREEN_H or ReaderViewport.SCREEN_W
	local viewH = isVertical and ReaderViewport.SCREEN_W or ReaderViewport.SCREEN_H

	local vp = {
		orientation = orientation,
		readDirection = readDirection,
		isVertical = isVertical,
		is270 = is270,
		isDown = isDown,
		angle = angle,
		vSign = vSign,
		uX = uX,
		uY = uY,
		vX = vX,
		vY = vY,
		viewW = viewW,
		viewH = viewH,
		pageAxis = pageAxis,
		pageStepSign = pageStepSign,
		pageStepSize = pageStepSize,
		crossAxis = crossAxis,
		crossSize = crossSize
	}

	---Computes rendered screen bounding box (scrW, scrH) for an image of (imgW, imgH) at zoom
	function vp:screenSize(imgW, imgH, zoom)
		if self.isVertical then
			return imgH * zoom, imgW * zoom
		end
		return imgW * zoom, imgH * zoom
	end

	---Computes autozoom scale and initial (x, y) center for a page at slotOffset (-1, 0, +1)
	---enterDir: +1 when entering from previous index (PrevPage < Page), -1 from next index, 0 neutral
	function vp:computePageLayout(imgW, imgH, autozoom, slotOffset, enterDir)
		slotOffset = slotOffset or 0
		enterDir = enterDir or 0
		local zoom
		if autozoom == "Smart" then
			if self.isDown then
				zoom = (imgW < imgH) and (self.viewW / imgW) or (self.viewH / imgH)
			else
				zoom = (imgW > imgH) and (self.viewH / imgH) or (self.viewW / imgW)
			end
		elseif autozoom == "Width" then
			zoom = self.viewW / imgW
		elseif autozoom == "Height" then
			zoom = self.viewH / imgH
		else
			zoom = self.viewW / imgW
		end

		local minZoom = math.min(self.viewH / imgH, self.viewW / imgW)
		local scrW, scrH = self:screenSize(imgW, imgH, zoom)

		local cx = ReaderViewport.HALF_W + (self.pageAxis == "x" and (slotOffset * self.pageStepSign * ReaderViewport.SCREEN_W) or 0)
		local cy = ReaderViewport.HALF_H + (self.pageAxis == "y" and (slotOffset * self.pageStepSign * ReaderViewport.SCREEN_H) or 0)

		-- Align oversized page along pageAxis based on entry direction
		local pLen = (self.pageAxis == "x") and scrW or scrH
		local pView = self.pageStepSize
		if pLen > pView then
			local alignSign
			if slotOffset == 0 then
				alignSign = (enterDir < 0) and -self.pageStepSign or self.pageStepSign
			else
				alignSign = (slotOffset > 0) and self.pageStepSign or -self.pageStepSign
			end
			if self.pageAxis == "x" then
				cx = cx + alignSign * (pLen - pView) / 2
			else
				cy = cy + alignSign * (pLen - pView) / 2
			end
		end

		-- Align oversized page along crossAxis to top/reading-start edge
		local cLen = (self.crossAxis == "x") and scrW or scrH
		local cView = self.crossSize
		if cLen > cView then
			local crossDir
			if self.isDown then
				-- Cross axis is image horizontal (u); start at right in LEFT mode, left otherwise
				local uAxisSign = (self.crossAxis == "x") and self.uX or self.uY
				crossDir = (self.readDirection == "LEFT") and -uAxisSign or uAxisSign
			else
				-- Cross axis is image vertical (v); always start at top of page
				crossDir = (self.crossAxis == "x") and self.vX or self.vY
			end
			if self.crossAxis == "x" then
				cx = ReaderViewport.HALF_W + crossDir * (cLen - cView) / 2
			else
				cy = ReaderViewport.HALF_H + crossDir * (cLen - cView) / 2
			end
		end

		return {
			Zoom = zoom,
			min_Zoom = minZoom,
			start_Zoom = zoom,
			x = cx,
			y = cy
		}
	end

	---Clamps page center (page.x, page.y) inside screen bounds and computes edge swipe pageMode
	function vp:clampPage(page, effW, effH, hasPrev, hasNext)
		if not page or not page.Zoom then
			return ReaderViewport.PAGE_LEFT + ReaderViewport.PAGE_RIGHT
		end
		local scrW, scrH = self:screenSize(effW, effH, page.Zoom)
		local pMode = ReaderViewport.PAGE_NONE

		-- Clamp crossAxis
		if self.crossAxis == "x" then
			if scrW < ReaderViewport.SCREEN_W then
				page.x = ReaderViewport.HALF_W
			elseif page.x - scrW / 2 > 0 then
				page.x = scrW / 2
			elseif page.x + scrW / 2 < ReaderViewport.SCREEN_W then
				page.x = ReaderViewport.SCREEN_W - scrW / 2
			end
		else
			if scrH < ReaderViewport.SCREEN_H then
				page.y = ReaderViewport.HALF_H
			elseif page.y - scrH / 2 > 0 then
				page.y = scrH / 2
			elseif page.y + scrH / 2 < ReaderViewport.SCREEN_H then
				page.y = ReaderViewport.SCREEN_H - scrH / 2
			end
		end

		-- Clamp pageAxis and set edge flags (PAGE_LEFT = at prev-page edge, PAGE_RIGHT = at next-page edge)
		local pos = page[self.pageAxis]
		local len = (self.pageAxis == "x") and scrW or scrH
		local view = self.pageStepSize
		if len > view + 1 then
			local startEdge = len / 2
			local endEdge = view - len / 2
			if pos >= startEdge then
				page[self.pageAxis] = startEdge
				if self.pageStepSign > 0 then
					pMode = hasPrev and ReaderViewport.PAGE_LEFT or ReaderViewport.PAGE_NONE
				else
					pMode = hasNext and ReaderViewport.PAGE_RIGHT or ReaderViewport.PAGE_NONE
				end
			elseif pos <= endEdge then
				page[self.pageAxis] = endEdge
				if self.pageStepSign > 0 then
					pMode = hasNext and ReaderViewport.PAGE_RIGHT or ReaderViewport.PAGE_NONE
				else
					pMode = hasPrev and ReaderViewport.PAGE_LEFT or ReaderViewport.PAGE_NONE
				end
			end
		else
			page[self.pageAxis] = view / 2
			pMode = ReaderViewport.PAGE_LEFT + ReaderViewport.PAGE_RIGHT
		end

		return pMode
	end

	---Checks whether a touch drag gesture should enter TOUCH_SWIPE instead of TOUCH_MOVE
	function vp:shouldStartSwipe(dx, dy, page, effW, effH, pageMode)
		if not page or not page.Zoom then
			return true
		end
		local scrW, scrH = self:screenSize(effW, effH, page.Zoom)
		local crossLen = (self.crossAxis == "x") and scrW or scrH
		local dPrimary = (self.pageAxis == "x") and dx or dy
		local dCross = (self.crossAxis == "x") and dx or dy
		local aligned = (crossLen < self.crossSize + 1) or (math.abs(dPrimary) > math.abs(dCross) * 1.5)
		if not aligned then
			return false
		end
		-- Pulling in -pageStepSign reveals next page (index + 1); pulling in +pageStepSign reveals prev (index - 1)
		local towardNext = (dPrimary * self.pageStepSign) < 0
		local towardPrev = (dPrimary * self.pageStepSign) > 0
		local atNextEdge = (pageMode == ReaderViewport.PAGE_RIGHT or pageMode == (ReaderViewport.PAGE_LEFT + ReaderViewport.PAGE_RIGHT))
		local atPrevEdge = (pageMode == ReaderViewport.PAGE_LEFT or pageMode == (ReaderViewport.PAGE_LEFT + ReaderViewport.PAGE_RIGHT))
		return (towardNext and atNextEdge) or (towardPrev and atPrevEdge)
	end

	---Returns index step (+1 next index, -1 prev index, 0 none) from currentPageOffset
	function vp:swipeThresholdStep(offsetX, offsetY, threshold)
		threshold = threshold or 90
		local off = (self.pageAxis == "x") and offsetX or offsetY
		local projected = off * self.pageStepSign
		if projected < -threshold then
			return 1
		elseif projected > threshold then
			return -1
		end
		return 0
	end

	---Returns index step (+1, -1, 0) for edge-tap navigation at screen (tx, ty)
	function vp:edgeTapStep(tx, ty)
		local pos = (self.pageAxis == "x") and tx or ty
		local mid = self.pageStepSize / 2
		local dead = (self.pageAxis == "x") and 180 or 120
		local delta = (pos - mid) * self.pageStepSign
		if delta > dead then
			return 1
		elseif delta < -dead then
			return -1
		end
		return 0
	end

	---Computes screen center (x, y) and visibility for slice k (1-based) of a vertically sliced image
	function vp:computeSlicePos(pageX, pageY, imgW, imgH, zoom, sliceIdx, sliceHeight, actualH, offsetX, offsetY)
		local alongV = ((sliceIdx - 1) * sliceHeight + actualH / 2 - imgH / 2) * zoom
		local cx = math.ceil((offsetX + pageX + self.vX * alongV) * 4) / 4
		local cy = math.ceil((offsetY + pageY + self.vY * alongV) * 4) / 4
		local halfAlongV = (actualH / 2) * zoom
		local visible
		if self.vY ~= 0 then
			visible = (cy + halfAlongV >= 0 and cy - halfAlongV <= ReaderViewport.SCREEN_H)
		else
			visible = (cx + halfAlongV >= 0 and cx - halfAlongV <= ReaderViewport.SCREEN_W)
		end
		return cx, cy, visible
	end

	---Returns true when seekbar should be drawn right-to-left (page 1 on right)
	function vp:isSeekbarReversed()
		if self.readDirection == "LEFT" then
			return true
		end
		if self.isDown and self.isVertical and not self.is270 then
			return true
		end
		return false
	end

	---Returns logical page delta (+1 / -1) for right/left page buttons in DPAD mode
	function vp:getDpadPageButtons(ctrlLeft, ctrlRight, ctrlUp, ctrlDown)
		if self.pageAxis == "x" then
			if self.pageStepSign > 0 then
				return ctrlRight, ctrlLeft -- nextIndexBtn, prevIndexBtn
			else
				return ctrlLeft, ctrlRight
			end
		else
			if self.pageStepSign > 0 then
				return ctrlDown, ctrlUp
			else
				return ctrlUp, ctrlDown
			end
		end
	end

	return vp
end

--------------------------------------------------------------------------------
-- Continuous Webtoon / Long-Strip Layout Helpers
--------------------------------------------------------------------------------

ReaderViewport.Webtoon = {}

---Recomputes cumulative strip layout (stripTop, stripH, baseZoom) for all pages.
---Returns (totalHeight, anchorDelta) where anchorDelta should be added to stripPos
---so pages loading above the viewport center never cause visual jumps.
function ReaderViewport.Webtoon.recomputeStrip(allPages, count, viewW, viewH, stripPos, defaultEstH)
	count = count or (allPages and allPages.Count) or 0
	if count < 1 then
		return 0, 0
	end

	-- Compute average loaded page height to refine unloaded page estimates
	local loadedSum, loadedCount = 0, 0
	for i = 1, count do
		local p = allPages[i]
		if p and p.Image and p.Image.Width and p.Image.Width > 0 and p.Image.Height and p.Image.Height > 0 then
			loadedSum = loadedSum + p.Image.Height * (viewW / p.Image.Width)
			loadedCount = loadedCount + 1
		end
	end
	local estH = loadedCount > 0 and (loadedSum / loadedCount) or (defaultEstH or (viewH * 1.4))

	local anchorDelta = 0
	local cursor = 0
	for i = 1, count do
		local p = allPages[i]
		if p then
			local oldTop = p.stripTop
			local oldH = p.stripH
			local newH, baseZoom
			if p.Image and p.Image.Width and p.Image.Width > 0 and p.Image.Height and p.Image.Height > 0 then
				baseZoom = viewW / p.Image.Width
				newH = p.Image.Height * baseZoom
				p.stripMeasured = true
			else
				baseZoom = 1
				newH = (oldH and p.stripMeasured) and oldH or estH
			end
			if oldTop ~= nil and oldH ~= nil and stripPos ~= nil then
				if (oldTop + oldH) <= stripPos then
					anchorDelta = anchorDelta + (newH - oldH)
				end
			end
			p.stripTop = cursor
			p.stripH = newH
			p.stripBaseZoom = baseZoom
			cursor = cursor + newH
		end
	end

	return cursor, anchorDelta
end

---Finds visible page range [firstIdx..lastIdx] and center page index for stripPos (unscaled center coord)
function ReaderViewport.Webtoon.getVisibleRange(allPages, count, stripPos, viewH, stripZoom, margin)
	count = count or (allPages and allPages.Count) or 0
	if count < 1 then
		return 1, 0, 1
	end
	stripZoom = math.max(0.5, stripZoom or 1)
	margin = margin or 64
	local halfSpan = (viewH / 2 + margin) / stripZoom
	local topBound = stripPos - halfSpan
	local botBound = stripPos + halfSpan

	local firstIdx, lastIdx, centerIdx = nil, nil, 1
	for i = 1, count do
		local p = allPages[i]
		if p and p.stripTop ~= nil and p.stripH ~= nil then
			local pTop = p.stripTop
			local pBot = pTop + p.stripH
			if pBot >= topBound and pTop <= botBound then
				if not firstIdx then
					firstIdx = i
				end
				lastIdx = i
			end
			if stripPos >= pTop and stripPos <= pBot then
				centerIdx = i
			end
		end
	end

	if not firstIdx then
		if stripPos <= 0 then
			firstIdx, lastIdx, centerIdx = 1, math.min(count, 2), 1
		else
			firstIdx, lastIdx, centerIdx = math.max(1, count - 1), count, count
		end
	elseif stripPos > (allPages[count].stripTop + allPages[count].stripH) then
		centerIdx = count
	elseif stripPos < 0 then
		centerIdx = 1
	end

	return firstIdx, lastIdx, centerIdx
end

--------------------------------------------------------------------------------
-- Double-Page Spread & Auto-Split Wide Spread Helpers
--------------------------------------------------------------------------------

ReaderViewport.Spread = {}

---Returns true if page dimensions indicate a wide landscape spread
function ReaderViewport.Spread.isWidePage(w, h)
	if not w or not h or h <= 0 then
		return false
	end
	return (w / h) > 1.12
end

local function isLoadedWide(page)
	if not page or not page.Image then
		return false
	end
	local w = page.Image.Width or page.Width
	local h = page.Image.Height or page.Height
	return ReaderViewport.Spread.isWidePage(w, h)
end

---Builds deterministic spread groups from logical page 1..Count respecting coverSolo and wide spreads.
---Returns spread descriptor containing `index`:
---{ leftIdx, rightIdx, primaryIdx, secondaryIdx, prevIndex, nextIndex, isPair, logicalStart, logicalEnd }
function ReaderViewport.Spread.getSpreadForIndex(allPages, count, index, readDirection, coverSolo)
	count = count or (allPages and allPages.Count) or 0
	if count < 1 or index < 1 or index > count then
		return nil
	end

	local isRTL = (readDirection == "LEFT")
	local step = isRTL and -1 or 1
	local startIdx = isRTL and count or 1

	local groups = {}
	local cur = startIdx
	local logicalNum = 1
	while (isRTL and cur >= 1) or (not isRTL and cur <= count) do
		local p1 = allPages[cur]
		local nextCur = cur + step
		local hasNext = (isRTL and nextCur >= 1) or (not isRTL and nextCur <= count)
		local p2 = hasNext and allPages[nextCur] or nil

		local solo = false
		if coverSolo and logicalNum == 1 then
			solo = true
		elseif isLoadedWide(p1) then
			solo = true
		elseif not hasNext or isLoadedWide(p2) then
			solo = true
		elseif (p1 and p1.Image and p1.Image.Parts) or (p2 and p2.Image and p2.Image.Parts) then
			solo = true
		end

		if solo then
			groups[#groups + 1] = {
				primaryIdx = cur,
				secondaryIdx = nil,
				leftIdx = cur,
				rightIdx = nil,
				isPair = false,
				logicalStart = logicalNum,
				logicalEnd = logicalNum
			}
			cur = cur + step
			logicalNum = logicalNum + 1
		else
			-- Smaller array index is always on screen LEFT; larger array index is always on screen RIGHT
			local leftIdx = math.min(cur, nextCur)
			local rightIdx = math.max(cur, nextCur)
			groups[#groups + 1] = {
				primaryIdx = cur,
				secondaryIdx = nextCur,
				leftIdx = leftIdx,
				rightIdx = rightIdx,
				isPair = true,
				logicalStart = logicalNum,
				logicalEnd = logicalNum + 1
			}
			cur = cur + step * 2
			logicalNum = logicalNum + 2
		end
	end

	for g = 1, #groups do
		local grp = groups[g]
		if grp.primaryIdx == index or grp.secondaryIdx == index then
			-- Determine screen-left (index - 1 direction) and screen-right (index + 1 direction) neighbor spreads
			-- Remember: in allPages, index - 1 is screen-left, index + 1 is screen-right!
			local prevInReading = groups[g - 1]
			local nextInReading = groups[g + 1]
			if isRTL then
				-- Screen-left (lower index) = nextInReading; screen-right (higher index) = prevInReading
				grp.stepMinusIdx = nextInReading and nextInReading.primaryIdx or 0
				grp.stepPlusIdx = prevInReading and prevInReading.primaryIdx or (count + 1)
			else
				-- Screen-left (lower index) = prevInReading; screen-right (higher index) = nextInReading
				grp.stepMinusIdx = prevInReading and prevInReading.primaryIdx or 0
				grp.stepPlusIdx = nextInReading and nextInReading.primaryIdx or (count + 1)
			end
			return grp
		end
	end

	return {
		primaryIdx = index,
		secondaryIdx = nil,
		leftIdx = index,
		rightIdx = nil,
		isPair = false,
		logicalStart = isRTL and (count - index + 1) or index,
		logicalEnd = isRTL and (count - index + 1) or index,
		stepMinusIdx = index - 1,
		stepPlusIdx = index + 1
	}
end

---Computes combined layout for a 2-page horizontal spread normalized to equal rendered height
function ReaderViewport.Spread.computePairLayout(leftW, leftH, rightW, rightH, viewW, viewH)
	viewW = viewW or ReaderViewport.SCREEN_W
	viewH = viewH or ReaderViewport.SCREEN_H
	-- Normalize right page height to left page height so both draw at identical visual height
	local rightScaleRel = (rightH > 0) and (leftH / rightH) or 1
	local combinedW = leftW + rightW * rightScaleRel
	local combinedH = leftH
	local fitZoom = math.min(viewW / combinedW, viewH / combinedH)
	return {
		combinedW = combinedW,
		combinedH = combinedH,
		leftZoomFactor = 1,
		rightZoomFactor = rightScaleRel,
		leftNormW = leftW,
		rightNormW = rightW * rightScaleRel,
		min_Zoom = fitZoom,
		start_Zoom = fitZoom,
		Zoom = fitZoom
	}
end

---Computes UV source crop rectangle for Auto-Split Wide Spreads (subHalf = 1 or 2)
function ReaderViewport.Spread.computeSplitHalf(imgW, imgH, subHalf, readDirection)
	local halfW = math.floor(imgW / 2)
	local isRTL = (readDirection == "LEFT")
	local useRightHalf
	if isRTL then
		useRightHalf = (subHalf == 1)
	else
		useRightHalf = (subHalf == 2)
	end
	local srcX = useRightHalf and (imgW - halfW) or 0
	return {
		srcX = srcX,
		srcY = 0,
		srcW = halfW,
		srcH = imgH
	}
end
