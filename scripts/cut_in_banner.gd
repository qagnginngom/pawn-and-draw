class_name CutInBanner
extends Node2D

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

## Dramatic Persona 5 Royal / P3R Cut-In Slash Flash Banner.
## - Torn jagged comic top/bottom black borders
## - Auto-loads res://assets/cutin.png if present; otherwise draws a sharp stylized eye/crown silhouette
## - Runs ignore_time_scale = true so it stays crisp during Slow-Motion finishers!

const CUSTOM_PORTRAIT_PATH: String = "res://assets/cutin.png"

var title_text: String = "TAKEOVER!"
var sub_text: String = ""
var accent_color: Color = Color("#e60012")
var _bar_progress: float = 0.0
var _text_offset_x: float = -480.0
var _alpha_mult: float = 1.0
var _custom_tex: Texture2D = null
var _show_eye_silhouette: bool = true


func play(p_title: String, p_sub: String, p_accent: Color, p_duration: float = 0.44, p_show_eye: bool = true) -> void:
	title_text = p_title.to_upper()
	sub_text = p_sub.to_upper()
	accent_color = p_accent
	_show_eye_silhouette = p_show_eye
	position = Vector2(640.0, 290.0)
	rotation = -0.048 # Subtle angle — BarlowCondensed-BlackItalic is already italic!
	z_index = 125
	_bar_progress = 0.0
	_text_offset_x = -520.0
	_alpha_mult = 1.0

	if _show_eye_silhouette and ResourceLoader.exists(CUSTOM_PORTRAIT_PATH):
		var res: Resource = ResourceLoader.load(CUSTOM_PORTRAIT_PATH)
		if res is Texture2D:
			_custom_tex = res as Texture2D

	queue_redraw()

	var hold_t: float = maxf(0.14, p_duration - 0.18)
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(self, "_bar_progress", 1.0, 0.075).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "_text_offset_x", 0.0, 0.095).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(hold_t)
	tw.tween_property(self, "_text_offset_x", 580.0, 0.105).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "_alpha_mult", 0.0, 0.105)
	tw.parallel().tween_property(self, "scale:y", 0.04, 0.105).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)


func _process(_delta: float) -> void:
	queue_redraw()


func _make_jagged_border(half_w: float, base_y: float, amp: float, is_top: bool) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 18
	var inner_y: float = base_y + (16.0 if is_top else -16.0)
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		var x: float = lerpf(-half_w, half_w, t)
		var spike: float = amp if (i % 2 == 0) else -amp * 0.45
		pts.append(Vector2(x, base_y + spike))
	for i: int in range(steps, -1, -1):
		var t: float = float(i) / float(steps)
		var x: float = lerpf(-half_w, half_w, t)
		pts.append(Vector2(x, inner_y))
	return pts


