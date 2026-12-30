class_name ChessPiece
extends Node2D

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

## Persona-styled high-contrast procedural chess piece renderer (White & Black).
## Stark black/white/crimson palette with spinning star & sharp triangle bursts
## underneath selected, swap, check, or card-target pieces.

var piece_type: String = "pawn" # "king", "queen", "rook", "bishop", "knight", "pawn"
var team: int = ChessRules.TEAM_WHITE
var grid_pos: Vector2i = Vector2i.ZERO
var tile_size: float = 58.0
var has_moved: bool = false

# Status effects
var frozen_turns: int = 0
var bribed: bool = false
var frozen_just_applied: bool = false

# Visual flags
var is_selected: bool = false
var is_in_check_king: bool = false
var is_card_target: bool = false
var is_swap_first: bool = false

var _bob_phase: float = 0.0
var _spin_angle: float = 0.0
var _flash_amount: float = 0.0
var _squash: Vector2 = Vector2.ONE
var _move_tween: Tween = null
var _flash_tween: Tween = null


func setup(p_type: String, p_team: int, p_grid_pos: Vector2i, p_tile_size: float) -> void:
	piece_type = p_type
	team = p_team
	grid_pos = p_grid_pos
	tile_size = p_tile_size
	has_moved = false
	frozen_turns = 0
	bribed = false
	frozen_just_applied = false
	_bob_phase = randf() * TAU
	_spin_angle = randf() * TAU
	queue_redraw()


func _process(delta: float) -> void:
	_bob_phase += delta * (4.6 if (is_selected or is_in_check_king or is_swap_first) else 2.2)
	_spin_angle += delta * (2.6 if is_in_check_king else 1.6)
	queue_redraw()


