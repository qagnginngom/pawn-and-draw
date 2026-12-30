class_name GuideUI
extends Control

## Persona-styled 4-Tab HOW TO PLAY / HƯỚNG DẪN modal overlay for Pawn & Draw.
## - Uses PRESET_FULL_RECT root + full-screen ColorRect scrim + CenterContainer
##   so the modal stays perfectly centered at ANY viewport size (1280x720, 990x557, etc.).
## - Tab 2 (LÁ BÀI / CARDS) builds dynamically from CardLibrary.build_deck() (CardData Resources)
##   so adding/editing cards automatically reflects here!
## - Tab 1 reads live rule constants (TURN_TIME_LIMIT, START_ENERGY, MAX_ENERGY, HAND_SIZE).
## - Anti-aliased GLES3-safe Polygon2D / Line2D (zero reliance on 2D MSAA).
## - Uses all 3 font roles:
##     * BarlowCondensed-BlackItalic -> modal title (0 deg extra skew)
##     * BarlowCondensed-Bold        -> tabs, card names, numbers, Close button
##     * ChakraPetch-SemiBold        -> descriptions & readable Vietnamese text
## Strictly typed GDScript (zero := operator).

signal closed

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")
const CardUIScript: GDScript = preload("res://scripts/card_ui.gd")

const COL_NAVY: Color = Color("#061021")
const COL_PANEL: Color = Color("#0a1830")
const COL_CYAN: Color = Color("#00d8ff")
const COL_RED: Color = Color("#ff2a5f")
const COL_GOLD: Color = Color("#ffd447")
const COL_GREEN: Color = Color("#3dff96")
const COL_WHITE: Color = Color("#ffffff")
const COL_DIM: Color = Color("#a8c7e8")

const SHADOW_PAD: float = 8.0
const HEADER_H: float = 84.0

var turn_time_limit: float = 50.0
var start_energy: int = 2
var max_energy: int = 10
var hand_size: int = 4

var _active_tab: int = 0
var _online_clock_live: bool = false
var _panel_w: float = 1000.0
var _panel_h: float = 588.0

var _scrim: ColorRect = null
var _center: CenterContainer = null
var _panel_root: Control = null
var _sh_poly: Polygon2D = null
var _bg_poly: Polygon2D = null
var _border_line: Line2D = null
var _top_bar: Polygon2D = null
var _slash_line: Line2D = null

var _lbl_title: Label = null
var _lbl_sub: Label = null
var _tab_btns: Array[PersonaButton] = []
var _btn_close: PersonaButton = null
var _scroll: ScrollContainer = null
var _content_vbox: VBoxContainer = null
var _open_tween: Tween = null
var sfx: RetroSFX = null


func configure_rules(p_turn_limit: float, p_start_e: int, p_max_e: int, p_hand_sz: int) -> void:
	turn_time_limit = p_turn_limit
	start_energy = p_start_e
	max_energy = p_max_e
	hand_size = p_hand_sz
	if _content_vbox != null and visible:
		_render_tab(_active_tab)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.size_changed.connect(_on_viewport_size_changed)
	_apply_responsive_layout()
	call_deferred("_apply_responsive_layout")


func _on_viewport_size_changed() -> void:
	_apply_responsive_layout()


