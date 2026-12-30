class_name LobbyUI
extends Control

## Authentic Persona 3 Reload (P3R) Main Menu / Lobby:
## Pure boxless angled typography staggered diagonally along the left wing,
## no surrounding panel boxes, crisp title mark on the right, and sleek inline
## IP connect drawer for JOIN.

signal host_requested(use_lan: bool)
signal join_requested(target: String, use_lan: bool)
signal local_requested
signal ai_requested
signal settings_requested
signal quit_requested
signal cancel_requested

const DEFAULT_IP: String = "127.0.0.1"
const DEFAULT_PORT: int = 8910
const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")
const GuideUIScript: GDScript = preload("res://scripts/guide_ui.gd")

var sfx: RetroSFX = null
var use_lan_mode: bool = false

var item_ai: P3RMenuItem = null
var item_host: P3RMenuItem = null
var item_join: P3RMenuItem = null
var item_local: P3RMenuItem = null
var item_settings: P3RMenuItem = null
var item_guide: P3RMenuItem = null
var item_quit: P3RMenuItem = null
var guide_layer: CanvasLayer = null
var guide_ui: Control = null

var join_drawer: Node2D = null
var ip_input: LineEdit = null
var btn_connect: PersonaButton = null
var btn_net_toggle: PersonaButton = null
var btn_download_pc: PersonaButton = null
var room_code_box: Node2D = null
var lbl_room_code: Label = null
var _lbl_room_ttl: Label = null
var _room_ttl_left: float = 0.0
var btn_copy_code: PersonaButton = null
var _cur_room_code: String = ""
var _open_rooms_panel: PersonaPanel = null
var _open_rooms_vbox: VBoxContainer = null
var _lbl_open_rooms_status: Label = null
var _btn_refresh_rooms: PersonaButton = null
var _rooms_http: HTTPRequest = null
var _rooms_poll_timer: float = 0.0
var _rooms_fetching: bool = false
var btn_cancel: PersonaButton = null
var lbl_status: Label = null
var lbl_tip: Label = null
var _quit_overlay: Control = null
var _quit_panel: Node2D = null
var _quit_lbl: Label = null
var _btn_quit_yes: PersonaButton = null
var _btn_quit_no: PersonaButton = null
var _quit_tween: Tween = null
var _wake_overlay: Control = null
var _wake_spinner: Control = null
var _wake_lbl_msg: Label = null
var _wake_lbl_sec: Label = null
var _wake_btn_cancel: PersonaButton = null
var _wake_active: bool = false
var _wake_elapsed: float = 0.0
var _wake_angle: float = 0.0
var _copy_reset_gen: int = 0
var _title_mark: Node2D = null
var _title_time: float = 0.0
var _join_open: bool = false
var _is_waiting: bool = false
var _drawer_tween: Tween = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# PASS so empty-space clicks fall through to LobbyFloatingPieces!
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_ui()


func _process(delta: float) -> void:
	if _wake_active:
		_wake_elapsed += delta
		_wake_angle += delta * 5.2
		if _wake_spinner != null:
			_wake_spinner.queue_redraw()
		if _wake_lbl_sec != null:
			_wake_lbl_sec.text = GameSettings.text("wake_elapsed") % int(floor(_wake_elapsed))
	if not visible:
		return
	if room_code_box != null and room_code_box.visible and _room_ttl_left > 0.0:
		_room_ttl_left = maxf(0.0, _room_ttl_left - delta)
		if _lbl_room_ttl != null:
			var sec_left: int = int(ceil(_room_ttl_left))
			_lbl_room_ttl.text = ("ROOM CODE  //  EXPIRES IN %ds" % sec_left) if GameSettings.is_en() else ("MÃ PHÒNG  //  CHỜ ĐỐI THỦ: %ds" % sec_left)
			_lbl_room_ttl.add_theme_color_override("font_color", Color("#ff2a5f") if sec_left <= 10 else Color("#ffd447"))
	if _join_open and not use_lan_mode and not _is_waiting:
		_rooms_poll_timer += delta
		if _rooms_poll_timer >= 2.5:
			_rooms_poll_timer = 0.0
			_fetch_open_rooms()
	_title_time += delta
	if _title_mark != null:
		_title_mark.position = Vector2(round(930.0 + sin(_title_time * 1.1) * 2.0), round(250.0 + cos(_title_time * 1.4) * 2.0))


