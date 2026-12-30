class_name RadialActionMenu
extends Node2D

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

## Persona 5 Royal (P5R) Radial Action Menu bursting around an attacking chess piece.
## 4 Finishers: SHOOT, SLASH, SLAM, SNIPE + CANCEL tucked cleanly below.
## Strictly typed GDScript (zero := operator).

signal action_selected(action_name: String, from_cell: Vector2i, to_cell: Vector2i)
signal cancelled

var from_cell: Vector2i = Vector2i(-1, -1)
var to_cell: Vector2i = Vector2i(-1, -1)

var _items: Array[Dictionary] = []
var _hovered_idx: int = -1
var _open_progress: float = 0.0
var _open_tween: Tween = null
var _pulse: float = 0.0


func open(world_pos: Vector2, p_from: Vector2i, p_to: Vector2i) -> void:
	from_cell = p_from
	to_cell = p_to
	position = Vector2(clampf(world_pos.x, 195.0, 1085.0), clampf(world_pos.y, 130.0, 520.0))
	z_index = 95

	_items = [
		{
			"id": "shoot",
			"label": "SHOOT",
			"key": "1",
			"offset": Vector2(-120.0, -58.0),
			"rot": -0.14,
			"color": Color("#ff5e3a"),
			"size": Vector2(122.0, 38.0),
		},
		{
			"id": "slash",
			"label": "SLASH",
			"key": "2",
			"offset": Vector2(120.0, -54.0),
			"rot": 0.11,
			"color": Color("#00d8ff"),
			"size": Vector2(122.0, 38.0),
		},
		{
			"id": "slam",
			"label": "SLAM",
			"key": "3",
			"offset": Vector2(-122.0, 44.0),
			"rot": 0.10,
			"color": Color("#ffe600"),
			"size": Vector2(122.0, 38.0),
		},
		{
			"id": "snipe",
			"label": "SNIPE",
			"key": "4",
			"offset": Vector2(122.0, 46.0),
			"rot": -0.10,
			"color": Color("#ff2e55"),
			"size": Vector2(122.0, 38.0),
		},
		{
			"id": "cancel",
			"label": "CANCEL",
			"key": "ESC",
			"offset": Vector2(0.0, 104.0),
			"rot": -0.04,
			"color": Color("#a8b2d1"),
			"size": Vector2(120.0, 32.0),
		},
	]

	_hovered_idx = -1
	_open_progress = 0.0
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_open_tween = create_tween()
	_open_tween.tween_property(self, "_open_progress", 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	queue_redraw()


func _process(delta: float) -> void:
	_pulse += delta * 8.0
	var local_m: Vector2 = get_local_mouse_position()
	var found_idx: int = -1
	for i: int in range(_items.size()):
		var it: Dictionary = _items[i]
		var center: Vector2 = (it["offset"] as Vector2) * _open_progress
		var sz: Vector2 = it["size"] as Vector2
		var rect: Rect2 = Rect2(center - sz * 0.5, sz).grow(8.0)
		if rect.has_point(local_m):
			found_idx = i
			break
	_hovered_idx = found_idx
	queue_redraw()


func _input(event: InputEvent) -> void:
	if _open_progress < 0.25:
		return

	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				_emit_cancel()
				return
			if ke.keycode == KEY_1 or ke.keycode == KEY_Q:
				get_viewport().set_input_as_handled()
				_emit_choice("shoot")
				return
			if ke.keycode == KEY_2 or ke.keycode == KEY_W:
				get_viewport().set_input_as_handled()
				_emit_choice("slash")
				return
			if ke.keycode == KEY_3 or ke.keycode == KEY_E:
				get_viewport().set_input_as_handled()
				_emit_choice("slam")
				return
			if ke.keycode == KEY_4 or ke.keycode == KEY_R:
				get_viewport().set_input_as_handled()
				_emit_choice("snipe")
				return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				get_viewport().set_input_as_handled()
				_emit_cancel()
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				get_viewport().set_input_as_handled()
				if _hovered_idx >= 0 and _hovered_idx < _items.size():
					var cid: String = str(_items[_hovered_idx]["id"])
					if cid == "cancel":
						_emit_cancel()
					else:
						_emit_choice(cid)
				else:
					_emit_cancel()


func _emit_choice(action_id: String) -> void:
	var f: Vector2i = from_cell
	var t: Vector2i = to_cell
	action_selected.emit(action_id, f, t)
	queue_free()


func _emit_cancel() -> void:
	cancelled.emit()
	queue_free()


func _draw() -> void:
	var font: Font = GameFontsScript.get_display_font()
	var ring_r: float = 34.0 * _open_progress
	var ring_col: Color = Color(1.0, 0.90, 0.0, 0.85) if _hovered_idx >= 0 else Color(0.0, 0.85, 1.0, 0.72)
	draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, 24, ring_col, 2.5)
	draw_arc(Vector2.ZERO, ring_r + 6.0, _pulse * 0.4, _pulse * 0.4 + PI * 1.1, 18, Color(1.0, 1.0, 1.0, 0.65), 1.8)

	for i: int in range(_items.size()):
		var it: Dictionary = _items[i]
		var end_pt: Vector2 = (it["offset"] as Vector2) * _open_progress
		var col: Color = it["color"] as Color
		var is_hov: bool = (i == _hovered_idx)
		draw_line(Vector2.ZERO, end_pt, Color("#0a1628"), 5.0 if is_hov else 2.8)
		draw_line(Vector2.ZERO, end_pt, Color("#ffffff") if is_hov else col, 2.4 if is_hov else 1.5)

	for i: int in range(_items.size()):
		var it: Dictionary = _items[i]
		var center: Vector2 = (it["offset"] as Vector2) * _open_progress
		var rot: float = float(it["rot"])
		var col: Color = it["color"] as Color
		var sz: Vector2 = it["size"] as Vector2
		var lbl: String = str(it["label"])
		var key_txt: String = str(it["key"])
		var is_hov: bool = (i == _hovered_idx)
		var sc: float = (1.18 if is_hov else 1.0) * _open_progress

		draw_set_transform(center, rot, Vector2(sc, sc))
		var hw: float = sz.x * 0.5
		var hh: float = sz.y * 0.5
		var skew: float = 11.0
		var poly: PackedVector2Array = PackedVector2Array([
			Vector2(-hw + skew, -hh),
			Vector2(hw + skew, -hh),
			Vector2(hw - skew, hh),
			Vector2(-hw - skew, hh),
		])
		var shad_off: Vector2 = Vector2(7.0, 7.0) if is_hov else Vector2(4.0, 4.0)
		var shad: PackedVector2Array = PackedVector2Array([
			poly[0] + shad_off,
			poly[1] + shad_off,
			poly[2] + shad_off,
			poly[3] + shad_off,
		])
		draw_colored_polygon(shad, Color("#ffffff") if is_hov else Color("#061021"))

		var bg_col: Color = col if is_hov else Color("#0a1628")
		var fg_col: Color = Color("#061021") if is_hov else Color("#ffffff")
		var bd_col: Color = Color("#061021") if is_hov else col
		draw_colored_polygon(poly, bg_col)
		var cl: PackedVector2Array = PackedVector2Array(poly)
		cl.append(poly[0])
		draw_polyline(cl, bd_col, 3.0 if is_hov else 2.2, false)

		var key_poly: PackedVector2Array = PackedVector2Array([
			Vector2(-hw + 4.0, -hh + 5.0),
			Vector2(-hw + 30.0, -hh + 5.0),
			Vector2(-hw + 24.0, hh - 5.0),
			Vector2(-hw - 2.0, hh - 5.0),
		])
		draw_colored_polygon(key_poly, Color("#061021") if is_hov else col)
		var ksz: Vector2 = font.get_string_size(key_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
		draw_string(font, Vector2(-hw + 14.0 - ksz.x * 0.5, 4.0), key_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#ffffff") if is_hov else Color("#061021"))

		var tsz: Vector2 = font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		draw_string(font, Vector2(14.0 - tsz.x * 0.5, 5.5), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, fg_col)

		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