func _build_ui() -> void:
	# Full-screen semi-transparent scrim — blocks hover/clicks to Lobby underneath & closes on outside click.
	_scrim = ColorRect.new()
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.color = Color(0.02, 0.05, 0.10, 0.75)
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_scrim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				close_guide()
	)
	add_child(_scrim)

	# CenterContainer guarantees mathematically centered placement at ANY viewport resolution.
	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)

	# Panel root lives inside CenterContainer — NO manual position or negative offsets!
	_panel_root = Control.new()
	_panel_root.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel_root.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_panel_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_center.add_child(_panel_root)

	# Anti-aliased slanted polygons drawn in local coords (0.._panel_w, 0.._panel_h).
	_sh_poly = Polygon2D.new()
	_sh_poly.color = COL_CYAN
	_sh_poly.antialiased = true
	_panel_root.add_child(_sh_poly)

	_bg_poly = Polygon2D.new()
	_bg_poly.color = COL_PANEL
	_bg_poly.antialiased = true
	_panel_root.add_child(_bg_poly)

	_border_line = Line2D.new()
	_border_line.width = 2.6
	_border_line.default_color = COL_WHITE
	_border_line.antialiased = true
	_panel_root.add_child(_border_line)

	_top_bar = Polygon2D.new()
	_top_bar.color = Color(0.03, 0.09, 0.19, 0.96)
	_top_bar.antialiased = true
	_panel_root.add_child(_top_bar)

	_slash_line = Line2D.new()
	_slash_line.width = 2.4
	_slash_line.default_color = COL_CYAN
	_slash_line.antialiased = true
	_panel_root.add_child(_slash_line)

	# Hero Title (BarlowCondensed-BlackItalic — 0 deg extra rotation!)
	_lbl_title = Label.new()
	_lbl_title.add_theme_font_override("font", GameFontsScript.get_accent_font())
	_lbl_title.add_theme_font_size_override("font_size", 38)
	_lbl_title.add_theme_color_override("font_color", COL_WHITE)
	_lbl_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panel_root.add_child(_lbl_title)

	_lbl_sub = Label.new()
	_lbl_sub.add_theme_font_override("font", GameFontsScript.get_body_font())
	_lbl_sub.add_theme_font_size_override("font_size", 13)
	_lbl_sub.add_theme_color_override("font_color", COL_CYAN)
	_lbl_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panel_root.add_child(_lbl_sub)

	# Close Button (BarlowCondensed-Bold)
	_btn_close = PersonaButton.new()
	_btn_close.configure("ĐÓNG", COL_RED, COL_WHITE, COL_WHITE, COL_WHITE, COL_NAVY, COL_RED, Color("#040812"), 15, 10.0)
	_btn_close.pressed.connect(close_guide)
	_panel_root.add_child(_btn_close)

	# 4 Tab Buttons Row
	for i: int in range(4):
		var tb: PersonaButton = PersonaButton.new()
		var idx_cap: int = i
		tb.pressed.connect(func() -> void:
			_switch_tab(idx_cap)
		)
		_panel_root.add_child(tb)
		_tab_btns.append(tb)

	# Scrollable Content Area
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel_root.add_child(_scroll)

	_content_vbox = VBoxContainer.new()
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_theme_constant_override("separation", 10)
	_scroll.add_child(_content_vbox)

	refresh_language()


