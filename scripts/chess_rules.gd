class_name ChessRules
extends RefCounted

## Full 8x8 Chess rules with Decoy Wall blocking, frozen/bribed pieces,
## en passant, castling, check, checkmate, and card-targeting helpers.
## Strictly typed for Godot 4 compatibility.

const BOARD_SIZE: int = 8
const TEAM_WHITE: int = 0
const TEAM_BLACK: int = 1

const CARDINAL_DIRS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-1, 0),
]

const DIAGONAL_DIRS: Array[Vector2i] = [
	Vector2i(1, -1),
	Vector2i(1, 1),
	Vector2i(-1, 1),
	Vector2i(-1, -1),
]

const ALL_DIRS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, -1),
	Vector2i(1, 0),
	Vector2i(1, 1),
	Vector2i(0, 1),
	Vector2i(-1, 1),
	Vector2i(-1, 0),
	Vector2i(-1, -1),
]

const KNIGHT_OFFSETS: Array[Vector2i] = [
	Vector2i(1, -2),
	Vector2i(2, -1),
	Vector2i(2, 1),
	Vector2i(1, 2),
	Vector2i(-1, 2),
	Vector2i(-2, 1),
	Vector2i(-2, -1),
	Vector2i(-1, -2),
]


static func is_valid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < BOARD_SIZE and cell.y >= 0 and cell.y < BOARD_SIZE


static func opponent(team: int) -> int:
	return TEAM_BLACK if team == TEAM_WHITE else TEAM_WHITE


static func forward_dir(team: int) -> int:
	return -1 if team == TEAM_WHITE else 1


static func is_in_enemy_half(team: int, cell: Vector2i) -> bool:
	if team == TEAM_WHITE:
		return cell.y <= 3
	return cell.y >= 4


static func is_promotion_row(team: int, row: int) -> bool:
	return row == 0 if team == TEAM_WHITE else row == 7


static func build_state_map(pieces: Dictionary) -> Dictionary:
	## Converts Vector2i -> ChessPiece into lightweight Dictionary of Vector2i -> Dictionary
	## so we can simulate moves without mutating scene nodes.
	var state: Dictionary = {}
	for key: Variant in pieces.keys():
		var cell: Vector2i = key as Vector2i
		var pv: ChessPiece = pieces[cell] as ChessPiece
		if pv != null:
			state[cell] = {
				"type": pv.piece_type,
				"team": pv.team,
				"has_moved": pv.has_moved,
				"frozen": pv.frozen_turns > 0,
			}
	return state


static func get_attack_squares(state: Dictionary, walls: Dictionary, from: Vector2i, data: Dictionary) -> Array[Vector2i]:
	## Squares attacked by a piece (used for check detection). Frozen pieces do not threaten.
	var attacks: Array[Vector2i] = []
	var is_frozen: bool = bool(data["frozen"])
	if is_frozen:
		return attacks

	var p_type: String = str(data["type"])
	var team: int = int(data["team"])
	var fwd: int = forward_dir(team)

	match p_type:
		"pawn":
			var left_cap: Vector2i = from + Vector2i(-1, fwd)
			var right_cap: Vector2i = from + Vector2i(1, fwd)
			if is_valid(left_cap) and not walls.has(left_cap):
				attacks.append(left_cap)
			if is_valid(right_cap) and not walls.has(right_cap):
				attacks.append(right_cap)
		"knight":
			for off: Vector2i in KNIGHT_OFFSETS:
				var c: Vector2i = from + off
				if is_valid(c) and not walls.has(c):
					attacks.append(c)
		"bishop":
			_collect_ray_attacks(attacks, state, walls, from, DIAGONAL_DIRS)
		"rook":
			_collect_ray_attacks(attacks, state, walls, from, CARDINAL_DIRS)
		"queen":
			_collect_ray_attacks(attacks, state, walls, from, ALL_DIRS)
		"king":
			for d: Vector2i in ALL_DIRS:
				var c: Vector2i = from + d
				if is_valid(c) and not walls.has(c):
					attacks.append(c)
	return attacks


static func _collect_ray_attacks(out: Array[Vector2i], state: Dictionary, walls: Dictionary, from: Vector2i, dirs: Array[Vector2i]) -> void:
	for d: Vector2i in dirs:
		var c: Vector2i = from + d
		while is_valid(c):
			if walls.has(c):
				break
			out.append(c)
			if state.has(c):
				break
			c += d


