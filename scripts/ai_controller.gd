class_name AIController
extends RefCounted

## Tactical AI for Pawn & Draw (plays Black in VS AI mode).
## Uses depth-2 minimax/heuristic evaluation for chess moves
## and strategic rule-based scoring for all 8 tactical cards.
## Strictly typed GDScript (zero := operator).

const PIECE_VALUES: Dictionary = {
	"pawn": 100,
	"knight": 320,
	"bishop": 330,
	"rook": 500,
	"queen": 900,
	"king": 20000,
}

const CENTER_TILES: Array[Vector2i] = [
	Vector2i(3, 3),
	Vector2i(4, 3),
	Vector2i(3, 4),
	Vector2i(4, 4),
]


static func piece_value(p_type: String) -> int:
	if PIECE_VALUES.has(p_type):
		return int(PIECE_VALUES[p_type])
	return 100


static func choose_best_card(
	ai_team: int,
	hand: Array,
	current_energy: int,
	card_plays_left: int,
	pieces: Dictionary,
	walls: Dictionary,
	traps: Dictionary,
	en_passant_cell: Vector2i
) -> Dictionary:
	## Returns Dictionary: { "use": bool, "card_index": int, "cell_a": Vector2i, "cell_b": Vector2i }
	var none_result: Dictionary = {
		"use": false,
		"card_index": -1,
		"cell_a": Vector2i(-1, -1),
		"cell_b": Vector2i(-1, -1),
	}
	if card_plays_left <= 0 or hand.is_empty():
		return none_result

	var state: Dictionary = ChessRules.build_state_map(pieces)
	var opp_team: int = ChessRules.opponent(ai_team)
	var in_check: bool = ChessRules.is_in_check(state, walls, ai_team)

	var best_score: float = 0.0
	var best_plan: Dictionary = none_result

	for i: int in range(hand.size()):
		var cd: CardData = hand[i] as CardData
		if cd == null or cd.cost > current_energy:
			continue

		var plan: Dictionary = _evaluate_single_card(cd, i, ai_team, opp_team, current_energy, hand, in_check, state, walls, traps, en_passant_cell)
		var sc: float = float(plan["score"])
		if sc > best_score:
			best_score = sc
			best_plan = {
				"use": true,
				"card_index": i,
				"cell_a": plan["cell_a"],
				"cell_b": plan["cell_b"],
			}

	return best_plan


static func _evaluate_single_card(
	cd: CardData,
	idx: int,
	ai_team: int,
	opp_team: int,
	cur_energy: int,
	hand: Array,
	in_check: bool,
	state: Dictionary,
	walls: Dictionary,
	traps: Dictionary,
	_ep: Vector2i
) -> Dictionary:
	var best: Dictionary = {"score": -1.0, "cell_a": Vector2i(-1, -1), "cell_b": Vector2i(-1, -1)}

	match cd.id:
		"promotion_scroll":
			for key: Variant in state.keys():
				var c: Vector2i = key as Vector2i
				var d: Dictionary = state[c] as Dictionary
				if int(d["team"]) == ai_team and str(d["type"]) == "pawn" and ChessRules.is_in_enemy_half(ai_team, c):
					var sc: float = 440.0 + float(c.y) * 15.0
					if sc > float(best["score"]):
						best = {"score": sc, "cell_a": c, "cell_b": Vector2i(-1, -1)}

		"overdrive":
			if cur_energy >= 6:
				var usable_others: int = 0
				var rem_e: int = cur_energy - cd.cost
				for j: int in range(hand.size()):
					if j == idx:
						continue
					var other: CardData = hand[j] as CardData
					if other != null and other.id != "overdrive" and other.cost <= rem_e:
						usable_others += 1
				if usable_others >= 2:
					best = {"score": 320.0, "cell_a": Vector2i(-1, -1), "cell_b": Vector2i(-1, -1)}

		"decoy_wall":
			var block_cell: Vector2i = _find_best_wall_block_cell(state, walls, traps, ai_team, opp_team)
			if block_cell != Vector2i(-1, -1):
				var w_sc: float = 390.0 if in_check else 235.0
				best = {"score": w_sc, "cell_a": block_cell, "cell_b": Vector2i(-1, -1)}

		"bribe":
			var best_target: Vector2i = Vector2i(-1, -1)
			var best_val: float = 0.0
			for key: Variant in state.keys():
				var c: Vector2i = key as Vector2i
				var d: Dictionary = state[c] as Dictionary
				if int(d["team"]) != opp_team or bool(d["frozen"]):
					continue
				var pt: String = str(d["type"])
				if pt == "king" or pt == "queen":
					continue
				var val: float = float(piece_value(pt))
				if ChessRules.is_in_enemy_half(opp_team, c):
					val += 90.0
				if val > best_val:
					best_val = val
					best_target = c
			if best_target != Vector2i(-1, -1) and best_val >= 300.0:
				best = {"score": best_val * 0.72, "cell_a": best_target, "cell_b": Vector2i(-1, -1)}

		"twin_swap":
			var swap_plan: Dictionary = _find_best_twin_swap(state, walls, ai_team, opp_team)
			if bool(swap_plan["found"]):
				best = {"score": float(swap_plan["score"]), "cell_a": swap_plan["a"], "cell_b": swap_plan["b"]}

		"landmine":
			var mine_cell: Vector2i = _find_best_trap_cell(state, walls, traps, ai_team, opp_team, true)
			if mine_cell != Vector2i(-1, -1):
				best = {"score": 215.0 + randf() * 25.0, "cell_a": mine_cell, "cell_b": Vector2i(-1, -1)}

		"bear_trap":
			var trap_cell: Vector2i = _find_best_trap_cell(state, walls, traps, ai_team, opp_team, false)
			if trap_cell != Vector2i(-1, -1):
				best = {"score": 185.0 + randf() * 25.0, "cell_a": trap_cell, "cell_b": Vector2i(-1, -1)}

		"double_step":
			var fwd: int = ChessRules.forward_dir(ai_team)
			var best_pawn: Vector2i = Vector2i(-1, -1)
			var best_p_sc: float = 0.0
			for key: Variant in state.keys():
				var c: Vector2i = key as Vector2i
				if not ChessRules.can_double_step_pawn(state, walls, c, ai_team):
					continue
				var dest: Vector2i = c + Vector2i(0, fwd * 2)
				if ChessRules.is_square_attacked(state, walls, dest, opp_team):
					continue
				var sc: float = 135.0 + float(dest.y) * 14.0
				if dest in CENTER_TILES:
					sc += 55.0
				if sc > best_p_sc:
					best_p_sc = sc
					best_pawn = c
			if best_pawn != Vector2i(-1, -1):
				best = {"score": best_p_sc, "cell_a": best_pawn, "cell_b": Vector2i(-1, -1)}

	return best


