class_name CardUI
extends Control

## Gothic / Anime ornate playing card UI (Drunken Goddess Reflux x P3R aesthetic).
## - Multi-layer gold/crimson/cyan filigree border & recessed artwork frame
## - Auto-loads res://assets/cards/<card_id>.png if present; otherwise draws rich vector art
## - Foil sheen tilted smoothly with mouse position + non-overlapping shrink when selected.
## Strictly typed GDScript (zero := operator).

signal card_clicked(card_ui: CardUI)
signal card_hovered(card_ui: CardUI)

const CARD_SIZE: Vector2 = Vector2(140.0, 184.0)
const CARD_ART_DIR: String = "res://assets/cards/"
const ART_CROP_BOTTOM_RATIO: float = 0.11 # Cut bottom corner icon/watermark (0.0 .. 0.35)
const ART_CROP_RIGHT_RATIO: float = 0.11  # Cut right corner icon/watermark (0.0 .. 0.35)
const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

static var _tex_cache: Dictionary = {}


static func load_card_texture(base_name: String) -> Texture2D:
	if _tex_cache.has(base_name):
		return _tex_cache[base_name] as Texture2D
	var candidates: Array[String] = []
	candidates.assign([CARD_ART_DIR + base_name + ".webp", CARD_ART_DIR + base_name + ".png"])
	for p: String in candidates:
		if ResourceLoader.exists(p):
			var res: Resource = ResourceLoader.load(p)
			if res is Texture2D:
				var tex: Texture2D = res as Texture2D
				_tex_cache[base_name] = tex
				return tex
	return null


static func load_card_back_texture() -> Texture2D:
	return load_card_texture("card_back")


static func compute_cropped_cover_src_rect(
	tex: Texture2D,
	dst_size: Vector2,
	crop_right: float = ART_CROP_RIGHT_RATIO,
	crop_bottom: float = ART_CROP_BOTTOM_RATIO
) -> Rect2:
	var tw: float = maxf(1.0, float(tex.get_width()))
	var th: float = maxf(1.0, float(tex.get_height()))
	var avail_w: float = tw * clampf(1.0 - crop_right, 0.2, 1.0)
	var avail_h: float = th * clampf(1.0 - crop_bottom, 0.2, 1.0)
	var src_aspect: float = avail_w / maxf(1.0, avail_h)
	var dst_aspect: float = maxf(1.0, dst_size.x) / maxf(1.0, dst_size.y)
	var src_w: float = avail_w
	var src_h: float = avail_h
	var src_x: float = 0.0
	var src_y: float = 0.0
	if src_aspect > dst_aspect:
		src_w = avail_h * dst_aspect
		src_x = (avail_w - src_w) * 0.5
	elif src_aspect < dst_aspect:
		src_h = avail_w / dst_aspect
		src_y = (avail_h - src_h) * 0.5
	return Rect2(src_x, src_y, src_w, src_h)

var card_data: CardData = null
var is_hovered: bool = false
var is_selected: bool = false
var is_usable: bool = true
var is_dimmed: bool = false
var locked: bool = false

var home_pos: Vector2 = Vector2.ZERO
var home_rot: float = 0.0
var home_scale: Vector2 = Vector2.ONE
var home_z: int = 0

var _hover_tilt: float = -0.04
var _mouse_nx: float = 0.0
var _pulse_time: float = 0.0
var _sheen_pos: float = -1.2
var _is_playing_out: bool = false
var _custom_art: Texture2D = null

var _pos_tween: Tween = null
var _scale_tween: Tween = null
var _rot_tween: Tween = null
var _shake_tween: Tween = null
var _sheen_tween: Tween = null


func _init() -> void:
	size = CARD_SIZE
	custom_minimum_size = CARD_SIZE
	pivot_offset = CARD_SIZE * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func setup(data: CardData) -> void:
	card_data = data
	_pulse_time = randf() * TAU
	_custom_art = null
	if card_data != null:
		_custom_art = load_card_texture(card_data.id)
	queue_redraw()


