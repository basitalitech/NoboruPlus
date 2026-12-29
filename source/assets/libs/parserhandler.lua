--[[
ParserManager is a pack of functions needed to work with
async functions related to parsers, it will help you to
get all available info from parsers, from manga List to
List of links to images of their chapter pages
]]
ParserManager = {}

local order = {}

local currentTask = nil
local trash = {}
local uniques = {}

local doesFileExist = System.doesFileExist
local deleteFile = System.deleteFile
local renameFile = System.rename

---Updates ParserManager functions
function ParserManager.update()
	if #order == 0 and not currentTask then
		return
	end
	if not currentTask then
		currentTask = table.remove(order, 1)
		if currentTask.Type == "Skip" then
			currentTask = nil
		else
			currentTask.Update = coroutine.create(currentTask.F)
		end
	else
		if coroutine.status(currentTask.Update) == "dead" then
			if currentTask.Type ~= "UpdateParsers" and currentTask.Type ~= "UpdateCounters" then
				currentTask.Table.Done = true
			end
			uniques[currentTask.Table] = nil
			currentTask = nil
		else
			local _, isSafeToleave = coroutine.resume(currentTask.Update)
			if currentTask.Stop then
				Network.stopCurrentDownload()
				uniques[currentTask.Table] = nil
				currentTask = nil
			end
			if not _ then
				Console.error(isSafeToleave)
			end
		end
	end
end