func _draw() -> void:
	var half_w: float = 920.0 * _bar_progress
	var half_h: float = 64.0

	# Hard offset shadow band
	var shad: PackedVector2Array = PackedVector2Array([
		Vector2(-half_w + 16.0, -half_h + 12.0),
		Vector2(half_w + 16.0, -half_h + 12.0),
		Vector2(half_w - 20.0, half_h + 12.0),
		Vector2(-half_w - 20.0, half_h + 12.0),
	])
	draw_colored_polygon(shad, Color(0.02, 0.04, 0.08, 0.90 * _alpha_mult))

	# Stark white frame slice
	var white_bar: PackedVector2Array = PackedVector2Array([
		Vector2(-half_w + 8.0, -half_h - 6.0),
		Vector2(half_w + 8.0, -half_h - 6.0),
		Vector2(half_w - 14.0, half_h + 6.0),
		Vector2(-half_w - 14.0, half_h + 6.0),
	])
	draw_colored_polygon(white_bar, Color(1.0, 1.0, 1.0, _alpha_mult))

	# Vibrant accent comic body
	var main_bar: PackedVector2Array = PackedVector2Array([
		Vector2(-half_w, -half_h + 2.0),
		Vector2(half_w, -half_h + 2.0),
		Vector2(half_w - 16.0, half_h - 2.0),
		Vector2(-half_w - 16.0, half_h - 2.0),
	])
	draw_colored_polygon(main_bar, Color(accent_color.r, accent_color.g, accent_color.b, _alpha_mult))

	# Deep inner graphic strip
	var inner_bar: PackedVector2Array = PackedVector2Array([
		Vector2(-half_w, -half_h + 16.0),
		Vector2(half_w, -half_h + 16.0),
		Vector2(half_w - 12.0, half_h - 16.0),
		Vector2(-half_w - 12.0, half_h - 16.0),
	])
	draw_colored_polygon(inner_bar, Color(0.03, 0.06, 0.12, 0.94 * _alpha_mult))

	# Torn jagged comic top & bottom black borders
	draw_colored_polygon(_make_jagged_border(half_w, -half_h + 2.0, 9.0, true), Color(0.03, 0.03, 0.05, _alpha_mult))
	draw_colored_polygon(_make_jagged_border(half_w, half_h - 2.0, 9.0, false), Color(0.03, 0.03, 0.05, _alpha_mult))

	# Comic diagonal speed lines
	for i: int in range(8):
		var ly: float = -42.0 + float(i) * 12.0
		var lx_start: float = -half_w * 0.80 + float(i % 2) * 60.0
		var lx_end: float = half_w * 0.78 - float((i + 1) % 2) * 70.0
		draw_line(Vector2(lx_start, ly), Vector2(lx_end, ly), Color(1.0, 1.0, 1.0, 0.22 * _alpha_mult), 2.2)

	# Stylized P5R Portrait / Chess-Eye Silhouette behind headline
	if _show_eye_silhouette and _bar_progress > 0.25:
		if _custom_tex != null:
			var t_rect: Rect2 = Rect2(-190.0 + _text_offset_x * 0.3, -52.0, 380.0, 104.0)
			draw_texture_rect(_custom_tex, t_rect, false, Color(1.0, 1.0, 1.0, 0.85 * _alpha_mult))
		else:
			_draw_stylized_eye_silhouette(Vector2(_text_offset_x * 0.25 - 120.0, 0.0))

	# Giant dramatic comic headline & sub-ribbon
	var font: Font = GameFontsScript.get_accent_font()
	var f_big: int = 52
	var sz: Vector2 = font.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_big)
	var pos: Vector2 = Vector2(_text_offset_x - sz.x * 0.5 + 32.0, 14.0)
	draw_string(font, pos + Vector2(6.0, 6.0), title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_big, Color(0.0, 0.0, 0.0, _alpha_mult))
	draw_string_outline(font, pos, title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_big, 9, Color(0.03, 0.03, 0.05, _alpha_mult))
	draw_string(font, pos, title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_big, Color(1.0, 1.0, 1.0, _alpha_mult))

	if sub_text != "":
		var f_sub: int = 15
		var ssz: Vector2 = font.get_string_size(sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_sub)
		var tag_w: float = ssz.x + 28.0
		var tag_rect: Rect2 = Rect2(_text_offset_x - tag_w * 0.5 + 32.0, 29.0, tag_w, 22.0)
		var tpoly: PackedVector2Array = PackedVector2Array([
			Vector2(tag_rect.position.x + 8.0, tag_rect.position.y),
			Vector2(tag_rect.end.x + 8.0, tag_rect.position.y),
			Vector2(tag_rect.end.x - 4.0, tag_rect.end.y),
			Vector2(tag_rect.position.x - 4.0, tag_rect.end.y),
		])
		draw_colored_polygon(tpoly, Color(accent_color.r, accent_color.g, accent_color.b, _alpha_mult))
		draw_string(font, Vector2(_text_offset_x - ssz.x * 0.5 + 34.0, 46.0), sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_sub, Color(0.04, 0.06, 0.12, _alpha_mult))


func _draw_stylized_eye_silhouette(c: Vector2) -> void:
	# Dramatic sharp Persona-style eye glare framed by a tilted crown silhouette
	var eye_outer: PackedVector2Array = PackedVector2Array([
		c + Vector2(-108.0, 6.0),
		c + Vector2(-36.0, -30.0),
		c + Vector2(54.0, -24.0),
		c + Vector2(104.0, 4.0),
		c + Vector2(46.0, 28.0),
		c + Vector2(-42.0, 26.0),
	])
	draw_colored_polygon(eye_outer, Color(1.0, 1.0, 1.0, 0.92 * _alpha_mult))
	# Sharp dark mask brow slash
	var brow: PackedVector2Array = PackedVector2Array([
		c + Vector2(-118.0, -4.0),
		c + Vector2(-42.0, -38.0),
		c + Vector2(68.0, -30.0),
		c + Vector2(114.0, -2.0),
		c + Vector2(52.0, -18.0),
		c + Vector2(-36.0, -24.0),
	])
	draw_colored_polygon(brow, Color(0.03, 0.03, 0.05, _alpha_mult))
	# Glowing iris + razor glint cross
	draw_circle(c + Vector2(6.0, 0.0), 21.0, Color(accent_color.r, accent_color.g, accent_color.b, 0.95 * _alpha_mult))
	draw_circle(c + Vector2(6.0, 0.0), 10.0, Color(0.03, 0.04, 0.08, _alpha_mult))
	draw_circle(c + Vector2(-2.0, -7.0), 4.5, Color(1.0, 1.0, 1.0, _alpha_mult))
	# Iconic star glint spark
	draw_line(c + Vector2(6.0, -32.0), c + Vector2(6.0, 32.0), Color(1.0, 1.0, 1.0, 0.65 * _alpha_mult), 2.5)
	draw_line(c + Vector2(-36.0, 0.0), c + Vector2(48.0, 0.0), Color(1.0, 1.0, 1.0, 0.55 * _alpha_mult), 2.0)
