class_name PauseMenu
extends Control

## Authentic Persona 3 Reload (P3R) Edge-Slide Drawer Overlay.
## Used identically from Lobby (SETTINGS) and In-Game (ESC / MENU):
## slides diagonally in from the right edge (0.18s TRANS_EXPO) with thin cyan/white
## angular sliders and angled typography nav items.

signal resume_requested
signal restart_requested
signal lobby_requested
signal bgm_volume_changed(val: float)
signal sfx_volume_changed(val: float)
signal language_changed
signal compact_mode_changed(enabled: bool)

const COL_NAVY_DEEP: Color = Color("#061021")
const COL_NAVY_MID: Color = Color("#0e2f5c")
const COL_CYAN: Color = Color("#00d8ff")
const COL_WHITE: Color = Color("#ffffff")
const COL_YELLOW: Color = Color("#ffe600")
const COL_DIM: Color = Color("#9fd0f5")

const DRAWER_TARGET_X: float = 510.0
const DRAWER_HIDDEN_X: float = 1360.0
const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

var _is_lobby_mode: bool = false
var _active_tab: String = "settings"
var _drawer_node: Node2D = null
var _drawer_ui: Control = null
var _title_lbl: Label = null

var _nav_column: Control = null
var _nav_resume: P3RMenuItem = null
var _nav_deck: P3RMenuItem = null
var _nav_settings: P3RMenuItem = null
var _nav_restart: P3RMenuItem = null
var _nav_lobby: P3RMenuItem = null
var _btn_close_lobby: P3RMenuItem = null

var _deck_view: ScrollContainer = null
var _deck_vbox: VBoxContainer = null
var _settings_view: VBoxContainer = null

var _lbl_bgm_title: Label = null
var _sld_bgm: HSlider = null
var _lbl_bgm_val: Label = null
var _lbl_bgm_hint: Label = null
var _lbl_sfx_title: Label = null
var _sld_sfx: HSlider = null
var _lbl_sfx_val: Label = null
var _lbl_lang_title: Label = null
var _btn_lang: PersonaButton = null
var _lbl_compact_title: Label = null
var _btn_compact: PersonaButton = null
var _lbl_cutin_title: Label = null
var _btn_cutin_mode: PersonaButton = null
var _cutin_piece_row: HBoxContainer = null
var _lbl_cutin_piece_title: Label = null
var _btn_cutin_piece: PersonaButton = null
var _lbl_note: Label = null

var _last_deck: Array = []
var _last_discard: Array = []
var _has_bgm_track: bool = false
var _slide_tween: Tween = null
var _scrim_alpha: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func _process(_delta: float) -> void:
	if _slide_tween != null and _slide_tween.is_valid() and _slide_tween.is_running():
		queue_redraw()


func _draw() -> void:
	# Deep ocean translucent scrim
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.06, 0.14, 0.72 * _scrim_alpha), true)