static func _find_best_wall_block_cell(state: Dictionary, walls: Dictionary, traps: Dictionary, ai_team: int, opp_team: int) -> Vector2i:
	var king_c: Vector2i = ChessRules.find_king_cell(state, ai_team)
	if king_c == Vector2i(-1, -1):
		return Vector2i(-1, -1)
	var dirs: Array[Vector2i] = ChessRules.ALL_DIRS
	for d: Vector2i in dirs:
		var ray_empty: Array[Vector2i] = []
		var c: Vector2i = king_c + d
		while ChessRules.is_valid(c):
			if walls.has(c):
				break
			if state.has(c):
				var pdata: Dictionary = state[c] as Dictionary
				if int(pdata["team"]) == opp_team and not bool(pdata["frozen"]):
					var pt: String = str(pdata["type"])
					var is_diag: bool = (d.x != 0 and d.y != 0)
					var threatens: bool = (pt == "queen") or (pt == "bishop" and is_diag) or (pt == "rook" and not is_diag)
					if threatens and not ray_empty.is_empty():
						for empty_c: Vector2i in ray_empty:
							if not traps.has(empty_c):
								return empty_c
				break
			ray_empty.append(c)
			c += d
	return Vector2i(-1, -1)


static func _find_best_twin_swap(state: Dictionary, walls: Dictionary, ai_team: int, opp_team: int) -> Dictionary:
	# 1) High-priority combo: swap any piece already on opponent's back rank with a living pawn to promote instantly!
	var promo_anchor: Vector2i = Vector2i(-1, -1)
	var promo_anchor_score: float = -1.0
	var promo_pawn: Vector2i = Vector2i(-1, -1)
	var promo_pawn_row_dist: int = -1
	var promo_row: int = 7 if ai_team == ChessRules.TEAM_BLACK else 0

	for key_p: Variant in state.keys():
		var cp: Vector2i = key_p as Vector2i
		var dp: Dictionary = state[cp] as Dictionary
		if int(dp["team"]) != ai_team:
			continue
		var ptp: String = str(dp["type"])
		if ptp == "pawn" and not ChessRules.is_promotion_row(ai_team, cp.y):
			var dist: int = absi(promo_row - cp.y)
			if dist > promo_pawn_row_dist:
				promo_pawn_row_dist = dist
				promo_pawn = cp

	if promo_pawn != Vector2i(-1, -1):
		for key_a: Variant in state.keys():
			var ca: Vector2i = key_a as Vector2i
			var da: Dictionary = state[ca] as Dictionary
			if int(da["team"]) != ai_team:
				continue
			if not ChessRules.is_promotion_row(ai_team, ca.y):
				continue
			var pta: String = str(da["type"])
			if pta == "pawn":
				continue
			# If swapping the King, ensure the pawn's square is not in check!
			if pta == "king":
				var sim_state: Dictionary = state.duplicate(true)
				var tmp_a: Dictionary = sim_state[ca] as Dictionary
				var tmp_b: Dictionary = sim_state[promo_pawn] as Dictionary
				sim_state[ca] = tmp_b
				sim_state[promo_pawn] = tmp_a
				if ChessRules.is_in_check(sim_state, walls, ai_team):
					continue
			var attacked_a: bool = ChessRules.is_square_attacked(state, walls, ca, opp_team)
			var anchor_sc: float = 425.0
			if pta == "queen" and not attacked_a:
				# Already a safe Queen on promotion row — skip wasting Twin Swap
				continue
			if attacked_a:
				anchor_sc = 460.0
			elif pta == "bishop" or pta == "knight":
				anchor_sc = 445.0
			elif pta == "rook":
				anchor_sc = 435.0
			if anchor_sc > promo_anchor_score:
				promo_anchor_score = anchor_sc
				promo_anchor = ca

	if promo_anchor != Vector2i(-1, -1) and promo_pawn != Vector2i(-1, -1):
		return {"found": true, "score": promo_anchor_score, "a": promo_anchor, "b": promo_pawn}

	# 2) Otherwise save a threatened Queen/Rook by swapping with a cheaper safe piece
	var threatened_heavy: Vector2i = Vector2i(-1, -1)
	var heavy_val: int = 0
	var safe_pawn: Vector2i = Vector2i(-1, -1)

	for key: Variant in state.keys():
		var c: Vector2i = key as Vector2i
		var d: Dictionary = state[c] as Dictionary
		if int(d["team"]) != ai_team:
			continue
		var pt: String = str(d["type"])
		var val: int = piece_value(pt)
		var attacked: bool = ChessRules.is_square_attacked(state, walls, c, opp_team)
		if (pt == "queen" or pt == "rook") and attacked and val > heavy_val:
			heavy_val = val
			threatened_heavy = c
		elif (pt == "pawn" or pt == "bishop" or pt == "knight") and not attacked and val < 400:
			if safe_pawn == Vector2i(-1, -1):
				safe_pawn = c
			elif c.y < safe_pawn.y:
				safe_pawn = c

	if threatened_heavy != Vector2i(-1, -1) and safe_pawn != Vector2i(-1, -1):
		return {"found": true, "score": 330.0, "a": threatened_heavy, "b": safe_pawn}
	return {"found": false, "score": -1.0, "a": Vector2i(-1, -1), "b": Vector2i(-1, -1)}


