class_name GameFonts
extends RefCounted

## Centralized 3-Role Font & Theme manager for Pawn & Draw (P3R / P5R Edition).
##   1) font_accent  -> BarlowCondensed-BlackItalic.ttf (Lobby 01..06, Turn Banner, CHECKMATE/VICTORY)
##   2) font_display -> BarlowCondensed-Bold.ttf        (Panel titles, Card names & cost, Energy, Buttons)
##   3) font_body    -> ChakraPetch-SemiBold.ttf        (Theme default: Card desc, Settings, IP, Hints, Dialogs)
## Attaches ThemeDB.fallback_font as glyph fallback so Unicode chess pieces (♔♕),
## arrows (→↔), and icons (▶⚠🔒) never show missing boxes.
## Strictly typed GDScript (zero := operator).

const ACCENT_PATH: String = "res://assets/fonts/BarlowCondensed-BlackItalic.ttf"
const DISPLAY_PATH: String = "res://assets/fonts/BarlowCondensed-Bold.ttf"
const BODY_PATH: String = "res://assets/fonts/ChakraPetch-SemiBold.ttf"

static var font_accent: Font = null
static var font_display: Font = null
static var font_body: Font = null
static var app_theme: Theme = null
static var _initialized: bool = false


static func init_fonts(root_window: Window = null) -> void:
	if _initialized:
		if root_window != null and app_theme != null:
			root_window.theme = app_theme
		return
	_initialized = true

	var raw_accent: Font = _load_font_with_fallback(ACCENT_PATH)
	var raw_display: Font = _load_font_with_fallback(DISPLAY_PATH)
	var raw_body: Font = _load_font_with_fallback(BODY_PATH)

	print("[FONTS] accent  : %s | %s" % ["OK" if raw_accent != null else "MISSING", ACCENT_PATH])
	print("[FONTS] display : %s | %s" % ["OK" if raw_display != null else "MISSING", DISPLAY_PATH])
	print("[FONTS] body    : %s | %s" % ["OK" if raw_body != null else "MISSING", BODY_PATH])

	# Safe cross-fallback chain so missing 1 file never crashes or leaves blank text
	var sys_fb: Font = ThemeDB.fallback_font
	font_body = raw_body if raw_body != null else (raw_display if raw_display != null else (raw_accent if raw_accent != null else sys_fb))
	font_display = raw_display if raw_display != null else (raw_accent if raw_accent != null else font_body)
	font_accent = raw_accent if raw_accent != null else font_display

	_build_app_theme()
	if root_window != null and app_theme != null:
		root_window.theme = app_theme


static func get_accent_font() -> Font:
	if not _initialized:
		init_fonts(null)
	if font_accent != null:
		return font_accent
	return ThemeDB.fallback_font


static func get_display_font() -> Font:
	if not _initialized:
		init_fonts(null)
	if font_display != null:
		return font_display
	return ThemeDB.fallback_font


static func get_body_font() -> Font:
	if not _initialized:
		init_fonts(null)
	if font_body != null:
		return font_body
	return ThemeDB.fallback_font


static func _load_font_with_fallback(res_path: String) -> Font:
	if res_path == "":
		return null

	var loaded_font: Font = null
	if ResourceLoader.exists(res_path):
		var res: Resource = ResourceLoader.load(res_path)
		if res is Font:
			loaded_font = res as Font

	# Direct disk fallback for freshly copied un-reimported FontFile in Editor
	if loaded_font == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var ff: FontFile = FontFile.new()
			var err: Error = ff.load_dynamic_font(abs_path)
			if err == OK:
				loaded_font = ff

	if loaded_font == null:
		return null

	if loaded_font is FontFile:
		var ffile: FontFile = loaded_font as FontFile
		ffile.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		ffile.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		var sys_fb: Font = ThemeDB.fallback_font
		if sys_fb != null and sys_fb != ffile:
			var fb_arr: Array[Font] = []
			fb_arr.append(sys_fb)
			ffile.fallbacks = fb_arr
		return ffile

	return loaded_font


static func _build_app_theme() -> void:
	var th: Theme = Theme.new()
	var body_f: Font = font_body if font_body != null else ThemeDB.fallback_font
	var disp_f: Font = font_display if font_display != null else body_f

	# ChakraPetch-SemiBold as global default theme font
	th.default_font = body_f
	th.default_font_size = 14

	# Labels: comfortable line spacing for Vietnamese stacked accents (Ế, Ộ, Ữ, Đ)
	th.set_font("font", "Label", body_f)
	th.set_constant("line_spacing", "Label", 4)

	# RichTextLabel
	th.set_font("normal_font", "RichTextLabel", body_f)
	th.set_font("bold_font", "RichTextLabel", disp_f)
	th.set_constant("line_separation", "RichTextLabel", 4)

	# Standard buttons use bold condensed display font; inputs use clean Chakra Petch
	th.set_font("font", "Button", disp_f)
	th.set_font("font", "OptionButton", body_f)
	th.set_font("font", "LineEdit", body_f)
	th.set_font("font", "TextEdit", body_f)

	app_theme = th
