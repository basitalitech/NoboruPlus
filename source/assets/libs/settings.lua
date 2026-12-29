Settings = {
	Language = "Default",
	Theme = "Dark",
	Version = "1.0.0",
	NSFW = false,
	Orientation = "Horizontal",
	ZoomReader = "Smart",
	DoubleTapReader = true,
	PressEdgesToChangePage = false,
	KeyType = "EU",
	ReaderDirection = "RIGHT",
	HideInOffline = true,
	SkipFontLoad = false,
	ParserLanguage = "DIF",
	LibrarySorting = "Date added",
	ChapterSorting = "1->N",
	RefreshLibAtStart = false,
	ChangingPageButtons = "LR",
	LeftStickDeadZone = 30,
	LeftStickSensitivity = 1,
	RightStickDeadZone = 30,
	RightStickSensitivity = 1,
	SilentDownloads = false,
	UseProxy = false,
	ProxyIP = "192.168.0.1",
	ProxyPort = "8080",
	UseProxyAuth = false,
	ProxyAuth = "login:password",
	SkipCacheChapterChecking = true,
	ConnectionTime = 10,
	FavouriteParsers = {},
	AnimatedGif = false,
	SaveDataPath = "ux0",
	LoadSummary = true,
	WebtoonScroll = true,
	DoublePage = false,
	DoublePageCoverSolo = true,
	SplitWideSpreads = false,
	ReaderFilter = "None",
	ShowStatusBar = true,
	ParserRepoURL = "https://api.github.com/repos/basitalitech/NoboruPlus-parsers/contents/parsers",
	ServerType = "None",
	ServerURL = "http://192.168.1.100:4567",
	ServerAuth = ""
}

NSFWLock = System.doesFileExist(DATA_ROOT .. ".lock")

local settingsDefaults = table.clone(Settings)

DeadZoneValues = { 20, 30, 40, 50, 90 }
SensitivityValues = { 0.25, 0.50, 0.75, 1, 1.25, 1.5, 1.75 }

local settings = Settings

settings.LateVersion = settings.Version

local cross = SCE_CTRL_CROSS
local circle = SCE_CTRL_CIRCLE
local writeFile = System.writeFile
local closeFile = System.closeFile
local deleteFile = System.deleteFile
local openFile = System.openFile
local readFile = System.readFile
local sizeFile = System.sizeFile
local doesFileExist = System.doesFileExist
local doesDirExist = System.doesDirExist
local createDirectory = System.createDirectory
local installApp = System.installApp
local launchApp = System.launchApp
local removeDirectory = RemoveDirectory

local is_app_updating = false

---@return boolean
---Gives true if app is updating
function settings.isAppUpdating()
	return is_app_updating
end

local copyFile = CopyFile

---Sets colors from Themes[Settings.Theme] to their values
local function setTheme(name)
	if Themes[name] then
		for k, v in pairs(Themes[name]) do
			_G[k] = v
		end
	end
end

---Unpacks downloaded NoboruPlus.vpk and installs it via NOBPLUPDT
local function UpdateApp()
	local notify = Notifications ~= nil
	local vpkPath = DATA_ROOT .. "NoboruPlus.vpk"
	if doesFileExist(vpkPath) then
		local fh = openFile(vpkPath, FREAD)
		if sizeFile(fh) < 1000 then
			closeFile(fh)
			deleteFile(vpkPath)
			if notify then
				Notifications.push(Language[settings.Language].SETTINGS.FailedToUpdate)
				is_app_updating = false
			end
			return
		end
		closeFile(fh)
		removeDirectory(DATA_ROOT .. "NOBORUPLUS")
		if notify then
			Notifications.push(Language[settings.Language].SETTINGS.UnzipingVPK)
			Notifications.push(Language[settings.Language].SETTINGS.PleaseWait, 60000)
		end
		Threads.insertTask(
			"ExtractingApp",
			{
				Type = "UnZip",
				DestPath = DATA_ROOT .. "NOBORUPLUS",
				Path = "NoboruPlus.vpk",
				OnComplete = function()
					deleteFile(vpkPath)
					removeDirectory(DATA_ROOT .. "pkg")
					createDirectory(DATA_ROOT .. "pkg")
					createDirectory(DATA_ROOT .. "pkg/sce_sys")
					copyFile("app0:updater/eboot.bin", DATA_ROOT .. "pkg/eboot.bin")
					copyFile("app0:updater/param.sfo", DATA_ROOT .. "pkg/sce_sys/param.sfo")
					installApp(DATA_ROOT .. "pkg")
					removeDirectory(DATA_ROOT .. "pkg")
					launchApp(UPDATER_TITLE_ID)
					is_app_updating = false
				end
			}
		)
	end
	if notify and not Threads.check("ExtractingApp") then
		Notifications.push(Language[settings.Language].SETTINGS.FailedToUpdate)
		is_app_updating = false
	end