func _ready() -> void:
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func _process(delta: float) -> void:
	_pulse_time += delta * 6.0
	if is_hovered and not locked and not _is_playing_out and not is_selected:
		var local_m: Vector2 = get_local_mouse_position()
		_mouse_nx = clampf((local_m.x - CARD_SIZE.x * 0.5) / (CARD_SIZE.x * 0.5), -1.0, 1.0)
		var ny: float = clampf((local_m.y - CARD_SIZE.y * 0.5) / (CARD_SIZE.y * 0.5), -1.0, 1.0)
		_hover_tilt = _mouse_nx * 0.14 - 0.03
		rotation = lerpf(rotation, _hover_tilt, minf(1.0, delta * 18.0))
		if _pos_tween == null or not _pos_tween.is_running():
			var wanted_y: float = home_pos.y - 20.0 + ny * 3.0
			position.y = lerpf(position.y, wanted_y, minf(1.0, delta * 18.0))
	if is_selected or is_hovered or (_sheen_tween != null and _sheen_tween.is_running()):
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if locked or _is_playing_out:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			accept_event()
			card_clicked.emit(self)


func set_home_transform(pos: Vector2, rot: float, sc: Vector2, z: int, animate: bool = true) -> void:
	home_pos = pos
	home_rot = rot
	home_scale = sc
	home_z = z
	if not is_hovered and not is_selected and not _is_playing_out:
		z_index = home_z
		if animate:
			_tween_to_state(home_pos, home_rot, home_scale, 0.18, Tween.TRANS_BACK)
		else:
			position = home_pos
			rotation = home_rot
			scale = home_scale
	elif is_selected and not _is_playing_out:
		_tween_to_state(home_pos + Vector2(0.0, 14.0), -0.02, Vector2(0.86, 0.86), 0.14, Tween.TRANS_BACK)


func set_selected(val: bool) -> void:
	if is_selected == val:
		return
	is_selected = val
	_refresh_visual_state()
	queue_redraw()


func set_dimmed(val: bool) -> void:
	if is_dimmed == val:
		return
	is_dimmed = val
	_update_modulate()
	_refresh_visual_state()
	queue_redraw()


func trigger_sheen() -> void:
	if _sheen_tween != null and _sheen_tween.is_valid():
		_sheen_tween.kill()
	_sheen_pos = -0.6
	_sheen_tween = create_tween()
	_sheen_tween.tween_property(self, "_sheen_pos", 1.85, 0.34).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	queue_redraw()


func play_land_pop() -> void:
	position = home_pos
	rotation = home_rot
	scale = Vector2(1.08, 1.08)
	z_index = home_z
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	_scale_tween = create_tween()
	_scale_tween.tween_property(self, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_usable(val: bool) -> void:
	if is_usable == val:
		return
	is_usable = val
	_update_modulate()
	queue_redraw()


func _update_modulate() -> void:
	if is_selected:
		modulate = Color.WHITE
	elif is_dimmed:
		modulate = Color(0.42, 0.40, 0.48, 0.65)
	elif not is_usable:
		modulate = Color(0.56, 0.54, 0.64, 0.94)
	else:
		modulate = Color.WHITE


func shake_denied() -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	var base_x: float = position.x
	_shake_tween = create_tween()
	_shake_tween.tween_property(self, "position:x", base_x - 10.0, 0.03)
	_shake_tween.tween_property(self, "position:x", base_x + 10.0, 0.04)
	_shake_tween.tween_property(self, "position:x", base_x - 6.0, 0.03)
	_shake_tween.tween_property(self, "position:x", base_x, 0.04)


func play_discard_animation() -> void:
	_is_playing_out = true
	locked = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 90
	var tw: Tween = create_tween()
	tw.tween_property(self, "position:y", position.y - 90.0, 0.12).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "scale", Vector2(1.26, 1.26), 0.10).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(self, "rotation", randf_range(-0.24, -0.08), 0.12)
	tw.tween_property(self, "scale", Vector2(0.08, 0.08), 0.13).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "modulate:a", 0.0, 0.13)
	tw.tween_callback(queue_free)