---@param mode string | "Popular" | "Latest" | "Search"
---@param parser Parser
---@param i number
---@param Table table
---@param data string | nil
---@param tag_data string | table | nil
---Puts all manga on `i` page in `mode` to `Table`
---
---`data` is search string works only if `mode` == "Search"
---`tag_data` is search string works only if `mode` == "Search"
function ParserManager.getMangaListAsync(mode, parser, i, Table, data, tag_data)
	if not parser or uniques[Table] then
		return
	end
	Console.write("Task created")
	if mode == "Search" then
		data = data:gsub("%%", "%%%%25"):gsub("!", "%%%%21"):gsub("#", "%%%%23"):gsub("%$", "%%%%24"):gsub("&", "%%%%26"):gsub("'", "%%%%27"):gsub("%(", "%%%%28"):gsub("%)", "%%%%29"):gsub("%*", "%%%%2A"):gsub("%+", "%%%%2B"):gsub(",", "%%%%2C"):gsub("%.", "%%%%2E"):gsub("/", "%%%%2F"):gsub(" ", "%+")
	end
	local T = {
		Type = "MangaList",
		F = function()
			if mode == "Popular" then
				if parser.getPopularManga then
					parser:getPopularManga(i, Table)
				else
					Console.write(parser.Name .. " doesn't support getPopularManga function", COLOR_GRAY)
				end
			elseif mode == "Latest" then
				if parser.getLatestManga then
					parser:getLatestManga(i, Table)
				else
					Console.write(parser.Name .. " doesn't support getLatestManga function", COLOR_GRAY)
				end
			elseif mode == "Alphabet" then
				if parser.getAZManga then
					parser:getAZManga(i, Table)
				else
					Console.write(parser.Name .. " doesn't support getAZManga function", COLOR_GRAY)
				end
			elseif mode == "ByLetter" then
				if parser.getLetterManga then
					parser:getLetterManga(i, Table, CatalogModes.getLetter())
				else
					Console.write(parser.Name .. " doesn't support getLetterManga function", COLOR_GRAY)
				end
			elseif mode == "ByTag" then
				if parser.getTagManga then
					parser:getTagManga(i, Table, CatalogModes.getTag())
				else
					Console.write(parser.Name .. " doesn't support getTagManga function", COLOR_GRAY)
				end
			elseif mode == "Search" then
				if parser.searchManga then
					parser:searchManga(data, i, Table, tag_data)
				else
					Console.write(parser.Name .. " doesn't support searchManga function", COLOR_GRAY)
				end
			end
		end,
		Table = Table
	}
	order[#order + 1] = T
	uniques[Table] = T
end

---@param manga table
---@param Table table
---@param Insert boolean
---Puts all chapters info from `manga` to `Table`, `insert` is priority (`true` for high or `false` for low)
---
---Chapter info table is a list of `{Name: string, Link: string, Manga: table}` values
function ParserManager.getChaptersAsync(manga, Table, Insert)
	local parser = GetParserByID(manga.ParserID)
	if not parser or uniques[Table] then
		return
	end
	local T = {
		Type = "Chapters",
		F = function()
			parser:getChapters(manga, Table)
		end,
		Table = Table
	}
	if Insert then
		table.insert(order, 1, T)
	else
		order[#order + 1] = T
	end
	uniques[Table] = T
end

---@param chapter table
---@param Table table
---@param insert boolean
---Puts all helpful for parser links to `Table`
function ParserManager.prepareChapter(chapter, Table, insert)
	local parser = GetParserByID(chapter.Manga.ParserID)
	if not parser or uniques[Table] then
		return
	end
	local T = {
		Type = "PrepareChapter",
		F = function()
			parser:prepareChapter(chapter, Table)
		end,
		Table = Table
	}
	if insert then
		table.insert(order, 1, T)
	else
		order[#order + 1] = T
	end
	uniques[Table] = T
end

---@param parserID string
---@param Link string
---@param Table table
---@param insert boolean
---Parses `Link` from prepareChapter function to image link of the page
function ParserManager.loadPageImage(parserID, Link, Table, insert)
	local parser = GetParserByID(parserID)
	if not parser or uniques[Table] then
		return
	end
	local T = {
		Type = "getPageImage",
		F = function()
			parser:loadChapterPage(Link, Table)
			coroutine.yield(true)
			local foo = insert and Threads.insertTask or Threads.addTask
			foo(
				Table,
				{
					Type = "ImageDownload",
					Link = Table.Link,
					Table = Table,
					Index = "Image",
					Animated = Settings.AnimatedGif
				}
			)
		end,
		Table = Table
	}
	if insert then
		table.insert(order, 1, T)
	else
		order[#order + 1] = T
	end
	uniques[Table] = T
end

---@param parserID string
---@param Link string
---@param Table table
---Parses `Link` from prepareChapter function to image link of the page
function ParserManager.getPageImage(parserID, Link, Table)
	local parser = GetParserByID(parserID)
	if not parser or uniques[Table] then
		return
	end
	local T = {
		Type = "getPageImage",
		F = function()
			parser:loadChapterPage(Link, Table)
		end,
		Table = Table
	}
	table.insert(order, 1, T)
	uniques[Table] = T
end

function ParserManager.updateCounters()
	if uniques["UpdateCounters"] then
		return
	end
	local T = {
		Type = "UpdateCounters",
		F = function()
			local list = Database.getMangaList()
			local is_wifi_enabled = Threads.netActionUnSafe(Network.isWifiEnabled)
			if is_wifi_enabled then
				for j = 1, #list do
					local v = list[j]
					local oldName = v.Name
					Cache.addManga(v)
					local parser = GetParserByID(v.ParserID)
					if parser then
						local chapters = {}
						parser:getChapters(v, chapters)
						if #chapters > 0 then
							Cache.saveChapters(v, chapters)
							Cache.loadBookmarks(v)
							v.Counter = #chapters
							local Latest = Cache.getLatestBookmark(v)
							for i = 1, #chapters do
								local key = chapters[i].Link:gsub("%p", "")
								if key == Latest then
									if Cache.getBookmark(chapters[i]) == true then
										v.Counter = #chapters - i
									else
										v.Counter = #chapters - i + 1
									end
									break
								end
							end
						else
							v.Counter = 0
						end
					elseif v.ParserID == "IMPORTED" then
						local chapters = Cache.loadChapters(v, true)
						if #chapters > 0 then
							Cache.loadBookmarks(v)
							v.Counter = #chapters
							local Latest = Cache.getLatestBookmark(v)
							for i = 1, #chapters do
								local key = chapters[i].Link:gsub("%p", "")
								if key == Latest then
									if Cache.getBookmark(chapters[i]) == true then
										v.Counter = #chapters - i
									else
										v.Counter = #chapters - i + 1
									end
									break
								end
							end
						else
							v.Counter = 0
						end
					end
					if oldName ~= v.Name then
						v.PrintName = nil
					end
				end
				Database.save()
			else
				for j = 1, #list do
					local v = list[j]
					local chapters = Cache.loadChapters(v, true)
					if #chapters > 0 then
						Cache.loadBookmarks(v)
						v.Counter = #chapters
						local Latest = Cache.getLatestBookmark(v)
						for i = 1, #chapters do
							local key = chapters[i].Link:gsub("%p", "")
							if key == Latest then
								if Cache.getBookmark(chapters[i]) == true then
									v.Counter = #chapters - i
								else
									v.Counter = #chapters - i + 1
								end
								break
							end
						end
					else
						v.Counter = 0
					end
				end
			end
			Notifications.push(Language[Settings.Language].NOTIFICATIONS.REFRESH_COMPLETED)
		end,
		Table = "UpdateCounters"
	}
	table.insert(order, 1, T)
	uniques["UpdateCounters"] = T
end

---@param Table table
---@return boolean
---Checks if task for `Table` is running or in order
function ParserManager.check(Table)
	return uniques[Table] ~= nil
end

---@param Table table
---Removes task for `Table` from is running or order list
function ParserManager.remove(Table)
	if uniques[Table] then
		if uniques[Table] == currentTask then
			currentTask.Table = trash
			currentTask.Stop = true
			Network.stopCurrentDownload()
		else
			uniques[Table].Type = "Skip"
		end
		uniques[Table] = nil
	end
end

---Safely resolves a parser page link inside a coroutine and downloads it to `destPath`
function ParserManager.resolvePageAndDownload(parserID, link, destPath, onComplete)
	local parser = GetParserByID(parserID)
	if not parser then
		return
	end
	local key = {}
	local T = {
		Type = "ResolveAndDownload",
		F = function()
			local pageTbl = {}
			local ok, err = pcall(parser.loadChapterPage, parser, link, pageTbl)
			if not ok then
				Console.error("resolvePageAndDownload error: " .. tostring(err))
				return
			end
			coroutine.yield(true)
			if pageTbl.Link then
				Threads.insertTask(
					pageTbl,
					{
						Type = "FileDownload",
						Link = pageTbl.Link,
						Path = destPath,
						OnComplete = onComplete
					}
				)
			end
		end,
		Table = key
	}
	table.insert(order, 1, T)
	uniques[key] = T
end

DEFAULT_PARSER_REPO_URL = "https://api.github.com/repos/basitalitech/NoboruPlus-parsers/contents/parsers"

local PARSERS_MANIFEST_PATH = DATA_ROOT .. "parsers_manifest.ini"

---Parses a manifest.json or GitHub Contents API response into normalized parser entries.
---Filters out non-.lua files, template files (_*.lua), and user-reserved local_*.lua files.
---@param raw string
---@return table entries, string|nil err
function ParserManager._parseManifestEntries(raw)
	local parsed, jsonErr = JSON.decode(raw or "")
	if type(parsed) ~= "table" then
		return {}, tostring(jsonErr or "Invalid JSON")
	end
	local list = type(parsed.parsers) == "table" and parsed.parsers or parsed
	local entries = {}
	for i = 1, #list do
		local item = list[i]
		if type(item) == "table" and type(item.name) == "string" then
			local lowerName = item.name:lower()
			if lowerName:find("%.lua$") and not lowerName:find("^_") and not lowerName:find("^local_") and not item.name:find("[/\\]") then
				local dlUrl = item.download_url or item.url
				if type(dlUrl) == "string" and dlUrl:find("^https?://") then
					entries[#entries + 1] = {
						name = item.name,
						url = dlUrl,
						sha = type(item.sha) == "string" and item.sha or nil,
						version = item.version
					}
				end
			end
		end
	end
	return entries, nil
end

---Determines whether a remote parser entry needs downloading based on local manifest state
function ParserManager._needsUpdate(entry, managedEntry, fileExists)
	if not fileExists then
		return true
	end
	if type(managedEntry) ~= "table" then
		return true
	end
	if entry.sha and managedEntry.sha then
		return entry.sha ~= managedEntry.sha
	end
	if entry.version ~= nil and managedEntry.version ~= nil then
		return tostring(entry.version) ~= tostring(managedEntry.version)
	end
	return true
end

---@param Table table
---@param Insert boolean
---Non-destructively syncs parsers from Settings.ParserRepoURL with incremental SHA/version diffing
---and guaranteed preservation of local user parsers
function ParserManager.updateParserList(Table, Insert)
	if uniques["UpdateParsers"] then
		return
	end
	local T = {
		Type = "UpdateParsers",
		F = function()
			if not Threads.netActionUnSafe(Network.isWifiEnabled) then
				Notifications.push(Language[Settings.Language].SETTINGS.NoConnection)
				return
			end
			local repoUrl = (Settings.ParserRepoURL and Settings.ParserRepoURL ~= "") and Settings.ParserRepoURL or DEFAULT_PARSER_REPO_URL
			local file = {}
			Threads.insertTask(
				file,
				{
					Type = "StringRequest",
					Link = repoUrl,
					Header1 = "Accept: application/vnd.github+json",
					Table = file,
					Index = "string"
				}
			)
			while Threads.check(file) do
				coroutine.yield(false)
			end
			local raw = file.string
			if not raw or raw == "" then
				Notifications.push("Parser update failed: no response (existing parsers kept)", 2500)
				return
			end
			local entries, parseErr = ParserManager._parseManifestEntries(raw)
			if parseErr then
				Console.error("Parser repo JSON error: " .. tostring(parseErr))
			end
			if #entries == 0 then
				Notifications.push("No valid parsers found at repo URL (existing parsers kept)", 2500)
				return
			end

			local manifestState = Storage.loadTableSafe(
				PARSERS_MANIFEST_PATH,
				{ managed = {} },
				function(r)
					if r:find("^%s*return%s") then
						return r
					end
					return "return " .. r
				end
			)
			if type(manifestState) ~= "table" or type(manifestState.managed) ~= "table" then
				manifestState = { managed = {} }
			end

			local updatedCount = 0
			local upToDateCount = 0
			local failedCount = 0

			for i = 1, #entries do
				local entry = entries[i]
				local finalAbs = DATA_ROOT .. "parsers/" .. entry.name
				local exists = doesFileExist(finalAbs)
				if not ParserManager._needsUpdate(entry, manifestState.managed[entry.name], exists) then
					upToDateCount = upToDateCount + 1
				else
					local tmpRel = "parsers/" .. entry.name .. ".tmp"
					local tmpAbs = DATA_ROOT .. tmpRel
					Threads.addTask(
						entry.url,
						{
							Type = "FileDownload",
							Link = entry.url,
							Path = tmpRel
						}
					)
					while Threads.check(entry.url) do
						coroutine.yield(false)
					end
					if doesFileExist(tmpAbs) then
						local suc, err = pcall(dofile, tmpAbs)
						if suc then
							if doesFileExist(finalAbs) then
								deleteFile(finalAbs)
							end
							renameFile(tmpAbs, finalAbs)
							manifestState.managed[entry.name] = {
								sha = entry.sha,
								version = entry.version
							}
							updatedCount = updatedCount + 1
						else
							deleteFile(tmpAbs)
							failedCount = failedCount + 1
							Console.error("Skipped broken parser " .. entry.name .. ": " .. tostring(err))
						end
					else
						failedCount = failedCount + 1
					end
				end
			end

			Storage.saveTableAtomic(PARSERS_MANIFEST_PATH, manifestState, "return ", true)
			Notifications.push(string.format("Parsers: %d updated, %d up-to-date, %d failed", updatedCount, upToDateCount, failedCount), 2500)
		end,
		Table = "UpdateParsers"
	}
	if Insert then
		table.insert(order, 1, T)
	else
		order[#order + 1] = T
	end
	uniques["UpdateParsers"] = T
end

---Clears ParserManager tasks
function ParserManager.clear()
	order = {}
	uniques = {}
	if currentTask then
		currentTask.Stop = true
		Network.stopCurrentDownload()
	end
end