end

function Settings.toggleFavouriteParser(Parser)
	if Parser and Parser.ID then
		settings.FavouriteParsers[Parser.ID] = not settings.FavouriteParsers[Parser.ID] and true or nil
		ChangeNSFW()
		Settings.save()
	end
end

function Settings.getSaveDrivePath()
	if settings.SaveDataPath == "uma0" and not doesDirExist(UMA0_ROOT) then
		return "ux0"
	else
		return settings.SaveDataPath
	end
end

---Table of all available options
local settingsListTree = {
	"Language",
	"ChangeUI",
	"Library",
	"Catalogs",
	"Reader",
	"Network",
	"Data",
	"AdvancedChaptersDeletion",
	"Other",
	"Controls",
	"About",
	Library = {
		"LibrarySorting",
		"RefreshLibAtStart"
	},
	Catalogs = {
		"ShowNSFW",
		"HideInOffline",
		"PreferredCatalogLanguage",
		"ParserRepoURL",
		"ServerType",
		"ServerURL",
		"ServerAuth"
	},
	Reader = {
		"ReaderOrientation",
		"ZoomReader",
		"ReaderDirection",
		"WebtoonScroll",
		"DoublePage",
		"DoublePageCoverSolo",
		"SplitWideSpreads",
		"ReaderFilter",
		"DoubleTapReader",
		"PressEdgesToChangePage",
		"AnimatedGif"
	},
	Network = {
		"ConnectionTime",
		"UseProxy",
		"ProxyIP",
		"ProxyPort",
		"UseProxyAuth",
		"ProxyAuth"
	},
	Data = {
		"SaveDataPath",
		"MigrateFromNoboru",
		"ClearLibrary",
		"ClearCache",
		"ClearAllCache",
		"ClearChapters",
		"ResetAllSettings"
	},
	AdvancedChaptersDeletion = {},
	Other = {
		"ShowStatusBar",
		"SkipFontLoading",
		"ChapterSorting",
		"SilentDownloads",
		"SkipCacheChapterChecking",
		"LoadSummary"
	},
	About = {
		"ShowVersion",
		"CheckUpdate",
		"ShowAuthor",
		"Translators"
	},
	Controls = {
		"SwapXO",
		"ChangingPageButtons",
		"LeftStickDeadZone",
		"LeftStickSensitivity",
		"RightStickDeadZone",
		"RightStickSensitivity"
	}
}

---Table of current options
local settingsListCurrentNode = settingsListTree
local settingsListCurrentPath = {}
local settingsListCurrentNodeName = "MainSettingsMenu"
local settingsListCurrentPathNames = {}

---@param source table
---@param settingName string
---@param values table
---Sets `settings[setting_name]` value to `source[setting_name]` if value is in `values` table
---
---Example:
---
---`setSetting(new_settings, "SpeedOfScrolling", {1,5,10}) ->`
---
---`sets Settings.SpeedOfScrolling to new_settings.SpeedOfScrolling if it is 1, 5 or 10 else sets to nil`
local function setSetting(source, settingName, values)
	local newValue = source[settingName]
	if newValue == nil then
		return
	end
	if #values == 0 then
		settings[settingName] = newValue
	end
	for _, v in pairs(values) do
		if newValue == v then
			settings[settingName] = newValue
			return
		end
	end
	if values[newValue] then
		settings[settingName] = newValue
	end
end

local SETTINGS_SAVE_PATH = DATA_ROOT .. "settings.ini"

