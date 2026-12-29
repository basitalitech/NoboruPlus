---Reusable themed Confirmation Modal for destructive & heavy actions
ConfirmModal = {}

local is_active = false
local fade = 0
local titleText = ""
local bodyLines = {}
local confirmLabel = "Confirm"
local cancelLabel = "Cancel"
local isDestructive = true
local selectedBtn = 2 -- 1 = Cancel, 2 = Confirm
local onConfirmCb = nil
local onCancelCb = nil

local animationTimer = Timer.new()
local openGuardTimer = Timer.new()
local easingFunction = EaseInOutCubic

local CARD_W = 560
local CARD_X = (960 - CARD_W) / 2
local PAD_X = 28
local PAD_Y = 22
local BTN_H = 44
local BTN_GAP = 18
local BTN_W = (CARD_W - PAD_X * 2 - BTN_GAP) / 2

local function wrapText(str, font, maxWidth)
	local lines = {}
	if not str or str == "" then
		return lines
	end
	for rawLine in (tostring(str) .. "\n"):gmatch("(.-)\n") do
		if rawLine == "" then
			lines[#lines + 1] = ""
		else
			local current = ""
			for word in rawLine:gmatch("%S+") do
				local candidate = current == "" and word or (current .. " " .. word)
				if Font.getTextWidth(font, candidate) <= maxWidth then
					current = candidate
				else
					if current ~= "" then
						lines[#lines + 1] = current
					end
					current = word
				end
			end
			if current ~= "" then
				lines[#lines + 1] = current
			end
		end
	end
	return lines
end

local function computeCardLayout()
	local lineH = 24
	local titleH = 34
	local bodyH = math.max(lineH, #bodyLines * lineH)
	local cardH = math.min(420, math.max(186, PAD_Y + titleH + 14 + bodyH + 26 + BTN_H + PAD_Y))
	local cardY = (544 - cardH) / 2
	local btnY = cardY + cardH - PAD_Y - BTN_H
	local cancelX = CARD_X + PAD_X
	local confirmX = cancelX + BTN_W + BTN_GAP
	return cardY, cardH, btnY, cancelX, confirmX, lineH
end

local function closeModal(accepted)
	if not is_active then
		return
	end
	local cb = accepted and onConfirmCb or onCancelCb
	is_active = false
	onConfirmCb = nil
	onCancelCb = nil
	Timer.reset(animationTimer)
	if type(cb) == "function" then
		local ok, err = pcall(cb)
		if not ok and Console and Console.error then
			Console.error("ConfirmModal callback error: " .. tostring(err))
		end
	end
end

---@param title string
---@param message string
---@param onConfirm function
---@param onCancel function|nil
---@param opts table|nil { confirmLabel, cancelLabel, destructive }
function ConfirmModal.show(title, message, onConfirm, onCancel, opts)
	opts = opts or {}
	local langConfirm = Language and Language[Settings.Language] and Language[Settings.Language].CONFIRM or {}
	titleText = tostring(title or langConfirm.CONFIRM or "Confirm")
	bodyLines = wrapText(message or "", FONT16, CARD_W - PAD_X * 2)
	confirmLabel = tostring(opts.confirmLabel or langConfirm.CONFIRM or "Confirm")
	cancelLabel = tostring(opts.cancelLabel or langConfirm.CANCEL or "Cancel")
	isDestructive = opts.destructive ~= false
	selectedBtn = 2
	onConfirmCb = onConfirm
	onCancelCb = onCancel
	is_active = true
	Timer.reset(animationTimer)
	Timer.reset(openGuardTimer)
end

function ConfirmModal.close()
	closeModal(false)
end

function ConfirmModal.isActive()
	return is_active
end

function ConfirmModal.input(oldPad, pad, oldTouch, touch)
	if not is_active then
		return
	end
	if Timer.getTime(openGuardTimer) < 160 then
		return
	end
	if Controls.check(pad, SCE_CTRL_LEFT) and not Controls.check(oldPad, SCE_CTRL_LEFT) then
		selectedBtn = 1
	elseif Controls.check(pad, SCE_CTRL_RIGHT) and not Controls.check(oldPad, SCE_CTRL_RIGHT) then
		selectedBtn = 2
	elseif Controls.check(pad, SCE_CTRL_CIRCLE) and not Controls.check(oldPad, SCE_CTRL_CIRCLE) then
		closeModal(false)
		return
	elseif Controls.check(pad, SCE_CTRL_CROSS) and not Controls.check(oldPad, SCE_CTRL_CROSS) then
		closeModal(selectedBtn == 2)
		return
	end

	if touch and oldTouch and not touch.x and oldTouch.x and oldTouch.y then
		local cardY, cardH, btnY, cancelX, confirmX = computeCardLayout()
		local tx, ty = oldTouch.x, oldTouch.y
		if ty >= btnY and ty <= btnY + BTN_H then
			if tx >= cancelX and tx <= cancelX + BTN_W then
				closeModal(false)
				return
			elseif tx >= confirmX and tx <= confirmX + BTN_W then
				closeModal(true)
				return
			end
		elseif tx < CARD_X or tx > CARD_X + CARD_W or ty < cardY or ty > cardY + cardH then
			closeModal(false)
			return
		end
	end
end

function ConfirmModal.update()
	local elapsed = Timer.getTime(animationTimer)
	if is_active then
		fade = easingFunction(math.min(elapsed / 220, 1))
	else
		fade = 1 - easingFunction(math.min(elapsed / 180, 1))
		if fade < 0.01 then
			fade = 0
		end
	end
end

function ConfirmModal.draw()
	if fade <= 0 then
		return
	end
	local alpha = math.floor(255 * fade)
	local cardY, cardH, btnY, cancelX, confirmX, lineH = computeCardLayout()
	local slideOffset = (1 - fade) * 28
	local y0 = cardY + slideOffset
	local by = btnY + slideOffset

	-- Dimmed backdrop
	Graphics.fillRect(0, 960, 0, 544, Color.new(0, 0, 0, math.floor(165 * fade)))

	-- Modal card
	local bgColor = CloneColorWithNewAlpha(COLOR_BACK, alpha)
	local borderColor = CloneColorWithNewAlpha(isDestructive and COLOR_CRIMSON or COLOR_ROYAL_BLUE, alpha)
	local textColor = CloneColorWithNewAlpha(COLOR_FONT, alpha)
	local subColor = CloneColorWithNewAlpha(COLOR_SUBFONT, alpha)
	local selColor = CloneColorWithNewAlpha(COLOR_SELECTED, alpha)
	local whiteColor = Color.new(255, 255, 255, alpha)

	Graphics.fillRect(CARD_X, CARD_X + CARD_W, y0, y0 + cardH, bgColor)
	Graphics.fillRect(CARD_X, CARD_X + CARD_W, y0, y0 + 4, borderColor)
	Graphics.fillEmptyRect(CARD_X, CARD_X + CARD_W, y0, y0 + cardH, borderColor)

	-- Title & wrapped body
	Font.print(FONT26, CARD_X + PAD_X, y0 + PAD_Y, titleText, textColor)
	local textY = y0 + PAD_Y + 42
	for i = 1, #bodyLines do
		if textY + lineH > by - 12 then
			break
		end
		Font.print(FONT16, CARD_X + PAD_X, textY, bodyLines[i], subColor)
		textY = textY + lineH
	end

	-- Cancel button
	local cancelBg = selectedBtn == 1 and selColor or CloneColorWithNewAlpha(COLOR_PANEL, alpha)
	Graphics.fillRect(cancelX, cancelX + BTN_W, by, by + BTN_H, cancelBg)
	if selectedBtn == 1 then
		Graphics.fillEmptyRect(cancelX, cancelX + BTN_W, by, by + BTN_H, textColor)
	else
		Graphics.fillEmptyRect(cancelX, cancelX + BTN_W, by, by + BTN_H, subColor)
	end
	local cancelStr = "[O] " .. cancelLabel
	Font.print(FONT20, cancelX + (BTN_W - Font.getTextWidth(FONT20, cancelStr)) / 2, by + 10, cancelStr, textColor)

	-- Confirm button
	local confirmBase = isDestructive and COLOR_CRIMSON or COLOR_ROYAL_BLUE
	local confirmBg = selectedBtn == 2 and CloneColorWithNewAlpha(confirmBase, alpha) or CloneColorWithNewAlpha(COLOR_PANEL, alpha)
	Graphics.fillRect(confirmX, confirmX + BTN_W, by, by + BTN_H, confirmBg)
	if selectedBtn == 2 then
		Graphics.fillEmptyRect(confirmX, confirmX + BTN_W, by, by + BTN_H, whiteColor)
	else
		Graphics.fillEmptyRect(confirmX, confirmX + BTN_W, by, by + BTN_H, borderColor)
	end
	local confirmStr = "[X] " .. confirmLabel
	Font.print(FONT20, confirmX + (BTN_W - Font.getTextWidth(FONT20, confirmStr)) / 2, by + 10, confirmStr, selectedBtn == 2 and whiteColor or textColor)
end