static func find_king_cell(state: Dictionary, team: int) -> Vector2i:
	for key: Variant in state.keys():
		var cell: Vector2i = key as Vector2i
		var d: Dictionary = state[cell] as Dictionary
		if int(d["team"]) == team and str(d["type"]) == "king":
			return cell
	return Vector2i(-1, -1)


static func is_square_attacked(state: Dictionary, walls: Dictionary, target: Vector2i, by_team: int) -> bool:
	for key: Variant in state.keys():
		var cell: Vector2i = key as Vector2i
		var d: Dictionary = state[cell] as Dictionary
		if int(d["team"]) != by_team:
			continue
		var attacks: Array[Vector2i] = get_attack_squares(state, walls, cell, d)
		if target in attacks:
			return true
	return false


static func is_in_check(state: Dictionary, walls: Dictionary, team: int) -> bool:
	var king_cell: Vector2i = find_king_cell(state, team)
	if king_cell == Vector2i(-1, -1):
		return false
	return is_square_attacked(state, walls, king_cell, opponent(team))


static func get_pseudo_legal_moves(state: Dictionary, walls: Dictionary, from: Vector2i, en_passant_cell: Vector2i) -> Array[Vector2i]:
	var moves: Array[Vector2i] = []
	if not state.has(from):
		return moves
	var data: Dictionary = state[from] as Dictionary
	if bool(data["frozen"]):
		return moves

	var p_type: String = str(data["type"])
	var team: int = int(data["team"])
	var has_moved: bool = bool(data["has_moved"])
	var fwd: int = forward_dir(team)

	match p_type:
		"pawn":
			var one: Vector2i = from + Vector2i(0, fwd)
			if is_valid(one) and not state.has(one) and not walls.has(one):
				moves.append(one)
				var start_row: int = 6 if team == TEAM_WHITE else 1
				var two: Vector2i = from + Vector2i(0, fwd * 2)
				if from.y == start_row and is_valid(two) and not state.has(two) and not walls.has(two):
					moves.append(two)
			# Diagonal captures + en passant
			for dx: int in [-1, 1]:
				var cap: Vector2i = from + Vector2i(dx, fwd)
				if not is_valid(cap) or walls.has(cap):
					continue
				if state.has(cap):
					var tgt: Dictionary = state[cap] as Dictionary
					if int(tgt["team"]) != team:
						moves.append(cap)
				elif cap == en_passant_cell and en_passant_cell != Vector2i(-1, -1):
					moves.append(cap)

		"knight":
			# Knights JUMP over Decoy Walls, cannot land ON a wall.
			for off: Vector2i in KNIGHT_OFFSETS:
				var c: Vector2i = from + off
				if not is_valid(c) or walls.has(c):
					continue
				if not state.has(c):
					moves.append(c)
				else:
					var tgt: Dictionary = state[c] as Dictionary
					if int(tgt["team"]) != team:
						moves.append(c)

		"bishop":
			_collect_ray_moves(moves, state, walls, from, team, DIAGONAL_DIRS)

		"rook":
			_collect_ray_moves(moves, state, walls, from, team, CARDINAL_DIRS)

		"queen":
			_collect_ray_moves(moves, state, walls, from, team, ALL_DIRS)

		"king":
			for d: Vector2i in ALL_DIRS:
				var c: Vector2i = from + d
				if not is_valid(c) or walls.has(c):
					continue
				if not state.has(c):
					moves.append(c)
				else:
					var tgt: Dictionary = state[c] as Dictionary
					if int(tgt["team"]) != team:
						moves.append(c)

			# Castling (if King & Rook unmoved, clear path without walls, not in check)
			if not has_moved and not is_in_check(state, walls, team):
				var row: int = from.y
				# Kingside
				_try_add_castle(moves, state, walls, from, Vector2i(7, row), 1, team)
				# Queenside
				_try_add_castle(moves, state, walls, from, Vector2i(0, row), -1, team)

	return moves


static func _collect_ray_moves(out: Array[Vector2i], state: Dictionary, walls: Dictionary, from: Vector2i, team: int, dirs: Array[Vector2i]) -> void:
	for d: Vector2i in dirs:
		var c: Vector2i = from + d
		while is_valid(c):
			if walls.has(c):
				break
			if not state.has(c):
				out.append(c)
			else:
				var tgt: Dictionary = state[c] as Dictionary
				if int(tgt["team"]) != team:
					out.append(c)
				break
			c += d


