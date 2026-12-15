Themes = {
	OLED = {
		COLOR_COVER = Color.new(36, 42, 56),
		COLOR_LEFT_BACK = Color.new(0, 0, 0),
		COLOR_FONT = Color.new(240, 240, 240),
		COLOR_SUBFONT = Color.new(140, 140, 140),
		COLOR_BACK = Color.new(0, 0, 0),
		COLOR_SELECTED = Color.new(28, 32, 42),
		COLOR_PANEL = Color.new(18, 18, 22),
		COLOR_ICON_EXTRACT = Color.new(240, 240, 240),
		COLOR_LABEL = Color.new(65, 105, 226),
		COLOR_SELECTOR = Color.new(82, 130, 255),
		COLOR_MODAL_BG = Color.new(16, 18, 24),
		COLOR_MODAL_TEXT = Color.new(240, 240, 240)
	},
	Dark = {
		COLOR_COVER = Color.new(101, 115, 146),
		COLOR_LEFT_BACK = Color.new(12, 12, 16),
		COLOR_FONT = Color.new(255, 255, 255),
		COLOR_SUBFONT = Color.new(148, 148, 156),
		COLOR_BACK = Color.new(18, 18, 22),
		COLOR_SELECTED = Color.new(38, 38, 46),
		COLOR_PANEL = Color.new(44, 44, 52),
		COLOR_ICON_EXTRACT = Color.new(255, 255, 255),
		COLOR_LABEL = Color.new(137, 30, 43),
		COLOR_SELECTOR = Color.new(65, 105, 226),
		COLOR_MODAL_BG = Color.new(28, 28, 34),
		COLOR_MODAL_TEXT = Color.new(245, 245, 245)
	},
	Light = {
		COLOR_COVER = Color.new(101, 115, 146),
		COLOR_LEFT_BACK = Color.new(18, 18, 22),
		COLOR_FONT = Color.new(0, 0, 0),
		COLOR_SUBFONT = Color.new(110, 110, 110),
		COLOR_BACK = Color.new(255, 255, 255),
		COLOR_SELECTED = Color.new(220, 220, 226),
		COLOR_PANEL = Color.new(214, 214, 220),
		COLOR_ICON_EXTRACT = Color.new(0, 0, 0),
		COLOR_LABEL = Color.new(137, 30, 43),
		COLOR_SELECTOR = Color.new(65, 105, 226),
		COLOR_MODAL_BG = Color.new(248, 248, 250),
		COLOR_MODAL_TEXT = Color.new(18, 18, 22)
	},
	Sepia = {
		COLOR_COVER = Color.new(156, 134, 106),
		COLOR_LEFT_BACK = Color.new(54, 42, 32),
		COLOR_FONT = Color.new(48, 34, 22),
		COLOR_SUBFONT = Color.new(118, 96, 76),
		COLOR_BACK = Color.new(244, 236, 216),
		COLOR_SELECTED = Color.new(226, 214, 188),
		COLOR_PANEL = Color.new(218, 204, 176),
		COLOR_ICON_EXTRACT = Color.new(48, 34, 22),
		COLOR_LABEL = Color.new(152, 74, 44),
		COLOR_SELECTOR = Color.new(152, 74, 44),
		COLOR_MODAL_BG = Color.new(240, 230, 206),
		COLOR_MODAL_TEXT = Color.new(48, 34, 22)
	},
	Blue = {
		COLOR_COVER = Color.new(101, 115, 146),
		COLOR_LEFT_BACK = Color.new(15, 17, 50),
		COLOR_FONT = Color.new(0, 0, 0),
		COLOR_SUBFONT = Color.new(128, 128, 128),
		COLOR_BACK = Color.new(255, 255, 255),
		COLOR_SELECTED = Color.new(200, 200, 200),
		COLOR_PANEL = Color.new(209, 209, 209),
		COLOR_ICON_EXTRACT = Color.new(0, 0, 0),
		COLOR_LABEL = Color.new(65, 105, 226),
		COLOR_SELECTOR = Color.new(65, 105, 226),
		COLOR_MODAL_BG = Color.new(245, 247, 255),
		COLOR_MODAL_TEXT = Color.new(15, 17, 50)
	},
	Crimson = {
		COLOR_COVER = Color.new(101, 115, 146),
		COLOR_LEFT_BACK = Color.new(137, 30, 43),
		COLOR_FONT = Color.new(0, 0, 0),
		COLOR_SUBFONT = Color.new(128, 128, 128),
		COLOR_BACK = Color.new(255, 255, 255),
		COLOR_SELECTED = Color.new(200, 200, 200),
		COLOR_PANEL = Color.new(209, 209, 209),
		COLOR_ICON_EXTRACT = Color.new(0, 0, 0),
		COLOR_LABEL = Color.new(137, 30, 43),
		COLOR_SELECTOR = Color.new(65, 105, 226),
		COLOR_MODAL_BG = Color.new(252, 245, 246),
		COLOR_MODAL_TEXT = Color.new(32, 12, 16)
	},
	PiCrestOne = {
		COLOR_COVER = Color.new(101, 115, 146),
		COLOR_LEFT_BACK = Color.new(0, 0, 0),
		COLOR_FONT = Color.new(255, 255, 255),
		COLOR_SUBFONT = Color.new(128, 128, 128),
		COLOR_BACK = Color.new(0, 0, 0),
		COLOR_SELECTED = Color.new(24, 24, 24),
		COLOR_PANEL = Color.new(200, 0, 64),
		COLOR_ICON_EXTRACT = Color.new(255, 255, 255),
		COLOR_LABEL = Color.new(4, 100, 100),
		COLOR_SELECTOR = Color.new(104, 0, 200),
		COLOR_MODAL_BG = Color.new(18, 18, 22),
		COLOR_MODAL_TEXT = Color.new(255, 255, 255)
	}
}

local themes = { "OLED", "Dark", "Light", "Sepia", "Blue", "Crimson", "PiCrestOne" }

---@return table
---Gives deterministically ordered list of all available themes
function GetThemes()
	return themes
end
