---@param name string
---@param foo function
---Checks `foo` function for working
local function test(name, foo)
	_Gcopy = {}
	for k, v in pairs(_G) do
		_Gcopy[k] = v
	end
	local oldprint = print
	print = function(text)
		oldprint("[log] " .. name .. ": " .. text)
	end
	xpcall(
		function()
			foo()
			oldprint("\27[32m[success] " .. name .. "\27[00m")
		end,
		function(msg)
			oldprint("\27[31m[fail] " .. name .. ": " .. (msg:match(":%d+: (.*)") or tostring(msg)) .. "\27[00m")
		end
	)
	for k, _ in pairs(_G) do
		if _Gcopy[k] == nil then
			_G[k] = nil
		else
			_G[k] = _Gcopy[k]
		end
	end
end

test(
	"Language test",
	function()
		local success = true
		System = {
			getLanguage = function()
				return "Russian"
			end
		}
		dofile("../source/assets/libs/language.lua")
		Language.Default = nil
		local tabs = {}
		for name, Lang in pairs(Language) do
			for var, Cat in pairs(Lang) do
				if tabs[var] and type(tabs[var]) ~= type(Cat) then
					print("Conflict types of variable" .. name .. "." .. var .. " with AnotherLanguage." .. var)
					success = false
				end
				if type(Cat) == "table" then
					tabs[var] = tabs[var] or {}
					for k, _ in pairs(Cat) do
						tabs[var][k] = true
					end
				else
					tabs[var] = true
				end
			end
		end
		for name, Lang in pairs(Language) do
			for var, Cat in pairs(tabs) do
				if Lang[var] == nil then
					print(name .. " " .. var .. " not found!")
					success = false
				end
				if type(Lang[var]) == "table" then
					for k, _ in pairs(Cat) do
						if Lang[var][k] == nil then
							print(name .. "." .. var .. "." .. k .. " not found!")
							success = false
						end
					end
				end
			end
		end
		if not success then
			error("Watch log to see conflicts")
		end
	end
)

test(
	"Settings-Language test",
	function()
		local success = true
		DATA_ROOT = "ux0:data/noboruplus/"
		UMA0_ROOT = "uma0:data/noboruplus/"
		System = {
			getLanguage = function()
				return "Russian"
			end,
			doesFileExist = function()
				return false
			end
		}
		dofile("../source/assets/libs/utils.lua")
		dofile("../source/assets/libs/language.lua")
		dofile("../source/assets/libs/settings.lua")
		Language.Default = nil
		local list = Settings.list()
		for name, Lang in pairs(Language) do
			for _, v in pairs(list) do
				if (type(v) == "table") then
					for _, sub_v in pairs(v) do
						if Lang.SETTINGS[sub_v] == nil then
							print("Setting '" .. sub_v .. "' is not translated to " .. name .. "")
							success = false
						end
					end
				elseif Lang.SETTINGS[v] == nil then
					print("Setting '" .. v .. "' is not translated to " .. name .. "")
					success = false
				end
			end
		end
		if not success then
			error("Watch log to see conflicts")
		end
	end
)

function scandir(directory)
	local i, t, popen = 0, {}, io.popen
	local pfile
	pfile = popen('ls -a "' .. directory .. '"')
	for filename in pfile:lines() do
		i = i + 1
		t[i] = filename
	end
	pfile:close()
	return t
end