func _build_ui() -> void:
	# --- RIGHT WING: ANTI-ALIASED CRISP P3R TITLE MARK (1:1 scale, zero jagged skew!) ---
	var title_mark: Node2D = Node2D.new()
	title_mark.position = Vector2(930.0, 250.0)
	title_mark.rotation = 0.0 # Keep 0 deg — BarlowCondensed-BlackItalic already leans right cleanly!
	title_mark.z_index = 10 # Strictly above floating lobby pieces & decorative shards
	add_child(title_mark)
	_title_mark = title_mark

	var blade_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-248.0, -78.0),
		Vector2(272.0, -90.0),
		Vector2(252.0, 62.0),
		Vector2(-268.0, 74.0),
	])
	var blade_fill: Polygon2D = Polygon2D.new()
	blade_fill.polygon = blade_pts
	blade_fill.color = Color(0.02, 0.11, 0.24, 0.72)
	blade_fill.antialiased = true
	title_mark.add_child(blade_fill)

	var top_slash: Line2D = Line2D.new()
	top_slash.points = PackedVector2Array([Vector2(-276.0, -68.0), Vector2(292.0, -82.0)])
	top_slash.width = 3.0
	top_slash.default_color = Color("#00d8ff")
	top_slash.antialiased = true
	top_slash.begin_cap_mode = Line2D.LINE_CAP_ROUND
	top_slash.end_cap_mode = Line2D.LINE_CAP_ROUND
	title_mark.add_child(top_slash)

	var bot_slash: Line2D = Line2D.new()
	bot_slash.points = PackedVector2Array([Vector2(-254.0, 74.0), Vector2(280.0, 60.0)])
	bot_slash.width = 2.2
	bot_slash.default_color = Color("#ffffff")
	bot_slash.antialiased = true
	bot_slash.begin_cap_mode = Line2D.LINE_CAP_ROUND
	bot_slash.end_cap_mode = Line2D.LINE_CAP_ROUND
	title_mark.add_child(bot_slash)

	# Crisp 1:1 Label nodes for PAWN & DRAW (eliminates rotated draw_string pixelation!)
	var hero_font: Font = GameFontsScript.get_accent_font()
	var body_font: Font = GameFontsScript.get_body_font()

	var lbl_p_red: Label = _make_title_label("PAWN &", 76, Color(1.0, 0.16, 0.37, 0.68), hero_font)
	lbl_p_red.position = Vector2(-244.0, -96.0)
	title_mark.add_child(lbl_p_red)
	var lbl_p_cyan: Label = _make_title_label("PAWN &", 76, Color(0.0, 0.85, 1.0, 0.72), hero_font)
	lbl_p_cyan.position = Vector2(-236.0, -94.0)
	title_mark.add_child(lbl_p_cyan)
	var lbl_p_main: Label = _make_title_label("PAWN &", 76, Color("#ffffff"), hero_font)
	lbl_p_main.position = Vector2(-240.0, -98.0)
	title_mark.add_child(lbl_p_main)

	var lbl_d_red: Label = _make_title_label("DRAW", 96, Color(1.0, 0.16, 0.37, 0.70), hero_font)
	lbl_d_red.position = Vector2(-245.0, -29.0)
	title_mark.add_child(lbl_d_red)
	var lbl_d_dark: Label = _make_title_label("DRAW", 96, Color("#061021"), hero_font)
	lbl_d_dark.position = Vector2(-234.0, -26.0)
	title_mark.add_child(lbl_d_dark)
	var lbl_d_main: Label = _make_title_label("DRAW", 96, Color("#00d8ff"), hero_font)
	lbl_d_main.position = Vector2(-240.0, -32.0)
	title_mark.add_child(lbl_d_main)

	# Smooth anti-aliased white ribbon polygon for CHESS // CARDS // RELOAD
	var tag_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-118.0, 74.0),
		Vector2(130.0, 74.0),
		Vector2(122.0, 100.0),
		Vector2(-126.0, 100.0),
	])
	var tag_ribbon: Polygon2D = Polygon2D.new()
	tag_ribbon.polygon = tag_pts
	tag_ribbon.color = Color("#ffffff")
	tag_ribbon.antialiased = true
	title_mark.add_child(tag_ribbon)

	var lbl_tag: Label = Label.new()
	lbl_tag.text = "CHESS  //  CARDS  //  RELOAD"
	lbl_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_tag.position = Vector2(-126.0, 74.0)
	lbl_tag.size = Vector2(256.0, 26.0)
	lbl_tag.add_theme_font_override("font", body_font)
	lbl_tag.add_theme_font_size_override("font_size", 13)
	lbl_tag.add_theme_color_override("font_color", Color("#061021"))
	title_mark.add_child(lbl_tag)

	title_mark.draw.connect(func() -> void:
		var bp_closed: PackedVector2Array = PackedVector2Array(blade_pts)
		bp_closed.append(blade_pts[0])
		title_mark.draw_polyline(bp_closed, Color(0.0, 0.85, 1.0, 0.34), 1.4, true)
		var tp_closed: PackedVector2Array = PackedVector2Array(tag_pts)
		tp_closed.append(tag_pts[0])
		title_mark.draw_polyline(tp_closed, Color(1.0, 1.0, 1.0, 0.85), 1.2, true)
	)
	title_mark.queue_redraw()

	# --- LEFT WING: STAGGERED DIAGONAL BOXLESS P3R MENU (01 -> 07) ---
	item_ai = _add_menu_item(Vector2(96.0, 114.0), "VS AI", GameSettings.text("sub_ai"), 42, Color("#00d8ff"), "01")
	item_ai.pressed.connect(func() -> void: ai_requested.emit())

	item_host = _add_menu_item(Vector2(114.0, 174.0), "HOST", GameSettings.text("sub_host"), 42, Color("#00d8ff"), "02")
	item_host.pressed.connect(func() -> void:
		_close_join_drawer()
		host_requested.emit(use_lan_mode)
	)

	item_join = _add_menu_item(Vector2(132.0, 234.0), "JOIN", GameSettings.text("sub_join"), 42, Color("#ffffff"), "03")
	item_join.pressed.connect(_toggle_join_drawer)

	item_local = _add_menu_item(Vector2(150.0, 294.0), "LOCAL 2P", GameSettings.text("sub_local"), 42, Color("#00d8ff"), "04")
	item_local.pressed.connect(func() -> void:
		_close_join_drawer()
		local_requested.emit()
	)

	item_settings = _add_menu_item(Vector2(168.0, 354.0), "SETTINGS", GameSettings.text("sub_settings"), 38, Color("#ffd447"), "05")
	item_settings.pressed.connect(func() -> void: settings_requested.emit())

	item_guide = _add_menu_item(Vector2(186.0, 414.0), GameSettings.text("guide_label"), GameSettings.text("sub_guide"), 38, Color("#3dff96"), "06")
	item_guide.pressed.connect(func() -> void:
		_close_join_drawer()
		open_guide()
	)

	item_quit = _add_menu_item(Vector2(204.0, 474.0), GameSettings.text("quit_label"), GameSettings.text("sub_quit"), 38, Color("#ff2a5f"), "07")
	item_quit.rest_color = Color("#ffd5de")
	item_quit.hover_text_color = Color("#ffffff")
	item_quit.visible = not OS.has_feature("web")
	item_quit.pressed.connect(func() -> void:
		_close_join_drawer()
		open_quit_confirm()
	)

	# --- INLINE SLANTED IP STRIP (opens cleanly below PAWN & DRAW logo when JOIN is clicked) ---
	join_drawer = Node2D.new()
	join_drawer.position = Vector2(610.0, 412.0)
	join_drawer.z_index = 12
	join_drawer.visible = false
	add_child(join_drawer)
	join_drawer.draw.connect(func() -> void:
		var poly: PackedVector2Array = PackedVector2Array([
			Vector2(18.0, 0.0),
			Vector2(540.0, 0.0),
			Vector2(522.0, 74.0),
			Vector2(0.0, 74.0),
		])
		var sh: PackedVector2Array = PackedVector2Array([
			poly[0] + Vector2(6.0, 6.0),
			poly[1] + Vector2(6.0, 6.0),
			poly[2] + Vector2(6.0, 6.0),
			poly[3] + Vector2(6.0, 6.0),
		])
		join_drawer.draw_colored_polygon(sh, Color("#00d8ff"))
		join_drawer.draw_colored_polygon(poly, Color("#07152a"))
		var cl: PackedVector2Array = PackedVector2Array(poly)
		cl.append(poly[0])
		join_drawer.draw_polyline(cl, Color("#ffffff"), 2.5, false)
	)

	var jr: HBoxContainer = HBoxContainer.new()
	jr.position = Vector2(28.0, 14.0)
	jr.size = Vector2(486.0, 46.0)
	jr.add_theme_constant_override("separation", 10)
	join_drawer.add_child(jr)

	ip_input = LineEdit.new()
	ip_input.text = ""
	ip_input.placeholder_text = "K7M9P"
	ip_input.max_length = 6
	ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	ip_input.add_theme_font_size_override("font_size", 20)
	ip_input.add_theme_color_override("font_color", Color("#ffffff"))
	ip_input.add_theme_color_override("caret_color", Color("#00d8ff"))
	var sb_ip: StyleBoxFlat = StyleBoxFlat.new()
	sb_ip.bg_color = Color("#061021")
	sb_ip.border_color = Color("#00d8ff")
	sb_ip.set_border_width_all(2)
	sb_ip.content_margin_left = 10
	sb_ip.content_margin_right = 10
	ip_input.add_theme_stylebox_override("normal", sb_ip)
	var sb_ip_f: StyleBoxFlat = sb_ip.duplicate() as StyleBoxFlat
	sb_ip_f.border_color = Color("#ffffff")
	ip_input.add_theme_stylebox_override("focus", sb_ip_f)
	ip_input.text_changed.connect(func(new_txt: String) -> void:
		if not use_lan_mode:
			var up: String = new_txt.to_upper()
			if up != new_txt:
				var caret: int = ip_input.caret_column
				ip_input.text = up
				ip_input.caret_column = caret
	)
	jr.add_child(ip_input)

	btn_connect = PersonaButton.new()
	btn_connect.custom_minimum_size = Vector2(180.0, 46.0)
	btn_connect.size = Vector2(180.0, 46.0)
	btn_connect.configure("CONNECT  ▶", Color("#00d8ff"), Color("#061021"), Color("#ffffff"), Color("#ffffff"), Color("#061021"), Color("#00d8ff"), Color("#040b15"), 15, 10.0)
	btn_connect.pressed.connect(_on_connect_pressed)
	jr.add_child(btn_connect)

	# --- OPEN ROOMS BROWSER (right below room code input inside join_drawer) ---
	_open_rooms_panel = PersonaPanel.new()
	_open_rooms_panel.position = Vector2(0.0, 84.0)
	_open_rooms_panel.size = Vector2(540.0, 146.0)
	_open_rooms_panel.configure(Color("#07152a"), Color("#00d8ff"), Color("#1a3b68"), Color("#00d8ff"), 12.0, Vector2(6.0, 6.0), false)
	join_drawer.add_child(_open_rooms_panel)

	var or_hdr: HBoxContainer = HBoxContainer.new()
	or_hdr.position = Vector2(22.0, 10.0)
	or_hdr.size = Vector2(496.0, 28.0)
	_open_rooms_panel.add_child(or_hdr)

	var or_title: Label = _make_label("PHÒNG ĐANG MỞ (TỰ CẬP NHẬT)", 12, Color("#00d8ff"), HORIZONTAL_ALIGNMENT_LEFT)
	or_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	or_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	or_hdr.add_child(or_title)

	_btn_refresh_rooms = PersonaButton.new()
	_btn_refresh_rooms.custom_minimum_size = Vector2(108.0, 26.0)
	_btn_refresh_rooms.size = Vector2(108.0, 26.0)
	_btn_refresh_rooms.configure("↻ LÀM MỚI", Color("#0d2244"), Color("#00d8ff"), Color("#00d8ff"), Color("#00d8ff"), Color("#061021"), Color("#ffffff"), Color("#040b15"), 11, 6.0)
	_btn_refresh_rooms.pressed.connect(func() -> void:
		_fetch_open_rooms()
	)
	or_hdr.add_child(_btn_refresh_rooms)

	var or_scroll: ScrollContainer = ScrollContainer.new()
	or_scroll.position = Vector2(22.0, 42.0)
	or_scroll.size = Vector2(496.0, 94.0)
	or_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_open_rooms_panel.add_child(or_scroll)

	_open_rooms_vbox = VBoxContainer.new()
	_open_rooms_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_open_rooms_vbox.add_theme_constant_override("separation", 6)
	or_scroll.add_child(_open_rooms_vbox)

	_lbl_open_rooms_status = _make_label("Đang tìm phòng đang mở...", 12, Color("#9fd0f5"), HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_open_rooms_status.custom_minimum_size = Vector2(480.0, 40.0)
	_lbl_open_rooms_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_open_rooms_vbox.add_child(_lbl_open_rooms_status)

	_rooms_http = HTTPRequest.new()
	_rooms_http.timeout = 10.0
	_rooms_http.request_completed.connect(_on_open_rooms_http_completed)
	add_child(_rooms_http)

	# --- ROOM CODE DISPLAY BOX (shown to Host while waiting on Relay!) ---
	room_code_box = Node2D.new()
	room_code_box.position = Vector2(610.0, 412.0)
	room_code_box.z_index = 12
	room_code_box.visible = false
	add_child(room_code_box)
	room_code_box.draw.connect(func() -> void:
		var rpoly: PackedVector2Array = PackedVector2Array([
			Vector2(18.0, 0.0),
			Vector2(540.0, 0.0),
			Vector2(522.0, 88.0),
			Vector2(0.0, 88.0),
		])
		var rsh: PackedVector2Array = PackedVector2Array([
			rpoly[0] + Vector2(6.0, 6.0),
			rpoly[1] + Vector2(6.0, 6.0),
			rpoly[2] + Vector2(6.0, 6.0),
			rpoly[3] + Vector2(6.0, 6.0),
		])
		room_code_box.draw_colored_polygon(rsh, Color("#ffd447"))
		room_code_box.draw_colored_polygon(rpoly, Color("#07152a"))
		var rcl: PackedVector2Array = PackedVector2Array(rpoly)
		rcl.append(rpoly[0])
		room_code_box.draw_polyline(rcl, Color("#00d8ff"), 2.5, false)
	)
	_lbl_room_ttl = _make_label("MÃ PHÒNG  //  CHỜ ĐỐI THỦ: 30s", 12, Color("#ffd447"), HORIZONTAL_ALIGNMENT_LEFT)
	_lbl_room_ttl.position = Vector2(36.0, 10.0)
	_lbl_room_ttl.size = Vector2(300.0, 22.0)
	room_code_box.add_child(_lbl_room_ttl)

	lbl_room_code = _make_label("-----", 38, Color("#ffd447"), HORIZONTAL_ALIGNMENT_LEFT)
	lbl_room_code.add_theme_font_override("font", GameFontsScript.get_accent_font())
	lbl_room_code.position = Vector2(36.0, 30.0)
	lbl_room_code.size = Vector2(290.0, 50.0)
	room_code_box.add_child(lbl_room_code)

	btn_copy_code = PersonaButton.new()
	btn_copy_code.position = Vector2(342.0, 22.0)
	btn_copy_code.size = Vector2(162.0, 44.0)
	btn_copy_code.configure(GameSettings.text("copy_code"), Color("#00d8ff"), Color("#061021"), Color("#ffffff"), Color("#ffffff"), Color("#061021"), Color("#00d8ff"), Color("#040b15"), 15, 10.0)
	btn_copy_code.pressed.connect(_on_copy_room_code_pressed)
	room_code_box.add_child(btn_copy_code)

	# --- SUBTLE ONLINE/LAN TOGGLE (hidden on Web HTML5 where ENet is unsupported) ---
	btn_net_toggle = PersonaButton.new()
	btn_net_toggle.position = Vector2(64.0, 600.0)
	btn_net_toggle.size = Vector2(246.0, 34.0)
	btn_net_toggle.configure("ONLINE: MÃ PHÒNG", Color("#0d2244"), Color("#00d8ff"), Color("#00d8ff"), Color("#00d8ff"), Color("#061021"), Color("#ffffff"), Color("#040b15"), 12, 8.0)
	btn_net_toggle.visible = not OS.has_feature("web")
	btn_net_toggle.pressed.connect(_on_net_toggle_pressed)
	add_child(btn_net_toggle)

	# --- DOWNLOAD PC VERSION BUTTON (shown on Web HTML5 in the empty slot above status) ---
	btn_download_pc = PersonaButton.new()
	btn_download_pc.position = Vector2(64.0, 594.0)
	btn_download_pc.size = Vector2(268.0, 38.0)
	btn_download_pc.configure("⬇ TẢI BẢN PC (.EXE)", Color("#0d2244"), Color("#ffd447"), Color("#ffd447"), Color("#ffd447"), Color("#061021"), Color("#ffffff"), Color("#040b15"), 13, 10.0)
	btn_download_pc.visible = OS.has_feature("web")
	btn_download_pc.pressed.connect(func() -> void:
		if sfx != null:
			sfx.play("select", 0.03)
		OS.shell_open("https://github.com/qagnginngom/pawn-and-draw/releases/latest/download/PawnAndDraw-Windows.zip")
		set_status("Đang tải bản PC (PawnAndDraw-Windows.zip)... Giải nén và chạy PawnAndDraw.exe!", Color("#ffd447"), false)
	)
	add_child(btn_download_pc)

	# --- BOTTOM SLANTED STATUS LINE ---
	var status_row: HBoxContainer = HBoxContainer.new()
	status_row.position = Vector2(64.0, 644.0)
	status_row.size = Vector2(1152.0, 48.0)
	status_row.add_theme_constant_override("separation", 18)
	add_child(status_row)

	lbl_status = _make_label(GameSettings.text("lobby_hint"), 14, Color("#c7e7ff"), HORIZONTAL_ALIGNMENT_LEFT)
	lbl_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_row.add_child(lbl_status)

	btn_cancel = PersonaButton.new()
	btn_cancel.custom_minimum_size = Vector2(198.0, 40.0)
	btn_cancel.size = Vector2(198.0, 40.0)
	btn_cancel.configure(GameSettings.text("lobby_cancel"), Color("#ff2e55"), Color("#ffffff"), Color("#ffffff"), Color("#ffffff"), Color("#061021"), Color("#ff2e55"), Color("#040b15"), 13, 10.0)
	btn_cancel.visible = false
	btn_cancel.pressed.connect(func() -> void: cancel_requested.emit())
	status_row.add_child(btn_cancel)

	# Subtle tip in bottom-right corner inviting players to pop floating pieces!
	lbl_tip = _make_label(GameSettings.text("lobby_tip"), 12, Color(0.0, 0.85, 1.0, 0.82), HORIZONTAL_ALIGNMENT_RIGHT)
	lbl_tip.position = Vector2(760.0, 612.0)
	lbl_tip.size = Vector2(456.0, 28.0)
	add_child(lbl_tip)

	_build_quit_confirm_overlay()
	_build_wake_server_overlay()

	# Dedicated CanvasLayer strictly above ALL Lobby elements (layer 15, title_mark z=10, floating pieces z=2).
	guide_layer = CanvasLayer.new()
	guide_layer.name = "GuideLayer"
	guide_layer.layer = 50
	guide_layer.visible = false
	add_child(guide_layer)

	guide_ui = GuideUIScript.new()
	guide_ui.sfx = sfx
	guide_ui.closed.connect(func() -> void:
		if guide_layer != null:
			guide_layer.visible = false
	)
	guide_layer.add_child(guide_ui)
	visibility_changed.connect(func() -> void:
		if not visible:
			close_guide()
	)


func configure_guide_rules(turn_limit: float, start_e: int, max_e: int, hand_sz: int) -> void:
	if guide_ui != null:
		guide_ui.sfx = sfx
		guide_ui.configure_rules(turn_limit, start_e, max_e, hand_sz)


func is_guide_open() -> bool:
	return guide_ui != null and guide_ui.visible


func open_guide(start_tab: int = 0, online_clock_live: bool = false, allow_in_match: bool = false) -> void:
	if guide_ui == null:
		return
	if not allow_in_match and _is_waiting:
		return
	guide_ui.sfx = sfx
	if guide_layer != null:
		guide_layer.visible = true
	guide_ui.open_guide(start_tab, online_clock_live)


func close_guide() -> void:
	if guide_ui != null and guide_ui.visible:
		guide_ui.close_guide()
	if guide_layer != null:
		guide_layer.visible = false


func _on_copy_room_code_pressed() -> void:
	if _cur_room_code == "":
		return
	var copied: bool = false
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(_cur_room_code)
		copied = true
	if btn_copy_code != null:
		btn_copy_code.set_text(GameSettings.text("copied_code") if copied else _cur_room_code)
	if sfx != null:
		sfx.play("select", 0.03)
	_copy_reset_gen += 1
	var my_gen: int = _copy_reset_gen
	get_tree().create_timer(1.5).timeout.connect(func() -> void:
		if my_gen == _copy_reset_gen and btn_copy_code != null and is_instance_valid(btn_copy_code):
			btn_copy_code.set_text(GameSettings.text("copy_code"))
	)


func _build_wake_server_overlay() -> void:
	_wake_overlay = Control.new()
	_wake_overlay.position = Vector2.ZERO
	_wake_overlay.size = Vector2(1280.0, 720.0)
	_wake_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_wake_overlay.z_index = 40
	_wake_overlay.visible = false
	add_child(_wake_overlay)

	var scrim: ColorRect = ColorRect.new()
	scrim.position = Vector2.ZERO
	scrim.size = Vector2(1280.0, 720.0)
	scrim.color = Color(0.02, 0.05, 0.11, 0.80)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_wake_overlay.add_child(scrim)

	var card: PersonaPanel = PersonaPanel.new()
	card.position = Vector2(360.0, 244.0)
	card.custom_minimum_size = Vector2(560.0, 232.0)
	card.size = Vector2(560.0, 232.0)
	card.configure(Color("#081428"), Color("#00d8ff"), Color("#1a3b68"), Color("#00d8ff"), 16.0, Vector2(8.0, 8.0), true)
	_wake_overlay.add_child(card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.position = Vector2(34.0, 22.0)
	vb.size = Vector2(492.0, 188.0)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var spin_wrap: CenterContainer = CenterContainer.new()
	vb.add_child(spin_wrap)
	_wake_spinner = Control.new()
	_wake_spinner.custom_minimum_size = Vector2(48.0, 48.0)
	_wake_spinner.draw.connect(func() -> void:
		var c: Vector2 = _wake_spinner.size * 0.5
		_wake_spinner.draw_arc(c, 18.0, 0.0, TAU, 28, Color(0.0, 0.85, 1.0, 0.22), 4.0, true)
		_wake_spinner.draw_arc(c, 18.0, _wake_angle, _wake_angle + PI * 1.15, 24, Color("#00d8ff"), 4.2, true)
	)
	spin_wrap.add_child(_wake_spinner)

	_wake_lbl_msg = _make_label(GameSettings.text("wake_server_msg"), 15, Color("#ffffff"), HORIZONTAL_ALIGNMENT_CENTER)
	_wake_lbl_msg.add_theme_font_override("font", GameFontsScript.get_body_font())
	_wake_lbl_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_wake_lbl_msg)

	_wake_lbl_sec = _make_label(GameSettings.text("wake_elapsed") % 0, 16, Color("#ffd447"), HORIZONTAL_ALIGNMENT_CENTER)
	_wake_lbl_sec.add_theme_font_override("font", GameFontsScript.get_display_font())
	vb.add_child(_wake_lbl_sec)

	var btn_wrap: CenterContainer = CenterContainer.new()
	vb.add_child(btn_wrap)
	_wake_btn_cancel = PersonaButton.new()
	_wake_btn_cancel.custom_minimum_size = Vector2(180.0, 40.0)
	_wake_btn_cancel.size = Vector2(180.0, 40.0)
	_wake_btn_cancel.configure(GameSettings.text("lobby_cancel"), Color("#ff2a5f"), Color("#ffffff"), Color("#ffffff"), Color("#ffffff"), Color("#061021"), Color("#ff2a5f"), Color("#040b15"), 14, 10.0)
	_wake_btn_cancel.pressed.connect(func() -> void:
		hide_wake_overlay()
		cancel_requested.emit()
	)
	btn_wrap.add_child(_wake_btn_cancel)


func show_wake_overlay() -> void:
	_wake_active = true
	_wake_elapsed = 0.0
	if _wake_lbl_msg != null:
		_wake_lbl_msg.text = GameSettings.text("wake_server_msg")
	if _wake_lbl_sec != null:
		_wake_lbl_sec.text = GameSettings.text("wake_elapsed") % 0
	if _wake_btn_cancel != null:
		_wake_btn_cancel.set_text(GameSettings.text("lobby_cancel"))
	if _wake_overlay != null:
		_wake_overlay.visible = true
		_wake_overlay.move_to_front()


func hide_wake_overlay() -> void:
	_wake_active = false
	if _wake_overlay != null:
		_wake_overlay.visible = false


func _build_quit_confirm_overlay() -> void:
	_quit_overlay = Control.new()
	_quit_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_quit_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_quit_overlay.visible = false
	add_child(_quit_overlay)

	var scrim: ColorRect = ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.04, 0.09, 0.68)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quit_overlay.add_child(scrim)

	_quit_panel = Node2D.new()
	_quit_panel.position = Vector2(640.0, 360.0)
	_quit_overlay.add_child(_quit_panel)
	_quit_panel.draw.connect(func() -> void:
		var poly: PackedVector2Array = PackedVector2Array([
			Vector2(-248.0, -96.0),
			Vector2(268.0, -108.0),
			Vector2(246.0, 96.0),
			Vector2(-270.0, 108.0),
		])
		var sh: PackedVector2Array = PackedVector2Array([
			poly[0] + Vector2(10.0, 10.0),
			poly[1] + Vector2(10.0, 10.0),
			poly[2] + Vector2(10.0, 10.0),
			poly[3] + Vector2(10.0, 10.0),
		])
		_quit_panel.draw_colored_polygon(sh, Color("#ff2a5f"))
		_quit_panel.draw_colored_polygon(poly, Color("#061021"))
		var cl: PackedVector2Array = PackedVector2Array(poly)
		cl.append(poly[0])
		_quit_panel.draw_polyline(cl, Color("#ffffff"), 3.0, false)
		# Crisp red warning accent stripe at top
		var stripe: PackedVector2Array = PackedVector2Array([
			Vector2(-240.0, -92.0),
			Vector2(260.0, -104.0),
			Vector2(256.0, -82.0),
			Vector2(-244.0, -70.0),
		])
		_quit_panel.draw_colored_polygon(stripe, Color("#ff2a5f"))
	)

	_quit_lbl = _make_label(GameSettings.text("quit_confirm_msg"), 24, Color("#ffffff"), HORIZONTAL_ALIGNMENT_CENTER)
	_quit_lbl.add_theme_font_override("font", GameFontsScript.get_body_font())
	_quit_lbl.position = Vector2(-232.0, -54.0)
	_quit_lbl.size = Vector2(464.0, 56.0)
	_quit_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_quit_panel.add_child(_quit_lbl)

	_btn_quit_yes = PersonaButton.new()
	_btn_quit_yes.position = Vector2(-194.0, 18.0)
	_btn_quit_yes.size = Vector2(174.0, 50.0)
	_btn_quit_yes.rotation = -0.05
	_btn_quit_yes.configure(GameSettings.text("quit_yes"), Color("#ff2a5f"), Color("#ffffff"), Color("#ffffff"), Color("#ffffff"), Color("#061021"), Color("#ff2a5f"), Color("#040b15"), 17, 12.0)
	_btn_quit_yes.pressed.connect(func() -> void:
		if sfx != null:
			sfx.play("select", 0.03)
		close_quit_confirm()
		quit_requested.emit()
	)
	_quit_panel.add_child(_btn_quit_yes)

	_btn_quit_no = PersonaButton.new()
	_btn_quit_no.position = Vector2(20.0, 14.0)
	_btn_quit_no.size = Vector2(174.0, 50.0)
	_btn_quit_no.rotation = -0.05
	_btn_quit_no.configure(GameSettings.text("quit_no"), Color("#00d8ff"), Color("#061021"), Color("#ffffff"), Color("#ffffff"), Color("#061021"), Color("#00d8ff"), Color("#040b15"), 17, 12.0)
	_btn_quit_no.pressed.connect(func() -> void:
		if sfx != null:
			sfx.play("hover", 0.03)
		close_quit_confirm()
	)
	_quit_panel.add_child(_btn_quit_no)