func _on_mouse_entered() -> void:
	if locked or _is_playing_out:
		return
	is_hovered = true
	if _sheen_tween != null and _sheen_tween.is_valid():
		_sheen_tween.kill()
	_sheen_pos = -0.6
	_sheen_tween = create_tween()
	_sheen_tween.tween_property(self, "_sheen_pos", 1.85, 0.36).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	card_hovered.emit(self)
	_refresh_visual_state()
	queue_redraw()


func _on_mouse_exited() -> void:
	if _is_playing_out:
		return
	is_hovered = false
	_mouse_nx = 0.0
	_refresh_visual_state()
	queue_redraw()


func _refresh_visual_state() -> void:
	if _is_playing_out:
		return
	if is_selected:
		z_index = 65
		_tween_to_state(home_pos + Vector2(0.0, 14.0), -0.02, Vector2(0.86, 0.86), 0.13, Tween.TRANS_BACK)
	elif is_dimmed:
		z_index = home_z
		_tween_to_state(home_pos + Vector2(0.0, 18.0), home_rot, Vector2(0.90, 0.90), 0.14, Tween.TRANS_CUBIC)
	elif is_hovered:
		z_index = 50
		_tween_to_state(home_pos + Vector2(0.0, -20.0), _hover_tilt - 0.03, Vector2(1.12, 1.12), 0.14, Tween.TRANS_ELASTIC)
	else:
		z_index = home_z
		_tween_to_state(home_pos, home_rot, home_scale, 0.16, Tween.TRANS_CUBIC)


