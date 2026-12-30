class_name PersonaEnergyBar
extends Control

## Persona-style row of 10 slanted parallelogram Energy crystals/gems
## with hard drop shadows, crisp borders, and snappy fill-punch animation.

var max_energy: int = 10
var current_energy: int = 2
var active_color: Color = Color("#00e5ff")
var secondary_color: Color = Color("#ffe600")
var inactive_color: Color = Color("#1f1e26")
var _pulse: float = 0.0
var _flash_alpha: float = 0.0
var _flash_tween: Tween = null


func set_energy(value: int, p_max: int = 10) -> void:
	var changed: bool = (value != current_energy)
	current_energy = clampi(value, 0, p_max)
	max_energy = p_max
	if changed:
		_flash_alpha = 1.0
		if _flash_tween != null and _flash_tween.is_valid():
			_flash_tween.kill()
		_flash_tween = create_tween()
		_flash_tween.tween_property(self, "_flash_alpha", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	queue_redraw()


func _process(delta: float) -> void:
	_pulse += delta * 5.0
	queue_redraw()


func _draw() -> void:
	if max_energy <= 0:
		return
	var gap: float = 4.0
	var slant: float = 7.0
	var usable_w: float = size.x - slant - 4.0
	var gem_w: float = (usable_w - gap * float(max_energy - 1)) / float(max_energy)
	var gem_h: float = size.y - 6.0

	for i: int in range(max_energy):
		var x: float = 2.0 + float(i) * (gem_w + gap)
		var poly: PackedVector2Array = PackedVector2Array([
			Vector2(x + slant, 2.0),
			Vector2(x + slant + gem_w, 2.0),
			Vector2(x + gem_w, 2.0 + gem_h),
			Vector2(x, 2.0 + gem_h),
		])
		var shadow: PackedVector2Array = PackedVector2Array([
			poly[0] + Vector2(3.0, 3.0),
			poly[1] + Vector2(3.0, 3.0),
			poly[2] + Vector2(3.0, 3.0),
			poly[3] + Vector2(3.0, 3.0),
		])
		draw_colored_polygon(shadow, Color("#050507"))

		var is_lit: bool = (i < current_energy)
		var is_full: bool = (current_energy >= max_energy and max_energy > 0)
		var fill_col: Color = inactive_color
		if is_lit:
			var t: float = float(i) / float(maxi(1, max_energy - 1))
			fill_col = active_color.lerp(secondary_color, t * 0.45)
			if is_full:
				var full_glow: float = 0.22 * (0.5 + 0.5 * sin(_pulse * 1.9 - float(i) * 0.45))
				fill_col = fill_col.lerp(Color.WHITE, full_glow + _flash_alpha * 0.65)
			elif i == current_energy - 1:
				var glow: float = 0.14 * (0.5 + 0.5 * sin(_pulse * 1.4))
				fill_col = fill_col.lerp(Color.WHITE, glow + _flash_alpha * 0.65)

		draw_colored_polygon(poly, fill_col)

		# Diagonal bright slash glint on lit gems
		if is_lit:
			var glint: PackedVector2Array = PackedVector2Array([
				poly[0] + Vector2(2.0, 1.0),
				poly[0] + Vector2(gem_w * 0.50, 1.0),
				poly[3] + Vector2(gem_w * 0.25, -1.0),
				poly[3] + Vector2(2.0, -1.0),
			])
			draw_colored_polygon(glint, Color(1.0, 1.0, 1.0, 0.38))

		var closed: PackedVector2Array = PackedVector2Array(poly)
		closed.append(poly[0])
		var border: Color = Color.WHITE if is_lit else Color("#4a4859")
		draw_polyline(closed, border, 1.8 if is_lit else 1.2, false)