static func _try_add_castle(moves: Array[Vector2i], state: Dictionary, walls: Dictionary, king_from: Vector2i, rook_cell: Vector2i, step_x: int, team: int) -> void:
	if not state.has(rook_cell):
		return
	var rdata: Dictionary = state[rook_cell] as Dictionary
	if str(rdata["type"]) != "rook" or int(rdata["team"]) != team or bool(rdata["has_moved"]) or bool(rdata["frozen"]):
		return
	var col: int = king_from.x + step_x
	while col != rook_cell.x:
		var check_c: Vector2i = Vector2i(col, king_from.y)
		if state.has(check_c) or walls.has(check_c):
			return
		col += step_x
	var pass_cell: Vector2i = Vector2i(king_from.x + step_x, king_from.y)
	var dest_cell: Vector2i = Vector2i(king_from.x + step_x * 2, king_from.y)
	if is_square_attacked(state, walls, pass_cell, opponent(team)):
		return
	if is_square_attacked(state, walls, dest_cell, opponent(team)):
		return
	moves.append(dest_cell)


static func get_legal_moves(state: Dictionary, walls: Dictionary, from: Vector2i, en_passant_cell: Vector2i) -> Array[Vector2i]:
	var legal: Array[Vector2i] = []
	if not state.has(from):
		return legal
	var data: Dictionary = state[from] as Dictionary
	var team: int = int(data["team"])
	var pseudo: Array[Vector2i] = get_pseudo_legal_moves(state, walls, from, en_passant_cell)
	for dest: Vector2i in pseudo:
		# Always allow directly capturing the opponent's King if ever exposed!
		if state.has(dest):
			var tgt: Dictionary = state[dest] as Dictionary
			if str(tgt["type"]) == "king" and int(tgt["team"]) != team:
				legal.append(dest)
				continue
		var sim: Dictionary = simulate_move(state, from, dest, en_passant_cell)
		if not is_in_check(sim, walls, team):
			legal.append(dest)
	return legal


static func simulate_move(state: Dictionary, from: Vector2i, to: Vector2i, en_passant_cell: Vector2i) -> Dictionary:
	var sim: Dictionary = {}
	for key: Variant in state.keys():
		var c: Vector2i = key as Vector2i
		var d: Dictionary = state[c] as Dictionary
		sim[c] = d.duplicate()

	if not sim.has(from):
		return sim
	var mover: Dictionary = sim[from] as Dictionary
	var p_type: String = str(mover["type"])
	var team: int = int(mover["team"])

	# En passant capture removal
	if p_type == "pawn" and to == en_passant_cell and not sim.has(to):
		var cap_cell: Vector2i = Vector2i(to.x, from.y)
		sim.erase(cap_cell)

	# Castling rook shift
	if p_type == "king" and absi(to.x - from.x) == 2:
		if to.x > from.x:
			var r_from: Vector2i = Vector2i(7, from.y)
			if sim.has(r_from):
				var r_data: Dictionary = sim[r_from] as Dictionary
				sim.erase(r_from)
				r_data["has_moved"] = true
				sim[Vector2i(5, from.y)] = r_data
		else:
			var r_from_q: Vector2i = Vector2i(0, from.y)
			if sim.has(r_from_q):
				var r_data_q: Dictionary = sim[r_from_q] as Dictionary
				sim.erase(r_from_q)
				r_data_q["has_moved"] = true
				sim[Vector2i(3, from.y)] = r_data_q

	sim.erase(from)
	mover["has_moved"] = true
	sim[to] = mover
	return sim


static func has_any_legal_move(state: Dictionary, walls: Dictionary, team: int, en_passant_cell: Vector2i) -> bool:
	for key: Variant in state.keys():
		var cell: Vector2i = key as Vector2i
		var d: Dictionary = state[cell] as Dictionary
		if int(d["team"]) != team:
			continue
		var moves: Array[Vector2i] = get_legal_moves(state, walls, cell, en_passant_cell)
		if not moves.is_empty():
			return true
	return false


static func can_double_step_pawn(state: Dictionary, walls: Dictionary, cell: Vector2i, team: int) -> bool:
	if not state.has(cell):
		return false
	var d: Dictionary = state[cell] as Dictionary
	if str(d["type"]) != "pawn" or int(d["team"]) != team or bool(d["frozen"]):
		return false
	var fwd: int = forward_dir(team)
	var mid: Vector2i = cell + Vector2i(0, fwd)
	var dest: Vector2i = cell + Vector2i(0, fwd * 2)
	if not is_valid(mid) or not is_valid(dest):
		return false
	if state.has(mid) or walls.has(mid):
		return false
	if state.has(dest) or walls.has(dest):
		return false
	return true
