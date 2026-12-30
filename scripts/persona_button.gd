class_name PersonaButton
extends Control

## Snappy angled Persona-style button with hard drop shadow,
## instant color inversion on hover, punch scale, and micro-jitter.

signal pressed

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

var label_text: String = "BUTTON"
var normal_bg: Color = Color("#e60012")
var normal_fg: Color = Color("#ffffff")
var normal_border: Color = Color("#ffffff")
var hover_bg: Color = Color("#ffffff")
var hover_fg: Color = Color("#0d0d0d")
var hover_border: Color = Color("#e60012")
var shadow_color: Color = Color("#0d0d0d")
var font_size: int = 18
var skew_x: float = 12.0
var disabled: bool = false

var _is_hovered: bool = false
var _is_pressed: bool = false
var _jitter_time: float = 0.0
var _jitter_off: Vector2 = Vector2.ZERO
var _scale_tween: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func configure(
	p_text: String,
	p_bg: Color,
	p_fg: Color,
	p_border: Color,
	p_hover_bg: Color,
	p_hover_fg: Color,
	p_hover_border: Color,
	p_shadow: Color,
	p_font_size: int = 16,
	p_skew: float = 12.0
) -> void:
	label_text = p_text
	normal_bg = p_bg
	normal_fg = p_fg
	normal_border = p_border
	hover_bg = p_hover_bg
	hover_fg = p_hover_fg
	hover_border = p_hover_border
	shadow_color = p_shadow
	font_size = p_font_size
	skew_x = p_skew
	queue_redraw()


func set_text(p_text: String) -> void:
	label_text = p_text
	queue_redraw()


func set_disabled(val: bool) -> void:
	disabled = val
	if disabled:
		_is_hovered = false
		_is_pressed = false
		_jitter_off = Vector2.ZERO
		scale = Vector2.ONE
	queue_redraw()


func _ready() -> void:
	pivot_offset = size * 0.5
	mouse_entered.connect(_on_enter)
	mouse_exited.connect(_on_exit)
	resized.connect(func() -> void: pivot_offset = size * 0.5)


func _process(delta: float) -> void:
	if _is_hovered and not disabled:
		_jitter_time += delta
		if _jitter_time >= 0.045:
			_jitter_time = 0.0
			_jitter_off = Vector2(randf_range(-1.4, 1.4), randf_range(-1.1, 1.1))
			queue_redraw()
	elif _jitter_off != Vector2.ZERO:
		_jitter_off = Vector2.ZERO
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_is_pressed = true
				_punch_scale(Vector2(0.95, 0.95), 0.06)
				queue_redraw()
			elif _is_pressed:
				_is_pressed = false
				_punch_scale(Vector2(1.08, 1.08), 0.12)
				queue_redraw()
				accept_event()
				pressed.emit()


func _on_enter() -> void:
	if disabled:
		return
	_is_hovered = true
	_punch_scale(Vector2(1.07, 1.07), 0.12)
	queue_redraw()


func _on_exit() -> void:
	_is_hovered = false
	_is_pressed = false
	_punch_scale(Vector2.ONE, 0.12)
	queue_redraw()


func _punch_scale(target: Vector2, dur: float) -> void:
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	_scale_tween = create_tween()
	_scale_tween.tween_property(self, "scale", target, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var bg: Color = normal_bg
	var fg: Color = normal_fg
	var bd: Color = normal_border
	if disabled:
		bg = Color("#24222b")
		fg = Color("#6f6a7d")
		bd = Color("#3e3a4a")
	elif _is_hovered:
		bg = hover_bg
		fg = hover_fg
		bd = hover_border

	var sh_off: Vector2 = Vector2(8.0, 8.0) if (_is_hovered and not disabled) else Vector2(5.0, 5.0)
	if _is_pressed:
		sh_off = Vector2(2.0, 2.0)

	var r: Rect2 = Rect2(_jitter_off, size)
	var poly: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + skew_x, r.position.y),
		Vector2(r.end.x, r.position.y),
		Vector2(r.end.x - skew_x, r.end.y),
		Vector2(r.position.x, r.end.y),
	])
	var sh_poly: PackedVector2Array = PackedVector2Array([
		poly[0] + sh_off,
		poly[1] + sh_off,
		poly[2] + sh_off,
		poly[3] + sh_off,
	])

	draw_colored_polygon(sh_poly, shadow_color)
	draw_colored_polygon(poly, bg)
	var closed: PackedVector2Array = PackedVector2Array(poly)
	closed.append(poly[0])
	draw_polyline(closed, bd, 3.0 if _is_hovered else 2.4, false)

	var font: Font = GameFontsScript.get_display_font()
	var draw_fsz: int = font_size + 2
	var sz: Vector2 = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, draw_fsz)
	var txt_pos: Vector2 = r.get_center() + Vector2(-sz.x * 0.5, float(draw_fsz) * 0.35)
	if not disabled and _is_hovered:
		draw_string(font, txt_pos + Vector2(2.0, 2.0), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, draw_fsz, Color(0.0, 0.0, 0.0, 0.25))
	draw_string(font, txt_pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, draw_fsz, fg)