func _build_ui() -> void:
	# Angled full-height drawer anchored from the right edge
	_drawer_node = Node2D.new()
	_drawer_node.position = Vector2(DRAWER_HIDDEN_X, 0.0)
	add_child(_drawer_node)
	_drawer_node.draw.connect(_draw_drawer_bg)

	_drawer_ui = Control.new()
	_drawer_ui.position = Vector2(0.0, 0.0)
	_drawer_ui.size = Vector2(820.0, 720.0)
	_drawer_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer_node.add_child(_drawer_ui)

	# --- LEFT SIDE OF SCREEN: IN-GAME ANGLED NAV ITEMS (hidden in Lobby mode) ---
	_nav_column = Control.new()
	_nav_column.position = Vector2(-430.0, 0.0)
	_nav_column.size = Vector2(400.0, 720.0)
	_nav_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer_node.add_child(_nav_column)

	_nav_resume = _make_nav_item(Vector2(28.0, 146.0), "RESUME", "", 38, COL_CYAN)
	_nav_resume.pressed.connect(func() -> void: resume_requested.emit())
	_nav_column.add_child(_nav_resume)

	_nav_deck = _make_nav_item(Vector2(48.0, 224.0), "MY DECK", "", 38, COL_CYAN)
	_nav_deck.pressed.connect(func() -> void: _switch_tab("deck"))
	_nav_column.add_child(_nav_deck)

	_nav_settings = _make_nav_item(Vector2(68.0, 302.0), "SETTINGS", "", 38, COL_CYAN)
	_nav_settings.pressed.connect(func() -> void: _switch_tab("settings"))
	_nav_column.add_child(_nav_settings)

	_nav_restart = _make_nav_item(Vector2(88.0, 392.0), "RESTART", "", 34, COL_YELLOW)
	_nav_restart.pressed.connect(func() -> void: restart_requested.emit())
	_nav_column.add_child(_nav_restart)

	_nav_lobby = _make_nav_item(Vector2(108.0, 464.0), "LOBBY", "", 34, Color("#ff2e55"))
	_nav_lobby.pressed.connect(func() -> void: lobby_requested.emit())
	_nav_column.add_child(_nav_lobby)

	# --- DRAWER HEADER ---
	_title_lbl = _make_label("SETTINGS", 44, COL_WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_title_lbl.add_theme_font_override("font", GameFontsScript.get_display_font())
	_title_lbl.position = Vector2(118.0, 52.0)
	_title_lbl.size = Vector2(560.0, 58.0)
	_drawer_ui.add_child(_title_lbl)

	var hdr_line: ColorRect = ColorRect.new()
	hdr_line.color = COL_CYAN
	hdr_line.position = Vector2(110.0, 114.0)
	hdr_line.size = Vector2(580.0, 4.0)
	_drawer_ui.add_child(hdr_line)

	# --- SETTINGS VIEW (slender angular P3R vertical list) ---
	_settings_view = VBoxContainer.new()
	_settings_view.position = Vector2(108.0, 134.0)
	_settings_view.size = Vector2(590.0, 474.0)
	_settings_view.add_theme_constant_override("separation", 14)
	_drawer_ui.add_child(_settings_view)

	# BGM Slider
	var bgm_hdr: HBoxContainer = HBoxContainer.new()
	_settings_view.add_child(bgm_hdr)
	_lbl_bgm_title = _make_label(GameSettings.text("bgm_vol"), 16, COL_CYAN, HORIZONTAL_ALIGNMENT_LEFT)
	_lbl_bgm_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_bgm_val = _make_label("55%", 20, COL_WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	bgm_hdr.add_child(_lbl_bgm_title)
	bgm_hdr.add_child(_lbl_bgm_val)

	_sld_bgm = _make_p3r_slider(GameSettings.bgm_volume)
	_sld_bgm.value_changed.connect(_on_bgm_slider)
	_settings_view.add_child(_sld_bgm)

	_lbl_bgm_hint = _make_label("", 12, COL_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	_settings_view.add_child(_lbl_bgm_hint)

	# SFX Slider
	var sfx_hdr: HBoxContainer = HBoxContainer.new()
	_settings_view.add_child(sfx_hdr)
	_lbl_sfx_title = _make_label(GameSettings.text("sfx_vol"), 16, COL_CYAN, HORIZONTAL_ALIGNMENT_LEFT)
	_lbl_sfx_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_sfx_val = _make_label("85%", 20, COL_WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	sfx_hdr.add_child(_lbl_sfx_title)
	sfx_hdr.add_child(_lbl_sfx_val)

	_sld_sfx = _make_p3r_slider(GameSettings.sfx_volume)
	_sld_sfx.value_changed.connect(_on_sfx_slider)
	_settings_view.add_child(_sld_sfx)

	var div_line: ColorRect = ColorRect.new()
	div_line.color = Color(0.0, 0.85, 1.0, 0.35)
	div_line.custom_minimum_size = Vector2(0.0, 2.0)
	_settings_view.add_child(div_line)

	# Language Row
	var lang_row: HBoxContainer = HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 16)
	_settings_view.add_child(lang_row)
	_lbl_lang_title = _make_label(GameSettings.text("language"), 16, COL_WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_lbl_lang_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_lang = PersonaButton.new()
	_btn_lang.custom_minimum_size = Vector2(238.0, 44.0)
	_btn_lang.size = Vector2(238.0, 44.0)
	_btn_lang.configure(GameSettings.text("lang_value"), COL_NAVY_MID, COL_WHITE, COL_CYAN, COL_CYAN, COL_NAVY_DEEP, COL_WHITE, Color("#030814"), 15, 14.0)
	_btn_lang.pressed.connect(_on_lang_pressed)
	lang_row.add_child(_lbl_lang_title)
	lang_row.add_child(_btn_lang)

	# Compact Mode Row
	var cmp_row: HBoxContainer = HBoxContainer.new()
	cmp_row.add_theme_constant_override("separation", 16)
	_settings_view.add_child(cmp_row)
	_lbl_compact_title = _make_label(GameSettings.text("compact_label"), 15, COL_WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_lbl_compact_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_compact = PersonaButton.new()
	_btn_compact.custom_minimum_size = Vector2(238.0, 44.0)
	_btn_compact.size = Vector2(238.0, 44.0)
	_btn_compact.configure(_compact_btn_text(), COL_NAVY_MID, COL_CYAN, COL_CYAN, COL_CYAN, COL_NAVY_DEEP, COL_WHITE, Color("#030814"), 15, 14.0)
	_btn_compact.pressed.connect(_on_compact_pressed)
	cmp_row.add_child(_lbl_compact_title)
	cmp_row.add_child(_btn_compact)

	# Checkmate Cut-In Mode Row (auto / random / fixed / off)
	var cm_row: HBoxContainer = HBoxContainer.new()
	cm_row.add_theme_constant_override("separation", 16)
	_settings_view.add_child(cm_row)
	_lbl_cutin_title = _make_label(GameSettings.text("cutin_mode_label"), 15, COL_WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_lbl_cutin_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_cutin_mode = PersonaButton.new()
	_btn_cutin_mode.custom_minimum_size = Vector2(238.0, 40.0)
	_btn_cutin_mode.size = Vector2(238.0, 40.0)
	_btn_cutin_mode.configure(GameSettings.get_cutin_mode_label(GameSettings.cutin_mode), COL_NAVY_MID, Color("#ffd447"), Color("#ffd447"), Color("#ffd447"), COL_NAVY_DEEP, COL_WHITE, Color("#030814"), 14, 14.0)
	_btn_cutin_mode.pressed.connect(_on_cutin_mode_pressed)
	cm_row.add_child(_lbl_cutin_title)
	cm_row.add_child(_btn_cutin_mode)

	# Fixed Cut-In Piece Row (only shown when cutin_mode == "fixed")
	_cutin_piece_row = HBoxContainer.new()
	_cutin_piece_row.add_theme_constant_override("separation", 16)
	_cutin_piece_row.visible = (GameSettings.cutin_mode == "fixed")
	_settings_view.add_child(_cutin_piece_row)
	_lbl_cutin_piece_title = _make_label(GameSettings.text("cutin_piece_label"), 14, COL_CYAN, HORIZONTAL_ALIGNMENT_LEFT)
	_lbl_cutin_piece_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_cutin_piece = PersonaButton.new()
	_btn_cutin_piece.custom_minimum_size = Vector2(238.0, 38.0)
	_btn_cutin_piece.size = Vector2(238.0, 38.0)
	_btn_cutin_piece.configure(GameSettings.get_piece_display_name(GameSettings.cutin_fixed_piece), COL_NAVY_MID, COL_CYAN, COL_CYAN, COL_CYAN, COL_NAVY_DEEP, COL_WHITE, Color("#030814"), 14, 14.0)
	_btn_cutin_piece.pressed.connect(_on_cutin_piece_pressed)
	_cutin_piece_row.add_child(_lbl_cutin_piece_title)
	_cutin_piece_row.add_child(_btn_cutin_piece)

	var sp2: Control = Control.new()
	sp2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settings_view.add_child(sp2)

	_lbl_note = _make_label(GameSettings.text("settings_note"), 12, COL_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	_lbl_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_settings_view.add_child(_lbl_note)

	# Close button (prominent in Lobby mode)
	_btn_close_lobby = P3RMenuItem.new()
	_btn_close_lobby.position = Vector2(458.0, 620.0)
	_btn_close_lobby.size = Vector2(260.0, 56.0)
	_btn_close_lobby.configure("CLOSE", "[ESC]", 28, COL_CYAN, COL_WHITE)
	_btn_close_lobby.pressed.connect(func() -> void: resume_requested.emit())
	_drawer_ui.add_child(_btn_close_lobby)

	# --- DECK VIEW (Scrollable inside same P3R drawer) ---
	_deck_view = ScrollContainer.new()
	_deck_view.position = Vector2(98.0, 138.0)
	_deck_view.size = Vector2(616.0, 470.0)
	_deck_view.visible = false
	_drawer_ui.add_child(_deck_view)

	_deck_vbox = VBoxContainer.new()
	_deck_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deck_vbox.add_theme_constant_override("separation", 12)
	_deck_view.add_child(_deck_vbox)


func _draw_drawer_bg() -> void:
	# Slanted edge-to-edge right-side P3R drawer polygon
	var left_top_x: float = 78.0
	var left_bot_x: float = 0.0
	var bg_poly: PackedVector2Array = PackedVector2Array([
		Vector2(left_top_x, 0.0),
		Vector2(900.0, 0.0),
		Vector2(900.0, 720.0),
		Vector2(left_bot_x, 720.0),
	])
	# Cyan sharp outer blade shadow
	var blade: PackedVector2Array = PackedVector2Array([
		Vector2(left_top_x - 14.0, 0.0),
		Vector2(left_top_x + 4.0, 0.0),
		Vector2(left_bot_x + 4.0, 720.0),
		Vector2(left_bot_x - 14.0, 720.0),
	])
	_drawer_node.draw_colored_polygon(blade, COL_CYAN)
	_drawer_node.draw_colored_polygon(bg_poly, Color(0.03, 0.08, 0.17, 0.96))

	# Subtle ocean diagonal sheen inside drawer
	var sheen: PackedVector2Array = PackedVector2Array([
		Vector2(300.0, 0.0),
		Vector2(560.0, 0.0),
		Vector2(340.0, 720.0),
		Vector2(80.0, 720.0),
	])
	_drawer_node.draw_colored_polygon(sheen, Color(0.0, 0.85, 1.0, 0.045))

	# Razor stark white leading edge line
	_drawer_node.draw_line(Vector2(left_top_x, 0.0), Vector2(left_bot_x, 720.0), COL_WHITE, 3.0)


func open_menu(deck_list: Array, discard_list: Array, has_bgm: bool, start_tab: String = "settings", is_lobby_mode: bool = false) -> void:
	_last_deck = deck_list
	_last_discard = discard_list
	_has_bgm_track = has_bgm
	_is_lobby_mode = is_lobby_mode
	_nav_column.visible = not is_lobby_mode
	_sld_bgm.value = GameSettings.bgm_volume
	_sld_sfx.value = GameSettings.sfx_volume
	refresh_labels()
	_switch_tab("settings" if is_lobby_mode else start_tab)
	visible = true

	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	_drawer_node.position.x = DRAWER_HIDDEN_X
	_scrim_alpha = 0.0
	_slide_tween = create_tween()
	_slide_tween.tween_property(_drawer_node, "position:x", DRAWER_TARGET_X, 0.20).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_slide_tween.parallel().tween_property(self, "_scrim_alpha", 1.0, 0.16)
	_drawer_node.queue_redraw()
	queue_redraw()


func close_menu() -> void:
	if not visible:
		return
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	_slide_tween = create_tween()
	_slide_tween.tween_property(_drawer_node, "position:x", DRAWER_HIDDEN_X, 0.15).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	_slide_tween.parallel().tween_property(self, "_scrim_alpha", 0.0, 0.15)
	_slide_tween.tween_callback(func() -> void: visible = false)


func _switch_tab(tab_name: String) -> void:
	_active_tab = tab_name
	_deck_view.visible = (tab_name == "deck")
	_settings_view.visible = (tab_name == "settings")
	_title_lbl.text = GameSettings.text("my_deck") if tab_name == "deck" else GameSettings.text("settings")
	_nav_deck.set_active_tab(tab_name == "deck")
	_nav_settings.set_active_tab(tab_name == "settings")
	if tab_name == "deck":
		_populate_deck_view()


func refresh_labels() -> void:
	_title_lbl.text = GameSettings.text("my_deck") if _active_tab == "deck" else GameSettings.text("settings")
	_nav_resume.set_texts(GameSettings.text("resume"), "")
	_nav_deck.set_texts(GameSettings.text("my_deck"), "")
	_nav_settings.set_texts(GameSettings.text("settings"), "")
	_nav_restart.set_texts(GameSettings.text("restart"), "")
	_nav_lobby.set_texts(GameSettings.text("return_lobby"), "")
	_btn_close_lobby.set_texts("CLOSE" if GameSettings.is_en() else "ĐÓNG", "[ESC]")
	_lbl_bgm_title.text = GameSettings.text("bgm_vol")
	_lbl_bgm_val.text = "%d%%" % int(round(GameSettings.bgm_volume * 100.0))
	_lbl_bgm_hint.text = "" if _has_bgm_track else GameSettings.text("bgm_no_file")
	_lbl_sfx_title.text = GameSettings.text("sfx_vol")
	_lbl_sfx_val.text = "%d%%" % int(round(GameSettings.sfx_volume * 100.0))
	_lbl_lang_title.text = GameSettings.text("language")
	_btn_lang.set_text(GameSettings.text("lang_value"))
	_lbl_compact_title.text = GameSettings.text("compact_label")
	_btn_compact.set_text(_compact_btn_text())
	if _lbl_cutin_title != null:
		_lbl_cutin_title.text = GameSettings.text("cutin_mode_label")
	if _btn_cutin_mode != null:
		_btn_cutin_mode.set_text(GameSettings.get_cutin_mode_label(GameSettings.cutin_mode))
	if _lbl_cutin_piece_title != null:
		_lbl_cutin_piece_title.text = GameSettings.text("cutin_piece_label")
	if _btn_cutin_piece != null:
		_btn_cutin_piece.set_text(GameSettings.get_piece_display_name(GameSettings.cutin_fixed_piece))
	if _cutin_piece_row != null:
		_cutin_piece_row.visible = (GameSettings.cutin_mode == "fixed")
	_lbl_note.text = GameSettings.text("settings_note")
	if _active_tab == "deck":
		_populate_deck_view()


func _compact_btn_text() -> String:
	return GameSettings.text("toggle_on") if GameSettings.compact_mode else GameSettings.text("toggle_off")


func _make_p3r_slider(start_val: float) -> HSlider:
	var sld: HSlider = HSlider.new()
	sld.min_value = 0.0
	sld.max_value = 1.0
	sld.step = 0.05
	sld.value = start_val
	sld.custom_minimum_size = Vector2(0.0, 22.0)
	sld.focus_mode = Control.FOCUS_NONE

	# Sleek angular thin P3R slider track
	var bg_sb: StyleBoxFlat = StyleBoxFlat.new()
	bg_sb.bg_color = Color("#102542")
	bg_sb.border_color = Color("#2a5485")
	bg_sb.set_border_width_all(1)
	bg_sb.content_margin_top = 4
	bg_sb.content_margin_bottom = 4

	var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
	fill_sb.bg_color = COL_CYAN
	fill_sb.content_margin_top = 4
	fill_sb.content_margin_bottom = 4

	var fill_hi_sb: StyleBoxFlat = StyleBoxFlat.new()
	fill_hi_sb.bg_color = COL_WHITE
	fill_hi_sb.content_margin_top = 4
	fill_hi_sb.content_margin_bottom = 4

	sld.add_theme_stylebox_override("slider", bg_sb)
	sld.add_theme_stylebox_override("grabber_area", fill_sb)
	sld.add_theme_stylebox_override("grabber_area_highlight", fill_hi_sb)
	return sld


func _populate_deck_view() -> void:
	for child: Node in _deck_vbox.get_children():
		child.queue_free()

	_add_card_group_section(GameSettings.text("deck_remaining") % _last_deck.size(), _last_deck, COL_CYAN)
	var sp: Control = Control.new()
	sp.custom_minimum_size = Vector2(0.0, 12.0)
	_deck_vbox.add_child(sp)
	_add_card_group_section(GameSettings.text("discard_pile") % _last_discard.size(), _last_discard, COL_DIM)


func _add_card_group_section(header_txt: String, cards: Array, hdr_col: Color) -> void:
	var hdr: Label = _make_label(header_txt, 16, hdr_col, HORIZONTAL_ALIGNMENT_LEFT)
	_deck_vbox.add_child(hdr)
	if cards.is_empty():
		_deck_vbox.add_child(_make_label(GameSettings.text("deck_empty"), 13, COL_DIM, HORIZONTAL_ALIGNMENT_LEFT))
		return

	var counts: Dictionary = {}
	var sample: Dictionary = {}
	for item: Variant in cards:
		var cd: CardData = item as CardData
		if cd == null:
			continue
		if counts.has(cd.id):
			counts[cd.id] = int(counts[cd.id]) + 1
		else:
			counts[cd.id] = 1
			sample[cd.id] = cd

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	_deck_vbox.add_child(grid)

	for key: Variant in sample.keys():
		var cid: String = str(key)
		var cd: CardData = sample[cid] as CardData
		var cnt: int = int(counts[cid])
		grid.add_child(_make_mini_card_tile(cd, cnt))


func _make_mini_card_tile(cd: CardData, count: int) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.custom_minimum_size = Vector2(296.0, 70.0)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color("#0c1f3a")
	sb.border_color = cd.accent_color
	sb.set_border_width_all(2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	p.add_child(hb)

	var cost_lbl: Label = _make_label("%dE" % cd.cost, 18, COL_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	cost_lbl.custom_minimum_size = Vector2(36.0, 0.0)
	hb.add_child(cost_lbl)

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 2)
	hb.add_child(info_vb)
	info_vb.add_child(_make_label(GameSettings.get_card_title(cd.id, cd.title), 13, COL_WHITE, HORIZONTAL_ALIGNMENT_LEFT))
	var desc_flat: String = GameSettings.get_card_desc(cd.id, cd.description).replace("\n", " ")
	var d_lbl: Label = _make_label(desc_flat, 10, COL_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_vb.add_child(d_lbl)

	var c_lbl: Label = _make_label("x%d" % count, 18, COL_CYAN, HORIZONTAL_ALIGNMENT_RIGHT)
	c_lbl.custom_minimum_size = Vector2(32.0, 0.0)
	hb.add_child(c_lbl)
	return p


func _on_bgm_slider(val: float) -> void:
	GameSettings.bgm_volume = val
	_lbl_bgm_val.text = "%d%%" % int(round(val * 100.0))
	GameSettings.save_settings()
	bgm_volume_changed.emit(val)


func _on_sfx_slider(val: float) -> void:
	GameSettings.sfx_volume = val
	_lbl_sfx_val.text = "%d%%" % int(round(val * 100.0))
	GameSettings.save_settings()
	sfx_volume_changed.emit(val)


func _on_lang_pressed() -> void:
	GameSettings.toggle_language()
	GameSettings.save_settings()
	refresh_labels()
	language_changed.emit()


func _on_compact_pressed() -> void:
	GameSettings.compact_mode = not GameSettings.compact_mode
	GameSettings.save_settings()
	_btn_compact.set_text(_compact_btn_text())
	compact_mode_changed.emit(GameSettings.compact_mode)


func _on_cutin_mode_pressed() -> void:
	var modes: Array[String] = GameSettings.get_cutin_modes()
	var idx: int = modes.find(GameSettings.cutin_mode)
	GameSettings.cutin_mode = modes[(idx + 1) % modes.size()]
	GameSettings.save_settings()
	if _btn_cutin_mode != null:
		_btn_cutin_mode.set_text(GameSettings.get_cutin_mode_label(GameSettings.cutin_mode))
	if _cutin_piece_row != null:
		_cutin_piece_row.visible = (GameSettings.cutin_mode == "fixed")


func _on_cutin_piece_pressed() -> void:
	var pieces_list: Array[String] = GameSettings.get_cutin_pieces()
	var idx: int = pieces_list.find(GameSettings.cutin_fixed_piece)
	GameSettings.cutin_fixed_piece = pieces_list[(idx + 1) % pieces_list.size()]
	GameSettings.save_settings()
	if _btn_cutin_piece != null:
		_btn_cutin_piece.set_text(GameSettings.get_piece_display_name(GameSettings.cutin_fixed_piece))


func _make_nav_item(pos: Vector2, txt: String, sub: String, f_sz: int, rib_col: Color) -> P3RMenuItem:
	var item: P3RMenuItem = P3RMenuItem.new()
	item.position = pos
	item.size = Vector2(360.0, 56.0)
	item.configure(txt, sub, f_sz, rib_col, COL_WHITE)
	return item


func _make_label(txt: String, font_sz: int, col: Color, align: HorizontalAlignment) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color("#020712"))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