static func _find_best_trap_cell(state: Dictionary, walls: Dictionary, traps: Dictionary, ai_team: int, opp_team: int, is_mine: bool) -> Vector2i:
	var best_cell: Vector2i = Vector2i(-1, -1)
	var best_sc: float = -999.0
	var opp_fwd: int = ChessRules.forward_dir(opp_team)

	for row: int in range(2, 6):
		for col: int in range(1, 7):
			var c: Vector2i = Vector2i(col, row)
			if state.has(c) or walls.has(c) or traps.has(c):
				continue
			var sc: float = 0.0
			if c in CENTER_TILES:
				sc += 40.0
			# Strongly prefer squares directly ahead of active opponent pieces
			var check_behind: Vector2i = c - Vector2i(0, opp_fwd)
			if ChessRules.is_valid(check_behind) and state.has(check_behind):
				var pd: Dictionary = state[check_behind] as Dictionary
				if int(pd["team"]) == opp_team:
					sc += 55.0 if is_mine else 42.0
			# Avoid putting traps way behind our own lines unless active
			if ChessRules.is_in_enemy_half(ai_team, c):
				sc += 18.0
			sc += randf() * 14.0
			if sc > best_sc:
				best_sc = sc
				best_cell = c

	if best_sc < 35.0:
		return Vector2i(-1, -1)
	return best_cell