function lines_from(file)
	local lines = {}
	for line in io.lines(file) do
		lines[#lines + 1] = line
	end
	return table.concat(lines, "\n")
end

test(
	"All-files Language test",
	function()
		local success = true
		DATA_ROOT = "ux0:data/noboruplus/"
		UMA0_ROOT = "uma0:data/noboruplus/"
		System = {
			getLanguage = function()
				return "Russian"
			end,
			doesFileExist = function()
				return false
			end
		}
		dofile("../source/assets/libs/utils.lua")
		dofile("../source/assets/libs/language.lua")
		dofile("../source/assets/libs/settings.lua")
		Language.Default = nil
		local files = scandir("../source/assets/libs/")
		local blacklist = {"language.lua", ".", ".."}
		for i = 1, #blacklist do
			local b = blacklist[i]
			for j = 1, #files do
				if files[j] == b then
					table.remove(files, j)
					break
				end
			end
		end
		for i = 1, #files do
			local file = files[i]
			local content = lines_from("../source/assets/libs/" .. file)
			for k in content:gmatch("(Language%[%s-Settings.Language%s-%][%.A-Za-z_]+)") do
				for lang, _ in pairs(Language) do
					local has = pcall(load("return " .. k:gsub("Settings%.Language", '"' .. lang .. '"') .. "~=nil"))
					if not has then
						print("\27[31m" .. k .. " for " .. lang .. " not found!\27[00m")
						success = false
					end
				end
			end
		end
		if not success then
			error("Watch log to see conflicts")
		end
	end
)

test(
	"Utils checking",
	function()
		local success = true
		System = {}
		dofile("../source/assets/libs/utils.lua")
		print("Checking table.next")
		if table.next("a", {"a", "b", "c"}) ~= "b" then
			error('error table.next("a", {"a", "b", "c"})')
			success = false
		end
		if table.next("c", {"a", "b", "c"}) ~= "a" then
			error('error table.next("c", {"a", "b", "c"})')
			success = false
		end
		if table.next("d", {"a", "b", "c"}) ~= "a" then
			error('error table.next("d", {"a", "b", "c"})')
			success = false
		end
		if table.next("d", {}) ~= nil then
			error('error table.next("d", {})')
			success = false
		end
		if table.next(nil, {"p", "r"}) ~= "p" then
			error('error table.next(nil, {"p", "r"})')
			success = false
		end
		if table.next(nil, {nil}) ~= nil then
			error("error table.next(nil, {nil})")
			success = false
		end
		if not success then
			error("Watch log to see conflicts")
		end
	end
)

test(
	"ReaderViewport transform & dt physics",
	function()
		dofile("../source/assets/libs/reader_viewport.lua")
		local RV = ReaderViewport
		local orientations = {"Horizontal", "Vertical", "Vertical270"}
		local directions = {"RIGHT", "LEFT", "DOWN"}
		for _, ori in ipairs(orientations) do
			for _, dir in ipairs(directions) do
				local vp = RV.create(ori, dir)
				local layout = vp:computePageLayout(800, 1200, "Smart", 0, 1)
				assert(layout.Zoom > 0 and layout.min_Zoom > 0, "Invalid zoom for " .. ori .. "/" .. dir)
				local p = { x = layout.x, y = layout.y, Zoom = layout.Zoom }
				local pm = vp:clampPage(p, 800, 1200, true, true)
				assert(type(pm) == "number", "clampPage failed for " .. ori .. "/" .. dir)
			end
		end

		-- Vertical vs Vertical270 slice progression must run in opposite X directions
		local vp90 = RV.create("Vertical", "DOWN")
		local vp270 = RV.create("Vertical270", "DOWN")
		local x90_1 = vp90:computeSlicePos(480, 272, 800, 8000, 0.5, 1, 4000, 4000, 0, 0)
		local x90_2 = vp90:computeSlicePos(480, 272, 800, 8000, 0.5, 2, 4000, 4000, 0, 0)
		assert(x90_2 < x90_1, "Vertical (+90) slices must advance toward -X")
		local x270_1 = vp270:computeSlicePos(480, 272, 800, 8000, 0.5, 1, 4000, 4000, 0, 0)
		local x270_2 = vp270:computeSlicePos(480, 272, 800, 8000, 0.5, 2, 4000, 4000, 0, 0)
		assert(x270_2 > x270_1, "Vertical270 (-90) slices must advance toward +X")

		-- dt-normalized decay over 1.0s must match at 30 FPS and 60 FPS
		local v60 = 100
		for _ = 1, 60 do
			v60 = RV.decay(v60, 0.9, 1 / 60)
		end
		local v30 = 100
		for _ = 1, 30 do
			v30 = RV.decay(v30, 0.9, 1 / 30)
		end
		assert(math.abs(v60 - v30) < 1e-6, "dt decay mismatch between 30fps and 60fps")
	end
)

test(
	"ReaderViewport Webtoon continuous strip & anchor compensation",
	function()
		dofile("../source/assets/libs/reader_viewport.lua")
		local RV = ReaderViewport
		local pages = {
			Count = 3,
			[1] = {},
			[2] = { Image = { Width = 800, Height = 1600 } },
			[3] = {}
		}
		local total1 = RV.Webtoon.recomputeStrip(pages, 3, 960, 544, nil)
		assert(total1 > 0 and pages[2].stripTop > 0, "Initial strip layout failed")
		local stripPos = pages[2].stripTop + 200
		-- Page 1 loads taller than the estimate -> anchorDelta compensates stripPos
		local oldH1 = pages[1].stripH
		pages[1].Image = { Width = 800, Height = 2400 }
		local _, anchorDelta = RV.Webtoon.recomputeStrip(pages, 3, 960, 544, stripPos)
		local expectedDelta = (2400 * (960 / 800)) - oldH1
		assert(math.abs(anchorDelta - expectedDelta) < 1e-4, "Webtoon anchorDelta did not compensate height change")
		local f, l, c = RV.Webtoon.getVisibleRange(pages, 3, stripPos + anchorDelta, 544, 1.0, 64)
		assert(f <= c and c <= l and c == 2, "Visible range / center page mismatch")
	end
)

test(
	"ReaderViewport Double-Page Spread & Auto-Split",
	function()
		dofile("../source/assets/libs/reader_viewport.lua")
		local RV = ReaderViewport
		-- LTR with coverSolo = true: page 1 solo, (2,3) paired, page 4 wide solo, page 5 solo
		local pages = {
			Count = 5,
			[1] = { Image = { Width = 800, Height = 1200 } },
			[2] = { Image = { Width = 800, Height = 1200 } },
			[3] = { Image = { Width = 800, Height = 1200 } },
			[4] = { Image = { Width = 1800, Height = 1200 } },
			[5] = { Image = { Width = 800, Height = 1200 } }
		}
		local sp1 = RV.Spread.getSpreadForIndex(pages, 5, 1, "RIGHT", true)
		assert(not sp1.isPair and sp1.stepPlusIdx == 2, "Cover page should be solo")
		local sp2 = RV.Spread.getSpreadForIndex(pages, 5, 2, "RIGHT", true)
		assert(sp2.isPair and sp2.leftIdx == 2 and sp2.rightIdx == 3 and sp2.stepPlusIdx == 4, "Pages 2-3 should pair LTR")
		local sp4 = RV.Spread.getSpreadForIndex(pages, 5, 4, "RIGHT", true)
		assert(not sp4.isPair and sp4.stepPlusIdx == 5, "Wide spread page 4 should be solo")

		-- Auto-split UV crop: RTL puts right half first, LTR puts left half first
		local rtl1 = RV.Spread.computeSplitHalf(1600, 1100, 1, "LEFT")
		local rtl2 = RV.Spread.computeSplitHalf(1600, 1100, 2, "LEFT")
		assert(rtl1.srcX == 800 and rtl1.srcW == 800 and rtl2.srcX == 0, "RTL auto-split crop wrong")
		local ltr1 = RV.Spread.computeSplitHalf(1600, 1100, 1, "RIGHT")
		assert(ltr1.srcX == 0 and ltr1.srcW == 800, "LTR auto-split crop wrong")
	end
)

test(
	"ChapterSaver split facade (ChapterDownloader + MangaImporter)",
	function()
		DATA_ROOT = "ux0:data/noboruplus/"
		UMA0_ROOT = "uma0:data/noboruplus/"
		DATA_SUBDIR = "data/noboruplus"
		RemoveDirectory = function() end
		CopyFile = function() return true end
		Storage = {
			getChapterKey = function(ch) return "K_" .. tostring(ch.Link) end,
			saveTableAtomic = function() end,
			loadTableSafe = function(_, def) return def, false end
		}
		System = {
			writeFile = function() end,
			closeFile = function() end,
			deleteFile = function() end,
			openFile = function() return nil end,
			readFile = function() return "" end,
			sizeFile = function() return 0 end,
			doesFileExist = function() return false end,
			doesDirExist = function() return false end,
			createDirectory = function() end,
			listDirectory = function() return {} end,
			getFreeSpace = function() return 1024 * 1024 * 1024 end,
			statFile = function() return nil end,
			listZip = function() return {} end,
			extractFromZip = function() end,
			getPictureResolution = function() return 800, 1200 end,
			getTime = function() return 12, 0, 0 end,
			getDate = function() return 1, 19, 12, 2026 end
		}
		dofile("../source/assets/libs/utils.lua")
		dofile("../source/assets/libs/chdownloader.lua")
		dofile("../source/assets/libs/importer.lua")
		dofile("../source/assets/libs/chsaver.lua")
		assert(ChapterSaver.downloadChapter == ChapterDownloader.downloadChapter, "Facade missing downloadChapter")
		assert(ChapterSaver.importManga == MangaImporter.importManga, "Facade missing importManga")
		assert(ChapterDownloader.FileTypes.isJunkName("__MACOSX/foo.jpg"), "Should filter __MACOSX")
		assert(ChapterDownloader.FileTypes.isJunkName(".DS_Store"), "Should filter dotfiles")
		assert(ChapterDownloader.FileTypes.isArchiveName("Vol 1.CBZ"), "Case-insensitive CBZ check failed")
		assert(ChapterDownloader.FileTypes.isImageName("001.JPG"), "Case-insensitive JPG check failed")
		assert(ChapterDownloader.FileTypes.isWebpName("page.webp"), "WebP detection failed")
	end
)

test(
	"ParserManager incremental manifest sync & local preservation",
	function()
		DATA_ROOT = "ux0:data/noboruplus/"
		System = {
			doesFileExist = function() return false end,
			deleteFile = function() end,
			rename = function() end
		}
		dofile("../source/assets/libs/json.lua")
		dofile("../source/assets/libs/parserhandler.lua")

		local manifestJson = '{"schemaVersion":1,"parsers":[{"name":"mangadex.lua","version":2,"sha":"abc123","download_url":"https://example.com/mangadex.lua"},{"name":"_template.lua","download_url":"https://example.com/_template.lua"},{"name":"local_mine.lua","download_url":"https://example.com/local_mine.lua"}]}'
		local entries, err = ParserManager._parseManifestEntries(manifestJson)
		assert(not err and #entries == 1 and entries[1].name == "mangadex.lua" and entries[1].sha == "abc123", "Manifest filtering failed")

		-- Incremental SHA diffing
		assert(not ParserManager._needsUpdate(entries[1], { sha = "abc123", version = 2 }, true), "Matching SHA should skip download")
		assert(ParserManager._needsUpdate(entries[1], { sha = "oldsha", version = 1 }, true), "Changed SHA should trigger download")
		assert(ParserManager._needsUpdate(entries[1], { sha = "abc123", version = 2 }, false), "Missing file should trigger download")
	end
)

test(
	"ConfirmModal lifecycle & callbacks",
	function()
		local elapsed = 0
		Timer = {
			new = function() return {} end,
			reset = function() elapsed = 0 end,
			getTime = function() return elapsed end
		}
		Font = {
			getTextWidth = function(_, s) return #tostring(s) * 8 end,
			print = function() end
		}
		SCE_CTRL_LEFT, SCE_CTRL_RIGHT, SCE_CTRL_CROSS, SCE_CTRL_CIRCLE = 1, 2, 4, 8
		Controls = {
			check = function(pad, btn) return math.floor((pad or 0) / btn) % 2 == 1 end
		}
		Settings = { Language = "English" }
		Language = { English = { CONFIRM = { CONFIRM = "Confirm", CANCEL = "Cancel" } } }
		dofile("../source/assets/libs/utils.lua")
		dofile("../source/assets/libs/confirm.lua")

		local confirmed, cancelled = false, false
		ConfirmModal.show("Title", "Body text", function() confirmed = true end, function() cancelled = true end)
		assert(ConfirmModal.isActive(), "Modal should be active after show()")
		-- Guard rejects immediate press at t=0
		ConfirmModal.input(0, SCE_CTRL_CROSS, {}, {})
		assert(ConfirmModal.isActive() and not confirmed, "Open guard should block immediate press")
		-- After 200ms, Cross confirms
		elapsed = 200
		ConfirmModal.input(0, SCE_CTRL_CROSS, {}, {})
		assert(not ConfirmModal.isActive() and confirmed and not cancelled, "Cross should confirm modal")

		confirmed, cancelled = false, false
		ConfirmModal.show("Title", "Body", function() confirmed = true end, function() cancelled = true end)
		elapsed = 200
		ConfirmModal.input(0, SCE_CTRL_CIRCLE, {}, {})
		assert(not ConfirmModal.isActive() and cancelled and not confirmed, "Circle should cancel modal")
	end
)
