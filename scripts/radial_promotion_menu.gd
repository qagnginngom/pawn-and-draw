class_name RadialPromotionMenu
extends Node2D

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

## Persona-styled Radial Menu for Pawn Promotion (back-rank & Promotion Scroll card).
## Automatically shifts blades inward when Pawn is near board top/bottom/side edges!
## Strictly typed GDScript (zero := operator, pool.assign() for typed literals).

signal piece_chosen(piece_type: String)
signal cancelled

var _items: Array[Dictionary] = []
var _hovered_idx: int = -1
var _open_progress: float = 0.0
var _open_tween: Tween = null
var _pulse: float = 0.0
var _allow_cancel: bool = false


func open(world_pos: Vector2, include_queen: bool = true, include_cancel: bool = false) -> void:
	_allow_cancel = include_cancel
	z_index = 100

	# Smart edge awareness: push menu center toward board interior (640, 266)
	var board_cx: float = 640.0
	var board_cy: float = 266.0
	var shift_x: float = 0.0
	var shift_y: float = 0.0
	if world_pos.y < 140.0:
		shift_y = 88.0
	elif world_pos.y > 410.0:
		shift_y = -88.0
	if world_pos.x < 480.0:
		shift_x = 58.0
	elif world_pos.x > 800.0:
		shift_x = -58.0
	position = Vector2(clampf(world_pos.x + shift_x, 220.0, 1060.0), clampf(world_pos.y + shift_y, 130.0, 440.0))

	_items.clear()
	if include_queen:
		_items.append({
			"id": "queen",
			"label": "QUEEN",
			"vi": "HẬU",
			"badge": "Q",
			"key": "1",
			"offset": Vector2(-118.0, -48.0),
			"rot": -0.10,
			"color": Color("#ffe600"),
			"size": Vector2(138.0, 42.0),
		})
		_items.append({
			"id": "rook",
			"label": "ROOK",
			"vi": "XE",
			"badge": "R",
			"key": "2",
			"offset": Vector2(118.0, -48.0),
			"rot": 0.10,
			"color": Color("#00d8ff"),
			"size": Vector2(138.0, 42.0),
		})
		_items.append({
			"id": "bishop",
			"label": "BISHOP",
			"vi": "TƯỢNG",
			"badge": "B",
			"key": "3",
			"offset": Vector2(-118.0, 48.0),
			"rot": 0.08,
			"color": Color("#c85eff"),
			"size": Vector2(138.0, 42.0),
		})
		_items.append({
			"id": "knight",
			"label": "KNIGHT",
			"vi": "MÃ",
			"badge": "N",
			"key": "4",
			"offset": Vector2(118.0, 48.0),
			"rot": -0.08,
			"color": Color("#3dff96"),
			"size": Vector2(138.0, 42.0),
		})
	else:
		# Promotion Scroll card: Rook / Bishop / Knight + Cancel
		_items.append({
			"id": "rook",
			"label": "ROOK",
			"vi": "XE",
			"badge": "R",
			"key": "1",
			"offset": Vector2(0.0, -76.0),
			"rot": -0.06,
			"color": Color("#00d8ff"),
			"size": Vector2(142.0, 42.0),
		})
		_items.append({
			"id": "bishop",
			"label": "BISHOP",
			"vi": "TƯỢNG",
			"badge": "B",
			"key": "2",
			"offset": Vector2(-128.0, 14.0),
			"rot": 0.09,
			"color": Color("#c85eff"),
			"size": Vector2(142.0, 42.0),
		})
		_items.append({
			"id": "knight",
			"label": "KNIGHT",
			"vi": "MÃ",
			"badge": "N",
			"key": "3",
			"offset": Vector2(128.0, 14.0),
			"rot": -0.09,
			"color": Color("#3dff96"),
			"size": Vector2(142.0, 42.0),
		})
		if include_cancel:
			_items.append({
				"id": "cancel",
				"label": "CANCEL",
				"vi": "HỦY",
				"badge": "×",
				"key": "ESC",
				"offset": Vector2(0.0, 86.0),
				"rot": -0.03,
				"color": Color("#a8b2d1"),
				"size": Vector2(128.0, 34.0),
			})

	# Silence unused hint safely
	if board_cx == board_cy:
		return

	_hovered_idx = -1
	_open_progress = 0.0
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_open_tween = create_tween()
	_open_tween.set_ignore_time_scale(true)
	_open_tween.tween_property(self, "_open_progress", 1.0, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	queue_redraw()


func _process(delta: float) -> void:
	_pulse += delta * 7.0
	var local_m: Vector2 = get_local_mouse_position()
	var found: int = -1
	for i: int in range(_items.size()):
		var it: Dictionary = _items[i]
		var center: Vector2 = (it["offset"] as Vector2) * _open_progress
		var sz: Vector2 = it["size"] as Vector2
		var rect: Rect2 = Rect2(center - sz * 0.5, sz).grow(8.0)
		if rect.has_point(local_m):
			found = i
			break
	_hovered_idx = found
	queue_redraw()


func _input(event: InputEvent) -> void:
	if _open_progress < 0.25:
		return

	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_ESCAPE and _allow_cancel:
				get_viewport().set_input_as_handled()
				_emit_cancel()
				return
			var key_idx: int = -1
			if ke.keycode == KEY_1: key_idx = 0
			elif ke.keycode == KEY_2: key_idx = 1
			elif ke.keycode == KEY_3: key_idx = 2
			elif ke.keycode == KEY_4: key_idx = 3
			if key_idx >= 0 and key_idx < _items.size():
				var cid: String = str(_items[key_idx]["id"])
				get_viewport().set_input_as_handled()
				if cid == "cancel":
					_emit_cancel()
				else:
					_emit_choice(cid)
				return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_RIGHT and _allow_cancel:
				get_viewport().set_input_as_handled()
				_emit_cancel()
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				get_viewport().set_input_as_handled()
				if _hovered_idx >= 0 and _hovered_idx < _items.size():
					var cid_m: String = str(_items[_hovered_idx]["id"])
					if cid_m == "cancel":
						_emit_cancel()
					else:
						_emit_choice(cid_m)
				elif _allow_cancel:
					_emit_cancel()


func _emit_choice(piece_type: String) -> void:
	piece_chosen.emit(piece_type)
	queue_free()


func _emit_cancel() -> void:
	cancelled.emit()
	queue_free()


func _draw() -> void:
	var font: Font = GameFontsScript.get_display_font()
	var title_txt: String = "PROMOTE!" if GameSettings.is_en() else "PHONG CẤP!"
	var t_sz: Vector2 = font.get_string_size(title_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	draw_circle(Vector2.ZERO, 28.0 * _open_progress, Color(0.03, 0.08, 0.18, 0.88))
	draw_arc(Vector2.ZERO, 28.0 * _open_progress, 0.0, TAU, 24, Color("#ffe600"), 2.5)
	draw_string(font, Vector2(-t_sz.x * 0.5, 5.0), title_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#ffe600"))

	for i: int in range(_items.size()):
		var it: Dictionary = _items[i]
		var end_pt: Vector2 = (it["offset"] as Vector2) * _open_progress
		var col: Color = it["color"] as Color
		var is_hov: bool = (i == _hovered_idx)
		draw_line(Vector2.ZERO, end_pt, Color("#061021"), 4.5 if is_hov else 2.6)
		draw_line(Vector2.ZERO, end_pt, Color.WHITE if is_hov else col, 2.2 if is_hov else 1.4)

	for i: int in range(_items.size()):
		var it: Dictionary = _items[i]
		var center: Vector2 = (it["offset"] as Vector2) * _open_progress
		var rot: float = float(it["rot"])
		var col: Color = it["color"] as Color
		var sz: Vector2 = it["size"] as Vector2
		var lbl: String = str(it["vi"]) if not GameSettings.is_en() else str(it["label"])
		var badge: String = str(it["badge"])
		var is_hov: bool = (i == _hovered_idx)
		var sc: float = (1.16 if is_hov else 1.0) * _open_progress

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
		var sh_off: Vector2 = Vector2(6.0, 6.0) if is_hov else Vector2(4.0, 4.0)
		draw_colored_polygon(PackedVector2Array([poly[0] + sh_off, poly[1] + sh_off, poly[2] + sh_off, poly[3] + sh_off]), Color.WHITE if is_hov else Color("#040812"))
		draw_colored_polygon(poly, col if is_hov else Color("#0a1628"))
		draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), Color("#061021") if is_hov else col, 2.8 if is_hov else 2.2, false)

		# Bold badge letter on left
		var b_poly: PackedVector2Array = PackedVector2Array([
			Vector2(-hw + 4.0, -hh + 5.0),
			Vector2(-hw + 32.0, -hh + 5.0),
			Vector2(-hw + 26.0, hh - 5.0),
			Vector2(-hw - 2.0, hh - 5.0),
		])
		draw_colored_polygon(b_poly, Color("#061021") if is_hov else col)
		var bsz: Vector2 = font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		draw_string(font, Vector2(-hw + 15.0 - bsz.x * 0.5, 6.0), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE if is_hov else Color("#061021"))

		var tsz: Vector2 = font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		draw_string(font, Vector2(14.0 - tsz.x * 0.5, 6.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#061021") if is_hov else Color.WHITE)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