---Loads settings from `ux0:data/noboruplus/settings.ini` safely
function settings.load()
	local new, ok = Storage.loadTableSafe(
		SETTINGS_SAVE_PATH,
		{},
		function(raw)
			if raw:find("^%s*return%s") then
				return raw
			end
			return "local " .. raw .. " return Settings"
		end
	)
	if ok and type(new) == "table" then
		setSetting(new, "Language", Language)
		if Language[settings.Language] == nil then
			settings.Language = "Default"
		end
		if NSFWLock then
			setSetting(new, "NSFW", { false })
			if settingsListTree and settingsListTree.Catalogs and settingsListTree.Catalogs[1] == "ShowNSFW" then
				table.remove(settingsListTree.Catalogs, 1)
				for k, _ in pairs(Language) do
					Language[k].SETTINGS_DESCRIPTION.Catalogs = nil
				end
			end
		else
			setSetting(new, "NSFW", { true, false })
		end
		setSetting(new, "SkipFontLoad", { true, false })
		setSetting(new, "Orientation", { "Horizontal", "Vertical", "Vertical270" })
		setSetting(new, "ZoomReader", { "Width", "Height", "Smart" })
		setSetting(new, "ReaderDirection", { "LEFT", "RIGHT", "DOWN" })
		setSetting(new, "KeyType", { "JP", "EU" })
		setSetting(new, "HideInOffline", { true, false })
		setSetting(new, "DoubleTapReader", { true, false })
		setSetting(new, "Theme", Themes)
		setSetting(new, "ParserLanguage", GetParserLanguages())
		setSetting(new, "LibrarySorting", { "Date added", "A-Z", "Z-A", "Unread" })
		setSetting(new, "ChapterSorting", { "1->N", "N->1" })
		setSetting(new, "RefreshLibAtStart", { true, false })
		setSetting(new, "ChangingPageButtons", { "DPAD", "LR" })
		setSetting(new, "LeftStickDeadZone", DeadZoneValues)
		setSetting(new, "LeftStickSensitivity", SensitivityValues)
		setSetting(new, "RightStickDeadZone", DeadZoneValues)
		setSetting(new, "RightStickSensitivity", SensitivityValues)
		setSetting(new, "SilentDownloads", { true, false })
		setSetting(new, "UseProxy", { true, false })
		setSetting(new, "ProxyIP", {})
		setSetting(new, "ProxyPort", {})
		setSetting(new, "UseProxyAuth", { true, false })
		setSetting(new, "ProxyAuth", {})
		setSetting(new, "SkipCacheChapterChecking", { true, false })
		if tonumber(new.ConnectionTime) and tonumber(new.ConnectionTime) > 0 then
			settings.ConnectionTime = tonumber(new.ConnectionTime)
		end
		if type(new.FavouriteParsers) == "table" then
			settings.FavouriteParsers = new.FavouriteParsers
		end
		setSetting(new, "SaveDataPath", { "ux0", "uma0" })
		setSetting(new, "PressEdgesToChangePage", { true, false })
		setSetting(new, "AnimatedGif", { true, false })
		setSetting(new, "LoadSummary", { true, false })
		setSetting(new, "WebtoonScroll", { true, false })
		setSetting(new, "DoublePage", { true, false })
		setSetting(new, "DoublePageCoverSolo", { true, false })
		setSetting(new, "SplitWideSpreads", { true, false })
		setSetting(new, "ReaderFilter", { "None", "Dim", "Sepia", "Invert" })
		setSetting(new, "ShowStatusBar", { true, false })
		if type(new.ParserRepoURL) == "string" and new.ParserRepoURL ~= "" then
			settings.ParserRepoURL = new.ParserRepoURL
		end
		setSetting(new, "ServerType", { "None", "Suwayomi", "Komga", "Kavita", "OPDS" })
		if type(new.ServerURL) == "string" then
			settings.ServerURL = new.ServerURL
		end
		if type(new.ServerAuth) == "string" then
			settings.ServerAuth = new.ServerAuth
		end
	end
	if not doesFileExist(SETTINGS_SAVE_PATH) then
		settings.save()
	end
	GenPanels()
	Network.setConnectionTime(tonumber(settings.ConnectionTime) or 10)
	SCE_CTRL_CROSS = settings.KeyType == "JP" and circle or cross
	SCE_CTRL_CIRCLE = settings.KeyType == "JP" and cross or circle
	SCE_CTRL_RIGHTPAGE = settings.ChangingPageButtons == "DPAD" and SCE_CTRL_RIGHT or SCE_CTRL_RTRIGGER
	SCE_CTRL_LEFTPAGE = settings.ChangingPageButtons == "DPAD" and SCE_CTRL_LEFT or SCE_CTRL_LTRIGGER
	SCE_LEFT_STICK_DEADZONE = settings.LeftStickDeadZone
	SCE_LEFT_STICK_SENSITIVITY = settings.LeftStickSensitivity
	SCE_RIGHT_STICK_DEADZONE = settings.RightStickDeadZone
	SCE_RIGHT_STICK_SENSITIVITY = settings.RightStickSensitivity
	setTheme(settings.Theme)
