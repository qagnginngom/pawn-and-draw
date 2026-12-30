class_name PersonaPanel
extends Control

## Asymmetric skewed Persona-style panel with hard drop shadow,
## thick high-contrast border, and optional crimson/cyan corner slash.

var bg_color: Color = Color("#0d0d0d")
var border_color: Color = Color("#ffffff")
var outer_border_color: Color = Color("#0d0d0d")
var shadow_color: Color = Color("#e60012")
var accent_stripe: Color = Color("#e60012")
var skew_x: float = 16.0
var shadow_offset: Vector2 = Vector2(8.0, 8.0)
var show_top_slash: bool = true
var border_width: float = 3.0


func configure(
	p_bg: Color,
	p_border: Color,
	p_shadow: Color,
	p_accent: Color,
	p_skew: float = 16.0,
	p_shadow_off: Vector2 = Vector2(8.0, 8.0),
	p_top_slash: bool = true
) -> void:
	bg_color = p_bg
	border_color = p_border
	shadow_color = p_shadow
	accent_stripe = p_accent
	skew_x = p_skew
	shadow_offset = p_shadow_off
	show_top_slash = p_top_slash
	queue_redraw()


func _make_skew_poly(rect: Rect2, sx: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(rect.position.x + sx, rect.position.y),
		Vector2(rect.end.x, rect.position.y),
		Vector2(rect.end.x - sx, rect.end.y),
		Vector2(rect.position.x, rect.end.y),
	])


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	var main_poly: PackedVector2Array = _make_skew_poly(r, skew_x)

	# Hard offset drop shadow (zero blur)
	var shad_poly: PackedVector2Array = _make_skew_poly(Rect2(shadow_offset, size), skew_x)
	draw_colored_polygon(shad_poly, shadow_color)

	# Outer ink body
	draw_colored_polygon(main_poly, bg_color)

	# Decorative sharp diagonal slash accent on top-left corner
	if show_top_slash:
		var slash_poly: PackedVector2Array = PackedVector2Array([
			Vector2(skew_x, 0.0),
			Vector2(size.x * 0.62, 0.0),
			Vector2(size.x * 0.56, 8.0),
			Vector2(skew_x - 3.0, 8.0),
		])
		draw_colored_polygon(slash_poly, accent_stripe)

		# Small sharp side wedge
		var wedge: PackedVector2Array = PackedVector2Array([
			Vector2(size.x - 22.0, size.y),
			Vector2(size.x - skew_x, size.y),
			Vector2(size.x - skew_x + 8.0, size.y - 26.0),
		])
		draw_colored_polygon(wedge, Color(accent_stripe.r, accent_stripe.g, accent_stripe.b, 0.85))

	# Crisp thick border
	var closed: PackedVector2Array = PackedVector2Array(main_poly)
	closed.append(main_poly[0])
	draw_polyline(closed, border_color, border_width, false)
	draw_polyline(closed, outer_border_color, 1.4, false)