func _tween_to_state(pos: Vector2, rot: float, sc: Vector2, dur: float, trans: Tween.TransitionType) -> void:
	if _pos_tween != null and _pos_tween.is_valid():
		_pos_tween.kill()
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	if _rot_tween != null and _rot_tween.is_valid():
		_rot_tween.kill()

	_pos_tween = create_tween()
	_pos_tween.tween_property(self, "position", pos, minf(dur, 0.15)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_scale_tween = create_tween()
	_scale_tween.tween_property(self, "scale", sc, dur).set_trans(trans).set_ease(Tween.EASE_OUT)

	_rot_tween = create_tween()
	_rot_tween.tween_property(self, "rotation", rot, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _chamfer_poly(rect: Rect2, cut: float) -> PackedVector2Array:
	var x0: float = rect.position.x
	var y0: float = rect.position.y
	var x1: float = rect.end.x
	var y1: float = rect.end.y
	return PackedVector2Array([
		Vector2(x0 + cut, y0),
		Vector2(x1 - cut, y0),
		Vector2(x1, y0 + cut),
		Vector2(x1, y1 - cut),
		Vector2(x1 - cut, y1),
		Vector2(x0 + cut, y1),
		Vector2(x0, y1 - cut),
		Vector2(x0, y0 + cut),
	])


func _draw() -> void:
	if card_data == null:
		return

	var w: float = CARD_SIZE.x
	var h: float = CARD_SIZE.y
	var accent: Color = card_data.accent_color
	var gold: Color = Color("#d9b45b")
	var body_poly: PackedVector2Array = _chamfer_poly(Rect2(0.0, 0.0, w, h), 10.0)

	# Outer luminous glow aura when hovered/selected
	if is_hovered or is_selected:
		var glow_col: Color = Color("#ffe600") if is_selected else accent
		var glow_a: float = 0.45 + 0.22 * sin(_pulse_time * 1.8)
		var g_poly: PackedVector2Array = _chamfer_poly(Rect2(-5.0, -5.0, w + 10.0, h + 10.0), 13.0)
		var g_cl: PackedVector2Array = PackedVector2Array(g_poly)
		g_cl.append(g_poly[0])
		draw_polyline(g_cl, Color(glow_col.r, glow_col.g, glow_col.b, glow_a), 6.0, true)

	# Hard offset gothic shadow
	var sh_off: Vector2 = Vector2(10.0, 12.0) if (is_hovered or is_selected) else Vector2(5.0, 7.0)
	var sh_poly: PackedVector2Array = PackedVector2Array()
	for pt: Vector2 in body_poly:
		sh_poly.append(pt + sh_off)
	draw_colored_polygon(sh_poly, Color("#00d8ff") if is_selected else Color("#050914"))

	# Per-card tinted stock derived from card_data.bg_color
	var base_bg: Color = card_data.bg_color
	var outer_bg: Color = base_bg.darkened(0.42)
	var inner_bg: Color = base_bg.darkened(0.14)
	var plaque_bg: Color = base_bg.darkened(0.54)

	# Layer 1: Dark tinted card stock
	draw_colored_polygon(body_poly, outer_bg)

	# Layer 2: Inner gilt border well
	var inner_poly: PackedVector2Array = _chamfer_poly(Rect2(5.0, 5.0, w - 10.0, h - 10.0), 8.0)
	draw_colored_polygon(inner_poly, inner_bg)
	var inner_cl: PackedVector2Array = PackedVector2Array(inner_poly)
	inner_cl.append(inner_poly[0])
	draw_polyline(inner_cl, gold, 1.5, true)

	# Ornate gothic corner flourishes (diamond studs at all 4 corners)
	for cp: Vector2 in [Vector2(11.0, 11.0), Vector2(w - 11.0, 11.0), Vector2(w - 11.0, h - 11.0), Vector2(11.0, h - 11.0)]:
		var fl: PackedVector2Array = PackedVector2Array([
			cp + Vector2(0.0, -4.5),
			cp + Vector2(4.5, 0.0),
			cp + Vector2(0.0, 4.5),
			cp + Vector2(-4.5, 0.0),
		])
		draw_colored_polygon(fl, accent if is_hovered else gold)

	# Layer 3: Outer chamfered metallic frame
	var outer_col: Color = Color("#ffe600") if is_selected else (Color("#ffffff") if is_hovered else accent.lerp(gold, 0.45))
	var cl: PackedVector2Array = PackedVector2Array(body_poly)
	cl.append(body_poly[0])
	draw_polyline(cl, Color("#050811"), 5.5, true)
	draw_polyline(cl, outer_col, 2.8 if (is_hovered or is_selected) else 2.2, true)

	var font: Font = GameFontsScript.get_display_font()
	var body_font: Font = GameFontsScript.get_body_font()

	# Ornate title ribbon
	var rib_rect: Rect2 = Rect2(9.0, 26.0, w - 18.0, 22.0)
	draw_rect(rib_rect, plaque_bg, true)
	draw_rect(rib_rect, gold, false, 1.3)
	draw_rect(Rect2(rib_rect.position.x + 2.0, rib_rect.position.y + 2.0, 4.0, rib_rect.size.y - 4.0), accent, true)
	draw_rect(Rect2(rib_rect.end.x - 6.0, rib_rect.position.y + 2.0, 4.0, rib_rect.size.y - 4.0), accent, true)
	var title_txt: String = GameSettings.get_card_title(card_data.id, card_data.title).to_upper()
	draw_string(font, Vector2(14.0, 42.5), title_txt, HORIZONTAL_ALIGNMENT_CENTER, w - 28.0, 14, Color("#fff7e2"))

	# Energy cost ornate diamond gem pinned top-left
	var dc: Vector2 = Vector2(20.0, 17.0)
	var d_out: PackedVector2Array = PackedVector2Array([dc + Vector2(0.0, -16.0), dc + Vector2(16.0, 0.0), dc + Vector2(0.0, 16.0), dc + Vector2(-16.0, 0.0)])
	var d_sh: PackedVector2Array = PackedVector2Array([d_out[0] + Vector2(2.0, 2.0), d_out[1] + Vector2(2.0, 2.0), d_out[2] + Vector2(2.0, 2.0), d_out[3] + Vector2(2.0, 2.0)])
	draw_colored_polygon(d_sh, Color("#040812"))
	draw_colored_polygon(d_out, gold if not is_hovered else Color("#ffffff"))
	draw_polyline(PackedVector2Array([d_out[0], d_out[1], d_out[2], d_out[3], d_out[0]]), Color("#0a1020"), 2.4, true)
	var cost_txt: String = str(card_data.cost)
	var c_sz: Vector2 = font.get_string_size(cost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	draw_string(font, dc + Vector2(-c_sz.x * 0.5, 7.0), cost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#0a1020"))

	# Top-right tag badge
	var tag_txt: String = GameSettings.get_card_tag(card_data.id, card_data.tag).to_upper()
	draw_string(body_font, Vector2(40.0, 19.0), tag_txt, HORIZONTAL_ALIGNMENT_RIGHT, w - 52.0, 9, accent)

	# Central recessed gothic Artwork Frame (116x68 outer, 112x64 inner)
	var art_rect: Rect2 = Rect2(12.0, 52.0, w - 24.0, 68.0)
	var art_inner: Rect2 = art_rect.grow(-2.0)
	draw_rect(art_rect, Color("#070c18"), true)
	if _custom_art != null:
		var src_rect: Rect2 = compute_cropped_cover_src_rect(_custom_art, art_inner.size, ART_CROP_RIGHT_RATIO, ART_CROP_BOTTOM_RATIO)
		draw_texture_rect_region(_custom_art, art_inner, src_rect)
	else:
		# Subtle radial sunburst backdrop inside art frame for fallback vector art
		var ac: Vector2 = art_rect.get_center()
		draw_circle(ac, 30.0, Color(accent.r, accent.g, accent.b, 0.14))
		draw_arc(ac, 26.0, 0.0, TAU, 24, Color(gold.r, gold.g, gold.b, 0.28), 1.2, true)
		for ri: int in range(8):
			var rang: float = float(ri) * (TAU / 8.0)
			draw_line(ac, ac + Vector2(cos(rang), sin(rang)) * 32.0, Color(accent.r, accent.g, accent.b, 0.12), 1.2, true)
		_draw_gothic_card_art(ac, accent, gold)

	draw_rect(art_rect, gold, false, 1.8)
	draw_rect(art_inner, Color(accent.r, accent.g, accent.b, 0.55), false, 1.0)

	# Gothic description parchment plaque
	var desc_rect: Rect2 = Rect2(11.0, 125.0, w - 22.0, h - 135.0)
	draw_rect(desc_rect, plaque_bg, true)
	draw_rect(desc_rect, Color(gold.r, gold.g, gold.b, 0.55), false, 1.2)
	var lines: PackedStringArray = GameSettings.get_card_desc(card_data.id, card_data.description).split("\n")
	var y: float = 140.0
	for line: String in lines:
		draw_string(body_font, Vector2(13.0, y), line, HORIZONTAL_ALIGNMENT_CENTER, w - 26.0, 10, Color("#eef3ff"))
		y += 14.0

	# Upward gold arrow above selected card
	if is_selected:
		var arrow_bob: float = sin(_pulse_time * 2.2) * 3.5
		var ax: float = w * 0.5
		var ay: float = -10.0 + arrow_bob
		var arrow_pts: PackedVector2Array = PackedVector2Array([
			Vector2(ax, ay - 16.0),
			Vector2(ax - 12.0, ay + 2.0),
			Vector2(ax + 12.0, ay + 2.0),
		])
		draw_colored_polygon(arrow_pts, Color("#ffe600"))
		draw_polyline(PackedVector2Array([arrow_pts[0], arrow_pts[1], arrow_pts[2], arrow_pts[0]]), Color("#061021"), 2.4, false)

	# Mouse-tilted diagonal holographic foil sheen
	var active_sheen: float = _sheen_pos
	if is_hovered and (_sheen_tween == null or not _sheen_tween.is_running()):
		active_sheen = 0.5 + _mouse_nx * 0.45
	if active_sheen > -0.5 and active_sheen < 1.8:
		var sx: float = active_sheen * w
		var sheen_poly: PackedVector2Array = PackedVector2Array([
			Vector2(clampf(sx - 28.0, 4.0, w - 4.0), 6.0),
			Vector2(clampf(sx + 6.0, 4.0, w - 4.0), 6.0),
			Vector2(clampf(sx - 34.0, 4.0, w - 4.0), h - 6.0),
			Vector2(clampf(sx - 68.0, 4.0, w - 4.0), h - 6.0),
		])
		draw_colored_polygon(sheen_poly, Color(1.0, 0.96, 0.85, 0.20 if is_hovered else 0.28))


func _draw_gothic_card_art(c: Vector2, accent: Color, gold: Color) -> void:
	match card_data.id:
		"twin_swap":
			# Crossed celestial swords with glowing aura gems
			draw_line(c + Vector2(-28.0, 22.0), c + Vector2(24.0, -24.0), Color.WHITE, 4.2)
			draw_line(c + Vector2(-28.0, 22.0), c + Vector2(24.0, -24.0), accent, 2.0)
			draw_line(c + Vector2(28.0, 22.0), c + Vector2(-24.0, -24.0), Color.WHITE, 4.2)
			draw_line(c + Vector2(28.0, 22.0), c + Vector2(-24.0, -24.0), gold, 2.0)
			# Sword guards
			draw_line(c + Vector2(-22.0, 8.0), c + Vector2(-10.0, 20.0), gold, 4.0)
			draw_line(c + Vector2(22.0, 8.0), c + Vector2(10.0, 20.0), gold, 4.0)
			draw_circle(c, 5.5, accent)
			draw_circle(c, 2.5, Color.WHITE)

		"bear_trap":
			# Heavy steel spiked bear-trap jaws over crimson rune ring
			draw_arc(c + Vector2(0.0, 4.0), 23.0, 0.0, TAU, 24, Color(0.9, 0.2, 0.3, 0.45), 1.8)
			draw_arc(c + Vector2(0.0, 4.0), 20.0, 0.0, PI, 18, Color("#c6d0e0"), 4.5)
			draw_arc(c + Vector2(0.0, 4.0), 20.0, PI, TAU, 18, Color("#8894ab"), 3.2)
			for xo: float in [-14.0, -6.0, 6.0, 14.0]:
				var tooth: PackedVector2Array = PackedVector2Array([c + Vector2(xo - 3.5, 4.0), c + Vector2(xo + 3.5, 4.0), c + Vector2(xo, -7.0)])
				draw_colored_polygon(tooth, Color.WHITE)
			draw_circle(c + Vector2(0.0, 4.0), 6.5, Color("#ff3b4f"))
			draw_circle(c + Vector2(0.0, 4.0), 3.0, gold)

		"double_step":
			# Ornate winged pawn surging up twin golden chevrons
			for yo: float in [-10.0, 6.0]:
				var chev: PackedVector2Array = PackedVector2Array([
					c + Vector2(-24.0, yo + 6.0),
					c + Vector2(0.0, yo - 12.0),
					c + Vector2(24.0, yo + 6.0),
					c + Vector2(18.0, yo + 10.0),
					c + Vector2(0.0, yo - 4.0),
					c + Vector2(-18.0, yo + 10.0),
				])
				draw_colored_polygon(chev, accent if yo < 0.0 else gold)
			# Small pawn crest at center
			draw_circle(c + Vector2(0.0, -6.0), 7.5, Color.WHITE)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-9.0, 18.0), c + Vector2(9.0, 18.0), c + Vector2(4.0, 2.0), c + Vector2(-4.0, 2.0)]), Color.WHITE)

		"landmine":
			# Vintage brass naval mine pulsing crimson core with spark flares
			for i: int in range(8):
				var ang: float = float(i) * (TAU / 8.0)
				draw_line(c + Vector2(cos(ang), sin(ang)) * 13.0, c + Vector2(cos(ang), sin(ang)) * 24.0, gold, 3.6)
				draw_circle(c + Vector2(cos(ang), sin(ang)) * 24.0, 2.4, Color("#ffe600"))
			draw_circle(c, 16.0, Color("#1f2433"))
			draw_arc(c, 16.0, 0.0, TAU, 24, gold, 2.4)
			draw_circle(c, 8.0, accent)
			draw_circle(c, 3.8, Color.WHITE)

		"overdrive":
			# Radiant fractured lightning core ringed by arcane segments
			draw_arc(c, 22.0, 0.0, PI * 0.75, 16, accent, 2.6)
			draw_arc(c, 22.0, PI, PI * 1.75, 16, gold, 2.6)
			var bolt: PackedVector2Array = PackedVector2Array([
				c + Vector2(5.0, -24.0),
				c + Vector2(-14.0, 2.0),
				c + Vector2(-1.0, 2.0),
				c + Vector2(-6.0, 24.0),
				c + Vector2(15.0, -3.0),
				c + Vector2(2.0, -3.0),
			])
			draw_colored_polygon(bolt, accent)
			draw_polyline(PackedVector2Array([bolt[0], bolt[1], bolt[2], bolt[3], bolt[4], bolt[5], bolt[0]]), Color.WHITE, 1.8, false)

		"decoy_wall":
			# Fortified gothic stone bastion wall with brass studs
			for row: int in range(3):
				var by: float = c.y - 18.0 + float(row) * 13.0
				var shift: float = 0.0 if (row % 2 == 0) else 7.0
				for col: int in range(2):
					var bx: float = c.x - 28.0 + float(col) * 26.0 + shift
					var brick: Rect2 = Rect2(bx, by, 22.0, 10.0)
					draw_rect(brick, Color("#4a5c7a") if col == 0 else Color("#6e84a8"), true)
					draw_rect(brick, gold, false, 1.4)
			draw_arc(c, 18.0, 0.0, TAU, 24, Color(0.0, 0.85, 1.0, 0.55), 2.0)

		"bribe":
			# Stacked sovereign gold coins entwined with royal violet silk ribbon
			draw_circle(c + Vector2(-11.0, 4.0), 15.0, Color("#8b3dff"))
			draw_arc(c + Vector2(-11.0, 4.0), 15.0, 0.0, TAU, 22, gold, 2.4)
			draw_circle(c + Vector2(11.0, -2.0), 15.0, gold)
			draw_arc(c + Vector2(11.0, -2.0), 15.0, 0.0, TAU, 22, Color.WHITE, 2.0)
			var font: Font = GameFontsScript.get_display_font()
			draw_string(font, c + Vector2(6.0, 4.5), "$", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#0a1020"))
			draw_line(c + Vector2(-24.0, -14.0), c + Vector2(24.0, 16.0), accent, 2.8)

		"promotion_scroll":
			# Unrolled golden parchment scroll crowned by radiant Rook crest
			draw_rect(Rect2(c + Vector2(-24.0, -16.0), Vector2(48.0, 32.0)), Color("#f2e4bd"), true)
			draw_rect(Rect2(c + Vector2(-24.0, -16.0), Vector2(48.0, 32.0)), gold, false, 2.0)
			draw_rect(Rect2(c + Vector2(-28.0, -18.0), Vector2(6.0, 36.0)), Color("#9e7a34"), true)
			draw_rect(Rect2(c + Vector2(22.0, -18.0), Vector2(6.0, 36.0)), Color("#9e7a34"), true)
			var rook: PackedVector2Array = PackedVector2Array([
				c + Vector2(-10.0, 12.0),
				c + Vector2(10.0, 12.0),
				c + Vector2(8.0, -2.0),
				c + Vector2(12.0, -5.0),
				c + Vector2(12.0, -12.0),
				c + Vector2(6.0, -12.0),
				c + Vector2(6.0, -7.0),
				c + Vector2(2.0, -7.0),
				c + Vector2(2.0, -12.0),
				c + Vector2(-2.0, -12.0),
				c + Vector2(-2.0, -7.0),
				c + Vector2(-6.0, -7.0),
				c + Vector2(-6.0, -12.0),
				c + Vector2(-12.0, -12.0),
				c + Vector2(-12.0, -5.0),
				c + Vector2(-8.0, -2.0),
			])
			draw_colored_polygon(rook, accent)