static func choose_best_move(
	ai_team: int,
	pieces: Dictionary,
	walls: Dictionary,
	en_passant_cell: Vector2i
) -> Dictionary:
	## Depth-2 tactical move search (AI move -> opponent best immediate reply).
	## Returns Dictionary: { "found": bool, "from": Vector2i, "to": Vector2i }
	var state: Dictionary = ChessRules.build_state_map(pieces)
	var opp_team: int = ChessRules.opponent(ai_team)
	var best_score: float = -999999.0
	var best_from: Vector2i = Vector2i(-1, -1)
	var best_to: Vector2i = Vector2i(-1, -1)

	var candidates: Array[Dictionary] = []
	for key: Variant in state.keys():
		var from: Vector2i = key as Vector2i
		var d: Dictionary = state[from] as Dictionary
		if int(d["team"]) != ai_team or bool(d["frozen"]):
			continue
		var legals: Array[Vector2i] = ChessRules.get_legal_moves(state, walls, from, en_passant_cell)
		for to: Vector2i in legals:
			var sim: Dictionary = ChessRules.simulate_move(state, from, to, en_passant_cell)
			var quick_sc: float = _evaluate_board(sim, walls, ai_team, opp_team)
			if state.has(to):
				var tgt: Dictionary = state[to] as Dictionary
				if str(tgt["type"]) == "king":
					return {"found": true, "from": from, "to": to}
				quick_sc += float(piece_value(str(tgt["type"]))) * 0.25
			candidates.append({"from": from, "to": to, "quick": quick_sc, "sim": sim})

	if candidates.is_empty():
		return {"found": false, "from": Vector2i(-1, -1), "to": Vector2i(-1, -1)}

	# Sort by quick score and inspect top 16 moves deeply at depth 2 for snappy speed
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["quick"]) > float(b["quick"]))
	var limit: int = mini(candidates.size(), 16)

	for i: int in range(limit):
		var cand: Dictionary = candidates[i]
		var from: Vector2i = cand["from"] as Vector2i
		var to: Vector2i = cand["to"] as Vector2i
		var sim_after_ai: Dictionary = cand["sim"] as Dictionary

		# Immediate checkmate check!
		if ChessRules.is_in_check(sim_after_ai, walls, opp_team) and not ChessRules.has_any_legal_move(sim_after_ai, walls, opp_team, Vector2i(-1, -1)):
			return {"found": true, "from": from, "to": to}

		# Depth-2: assume opponent picks their strongest counter-move
		var worst_score: float = _evaluate_worst_opponent_reply(sim_after_ai, walls, ai_team, opp_team)
		# Tiny randomness tie-breaker so games feel natural
		var final_sc: float = worst_score + randf() * 4.0
		if final_sc > best_score:
			best_score = final_sc
			best_from = from
			best_to = to

	return {"found": best_from != Vector2i(-1, -1), "from": best_from, "to": best_to}


static func _evaluate_worst_opponent_reply(state_after_ai: Dictionary, walls: Dictionary, ai_team: int, opp_team: int) -> float:
	var worst: float = 999999.0
	var found_reply: bool = false

	for key: Variant in state_after_ai.keys():
		var from: Vector2i = key as Vector2i
		var d: Dictionary = state_after_ai[from] as Dictionary
		if int(d["team"]) != opp_team or bool(d["frozen"]):
			continue
		var legals: Array[Vector2i] = ChessRules.get_legal_moves(state_after_ai, walls, from, Vector2i(-1, -1))
		for to: Vector2i in legals:
			found_reply = true
			var sim2: Dictionary = ChessRules.simulate_move(state_after_ai, from, to, Vector2i(-1, -1))
			var sc: float = _evaluate_board(sim2, walls, ai_team, opp_team)
			if sc < worst:
				worst = sc

	if not found_reply:
		return _evaluate_board(state_after_ai, walls, ai_team, opp_team)
	return worst


static func _evaluate_board(state: Dictionary, walls: Dictionary, ai_team: int, opp_team: int) -> float:
	var score: float = 0.0
	var fwd: int = ChessRules.forward_dir(ai_team)

	for key: Variant in state.keys():
		var cell: Vector2i = key as Vector2i
		var d: Dictionary = state[cell] as Dictionary
		var team: int = int(d["team"])
		var pt: String = str(d["type"])
		var base_val: float = float(piece_value(pt))
		var pos_bonus: float = 0.0

		if cell in CENTER_TILES:
			pos_bonus += 26.0
		elif cell.x >= 2 and cell.x <= 5 and cell.y >= 2 and cell.y <= 5:
			pos_bonus += 10.0

		if pt == "pawn":
			var advance: int = cell.y if team == ChessRules.TEAM_BLACK else (7 - cell.y)
			pos_bonus += float(advance) * 14.0
		elif (pt == "knight" or pt == "bishop") and bool(d["has_moved"]):
			pos_bonus += 18.0
		elif pt == "king":
			# Prefer staying back near own rank early
			var home_row: int = 0 if team == ChessRules.TEAM_BLACK else 7
			if cell.y == home_row:
				pos_bonus += 20.0

		if bool(d["frozen"]):
			pos_bonus -= base_val * 0.20

		if team == ai_team:
			score += base_val + pos_bonus
		else:
			score -= base_val + pos_bonus

	# Check bonuses
	if ChessRules.is_in_check(state, walls, opp_team):
		score += 45.0
	if ChessRules.is_in_check(state, walls, ai_team):
		score -= 60.0

	# Slight nudge for keeping fwd parameter active/clean
	if fwd != 0:
		score += 0.0
	return score
