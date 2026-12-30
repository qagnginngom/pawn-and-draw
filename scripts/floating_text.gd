class_name FloatingText
extends Node2D

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

## Punchy Persona-style comic popup text: tilted, hard drop shadow,
## thick black outline, explosive pop scale, and snappy fade.

var text: String = ""
var color: Color = Color.WHITE
var font_size: int = 26
var drift: Vector2 = Vector2(0.0, -64.0)
var life: float = 0.85

var _elapsed: float = 0.0


func setup(p_text: String, p_color: Color, p_size: int = 26, p_drift: Vector2 = Vector2(0.0, -64.0), p_life: float = 0.85) -> void:
	text = p_text.to_upper()
	color = p_color
	font_size = p_size
	drift = p_drift
	life = p_life
	rotation = randf_range(-0.14, -0.05)
	scale = Vector2(0.20, 0.20)
	var tw: Tween = create_tween()
	tw.tween_property(self, "scale", Vector2(1.52, 1.52), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2(1.04, 1.04), 0.10).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	queue_redraw()


func _process(delta: float) -> void:
	_elapsed += delta
	position += drift * delta * maxf(0.16, 1.0 - (_elapsed / life))
	var alpha: float = 1.0
	if _elapsed > life * 0.56:
		alpha = 1.0 - ((_elapsed - life * 0.56) / (life * 0.44))
	modulate.a = clampf(alpha, 0.0, 1.0)
	if _elapsed >= life:
		queue_free()
	else:
		queue_redraw()


func _draw() -> void:
	var font: Font = GameFontsScript.get_accent_font()
	var sz: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pos: Vector2 = Vector2(-sz.x * 0.5, sz.y * 0.35)
	# Solid hard drop shadow
	draw_string(font, pos + Vector2(4.0, 4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#0d0d0d"))
	# Thick comic black outline + crisp colored face
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color("#0d0d0d"))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