func is_quit_confirm_open() -> bool:
	return _quit_overlay != null and _quit_overlay.visible


func open_quit_confirm() -> void:
	if _quit_overlay == null or _is_waiting:
		return
	refresh_language()
	_quit_overlay.visible = true
	_quit_panel.position = Vector2(780.0, 360.0)
	_quit_panel.modulate.a = 0.0
	_quit_panel.scale = Vector2(0.92, 0.92)
	_quit_panel.queue_redraw()
	if _quit_tween != null and _quit_tween.is_valid():
		_quit_tween.kill()
	_quit_tween = create_tween()
	_quit_tween.set_ignore_time_scale(true)
	_quit_tween.tween_property(_quit_panel, "position:x", 640.0, 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_quit_tween.parallel().tween_property(_quit_panel, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_quit_tween.parallel().tween_property(_quit_panel, "modulate:a", 1.0, 0.12)


func close_quit_confirm() -> void:
	if _quit_overlay == null or not _quit_overlay.visible:
		return
	if _quit_tween != null and _quit_tween.is_valid():
		_quit_tween.kill()
	_quit_overlay.visible = false


func _add_menu_item(pos: Vector2, title: String, sub: String, f_sz: int, rib_col: Color, idx_tag: String = "") -> P3RMenuItem:
	var item: P3RMenuItem = P3RMenuItem.new()
	item.position = pos
	item.size = Vector2(560.0, 66.0)
	item.configure(title, sub, f_sz, rib_col, Color("#eaf6ff"), idx_tag)
	item.mouse_entered.connect(func() -> void:
		if not item.disabled and sfx != null:
			sfx.play("hover", 0.04)
	)
	item.pressed.connect(func() -> void:
		if not item.disabled and sfx != null:
			sfx.play("select", 0.03)
	)
	add_child(item)
	return item


func _toggle_join_drawer() -> void:
	if _is_waiting:
		return
	if _join_open:
		_close_join_drawer()
	else:
		_join_open = true
		join_drawer.visible = true
		join_drawer.position.x = 680.0
		join_drawer.modulate.a = 0.0
		if _drawer_tween != null and _drawer_tween.is_valid():
			_drawer_tween.kill()
		_drawer_tween = create_tween()
		_drawer_tween.tween_property(join_drawer, "position:x", 610.0, 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_drawer_tween.parallel().tween_property(join_drawer, "modulate:a", 1.0, 0.14)
		join_drawer.queue_redraw()
		item_join.set_active_tab(true)
		if _open_rooms_panel != null:
			_open_rooms_panel.visible = not use_lan_mode
		_rooms_poll_timer = 0.0
		if not use_lan_mode:
			_fetch_open_rooms()


func _close_join_drawer() -> void:
	_join_open = false
	item_join.set_active_tab(false)
	if join_drawer != null:
		join_drawer.visible = false


func _fetch_open_rooms() -> void:
	if _rooms_http == null or _rooms_fetching or use_lan_mode:
		return
	_rooms_fetching = true
	if _open_rooms_vbox != null and _open_rooms_vbox.get_child_count() == 0:
		_set_open_rooms_message("Đang tải danh sách phòng...")
	var err: Error = _rooms_http.request("https://pawn-and-draw-relay.onrender.com/rooms")
	if err != OK:
		_rooms_fetching = false
		_set_open_rooms_message("Không thể tải danh sách phòng. Thử lại sau.")


func _set_open_rooms_message(msg: String) -> void:
	if _open_rooms_vbox == null:
		return
	for ch: Node in _open_rooms_vbox.get_children():
		ch.queue_free()
	var lbl: Label = _make_label(msg, 12, Color("#9fd0f5"), HORIZONTAL_ALIGNMENT_CENTER)
	lbl.custom_minimum_size = Vector2(480.0, 48.0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_open_rooms_vbox.add_child(lbl)


func _on_open_rooms_http_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_rooms_fetching = false
	if not _join_open or use_lan_mode:
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_set_open_rooms_message("Máy chủ đang đánh thức... Bấm LÀM MỚI sau vài giây.")
		return
	var txt: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		_set_open_rooms_message("Chưa có phòng nào đang mở.")
		return
	var d: Dictionary = parsed as Dictionary
	var rooms_raw: Variant = d.get("rooms", [])
	if not (rooms_raw is Array):
		_set_open_rooms_message("Chưa có phòng nào đang mở.")
		return
	var rooms_arr: Array = rooms_raw as Array
	if rooms_arr.is_empty():
		_set_open_rooms_message("Chưa có phòng nào đang mở — bấm HOST để tạo phòng (30s)!")
		return
	if _open_rooms_vbox == null:
		return
	for ch: Node in _open_rooms_vbox.get_children():
		ch.queue_free()
	for item_v: Variant in rooms_arr:
		if not (item_v is Dictionary):
			continue
		var item_d: Dictionary = item_v as Dictionary
		var r_code: String = str(item_d.get("code", "")).to_upper()
		var r_sec: int = int(item_d.get("remainingSec", 0))
		if r_code == "":
			continue
		var row: HBoxContainer = HBoxContainer.new()
		row.custom_minimum_size = Vector2(480.0, 34.0)
		row.add_theme_constant_override("separation", 10)
		_open_rooms_vbox.add_child(row)

		var lbl_c: Label = _make_label("PHÒNG  %s" % r_code, 16, Color("#ffd447"), HORIZONTAL_ALIGNMENT_LEFT)
		lbl_c.add_theme_font_override("font", GameFontsScript.get_accent_font())
		lbl_c.custom_minimum_size = Vector2(180.0, 34.0)
		lbl_c.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(lbl_c)

		var lbl_t: Label = _make_label("Còn %ds" % maxi(1, r_sec), 13, Color("#ff2a5f") if r_sec <= 10 else Color("#9fd0f5"), HORIZONTAL_ALIGNMENT_LEFT)
		lbl_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl_t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(lbl_t)

		var btn_go: PersonaButton = PersonaButton.new()
		btn_go.custom_minimum_size = Vector2(118.0, 32.0)
		btn_go.size = Vector2(118.0, 32.0)
		btn_go.configure("VÀO  ▶", Color("#00d8ff"), Color("#061021"), Color("#ffffff"), Color("#ffffff"), Color("#061021"), Color("#00d8ff"), Color("#040b15"), 13, 8.0)
		var join_code_cap: String = r_code
		btn_go.pressed.connect(func() -> void:
			_close_join_drawer()
			join_requested.emit(join_code_cap, false)
		)
		row.add_child(btn_go)


func _on_net_toggle_pressed() -> void:
	if _is_waiting or OS.has_feature("web"):
		return
	use_lan_mode = not use_lan_mode
	if use_lan_mode:
		btn_net_toggle.set_text("LAN: ENet IP")
		ip_input.max_length = 45
		ip_input.placeholder_text = "127.0.0.1"
		ip_input.text = DEFAULT_IP
	else:
		btn_net_toggle.set_text("ONLINE: MÃ PHÒNG")
		ip_input.max_length = 6
		ip_input.placeholder_text = "K7M9P"
		ip_input.text = ""
	if sfx != null:
		sfx.play("select", 0.03)


func show_room_code(code: String, ttl_sec: int = 30) -> void:
	_cur_room_code = code.to_upper()
	_room_ttl_left = float(maxi(1, ttl_sec))
	if lbl_room_code != null:
		lbl_room_code.text = _cur_room_code
	if _lbl_room_ttl != null:
		_lbl_room_ttl.text = ("ROOM CODE  //  EXPIRES IN %ds" % ttl_sec) if GameSettings.is_en() else ("MÃ PHÒNG  //  CHỜ ĐỐI THỦ: %ds" % ttl_sec)
		_lbl_room_ttl.add_theme_color_override("font_color", Color("#ffd447"))
	if btn_copy_code != null:
		btn_copy_code.set_text(GameSettings.text("copy_code"))
	if room_code_box != null:
		room_code_box.visible = true
		room_code_box.queue_redraw()


func hide_room_code() -> void:
	_cur_room_code = ""
	_room_ttl_left = 0.0
	if room_code_box != null:
		room_code_box.visible = false


func _on_connect_pressed() -> void:
	var val: String = ip_input.text.strip_edges()
	if use_lan_mode:
		if val == "":
			val = DEFAULT_IP
			ip_input.text = DEFAULT_IP
		_close_join_drawer()
		join_requested.emit(val, true)
	else:
		val = val.to_upper()
		if val.length() < 4:
			set_status("Vui lòng nhập mã phòng 4–6 ký tự!", Color("#ff2a5f"), false)
			if sfx != null:
				sfx.play("error", 0.04)
			return
		_close_join_drawer()
		join_requested.emit(val, false)


func set_status(msg: String, col: Color, waiting: bool = false) -> void:
	lbl_status.text = msg
	lbl_status.add_theme_color_override("font_color", col)
	_is_waiting = waiting
	item_ai.set_disabled(waiting)
	item_host.set_disabled(waiting)
	item_join.set_disabled(waiting)
	item_local.set_disabled(waiting)
	item_settings.set_disabled(waiting)
	if item_guide != null:
		item_guide.set_disabled(waiting)
	if item_quit != null:
		item_quit.set_disabled(waiting)
	if btn_net_toggle != null:
		btn_net_toggle.set_disabled(waiting)
	if ip_input != null:
		ip_input.editable = not waiting
	btn_cancel.visible = waiting
	if waiting:
		_close_join_drawer()
		close_quit_confirm()
		close_guide()
	else:
		hide_room_code()
		hide_wake_overlay()


func reset_idle(msg: String = "") -> void:
	hide_wake_overlay()
	var shown: String = msg if msg != "" else GameSettings.text("lobby_hint")
	set_status(shown, Color("#c7e7ff"), false)


func refresh_language() -> void:
	item_ai.set_texts("VS AI", GameSettings.text("sub_ai"))
	item_host.set_texts("HOST", GameSettings.text("sub_host"))
	item_join.set_texts("JOIN", GameSettings.text("sub_join"))
	item_local.set_texts("LOCAL 2P", GameSettings.text("sub_local"))
	item_settings.set_texts("SETTINGS", GameSettings.text("sub_settings"))
	if item_guide != null:
		item_guide.set_texts(GameSettings.text("guide_label"), GameSettings.text("sub_guide"))
	if guide_ui != null:
		guide_ui.refresh_language()
	if item_quit != null:
		item_quit.set_texts(GameSettings.text("quit_label"), GameSettings.text("sub_quit"))
	if _quit_lbl != null:
		_quit_lbl.text = GameSettings.text("quit_confirm_msg")
	if _btn_quit_yes != null:
		_btn_quit_yes.set_text(GameSettings.text("quit_yes"))
	if _btn_quit_no != null:
		_btn_quit_no.set_text(GameSettings.text("quit_no"))
	btn_cancel.set_text(GameSettings.text("lobby_cancel"))
	if btn_copy_code != null:
		btn_copy_code.set_text(GameSettings.text("copy_code"))
	if _wake_lbl_msg != null:
		_wake_lbl_msg.text = GameSettings.text("wake_server_msg")
	if _wake_btn_cancel != null:
		_wake_btn_cancel.set_text(GameSettings.text("lobby_cancel"))
	if lbl_tip != null:
		lbl_tip.text = GameSettings.text("lobby_tip")
	if not _is_waiting:
		lbl_status.text = GameSettings.text("lobby_hint")


func _make_title_label(txt: String, font_sz: int, col: Color, font_res: Font) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.size = Vector2(480.0, float(font_sz) * 1.25)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font_res)
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _make_label(txt: String, font_sz: int, col: Color, align: HorizontalAlignment) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color("#030812"))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l