func _apply_responsive_layout() -> void:
	if _panel_root == null:
		return

	# Ensure full-rect anchors & zero offsets inside CanvasLayer on every resize.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _scrim != null:
		_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _center != null:
		_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var vp: Viewport = get_viewport()
	var vp_sz: Vector2 = Vector2(1280.0, 720.0)
	if vp != null:
		var vr: Rect2 = vp.get_visible_rect()
		if vr.size.x > 1.0 and vr.size.y > 1.0:
			vp_sz = vr.size

	# Comfortable even margin (38–44px on small windows like 990x557, wider breathing room at 1280x720).
	var margin_x: float = 44.0
	var margin_y: float = 38.0
	_panel_w = clampf(vp_sz.x - margin_x * 2.0, 560.0, 1000.0)
	_panel_h = clampf(vp_sz.y - margin_y * 2.0, 360.0, 588.0)

	_panel_root.custom_minimum_size = Vector2(_panel_w, _panel_h)
	_panel_root.size = Vector2(_panel_w, _panel_h)
	_panel_root.pivot_offset = Vector2(_panel_w * 0.5, _panel_h * 0.5)

	# Keep BOTH main card and offset cyan blade strictly inside (0.._panel_w, 0.._panel_h)
	var inner_w: float = _panel_w - SHADOW_PAD
	var inner_h: float = _panel_h - SHADOW_PAD
	var slant: float = 16.0

	var bg_pts: PackedVector2Array = PackedVector2Array([
		Vector2(slant, 0.0),
		Vector2(inner_w, 0.0),
		Vector2(inner_w - slant, inner_h),
		Vector2(0.0, inner_h),
	])
	var sh_pts: PackedVector2Array = PackedVector2Array([
		Vector2(slant + SHADOW_PAD, SHADOW_PAD),
		Vector2(_panel_w, SHADOW_PAD),
		Vector2(_panel_w - slant, _panel_h),
		Vector2(SHADOW_PAD, _panel_h),
	])

	if _sh_poly != null:
		_sh_poly.polygon = sh_pts
	if _bg_poly != null:
		_bg_poly.polygon = bg_pts
	if _border_line != null:
		var b_pts: PackedVector2Array = PackedVector2Array(bg_pts)
		b_pts.append(bg_pts[0])
		_border_line.points = b_pts

	var hdr_h: float = clampf(HEADER_H, 74.0, inner_h * 0.22)
	var hdr_slant: float = slant * (hdr_h / inner_h)
	if _top_bar != null:
		_top_bar.polygon = PackedVector2Array([
			Vector2(slant, 0.0),
			Vector2(inner_w, 0.0),
			Vector2(inner_w - hdr_slant, hdr_h),
			Vector2(slant - hdr_slant, hdr_h),
		])
	if _slash_line != null:
		_slash_line.points = PackedVector2Array([
			Vector2(slant - hdr_slant, hdr_h),
			Vector2(inner_w - hdr_slant, hdr_h),
		])

	var close_w: float = 148.0
	var close_h: float = 42.0
	if _btn_close != null:
		_btn_close.position = Vector2(inner_w - close_w - 30.0, (hdr_h - close_h) * 0.5)
		_btn_close.size = Vector2(close_w, close_h)

	var text_w: float = maxf(260.0, inner_w - close_w - 104.0)
	if _lbl_title != null:
		_lbl_title.position = Vector2(40.0, 8.0)
		_lbl_title.size = Vector2(text_w, 42.0)
	if _lbl_sub != null:
		_lbl_sub.position = Vector2(42.0, hdr_h - 30.0)
		_lbl_sub.size = Vector2(text_w + 40.0, 24.0)

	# 4 Tab buttons spaced evenly inside inner_w
	var tab_left: float = 34.0
	var tab_right_pad: float = 34.0
	var tab_gap: float = 12.0
	var tab_y: float = hdr_h + 12.0
	var tab_h: float = 40.0
	var usable_tab_w: float = inner_w - tab_left - tab_right_pad - tab_gap * 3.0
	var single_tab_w: float = maxf(110.0, usable_tab_w * 0.25)
	for i: int in range(_tab_btns.size()):
		var tb: PersonaButton = _tab_btns[i]
		tb.position = Vector2(tab_left + float(i) * (single_tab_w + tab_gap), tab_y)
		tb.size = Vector2(single_tab_w, tab_h)

	# Scroll container fills remaining height with even bottom margin
	if _scroll != null:
		var sc_y: float = tab_y + tab_h + 14.0
		var sc_bottom_pad: float = 22.0
		_scroll.position = Vector2(36.0, sc_y)
		_scroll.size = Vector2(maxf(280.0, inner_w - 72.0), maxf(140.0, inner_h - sc_y - sc_bottom_pad))


