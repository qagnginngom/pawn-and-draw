class_name DeckStackUI
extends Node2D

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")
const CardUIScript: GDScript = preload("res://scripts/card_ui.gd")

## Compact-mode-compatible Mini Deck Stack Anchor.
## Draws 3–4 stacked chamfered gothic/Persona card backs (offset 2px for thickness),
## uses res://assets/cards/card_back.webp (fallback .png / vector),
## count badge, pop scale + glow ring on draw, and shake + "EMPTY!" when depleted.
## Completely independent from LeftPanel / RightPanel.
## Strictly typed GDScript (zero := operator).

var count: int = 12
var accent_color: Color = Color("#00d8ff")
var card_size: Vector2 = Vector2(52.0, 68.0)

var _pop_scale: float = 1.0
var _shake_x: float = 0.0
var _ring_alpha: float = 0.0
var _ring_radius: float = 18.0
var _empty_alert_t: float = 0.0
var _pop_tween: Tween = null
var _shake_tween: Tween = null
var _back_tex: Texture2D = null


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_back_tex = CardUIScript.load_card_back_texture()


func configure(p_accent: Color, p_scale: float = 1.0) -> void:
	accent_color = p_accent
	scale = Vector2(p_scale, p_scale)
	if _back_tex == null:
		_back_tex = CardUIScript.load_card_back_texture()
	queue_redraw()


func set_count(p_count: int) -> void:
	count = maxi(0, p_count)
	queue_redraw()


func pop(p_ring_col: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	if p_ring_col.a > 0.01:
		accent_color = p_ring_col
	_pop_scale = 1.14
	_ring_alpha = 1.0
	_ring_radius = 24.0
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	_pop_tween = create_tween()
	_pop_tween.set_ignore_time_scale(true)
	_pop_tween.tween_property(self, "_pop_scale", 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_tween.parallel().tween_property(self, "_ring_radius", 56.0, 0.24).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_pop_tween.parallel().tween_property(self, "_ring_alpha", 0.0, 0.24)
	queue_redraw()


func shake_empty() -> void:
	_empty_alert_t = 1.1
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = create_tween()
	_shake_tween.set_ignore_time_scale(true)
	_shake_tween.tween_property(self, "_shake_x", -6.0, 0.04)
	_shake_tween.tween_property(self, "_shake_x", 6.0, 0.05)
	_shake_tween.tween_property(self, "_shake_x", -4.0, 0.05)
	_shake_tween.tween_property(self, "_shake_x", 0.0, 0.05)
	queue_redraw()


func _process(delta: float) -> void:
	var dirty: bool = false
	if _empty_alert_t > 0.0:
		_empty_alert_t = maxf(0.0, _empty_alert_t - delta)
		dirty = true
	if _ring_alpha > 0.01 or absf(_pop_scale - 1.0) > 0.005 or absf(_shake_x) > 0.1:
		dirty = true
	if dirty:
		queue_redraw()


func _chamfer(r: Rect2, cut: float) -> PackedVector2Array:
	var x0: float = r.position.x
	var y0: float = r.position.y
	var x1: float = r.end.x
	var y1: float = r.end.y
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
	var hw: float = card_size.x * 0.5
	var hh: float = card_size.y * 0.5

	# Glow ring flash when a card flies out
	if _ring_alpha > 0.01:
		draw_arc(Vector2.ZERO, _ring_radius, 0.0, TAU, 24, Color(accent_color.r, accent_color.g, accent_color.b, _ring_alpha * 0.85), 2.8)

	draw_set_transform(Vector2(_shake_x, 0.0), -0.05, Vector2(_pop_scale, _pop_scale))

	var layers: int = 0
	if count >= 9:
		layers = 4
	elif count >= 5:
		layers = 3
	elif count >= 2:
		layers = 2
	elif count == 1:
		layers = 1

	if layers == 0:
		# Empty deck slot outline (flashes red on shake_empty)
		var slot: PackedVector2Array = _chamfer(Rect2(-hw, -hh, card_size.x, card_size.y), 6.0)
		var empty_col: Color = Color("#ff2a5f") if _empty_alert_t > 0.0 else Color(0.45, 0.62, 0.82, 0.55)
		draw_colored_polygon(slot, Color(0.03, 0.06, 0.14, 0.65))
		var cl_e: PackedVector2Array = PackedVector2Array(slot)
		cl_e.append(slot[0])
		draw_polyline(cl_e, empty_col, 2.0, false)
	else:
		# Stacked card backs offset by (2, -2) for tactile thickness!
		for i: int in range(layers):
			var off: Vector2 = Vector2(float(layers - 1 - i) * 2.2, float(i) * -2.2)
			var r: Rect2 = Rect2(-hw + off.x, -hh + off.y, card_size.x, card_size.y)
			var poly: PackedVector2Array = _chamfer(r, 6.0)
			if i == 0:
				var sh: PackedVector2Array = PackedVector2Array()
				for pt: Vector2 in poly:
					sh.append(pt + Vector2(4.0, 5.0))
				draw_colored_polygon(sh, Color(0.01, 0.02, 0.06, 0.85))
			draw_colored_polygon(poly, Color("#0a1830") if i < layers - 1 else Color("#0d2244"))
			var cl: PackedVector2Array = PackedVector2Array(poly)
			cl.append(poly[0])
			var border_c: Color = Color("#2e4a73") if i < layers - 1 else accent_color
			if i == layers - 1 and _back_tex != null:
				var img_r: Rect2 = r.grow(-2.0)
				var src_r: Rect2 = CardUIScript.compute_cropped_cover_src_rect(_back_tex, img_r.size, 0.0, 0.0)
				draw_texture_rect_region(_back_tex, img_r, src_r)
			draw_polyline(cl, border_c, 1.8 if i == layers - 1 else 1.2, true)
			if i == layers - 1 and _back_tex == null:
				var c: Vector2 = r.get_center()
				var dm: PackedVector2Array = PackedVector2Array([
					c + Vector2(0.0, -14.0),
					c + Vector2(11.0, 0.0),
					c + Vector2(0.0, 14.0),
					c + Vector2(-11.0, 0.0),
				])
				draw_colored_polygon(dm, Color(accent_color.r, accent_color.g, accent_color.b, 0.25))
				draw_polyline(PackedVector2Array([dm[0], dm[1], dm[2], dm[3], dm[0]]), Color("#ffd447"), 1.5, true)

	# Numeric remaining badge
	var font: Font = GameFontsScript.get_display_font()
	var badge_txt: String = str(count)
	var bsz: Vector2 = font.get_string_size(badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	var bp: Vector2 = Vector2(hw - 10.0, hh - 8.0)
	draw_circle(bp, 12.0, Color("#061021"))
	draw_arc(bp, 12.0, 0.0, TAU, 16, Color("#ff2a5f") if count == 0 else accent_color, 2.0)
	draw_string(font, bp + Vector2(-bsz.x * 0.5, 4.5), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)

	# "EMPTY!" mini banner when trying to draw from depleted deck
	if _empty_alert_t > 0.0:
		var ea: float = clampf(_empty_alert_t, 0.0, 1.0)
		draw_rect(Rect2(-28.0, -hh - 22.0, 56.0, 18.0), Color(1.0, 0.16, 0.37, ea), true)
		draw_string(font, Vector2(-22.0, -hh - 8.5), "EMPTY!", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 1.0, 1.0, ea))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
