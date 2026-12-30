class_name P3RMenuItem
extends Control

## Boxless Persona 3 Reload (P3R) angled typography menu button.
## Rest: crisp ice-white slanted text with no background rectangle.
## Hover/Active: slides right, zooms via TRANS_EXPO, sweeps a cyan/white slash
## highlight ribbon behind the letters, and inverts text to deep navy #061021.

signal pressed

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

var label_text: String = "ITEM"
var sub_text: String = ""
var index_tag: String = ""
var font_size: int = 42
var rest_color: Color = Color("#eaf6ff")
var hover_ribbon_color: Color = Color("#00d8ff")
var hover_text_color: Color = Color("#061021")
var is_active_tab: bool = false
var disabled: bool = false

var _is_hovered: bool = false
var _ribbon_progress: float = 0.0
var _shine_pos: float = -0.3
var _slide_x: float = 0.0
var _cur_scale: float = 1.0
var _tween: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	rotation = -0.042 # Subtle angle — BarlowCondensed-BlackItalic is already slanted!


func configure(
	p_text: String,
	p_sub: String = "",
	p_font_size: int = 42,
	p_ribbon: Color = Color("#00d8ff"),
	p_rest_col: Color = Color("#eaf6ff"),
	p_index_tag: String = ""
) -> void:
	label_text = p_text.to_upper()
	sub_text = p_sub
	font_size = p_font_size
	hover_ribbon_color = p_ribbon
	rest_color = p_rest_col
	index_tag = p_index_tag
	queue_redraw()


func set_texts(p_text: String, p_sub: String = "") -> void:
	label_text = p_text.to_upper()
	sub_text = p_sub
	queue_redraw()


func set_active_tab(val: bool) -> void:
	is_active_tab = val
	_animate_state(_is_hovered or is_active_tab)


func set_disabled(val: bool) -> void:
	disabled = val
	if disabled:
		_is_hovered = false
		_animate_state(false)
	queue_redraw()


func _ready() -> void:
	pivot_offset = Vector2(0.0, size.y * 0.5)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	resized.connect(func() -> void: pivot_offset = Vector2(0.0, size.y * 0.5))


func _process(_delta: float) -> void:
	if _tween != null and _tween.is_valid() and _tween.is_running():
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			accept_event()
			pressed.emit()


func _on_mouse_entered() -> void:
	if disabled:
		return
	_is_hovered = true
	_animate_state(true)


func _on_mouse_exited() -> void:
	_is_hovered = false
	_animate_state(is_active_tab)


func _animate_state(highlighted: bool) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var target_prog: float = 1.0 if highlighted else 0.0
	var target_x: float = 24.0 if highlighted else 0.0
	var target_sc: float = 1.12 if highlighted else 1.0
	var dur: float = 0.14 if highlighted else 0.16

	_tween = create_tween()
	_tween.tween_property(self, "_ribbon_progress", target_prog, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(self, "_slide_x", target_x, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(self, "_cur_scale", target_sc, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	if highlighted:
		_shine_pos = -0.25
		_tween.parallel().tween_property(self, "_shine_pos", 1.25, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	queue_redraw()


func _draw() -> void:
	var font: Font = GameFontsScript.get_accent_font()
	var body_font: Font = GameFontsScript.get_body_font()
	var sz: Vector2 = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var base_y: float = size.y * 0.5 + float(font_size) * 0.36
	var tx: float = 16.0 + _slide_x

	draw_set_transform(Vector2(0.0, size.y * 0.5), 0.0, Vector2(_cur_scale, _cur_scale))
	var local_y: float = base_y - size.y * 0.5

	var sub_sz: Vector2 = Vector2.ZERO
	if sub_text != "":
		sub_sz = body_font.get_string_size(sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)

	# Slanted cyan/white highlight ribbon wiping behind BOTH title & subtitle on hover/active
	if _ribbon_progress > 0.01:
		var extra_sub_w: float = (18.0 + sub_sz.x) if sub_text != "" else 0.0
		var rib_w: float = (sz.x + extra_sub_w + 46.0) * _ribbon_progress
		var top_y: float = -float(font_size) * 0.52
		var bot_y: float = float(font_size) * 0.48
		var slant: float = 16.0
		# Crisp secondary white trailing shard
		var white_poly: PackedVector2Array = PackedVector2Array([
			Vector2(tx - 14.0 + slant, top_y - 3.0),
			Vector2(tx + rib_w + 8.0 + slant, top_y - 3.0),
			Vector2(tx + rib_w + 8.0, bot_y + 3.0),
			Vector2(tx - 14.0, bot_y + 3.0),
		])
		draw_colored_polygon(white_poly, Color("#ffffff"))

		var rib_poly: PackedVector2Array = PackedVector2Array([
			Vector2(tx - 18.0 + slant, top_y),
			Vector2(tx + rib_w + slant, top_y),
			Vector2(tx + rib_w, bot_y),
			Vector2(tx - 18.0, bot_y),
		])
		draw_colored_polygon(rib_poly, hover_ribbon_color)

		# Diagonal shine wipe sweeping across the ribbon on hover
		if _shine_pos > -0.2 and _shine_pos < 1.2:
			var sx_w: float = tx - 10.0 + rib_w * _shine_pos
			var sw: float = 28.0
			var shine_poly: PackedVector2Array = PackedVector2Array([
				Vector2(sx_w + slant, top_y),
				Vector2(sx_w + sw + slant, top_y),
				Vector2(sx_w + sw, bot_y),
				Vector2(sx_w, bot_y),
			])
			draw_colored_polygon(shine_poly, Color(1.0, 1.0, 1.0, 0.42))

		# Small sharp leading diamond indicator
		var dc: Vector2 = Vector2(tx - 24.0, (top_y + bot_y) * 0.5)
		var dm: PackedVector2Array = PackedVector2Array([
			dc + Vector2(0.0, -7.0),
			dc + Vector2(7.0, 0.0),
			dc + Vector2(0.0, 7.0),
			dc + Vector2(-7.0, 0.0),
		])
		draw_colored_polygon(dm, Color("#ffffff"))

	var text_col: Color = rest_color
	if disabled:
		text_col = Color(0.55, 0.65, 0.78, 0.45)
	elif _ribbon_progress > 0.45:
		text_col = hover_text_color

	# Subtle index tag (01 -> 05) at left edge
	if index_tag != "":
		var idx_col: Color = Color("#061021") if _ribbon_progress > 0.45 else Color(0.0, 0.85, 1.0, 0.88)
		if disabled:
			idx_col = Color(0.55, 0.65, 0.78, 0.35)
		draw_string(font, Vector2(tx - 38.0 if _ribbon_progress < 0.25 else tx - 12.0, local_y - 12.0), index_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, idx_col)

	# Subtle navy shadow when unhovered for effortless legibility over ocean background
	if _ribbon_progress < 0.45:
		draw_string(font, Vector2(tx + 3.0, local_y + 3.0), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.02, 0.05, 0.12, 0.78))
	draw_string(font, Vector2(tx, local_y), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_col)

	# Small crisp inline subtitle tag beside the headline
	if sub_text != "":
		var sx: float = tx + sz.x + 18.0
		var sub_col: Color = Color("#0a1628") if _ribbon_progress > 0.45 else Color(0.56, 0.84, 1.0, 0.82)
		if disabled:
			sub_col = Color(0.55, 0.65, 0.78, 0.35)
		draw_string(body_font, Vector2(sx, local_y - 2.0), sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, sub_col)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