end

---Saves settings in `ux0:data/noboruplus/settings.ini` atomically
function settings.save()
	local copiedSettings = {}
	for k, v in pairs(settings) do
		if type(v) ~= "function" and k ~= "Version" and k ~= "LateVersion" then
			copiedSettings[k] = v
		end
	end
	Storage.saveTableAtomic(SETTINGS_SAVE_PATH, copiedSettings, "Settings = ", false)
end

---@return table
---Return list of available options
function settings.list()
	return settingsListCurrentNode
end

---@param mode string
---@return boolean
---Checks if setting is submenu
function settings.isTab(mode)
	return settingsListCurrentNode[mode] ~= nil or settingsListCurrentNodeName == "AdvancedChaptersDeletion"
end

local listDirectory = System.listDirectory

---@param mode string
---Sets settings menu as submenu `mode`
function settings.setTab(mode)
	if settingsListCurrentNodeName == "AdvancedChaptersDeletion" then
		Reader.load(
			{
				{
					FastLoad = true,
					Name = mode.name,
					Link = "AABBCCDDEEFFGG",
					Path = mode.chapterPath,
					Pages = {},
					Manga = {
						Name = mode.name,
						Link = "AABBCCDDEEFFGG",
						ImageLink = "",
						ParserID = "IMPORTED"
					}
				}
			},
			1
		)
		AppMode = READER
	elseif settingsListCurrentNodeName == "DonatorsList" then
	else
		if settingsListCurrentNode[mode] then
			if mode == "AdvancedChaptersDeletion" then
				local possibilities = {}
				local cachedManga = Cache.getManga()
				for _, manga in pairs(cachedManga) do
					local chapters = Cache.loadChapters(manga)
					for _, chapter in ipairs(chapters) do
						possibilities[ChapterSaver.getKey(chapter)] = chapter
					end
				end
				local drives = { "ux0:", "uma0:" }
				local t = {}
				for _, drive in ipairs(drives) do
					local chaptersDir = drive .. DATA_SUBDIR .. "/chapters"
					if doesDirExist(chaptersDir) then
						local entries = listDirectory(chaptersDir) or {}
						for _, v in ipairs(entries) do
							if v.directory and not v.name:find("^IMPORTED") then
								if possibilities[v.name] then
									local manga = possibilities[v.name].Manga
									local chapter = possibilities[v.name]
									t[#t + 1] = {
										name = (GetParserByID(manga.ParserID) and GetParserByID(manga.ParserID).Name or "Unknown Catalog") .. " - " .. manga.Name,
										info = chapter.Name,
										type = "savedChapter",
										chapterPath = chaptersDir .. "/" .. v.name,
										key = v.name
									}
								else
									t[#t + 1] = {
										name = "Unknown Manga ID: " .. (v.name:match("^([^_]+)_") or "UNKNOWN"),
										info = v.name:match("^[^_]+_(.+)$") or v.name,
										type = "savedChapter",
										chapterPath = chaptersDir .. "/" .. v.name,
										key = v.name
									}
								end
							end
						end
					end
				end
				settingsListCurrentNode[mode] = t
			elseif mode == "DonatorsList" then
				local t = {}
				t[#t + 1] = {
					name = Language[Settings.Language].MESSAGE.THANK_YOU,
					info = ""
				}
				if doesFileExist("ux0:data/noboru/donators") then
					local fh = openFile("ux0:data/noboru/donators", FREAD)
					local d_list = ToLines(readFile(fh, sizeFile(fh))) or {}
					for i = 1, #d_list do
						if d_list[i]:gsub("%s", "") ~= "" then
							t[#t + 1] = {
								name = d_list[i],
								info = ""
							}
						end
					end
					closeFile(fh)
				end
				settingsListCurrentNode[mode] = t
			end
			settingsListCurrentPath[#settingsListCurrentPath + 1] = settingsListCurrentNode
			settingsListCurrentNode = settingsListCurrentNode[mode]
			settingsListCurrentPathNames[#settingsListCurrentPathNames + 1] = settingsListCurrentNodeName
			settingsListCurrentNodeName = mode
		end
	end
end

---@param mode string
---Deletes `mode` submenu from settings
function settings.delTab(mode)
	if settingsListCurrentNodeName == "AdvancedChaptersDeletion" then
		for k = #settingsListCurrentNode, 1, -1 do
			if settingsListCurrentNode[k].chapterPath == mode.chapterPath then
				table.remove(settingsListCurrentNode, k)
			end
		end
		removeDirectory(mode.chapterPath)
		ChapterSaver.removeByKeyUnsafe(mode.key)
	end
end

---@return boolean
---Checks if settings not in main settings menu (subsettings screen)
function settings.inTab()
	return #settingsListCurrentPath > 0
end

---@return string
---Returns tab name of settings that user is in
function settings.getTab()
	return settingsListCurrentNodeName
end

---Throws in main settings menu
function settings.back()
	if #settingsListCurrentPath > 0 then
		settingsListCurrentNode = settingsListCurrentPath[#settingsListCurrentPath]
		settingsListCurrentPath[#settingsListCurrentPath] = nil
		settingsListCurrentNodeName = settingsListCurrentPathNames[#settingsListCurrentPathNames]
		settingsListCurrentPathNames[#settingsListCurrentPathNames] = nil
	end
end

local lastVpkLink
local lastVpkSize = "NaN"
local changesText

---Starting update for NoboruPlus Application
function settings.updateApp()
	if Threads.netActionUnSafe(Network.isWifiEnabled) then
		if lastVpkLink then
			is_app_updating = true
			Notifications.push(Language[settings.Language].SETTINGS.PleaseWait)
			local fullLink = lastVpkLink:find("^https?://") and lastVpkLink or ("https://github.com" .. lastVpkLink)
			Threads.insertTask(
				"DownloadAppUpdate",
				{
					Type = "FileDownload",
					Link = fullLink,
					Path = "NoboruPlus.vpk",
					OnComplete = function()
						UpdateApp()
					end
				}
			)
		end
	else
		Notifications.push(Language[settings.Language].SETTINGS.NoConnection)
	end
end

---Table with Option Names and their Functions
SettingsFunctions = {
	Language = function()
		Extra.setLanguage()
		--settings.Language = table.next(settings.Language, GetLanguages())
		--GenPanels()
	end,
	SkipFontLoading = function()
		settings.SkipFontLoad = not settings.SkipFontLoad
	end,
	ChangeUI = function()
		settings.Theme = table.next(settings.Theme, GetThemes())
		setTheme(settings.Theme)
	end,
	ShowNSFW = function()
		ChangeNSFW()
		settings.NSFW = not settings.NSFW
	end,
	HideInOffline = function()
		settings.HideInOffline = not settings.HideInOffline
	end,
	ReaderOrientation = function()
		settings.Orientation = table.next(settings.Orientation, { "Horizontal", "Vertical", "Vertical270" })
	end,
	ZoomReader = function()
		settings.ZoomReader = table.next(settings.ZoomReader, { "Width", "Height", "Smart" })
	end,
	ReaderDirection = function()
		settings.ReaderDirection = table.next(settings.ReaderDirection, { "LEFT", "RIGHT", "DOWN" })
	end,
	DoubleTapReader = function()
		settings.DoubleTapReader = not settings.DoubleTapReader
	end,
	ClearLibrary = function()
		Database.clear()
		Notifications.push(Language[settings.Language].NOTIFICATIONS.LIBRARY_CLEARED)
	end,
	ClearCache = function()
		Cache.clear()
		Notifications.push(Language[settings.Language].NOTIFICATIONS.CACHE_CLEARED)
	end,
	ClearAllCache = function()
		Cache.clear("all")
		Notifications.push(Language[settings.Language].NOTIFICATIONS.CACHE_CLEARED)
	end,
	ClearChapters = function()
		ChapterSaver.clear()
	end,
	CheckUpdate = function()
		if Threads.netActionUnSafe(Network.isWifiEnabled) then
			local file = {}
			Threads.insertTask(
				"CheckLatestVersion",
				{
					Type = "StringRequest",
					Link = "https://api.github.com/repos/basitalitech/NoboruPlus/releases/latest",
					Header1 = "Accept: application/vnd.github+json",
					Table = file,
					Index = "string",
					OnComplete = function()
						local data = JSON.decode(file.string or "")
						if type(data) ~= "table" or not data.tag_name then
							return
						end
						local latestTag = tostring(data.tag_name):gsub("^v", "")
						local vpkUrl, vpkSizeStr = nil, "NaN"
						if type(data.assets) == "table" then
							for i = 1, #data.assets do
								local asset = data.assets[i]
								if asset and type(asset.name) == "string" and asset.name:lower():find("%.vpk$") then
									vpkUrl = asset.browser_download_url
									if type(asset.size) == "number" then
										vpkSizeStr = BytesToStr(asset.size)
									end
									break
								end
							end
						end
						if vpkUrl then
							lastVpkLink = vpkUrl
							lastVpkSize = vpkSizeStr
							settings.LateVersion = latestTag
							changesText = tostring(data.body or ""):gsub("\r\n", "\n"):gsub("%s+$", "")
							if CompareSemver(settings.LateVersion, settings.Version) > 0 then
								Changes.load(Language[settings.Language].NOTIFICATIONS.NEW_UPDATE_AVAILABLE .. " : " .. settings.LateVersion .. "\n" .. Language[settings.Language].SETTINGS.CurrentVersionIs .. settings.Version .. "\n\n" .. changesText)
								Notifications.push(Language[settings.Language].NOTIFICATIONS.NEW_UPDATE_AVAILABLE .. " " .. settings.LateVersion)
							end
						end
					end
				}
			)
		else
			Notifications.push(Language[settings.Language].SETTINGS.NoConnection)
		end
	end,
	GetLastVpkSize = function()
		return lastVpkSize
	end,
	ShowAuthor = function()
		Notifications.push("NoboruPlus by basitalitech (fork of Creckeryop/NOBORU)\nhttps://github.com/basitalitech/NoboruPlus")
	end,
	SwapXO = function()
		settings.KeyType = table.next(settings.KeyType, { "JP", "EU" })
		SCE_CTRL_CROSS = settings.KeyType == "JP" and circle or cross
		SCE_CTRL_CIRCLE = settings.KeyType == "JP" and cross or circle
	end,
	PreferredCatalogLanguage = function()
		settings.ParserLanguage = table.next(settings.ParserLanguage, GetParserLanguages())
		ChangeNSFW()
	end,
	LibrarySorting = function()
		settings.LibrarySorting = table.next(settings.LibrarySorting, { "Date added", "A-Z", "Z-A", "Unread" })
	end,
	ChapterSorting = function()
		settings.ChapterSorting = table.next(settings.ChapterSorting, { "1->N", "N->1" })
	end,
	RefreshLibAtStart = function()
		settings.RefreshLibAtStart = table.next(settings.RefreshLibAtStart, { true, false })
	end,
	ChangingPageButtons = function()
		settings.ChangingPageButtons = table.next(settings.ChangingPageButtons, { "DPAD", "LR" })
		SCE_CTRL_RIGHTPAGE = settings.ChangingPageButtons == "DPAD" and SCE_CTRL_RIGHT or SCE_CTRL_RTRIGGER
		SCE_CTRL_LEFTPAGE = settings.ChangingPageButtons == "DPAD" and SCE_CTRL_LEFT or SCE_CTRL_LTRIGGER
	end,
	LeftStickDeadZone = function()
		settings.LeftStickDeadZone = table.next(settings.LeftStickDeadZone, DeadZoneValues)
		SCE_LEFT_STICK_DEADZONE = settings.LeftStickDeadZone
	end,
	LeftStickSensitivity = function()
		settings.LeftStickSensitivity = table.next(settings.LeftStickSensitivity, SensitivityValues)
		SCE_LEFT_STICK_SENSITIVITY = settings.LeftStickSensitivity
	end,
	RightStickDeadZone = function()
		settings.RightStickDeadZone = table.next(settings.RightStickDeadZone, DeadZoneValues)
		SCE_RIGHT_STICK_DEADZONE = settings.RightStickDeadZone
	end,
	RightStickSensitivity = function()
		settings.RightStickSensitivity = table.next(settings.RightStickSensitivity, SensitivityValues)
		SCE_RIGHT_STICK_SENSITIVITY = settings.RightStickSensitivity
	end,
	ResetAllSettings = function()
		for k, v in pairs(settingsDefaults) do
			if k ~= "FavouriteParsers" and k ~= "Language" and k ~= "Theme" then
				settings[k] = v
			end
		end
		Notifications.push(Language[Settings.Language].NOTIFICATIONS.SETTINGS_RESET)
	end,
	SilentDownloads = function()
		settings.SilentDownloads = not settings.SilentDownloads
	end,
	UseProxy = function()
		settings.UseProxy = not settings.UseProxy
	end,
	ProxyIP = function()
		Keyboard.show(Language[Settings.Language].SETTINGS.ProxyIP, settings.ProxyIP, 32, TYPE_EXT_NUMBER, MODE_TEXT, OPT_NO_AUTOCAP)
		while Keyboard.getState() == RUNNING do
			Graphics.initBlend()
			Screen.clear()
			Graphics.termBlend()
			Screen.waitVblankStart()
			Screen.flip()
		end
		if Keyboard.getState() == FINISHED then
			settings.ProxyIP = Keyboard.getInput()
		end
		Keyboard.clear()
	end,
	ProxyPort = function()
		Keyboard.show(Language[Settings.Language].SETTINGS.ProxyPort, settings.ProxyPort, 5, TYPE_EXT_NUMBER, MODE_TEXT, OPT_NO_AUTOCAP)
		while Keyboard.getState() == RUNNING do
			Graphics.initBlend()
			Screen.clear()
			Graphics.termBlend()
			Screen.waitVblankStart()
			Screen.flip()
		end
		if Keyboard.getState() == FINISHED then
			settings.ProxyPort = Keyboard.getInput()
		end
		Keyboard.clear()
	end,
	UseProxyAuth = function()
		settings.UseProxyAuth = not settings.UseProxyAuth
	end,
	ProxyAuth = function()
		Keyboard.show(Language[Settings.Language].SETTINGS.ProxyAuth, settings.ProxyAuth, 128, TYPE_LATIN, MODE_TEXT, OPT_NO_AUTOCAP)
		while Keyboard.getState() == RUNNING do
			Graphics.initBlend()
			Screen.clear()
			Graphics.termBlend()
			Screen.waitVblankStart()
			Screen.flip()
		end
		if Keyboard.getState() == FINISHED then
			settings.ProxyAuth = Keyboard.getInput()
		end
		Keyboard.clear()
	end,
	SkipCacheChapterChecking = function()
		settings.SkipCacheChapterChecking = not settings.SkipCacheChapterChecking
	end,
	ConnectionTime = function()
		Keyboard.show(Language[settings.Language].SETTINGS.InputValue, settings.ConnectionTime, 128, TYPE_NUMBER, MODE_TEXT, OPT_NO_AUTOCAP)
		while Keyboard.getState() == RUNNING do
			Graphics.initBlend()
			Screen.clear()
			Graphics.termBlend()
			Screen.waitVblankStart()
			Screen.flip()
		end
		if Keyboard.getState() == FINISHED then
			local new_time = tonumber(Keyboard.getInput())
			if new_time and new_time > 0 then
				settings.ConnectionTime = new_time
				Network.setConnectionTime(settings.ConnectionTime or 10)
			end
		end
		Keyboard.clear()
	end,
	PressEdgesToChangePage = function()
		settings.PressEdgesToChangePage = not settings.PressEdgesToChangePage
	end,
	SaveDataPath = function()
		settings.SaveDataPath = table.next(settings.SaveDataPath, { "ux0", "uma0" })
	end,
	AnimatedGif = function()
		settings.AnimatedGif = not settings.AnimatedGif
	end,
	LoadSummary = function()
		settings.LoadSummary = not settings.LoadSummary
	end,
	WebtoonScroll = function()
		settings.WebtoonScroll = not settings.WebtoonScroll
	end,
	DoublePage = function()
		settings.DoublePage = not settings.DoublePage
	end,
	DoublePageCoverSolo = function()
		settings.DoublePageCoverSolo = not settings.DoublePageCoverSolo
	end,
	SplitWideSpreads = function()
		settings.SplitWideSpreads = not settings.SplitWideSpreads
	end,
	ReaderFilter = function()
		settings.ReaderFilter = table.next(settings.ReaderFilter, { "None", "Dim", "Sepia", "Invert" })
	end,
	ShowStatusBar = function()
		settings.ShowStatusBar = not settings.ShowStatusBar
	end,
	MigrateFromNoboru = function()
		local ok, msg = Storage.migrateFromNoboru()
		Notifications.push(msg, 3000)
		if ok then
			Settings.save()
		end
	end,
	ParserRepoURL = function()
		Keyboard.show("Parser Repo / Manifest URL (blank = default)", settings.ParserRepoURL, 256, TYPE_LATIN, MODE_TEXT, OPT_NO_AUTOCAP)
		while Keyboard.getState() == RUNNING do
			Graphics.initBlend()
			Screen.clear()
			Graphics.termBlend()
			Screen.waitVblankStart()
			Screen.flip()
		end
		if Keyboard.getState() == FINISHED then
			local val = (Keyboard.getInput() or ""):gsub("^%s+", ""):gsub("%s+$", "")
			if val ~= "" then
				settings.ParserRepoURL = val
			else
				settings.ParserRepoURL = DEFAULT_PARSER_REPO_URL or settingsDefaults.ParserRepoURL
				Notifications.push("Parser repo URL reset to default", 2000)
			end
		end
		Keyboard.clear()
	end,
	ServerType = function()
		settings.ServerType = table.next(settings.ServerType, { "None", "Suwayomi", "Komga", "Kavita", "OPDS" })
		if SelfHosted and SelfHosted.register then
			SelfHosted.register()
		end
	end,
	ServerURL = function()
		Keyboard.show("Self-Hosted Server URL", settings.ServerURL, 256, TYPE_LATIN, MODE_TEXT, OPT_NO_AUTOCAP)
		while Keyboard.getState() == RUNNING do
			Graphics.initBlend()
			Screen.clear()
			Graphics.termBlend()
			Screen.waitVblankStart()
			Screen.flip()
		end
		if Keyboard.getState() == FINISHED then
			settings.ServerURL = (Keyboard.getInput() or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("/+$", "")
			if SelfHosted and SelfHosted.register then
				SelfHosted.register()
			end
		end
		Keyboard.clear()
	end,
	ServerAuth = function()
		Keyboard.show("Server Auth (user:pass or API key)", settings.ServerAuth, 256, TYPE_LATIN, MODE_TEXT, OPT_NO_AUTOCAP)
		while Keyboard.getState() == RUNNING do
			Graphics.initBlend()
			Screen.clear()
			Graphics.termBlend()
			Screen.waitVblankStart()
			Screen.flip()
		end
		if Keyboard.getState() == FINISHED then
			settings.ServerAuth = (Keyboard.getInput() or ""):gsub("^%s+", ""):gsub("%s+$", "")
			if SelfHosted and SelfHosted.register then
				SelfHosted.register()
			end
		end
		Keyboard.clear()
	end
}