func move_to_world(target_pos: Vector2, duration: float = 0.14, arc_height: float = 13.0, on_land: Callable = Callable()) -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	var start_pos: Vector2 = position
	var mid_pos: Vector2 = (start_pos + target_pos) * 0.5 + Vector2(0.0, -arc_height)
	_move_tween = create_tween()
	_move_tween.tween_property(self, "position", mid_pos, duration * 0.5).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_move_tween.parallel().tween_property(self, "_squash", Vector2(0.84, 1.20), duration * 0.5)
	_move_tween.tween_property(self, "position", target_pos, duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_move_tween.parallel().tween_property(self, "_squash", Vector2(1.18, 0.84), duration * 0.25)
	if on_land.is_valid():
		_move_tween.tween_callback(on_land)
	_move_tween.tween_property(self, "_squash", Vector2.ONE, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func flash_hit(strength: float = 1.0) -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_amount = strength
	_squash = Vector2(1.26, 0.78)
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "_flash_amount", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.parallel().tween_property(self, "_squash", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func get_display_letter() -> String:
	match piece_type:
		"king":
			return "K"
		"queen":
			return "Q"
		"rook":
			return "R"
		"bishop":
			return "B"
		"knight":
			return "N"
		"pawn":
			return "P"
	return "?"


func _draw_star_burst(center: Vector2, outer_r: float, inner_r: float, points: int, rot: float, fill: Color, outline: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var total: int = points * 2
	for i: int in range(total):
		var ang: float = rot + float(i) * (TAU / float(total))
		var r: float = outer_r if (i % 2 == 0) else inner_r
		pts.append(center + Vector2(cos(ang), sin(ang)) * r)
	draw_colored_polygon(pts, fill)
	var closed: PackedVector2Array = PackedVector2Array(pts)
	closed.append(pts[0])
	draw_polyline(closed, outline, 1.8, false)


func _draw() -> void:
	var s: float = tile_size * 0.42
	var is_white: bool = (team == ChessRules.TEAM_WHITE)
	var bob: float = sin(_bob_phase) * (2.6 if (is_selected or is_swap_first) else 0.6)
	var center: Vector2 = Vector2(0.0, bob - 1.5)
	var base_pt: Vector2 = Vector2(0.0, s * 0.64)

	# Hard flat Persona contact shadow
	draw_set_transform(Vector2(3.0, s * 0.72), 0.0, Vector2(1.0, 0.34))
	draw_circle(Vector2.ZERO, s * 0.86, Color(0.05, 0.05, 0.06, 0.75))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Spinning jagged star / triangle aura under special pieces
	if is_in_check_king:
		var pulse_r: float = s * (1.16 + 0.14 * sin(_bob_phase * 2.4))
		_draw_star_burst(Vector2.ZERO, pulse_r, s * 0.62, 6, _spin_angle, Color("#e60012"), Color("#ffffff"))
	elif is_swap_first:
		_draw_star_burst(base_pt, s * 1.08, s * 0.60, 4, _spin_angle, Color("#00e5ff"), Color("#0d0d0d"))
	elif is_selected:
		_draw_star_burst(base_pt, s * 1.12, s * 0.64, 5, _spin_angle, Color("#ffe600"), Color("#0d0d0d"))
	elif is_card_target:
		_draw_star_burst(base_pt, s * 0.98, s * 0.62, 3, -_spin_angle * 0.8, Color(0.28, 1.0, 0.60, 0.82), Color("#0d0d0d"))

	# Squash/stretch transform around base
	var pivot: Vector2 = Vector2(0.0, s * 0.66)
	draw_set_transform(pivot, 0.0, _squash)
	var lc: Vector2 = center - pivot

	# Bold stark Persona palette
	var base_fill: Color = Color("#ffffff") if is_white else Color("#121216")
	var accent: Color = Color("#00d8ff") if is_white else Color("#e60012")
	var outline: Color = Color("#0d0d0d") if is_white else Color("#ffffff")
	if piece_type == "king" or piece_type == "queen":
		accent = Color("#ffe600") if is_white else Color("#e60012")

	var fill: Color = base_fill.lerp(Color.WHITE, clampf(_flash_amount, 0.0, 1.0))
	if frozen_turns > 0:
		var lock_tint: Color = Color("#c86bff") if bribed else Color("#ff9838")
		fill = fill.lerp(lock_tint, 0.30)

	match piece_type:
		"king":
			_draw_king(lc, s, fill, outline, accent)
		"queen":
			_draw_queen(lc, s, fill, outline, accent)
		"rook":
			_draw_rook(lc, s, fill, outline, accent)
		"bishop":
			_draw_bishop(lc, s, fill, outline, accent)
		"knight":
			_draw_knight(lc, s, fill, outline, accent)
		"pawn":
			_draw_pawn(lc, s, fill, outline, accent)

	# Sharp bold ASCII piece label on chest/base
	var font: Font = GameFontsScript.get_display_font()
	var letter: String = get_display_letter()
	var letter_col: Color = Color("#0d0d0d") if is_white else Color("#ffffff")
	var f_size: int = int(tile_size * 0.19)
	draw_string(font, lc + Vector2(-float(f_size) * 0.34, s * 0.56), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, f_size, letter_col)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Skewed Persona status badge for Bear Trap / Bribe lock
	if frozen_turns > 0:
		var badge_col: Color = Color("#c86bff") if bribed else Color("#ff9838")
		var badge_txt: String = "B%d" % frozen_turns if bribed else "T%d" % frozen_turns
		var bx: float = s * 0.12
		var by: float = -s * 1.02
		var bp: PackedVector2Array = PackedVector2Array([
			Vector2(bx + 5.0, by),
			Vector2(bx + 29.0, by),
			Vector2(bx + 24.0, by + 18.0),
			Vector2(bx, by + 18.0),
		])
		var b_sh: PackedVector2Array = PackedVector2Array([
			bp[0] + Vector2(2.0, 2.0),
			bp[1] + Vector2(2.0, 2.0),
			bp[2] + Vector2(2.0, 2.0),
			bp[3] + Vector2(2.0, 2.0),
		])
		draw_colored_polygon(b_sh, Color("#0d0d0d"))
		draw_colored_polygon(bp, badge_col)
		var bcl: PackedVector2Array = PackedVector2Array(bp)
		bcl.append(bp[0])
		draw_polyline(bcl, Color("#0d0d0d"), 1.8, false)
		draw_string(font, Vector2(bx + 6.0, by + 13.5), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#0d0d0d"))
		draw_line(Vector2(-s * 0.58, s * 0.10), Vector2(s * 0.58, s * 0.44), badge_col, 2.8, false)
		draw_line(Vector2(s * 0.58, s * 0.10), Vector2(-s * 0.58, s * 0.44), badge_col, 2.8, false)


func _draw_poly_outline(pts: PackedVector2Array, fill: Color, outline: Color, w: float) -> void:
	draw_colored_polygon(pts, fill)
	var closed: PackedVector2Array = PackedVector2Array(pts)
	closed.append(pts[0])
	draw_polyline(closed, outline, w, false)


func _draw_king(c: Vector2, s: float, fill: Color, outline: Color, accent: Color) -> void:
	draw_rect(Rect2(c + Vector2(-s * 0.09, -s * 1.14), Vector2(s * 0.18, s * 0.44)), accent, true)
	draw_rect(Rect2(c + Vector2(-s * 0.26, -s * 0.98), Vector2(s * 0.52, s * 0.16)), accent, true)
	var pts: PackedVector2Array = PackedVector2Array([
		c + Vector2(-s * 0.68, s * 0.66),
		c + Vector2(s * 0.68, s * 0.66),
		c + Vector2(s * 0.56, s * 0.28),
		c + Vector2(s * 0.68, -s * 0.38),
		c + Vector2(s * 0.28, -s * 0.18),
		c + Vector2(0.0, -s * 0.70),
		c + Vector2(-s * 0.28, -s * 0.18),
		c + Vector2(-s * 0.68, -s * 0.38),
		c + Vector2(-s * 0.56, s * 0.28),
	])
	_draw_poly_outline(pts, fill, outline, 2.6)
	draw_rect(Rect2(c + Vector2(-s * 0.52, s * 0.14), Vector2(s * 1.04, s * 0.15)), accent, true)
	draw_circle(c + Vector2(0.0, -s * 0.72), s * 0.09, accent)


func _draw_queen(c: Vector2, s: float, fill: Color, outline: Color, accent: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		c + Vector2(-s * 0.66, s * 0.66),
		c + Vector2(s * 0.66, s * 0.66),
		c + Vector2(s * 0.54, s * 0.28),
		c + Vector2(s * 0.72, -s * 0.52),
		c + Vector2(s * 0.34, -s * 0.08),
		c + Vector2(s * 0.22, -s * 0.72),
		c + Vector2(0.0, -s * 0.14),
		c + Vector2(-s * 0.22, -s * 0.72),
		c + Vector2(-s * 0.34, -s * 0.08),
		c + Vector2(-s * 0.72, -s * 0.52),
		c + Vector2(-s * 0.54, s * 0.28),
	])
	_draw_poly_outline(pts, fill, outline, 2.5)
	draw_rect(Rect2(c + Vector2(-s * 0.52, s * 0.14), Vector2(s * 1.04, s * 0.15)), accent, true)
	for px: float in [-0.72, -0.22, 0.22, 0.72]:
		var py: float = -0.54 if absf(px) > 0.5 else -0.74
		draw_circle(c + Vector2(s * px, s * py), s * 0.09, accent)


func _draw_rook(c: Vector2, s: float, fill: Color, outline: Color, accent: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		c + Vector2(-s * 0.64, s * 0.66),
		c + Vector2(s * 0.64, s * 0.66),
		c + Vector2(s * 0.50, s * 0.30),
		c + Vector2(s * 0.42, -s * 0.26),
		c + Vector2(s * 0.58, -s * 0.38),
		c + Vector2(s * 0.58, -s * 0.78),
		c + Vector2(s * 0.26, -s * 0.78),
		c + Vector2(s * 0.26, -s * 0.52),
		c + Vector2(s * 0.12, -s * 0.52),
		c + Vector2(s * 0.12, -s * 0.78),
		c + Vector2(-s * 0.12, -s * 0.78),
		c + Vector2(-s * 0.12, -s * 0.52),
		c + Vector2(-s * 0.26, -s * 0.52),
		c + Vector2(-s * 0.26, -s * 0.78),
		c + Vector2(-s * 0.58, -s * 0.78),
		c + Vector2(-s * 0.58, -s * 0.38),
		c + Vector2(-s * 0.42, -s * 0.26),
		c + Vector2(-s * 0.50, s * 0.30),
	])
	_draw_poly_outline(pts, fill, outline, 2.5)
	draw_rect(Rect2(c + Vector2(-s * 0.46, s * 0.14), Vector2(s * 0.92, s * 0.14)), accent, true)


func _draw_bishop(c: Vector2, s: float, fill: Color, outline: Color, accent: Color) -> void:
	var body: PackedVector2Array = PackedVector2Array([
		c + Vector2(-s * 0.60, s * 0.66),
		c + Vector2(s * 0.60, s * 0.66),
		c + Vector2(s * 0.44, s * 0.30),
		c + Vector2(s * 0.28, -s * 0.10),
		c + Vector2(s * 0.40, -s * 0.38),
		c + Vector2(0.0, -s * 0.86),
		c + Vector2(-s * 0.40, -s * 0.38),
		c + Vector2(-s * 0.28, -s * 0.10),
		c + Vector2(-s * 0.44, s * 0.30),
	])
	_draw_poly_outline(body, fill, outline, 2.5)
	draw_circle(c + Vector2(0.0, -s * 0.92), s * 0.10, accent)
	draw_line(c + Vector2(-s * 0.08, -s * 0.56), c + Vector2(s * 0.22, -s * 0.24), accent, 3.2, false)
	draw_rect(Rect2(c + Vector2(-s * 0.44, s * 0.14), Vector2(s * 0.88, s * 0.13)), accent, true)


func _draw_knight(c: Vector2, s: float, fill: Color, outline: Color, accent: Color) -> void:
	var horse: PackedVector2Array = PackedVector2Array([
		c + Vector2(-s * 0.62, s * 0.66),
		c + Vector2(s * 0.62, s * 0.66),
		c + Vector2(s * 0.46, s * 0.26),
		c + Vector2(s * 0.38, -s * 0.44),
		c + Vector2(s * 0.12, -s * 0.88),
		c + Vector2(-s * 0.08, -s * 0.62),
		c + Vector2(-s * 0.64, -s * 0.30),
		c + Vector2(-s * 0.46, -s * 0.04),
		c + Vector2(-s * 0.12, -s * 0.08),
		c + Vector2(-s * 0.46, s * 0.32),
	])
	_draw_poly_outline(horse, fill, outline, 2.5)
	draw_line(c + Vector2(s * 0.12, -s * 0.68), c + Vector2(s * 0.32, s * 0.12), accent, 3.5, false)
	draw_circle(c + Vector2(-s * 0.14, -s * 0.40), s * 0.09, accent)


func _draw_pawn(c: Vector2, s: float, fill: Color, outline: Color, accent: Color) -> void:
	var body: PackedVector2Array = PackedVector2Array([
		c + Vector2(-s * 0.54, s * 0.66),
		c + Vector2(s * 0.54, s * 0.66),
		c + Vector2(s * 0.40, s * 0.32),
		c + Vector2(s * 0.20, -s * 0.10),
		c + Vector2(-s * 0.20, -s * 0.10),
		c + Vector2(-s * 0.40, s * 0.32),
	])
	_draw_poly_outline(body, fill, outline, 2.4)
	draw_rect(Rect2(c + Vector2(-s * 0.32, -s * 0.14), Vector2(s * 0.64, s * 0.13)), accent, true)
	draw_circle(c + Vector2(0.0, -s * 0.42), s * 0.28, fill)
	draw_arc(c + Vector2(0.0, -s * 0.42), s * 0.28, 0.0, TAU, 22, outline, 2.4)