func open_guide(start_tab: int = 0, online_clock_live: bool = false) -> void:
	_active_tab = clampi(start_tab, 0, 3)
	_online_clock_live = online_clock_live
	refresh_language()
	_apply_responsive_layout()
	move_to_front()
	visible = true
	if sfx != null:
		sfx.play("select", 0.03)
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	# Pure fade tween keeps CenterContainer alignment rock-solid (zero pivot corner drift).
	modulate.a = 0.0
	_open_tween = create_tween()
	_open_tween.set_ignore_time_scale(true)
	_open_tween.tween_property(self, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func close_guide() -> void:
	if not visible:
		return
	_online_clock_live = false
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	modulate.a = 1.0
	if sfx != null:
		sfx.play("hover", 0.03)
	visible = false
	closed.emit()


func refresh_language() -> void:
	var en: bool = GameSettings.is_en()
	if _lbl_title != null:
		_lbl_title.text = "HOW TO PLAY" if en else "HƯỚNG DẪN"
	if _lbl_sub != null:
		var base_sub: String = "CHESS  •  TACTICAL CARDS  •  CUT-IN FINISHERS" if en else "CỜ VUA  •  LÁ BÀI CHIẾN THUẬT  •  CUT-IN KẾT LIỄU"
		if _online_clock_live:
			_lbl_sub.text = base_sub + "   |   " + GameSettings.text("guide_online_note")
			_lbl_sub.add_theme_color_override("font_color", COL_GOLD)
		else:
			_lbl_sub.text = base_sub
			_lbl_sub.add_theme_color_override("font_color", COL_CYAN)
	if _btn_close != null:
		_btn_close.set_text("CLOSE" if en else "ĐÓNG")

	var names_vi: Array[String] = []
	names_vi.assign(["1. CƠ BẢN", "2. LÁ BÀI", "3. KẾT LIỄU", "4. CHẾ ĐỘ & MẸO"])
	var names_en: Array[String] = []
	names_en.assign(["1. BASICS", "2. CARDS", "3. CHECKMATE", "4. MODES & TIPS"])

	for i: int in range(_tab_btns.size()):
		var tb: PersonaButton = _tab_btns[i]
		var active: bool = (i == _active_tab)
		var label_s: String = names_en[i] if en else names_vi[i]
		if active:
			tb.configure(label_s, COL_CYAN, COL_NAVY, COL_WHITE, COL_WHITE, COL_NAVY, COL_CYAN, Color("#040812"), 13, 10.0)
		else:
			tb.configure(label_s, Color("#0d2244"), COL_WHITE, Color("#2c5a8a"), COL_CYAN, COL_NAVY, COL_WHITE, Color("#040812"), 13, 10.0)

	_render_tab(_active_tab)


func _switch_tab(idx: int) -> void:
	if _active_tab == idx:
		return
	_active_tab = idx
	if sfx != null:
		sfx.play("hover", 0.04)
	refresh_language()


func _render_tab(idx: int) -> void:
	if _content_vbox == null:
		return
	for ch: Node in _content_vbox.get_children():
		ch.queue_free()
	if _scroll != null:
		_scroll.scroll_vertical = 0

	match idx:
		0: _build_basics_tab()
		1: _build_cards_tab()
		2: _build_finisher_tab()
		3: _build_modes_tab()


func _build_basics_tab() -> void:
	var en: bool = GameSettings.is_en()
	var sec_limit: int = int(ceil(turn_time_limit))

	_add_info_card(
		"STANDARD CHESS + MANDATORY MOVE" if en else "LUẬT CỜ VUA CHUẨN & BẮT BUỘC ĐI QUÂN",
		(
			"• Keep classic 8×8 chess rules (en passant, castling, check, checkmate, stalemate, back-rank promotion).\n" +
			"• Every turn you MUST make 1 legal chess move (or capture) before ending your turn.\n" +
			"• Tactical cards can be played BEFORE or AFTER moving your chess piece in the same turn."
		) if en else (
			"• Giữ đầy đủ luật cờ vua 8×8 (bắt tốt qua đường, nhập thành, chiếu tướng, chiếu bí, hòa cờ, phong cấp hàng cuối).\n" +
			"• Mỗi lượt bạn BẮT BUỘC đi 1 nước cờ hợp lệ (hoặc ăn quân) thì nút END TURN mới mở.\n" +
			"• Có thể dùng lá bài TRƯỚC hoặc SAU khi đi quân trong cùng một lượt."
		),
		COL_CYAN
	)

	_add_info_card(
		("ENERGY & CARD LIMIT  (%d → %d)" % [start_energy, max_energy]) if en else ("NĂNG LƯỢNG & GIỚI HẠN BÀI  (%d → %d)" % [start_energy, max_energy]),
		(
			"• Each player starts with %d Energy and %d cards in hand (16-card deck: 2 copies of each card).\n" +
			"• Starting from Turn 2, gain +1 Energy at the beginning of each of your turns (max %d Energy).\n" +
			"• Limit: 1 card play per turn (except OVERDRIVE, which grants +2 extra plays this turn).\n" +
			"• After using a card, automatically draw a replacement from your deck (discards reshuffle when empty)."
		) % [start_energy, hand_size, max_energy] if en else (
			"• Mỗi bên khởi đầu với %d Energy và %d lá bài trên tay (bộ bài 16 lá gồm 2 bản sao của mỗi lá).\n" +
			"• Từ lượt thứ 2 trở đi, đầu mỗi lượt được cộng +1 Energy (tối đa %d Energy).\n" +
			"• Giới hạn: mỗi lượt chỉ dùng 1 lá bài (riêng OVERDRIVE cộng thêm +2 lượt dùng bài trong lượt đó).\n" +
			"• Dùng bài xong sẽ tự rút 1 lá mới từ cọc bài (hết cọc sẽ tự xào lại chồng bài bỏ)."
		) % [start_energy, hand_size, max_energy],
		COL_GOLD
	)

	_add_info_card(
		("THINKING CLOCK: %ds PER TURN" % sec_limit) if en else ("ĐỒNG HỒ SUY NGHĨ: %d GIÂY MỖI LƯỢT" % sec_limit),
		(
			"• Each player has %d seconds per turn. Reaching 0s results in an IMMEDIATE timeout loss!\n" +
			"• Timer pauses during Lobby, opening card deal, combat animations / Cut-Ins, game over, and offline ESC menu.\n" +
			"• Online matches do NOT pause on Settings to keep games fair; Host syncs the clock regularly."
		) % sec_limit if en else (
			"• Mỗi bên có %d giây để suy nghĩ trong mỗi lượt. Về 0s là THUA NGAY LẬP TỨC!\n" +
			"• Đồng hồ tạm dừng khi ở Sảnh, lúc rút bài mở màn, đang phát hoạt ảnh/Cut-In, hết trận, hoặc mở ESC offline.\n" +
			"• Khi đấu Online, mở Settings KHÔNG dừng đồng hồ để đảm bảo công bằng; máy Host định kỳ đồng bộ giờ."
		) % sec_limit,
		COL_RED
	)


func _build_cards_tab() -> void:
	var en: bool = GameSettings.is_en()
	var unique_cards: Array[CardData] = _get_unique_cards_from_library()

	var hdr: Label = Label.new()
	hdr.text = ("Total: %d unique cards  (2 copies each in a 16-card deck)" % unique_cards.size()) if en else ("Tổng cộng: %d loại lá bài  (mỗi loại 2 lá trong bộ bài 16 lá)" % unique_cards.size())
	hdr.add_theme_font_override("font", GameFontsScript.get_body_font())
	hdr.add_theme_font_size_override("font_size", 13)
	hdr.add_theme_color_override("font_color", COL_DIM)
	_content_vbox.add_child(hdr)

	for cd: CardData in unique_cards:
		_add_card_entry(cd, en)


func _get_unique_cards_from_library() -> Array[CardData]:
	var deck: Array[CardData] = CardLibrary.build_deck()
	var seen: Dictionary = {}
	var list: Array[CardData] = []
	for cd: CardData in deck:
		if cd != null and not seen.has(cd.id):
			seen[cd.id] = true
			list.append(cd)
	list.sort_custom(func(a: CardData, b: CardData) -> bool:
		if a.cost != b.cost:
			return a.cost < b.cost
		return a.title < b.title
	)
	return list


func _add_card_entry(cd: CardData, en: bool) -> void:
	var card_box: PanelContainer = PanelContainer.new()
	card_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color("#071326")
	sb.border_color = cd.accent_color
	sb.border_width_left = 6
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 9
	sb.content_margin_bottom = 9
	card_box.add_theme_stylebox_override("panel", sb)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	card_box.add_child(hb)

	# Thumbnail preview loaded via CardUI (.webp -> .png -> fallback badge) with corner crop
	var thumb_ctrl: Control = Control.new()
	thumb_ctrl.custom_minimum_size = Vector2(84.0, 48.0)
	thumb_ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	thumb_ctrl.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var art_tex: Texture2D = CardUIScript.load_card_texture(cd.id)
	var accent_cap: Color = cd.accent_color
	var bg_cap: Color = cd.bg_color
	var cost_cap: int = cd.cost
	thumb_ctrl.draw.connect(func() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, thumb_ctrl.size)
		thumb_ctrl.draw_rect(r, bg_cap.darkened(0.4), true)
		if art_tex != null:
			var inner_r: Rect2 = r.grow(-2.0)
			var src_r: Rect2 = CardUIScript.compute_cropped_cover_src_rect(
				art_tex,
				inner_r.size,
				CardUIScript.ART_CROP_RIGHT_RATIO,
				CardUIScript.ART_CROP_BOTTOM_RATIO
			)
			thumb_ctrl.draw_texture_rect_region(art_tex, inner_r, src_r)
		else:
			var f_fb: Font = GameFontsScript.get_display_font()
			var fb_txt: String = "%dE" % cost_cap
			var fb_sz: Vector2 = f_fb.get_string_size(fb_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
			thumb_ctrl.draw_string(f_fb, r.get_center() + Vector2(-fb_sz.x * 0.5, 6.0), fb_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, accent_cap)
		thumb_ctrl.draw_rect(r, accent_cap, false, 1.8)
	)
	hb.add_child(thumb_ctrl)

	# Cost Badge (BarlowCondensed-Bold)
	var cost_lbl: Label = Label.new()
	cost_lbl.custom_minimum_size = Vector2(46.0, 42.0)
	cost_lbl.text = "%d E" % cd.cost
	cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost_lbl.add_theme_font_override("font", GameFontsScript.get_display_font())
	cost_lbl.add_theme_font_size_override("font_size", 25)
	cost_lbl.add_theme_color_override("font_color", COL_GOLD)
	hb.add_child(cost_lbl)

	# Title + Tag column
	var mid_vb: VBoxContainer = VBoxContainer.new()
	mid_vb.custom_minimum_size = Vector2(185.0, 0.0)
	mid_vb.add_theme_constant_override("separation", 2)
	hb.add_child(mid_vb)

	var t_lbl: Label = Label.new()
	t_lbl.text = GameSettings.get_card_title(cd.id, cd.title).to_upper()
	t_lbl.add_theme_font_override("font", GameFontsScript.get_display_font())
	t_lbl.add_theme_font_size_override("font_size", 21)
	t_lbl.add_theme_color_override("font_color", cd.accent_color)
	mid_vb.add_child(t_lbl)

	var tag_lbl: Label = Label.new()
	tag_lbl.text = GameSettings.get_card_tag(cd.id, cd.tag).to_upper()
	tag_lbl.add_theme_font_override("font", GameFontsScript.get_body_font())
	tag_lbl.add_theme_font_size_override("font_size", 11)
	tag_lbl.add_theme_color_override("font_color", COL_DIM)
	mid_vb.add_child(tag_lbl)

	# Short Description (ChakraPetch-SemiBold)
	var clean_desc: String = GameSettings.get_card_desc(cd.id, cd.description).replace("\n", " ")
	var desc_lbl: Label = Label.new()
	desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.text = clean_desc
	desc_lbl.add_theme_font_override("font", GameFontsScript.get_body_font())
	desc_lbl.add_theme_font_size_override("font_size", 14)
	desc_lbl.add_theme_color_override("font_color", COL_WHITE)
	desc_lbl.add_theme_constant_override("line_spacing", 4)
	hb.add_child(desc_lbl)

	# Extra note if this is a hidden trap
	if cd.id == "bear_trap" or cd.id == "landmine":
		var priv_lbl: Label = Label.new()
		priv_lbl.text = "HIDDEN" if en else "BẪY ẨN"
		priv_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		priv_lbl.add_theme_font_override("font", GameFontsScript.get_display_font())
		priv_lbl.add_theme_font_size_override("font_size", 14)
		priv_lbl.add_theme_color_override("font_color", COL_RED)
		hb.add_child(priv_lbl)

	_content_vbox.add_child(card_box)


func _build_finisher_tab() -> void:
	var en: bool = GameSettings.is_en()

	_add_info_card(
		"NORMAL CAPTURES — 4-STYLE RADIAL MENU" if en else "ĂN QUÂN THƯỜNG — MENU TỎA 4 PHONG CÁCH",
		(
			"• When capturing an enemy piece (non-King), a Persona-style Radial Menu opens around your attacker:\n" +
			"  [1] SHOOT — Buckshot blast, bouncing brass shells, burning knockback trail.\n" +
			"  [2] SLASH — Iaijutsu dash, impact frame, victim splits in two.\n" +
			"  [3] SLAM — Meteor jump, elliptical shockwave, cracks floor & shakes neighbors.\n" +
			"  [4] SNIPE — Spotlight crosshair, charging railgun beam, neon voxels.\n" +
			"• Press ESC / CANCEL to abort the capture if you change your mind."
		) if en else (
			"• Khi ăn quân địch (không phải Vua), Radial Menu kiểu Persona bung ra quanh quân tấn công:\n" +
			"  [1] SHOOT — Xả đạn chùm, vỏ đạn đồng nảy lách tách, vệt cháy dài.\n" +
			"  [2] SLASH — Chém lướt Iaijutsu, khung impact, quân địch tách đôi.\n" +
			"  [3] SLAM — Nhảy dập thiên thạch, sóng xung kích rung 8 ô kế cận & nứt sàn.\n" +
			"  [4] SNIPE — Hồng tâm khóa mục tiêu, tia Railgun tích điện, vỡ khối neon.\n" +
			"• Nhấn ESC / CANCEL nếu đổi ý không muốn ăn quân đó nữa."
		),
		COL_CYAN
	)

	_add_info_card(
		"CHECKMATE & KING CAPTURE — 6 CHARACTER CUT-INS" if en else "CHIẾU BÍ & ĂN VUA — 6 CUT-IN NHÂN VẬT",
		(
			"• Delivering Checkmate or capturing the enemy King triggers a transparent Character Cut-In sliding across the screen with slow-motion (0.15×), audio ducking (-8 dB), and explosion finale.\n" +
			"• Current version automatically selects the Cut-In matching the attacking piece type (attacker_type) — there is no manual picker or toggle in Settings yet:\n" +
			"    ♔ KING   •   ♕ QUEEN   •   ♖ ROOK   •   ♗ BISHOP   •   ♘ KNIGHT   •   ♙ PAWN\n" +
			"• In Online mode, both Winner and Loser see the exact same finisher Cut-In."
		) if en else (
			"• Khi Chiếu bí hoặc ăn Vua đối thủ, dải ảnh Cut-In nhân vật tách nền sẽ xé ngang màn hình kèm Slow-motion (0.15×), hạ nhạc nền (-8 dB), rồi nổ tung ô Vua.\n" +
			"• Phiên bản hiện tại TỰ ĐỘNG chọn ảnh Cut-In theo đúng loại quân vừa ra đòn (attacker_type) — chưa có nút tự chọn hay tắt riêng Cut-In trong Settings:\n" +
			"    ♔ VUA   •   ♕ HẬU   •   ♖ XE   •   ♗ TƯỢNG   •   ♘ MÃ   •   ♙ TỐT\n" +
			"• Ở chế độ Online, cả người thắng lẫn người thua đều thấy cùng 1 dải Cut-In đồng bộ."
		),
		COL_RED
	)

	_add_info_card(
		"DEALER COMPANION & MOVE ANALYSIS" if en else "CỐ VẤN DEALER & PHÂN TÍCH NƯỚC ĐI",
		(
			"• Your Dealer evaluates each move you make using Chess.com-style grades (!! Brilliant, ! Great, ✓ Good, ?! Inaccuracy, ?? Blunder) and reacts with animated squash & stretch.\n" +
			"• Online: your Dealer only comments on YOUR moves (never your opponent's).\n" +
			"• Twin Swap Promotion: swapping a Pawn onto the opponent's back rank immediately opens Promotion (no Cancel button) and earns a !! BRILLIANT reaction!"
		) if en else (
			"• Nhân vật Dealer tự động chấm điểm từng nước đi của bạn kiểu Chess.com (!! Xuất thần, ! Tuyệt vời, ✓ Tốt, ?! Không chính xác, ?? Tệ quá) kèm biểu cảm sống động.\n" +
			"• Khi chơi Online, Dealer chỉ hiển thị và nhận xét nước đi của RIÊNG bạn.\n" +
			"• Combo Twin Swap phong cấp: tráo Tốt lên hàng cuối sân địch sẽ mở phong cấp bắt buộc (ẩn nút Hủy) và được Dealer khen !! XUẤT THẦN."
		),
		COL_GOLD
	)


func _build_modes_tab() -> void:
	var en: bool = GameSettings.is_en()

	_add_info_card(
		"GAME MODES" if en else "CÁC CHẾ ĐỘ CHƠI",
		(
			"• VS AI: Play as White against a strategic AI that evaluates captures, check evasion, and uses all 8 tactical cards.\n" +
			"• LOCAL 2P: Classic hotseat mode taking turns on the same screen.\n" +
			"• ONLINE (ROOM CODE): Default cross-network mode (works across different Wi-Fi/4G and HTML5 Web). Host clicks HOST to get a 5-letter room code with COPY button; Guest clicks JOIN and enters the code.\n" +
			"• LAN (ENet IP): Toggle button at bottom-left of Lobby switches to direct IP (default 127.0.0.1:8910) for local testing (Desktop only, hidden on Web)."
		) if en else (
			"• VS AI: Đấu với Máy thông minh (bạn cầm Trắng, AI cầm Đen, biết thoát chiếu, ăn quân có lợi và dùng cả 8 lá bài).\n" +
			"• LOCAL 2P: Chơi 2 người luân phiên trên cùng 1 máy.\n" +
			"• ONLINE (MÃ PHÒNG): Mặc định qua WebSocket Relay (chơi khác mạng Wi-Fi/4G và chạy được trên Web HTML5). Host bấm HOST lấy mã 5 ký tự (có nút COPY); người vào bấm JOIN nhập mã.\n" +
			"• LAN (ENet IP): Nút gạt nhỏ góc dưới trái ở Sảnh để chuyển sang nối IP trực tiếp (127.0.0.1:8910) cho mạng nội bộ (tự ẩn trên Web)."
		),
		COL_GREEN
	)

	_add_info_card(
		"CONTROLS & SHORTCUTS" if en else "THAO TÁC & PHÍM TẮT",
		(
			"• Left Click: Select piece / move / capture / pick card target.\n" +
			"• Right Click or ESC: Cancel current card/piece selection; press ESC again to open Menu / Settings.\n" +
			"• Keys 1–4: Quickly select cards in hand (or pick Finisher style in Radial Menu).\n" +
			"• Space / Enter: End turn (once you moved a piece), or speed up (2.5×) the opening card deal!\n" +
			"• Settings (VI / EN, BGM / SFX volume, Compact Mode): accessible from Lobby or ESC in-match.\n" +
			"• Bonus Fun: Click the floating chess pieces in the Lobby or the 5 desk props beside the board!"
		) if en else (
			"• Chuột trái: Chọn quân / di chuyển / ăn quân / chọn mục tiêu lá bài.\n" +
			"• Chuột phải hoặc ESC: Hủy chọn quân/bài đang cầm; nhấn ESC thêm lần nữa để mở Menu / Settings.\n" +
			"• Phím 1–4: Chọn nhanh lá bài trên tay (hoặc chọn nhanh chiêu kết liễu trong Radial Menu).\n" +
			"• Space / Enter: Kết thúc lượt (sau khi đã đi 1 quân), hoặc tua nhanh 2.5× lúc tràn bài đầu trận!\n" +
			"• Settings (VI / EN, âm lượng BGM / SFX, Compact Mode): mở được từ Sảnh lẫn phím ESC trong trận.\n" +
			"• Thư giãn: Thử bấm nổ các quân cờ trôi ở Sảnh và 5 món đồ tương tác sát viền bàn cờ!"
		),
		COL_CYAN
	)


func _add_info_card(title: String, body: String, accent: Color) -> void:
	var box: PanelContainer = PanelContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color("#071326")
	sb.border_color = accent
	sb.border_width_left = 5
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	box.add_theme_stylebox_override("panel", sb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	box.add_child(vb)

	var t_lbl: Label = Label.new()
	t_lbl.text = title
	t_lbl.add_theme_font_override("font", GameFontsScript.get_display_font())
	t_lbl.add_theme_font_size_override("font_size", 21)
	t_lbl.add_theme_color_override("font_color", accent)
	vb.add_child(t_lbl)

	var b_lbl: Label = Label.new()
	b_lbl.text = body
	b_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b_lbl.add_theme_font_override("font", GameFontsScript.get_body_font())
	b_lbl.add_theme_font_size_override("font_size", 14)
	b_lbl.add_theme_color_override("font_color", COL_WHITE)
	b_lbl.add_theme_constant_override("line_spacing", 5)
	vb.add_child(b_lbl)

	_content_vbox.add_child(box)
