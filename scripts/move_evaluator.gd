class_name MoveEvaluator
extends RefCounted

## Chess.com-style move evaluator for Pawn & Draw.
## Compares position score before & after a player's move (material, position,
## King safety, checks, and immediate opponent counter-capture risk).
## Strictly typed GDScript (zero := operator).

const CENTER_TILES: Array[Vector2i] = [
	Vector2i(3, 3),
	Vector2i(4, 3),
	Vector2i(3, 4),
	Vector2i(4, 4),
]


static func evaluate_move(
	state_before: Dictionary,
	state_after: Dictionary,
	walls: Dictionary,
	mover_team: int,
	from_cell: Vector2i,
	to_cell: Vector2i,
	was_capture: bool,
	captured_type: String,
	captured_king: bool
) -> Dictionary:
	## Returns Dictionary: { "grade": String, "badge": String, "color": Color, "comment": String }
	var opp_team: int = ChessRules.opponent(mover_team)

	if captured_king:
		return _build_result("brilliant", "!!", Color("#00e5ff"), "king_capture")

	# Check immediate checkmate!
	var delivers_check: bool = ChessRules.is_in_check(state_after, walls, opp_team)
	if delivers_check and not ChessRules.has_any_legal_move(state_after, walls, opp_team, Vector2i(-1, -1)):
		return _build_result("brilliant", "!!", Color("#00e5ff"), "checkmate")

	var was_in_check: bool = ChessRules.is_in_check(state_before, walls, mover_team)
	var before_score: float = _score_position(state_before, walls, mover_team, opp_team)
	var after_raw: float = _score_position(state_after, walls, mover_team, opp_team)

	# Simulate opponent's strongest immediate reply (depth-1 counter-capture awareness)
	var worst_reply_score: float = _worst_opponent_reply_score(state_after, walls, mover_team, opp_team)
	var effective_delta: float = (worst_reply_score - before_score)

	# Check if mover left moved piece hanging to a cheaper piece
	var mover_type: String = ""
	if state_after.has(to_cell):
		var md: Dictionary = state_after[to_cell] as Dictionary
		mover_type = str(md["type"])
	var cap_val: int = AIController.piece_value(captured_type) if was_capture else 0
	var mover_val: int = AIController.piece_value(mover_type) if mover_type != "" else 0
	var raw_gain: float = after_raw - before_score

	# Brilliant !! — massive tactical gain, huge sacrifice check, or winning Queen/Rook fork
	if (effective_delta >= 340.0) or (delivers_check and cap_val >= 300) or (was_in_check and cap_val >= 300 and effective_delta >= 120.0):
		return _build_result("brilliant", "!!", Color("#00e5ff"), "brilliant")

	# Blunder ?? — leaves high-value piece hanging for free or huge eval drop
	if effective_delta <= -260.0 or (mover_val >= 500 and not was_capture and ChessRules.is_square_attacked(state_after, walls, to_cell, opp_team) and effective_delta <= -180.0):
		return _build_result("blunder", "??", Color("#ff1744"), "blunder")

	# Great / Best ! — strong capture, escaping check cleanly, or sharp check
	if effective_delta >= 110.0 or (was_in_check and effective_delta >= -30.0) or (delivers_check and effective_delta >= 0.0) or (was_capture and cap_val >= 300 and effective_delta >= 20.0):
		return _build_result("best", "!", Color("#4caf50"), "best")

	# Inaccuracy ?! — slipped into passive position or missed easy defense
	if effective_delta <= -95.0 or (raw_gain < -20.0 and effective_delta < -45.0):
		return _build_result("inaccuracy", "?!", Color("#ffc107"), "inaccuracy")

	# Keep from_cell referenced cleanly for context
	if from_cell != to_cell:
		return _build_result("good", "✓", Color("#8bc34a"), "good")
	return _build_result("good", "✓", Color("#8bc34a"), "good")


static func _worst_opponent_reply_score(state_after: Dictionary, walls: Dictionary, mover_team: int, opp_team: int) -> float:
	var worst: float = 999999.0
	var found: bool = false

	for key: Variant in state_after.keys():
		var from: Vector2i = key as Vector2i
		var d: Dictionary = state_after[from] as Dictionary
		if int(d["team"]) != opp_team or bool(d["frozen"]):
			continue
		var legals: Array[Vector2i] = ChessRules.get_legal_moves(state_after, walls, from, Vector2i(-1, -1))
		for to: Vector2i in legals:
			# Prioritize checking captures and checks for crisp fast evaluation
			var is_cap: bool = state_after.has(to)
			if not is_cap and found:
				continue
			found = true
			var sim: Dictionary = ChessRules.simulate_move(state_after, from, to, Vector2i(-1, -1))
			var sc: float = _score_position(sim, walls, mover_team, opp_team)
			if sc < worst:
				worst = sc

	if not found:
		return _score_position(state_after, walls, mover_team, opp_team)
	return worst


static func _score_position(state: Dictionary, walls: Dictionary, team: int, opp_team: int) -> float:
	var score: float = 0.0
	for key: Variant in state.keys():
		var cell: Vector2i = key as Vector2i
		var d: Dictionary = state[cell] as Dictionary
		var p_team: int = int(d["team"])
		var pt: String = str(d["type"])
		var val: float = float(AIController.piece_value(pt))
		var bonus: float = 0.0

		if cell in CENTER_TILES:
			bonus += 24.0
		elif cell.x >= 2 and cell.x <= 5 and cell.y >= 2 and cell.y <= 5:
			bonus += 10.0

		if pt == "pawn":
			var adv: int = (7 - cell.y) if p_team == ChessRules.TEAM_WHITE else cell.y
			bonus += float(adv) * 12.0
		elif (pt == "knight" or pt == "bishop") and bool(d["has_moved"]):
			bonus += 16.0

		if bool(d["frozen"]):
			bonus -= val * 0.18

		if p_team == team:
			score += val + bonus
		else:
			score -= val + bonus

	if ChessRules.is_in_check(state, walls, opp_team):
		score += 55.0
	if ChessRules.is_in_check(state, walls, team):
		score -= 75.0
	return score


static func _build_result(grade: String, badge: String, col: Color, reason_key: String) -> Dictionary:
	var label_txt: String = _grade_label(grade)
	var comment: String = _pick_comment(reason_key)
	return {
		"grade": grade,
		"badge": "%s %s" % [badge, label_txt],
		"color": col,
		"comment": comment,
	}


static func _grade_label(grade: String) -> String:
	if GameSettings.is_en():
		match grade:
			"brilliant": return "BRILLIANT"
			"best": return "GREAT"
			"good": return "GOOD"
			"inaccuracy": return "INACCURACY"
			"blunder": return "BLUNDER"
		return "GOOD"
	match grade:
		"brilliant": return "XUẤT THẦN"
		"best": return "TUYỆT VỜI"
		"good": return "TỐT"
		"inaccuracy": return "CHƯA CHUẨN"
		"blunder": return "TỆ QUÁ"
	return "TỐT"


static func _pick_comment(reason_key: String) -> String:
	var is_en: bool = GameSettings.is_en()
	var pool: Array[String] = []
	match reason_key:
		"king_capture", "checkmate":
			if is_en:
				pool.assign(["Total domination~ Flawless finish!", "Checkmate! Drinks are on them tonight~"])
			else:
				pool.assign(["Hạ gục đẹp mắt~ Xứng đáng 10 điểm!", "Chiếu bí gọn gàng! Đêm nay ta thắng lớn~"])
		"brilliant":
			if is_en:
				pool.assign(["Ohoho~ What a dazzling move!", "Genius! Did you just break their brain?!", "Brilliant!! My heart skipped a beat~"])
			else:
				pool.assign(["Ối chà~ Nước đi thần sầu thật đấy!", "Xuất thần! Định làm đối thủ khóc à?!", "Quá đỉnh!! Làm tôi phải nghiêng mình đấy~"])
		"best":
			if is_en:
				pool.assign(["Nice! Sharp and classy~", "Great call! Keep turning the screws.", "Ooh, I like your style!"])
			else:
				pool.assign(["Hay lắm! Rất có bản lĩnh~", "Tuyệt vời! Cứ ép thế này nhé.", "Chuẩn bài luôn, rất thích phong cách này!"])
		"good":
			if is_en:
				pool.assign(["Solid~ Nothing wrong with playing cool.", "Clean move. Let's see what they do.", "Nice rhythm, keep pouring pressure!"])
			else:
				pool.assign(["Khá ổn~ Giữ nhịp tốt đấy.", "Nước đi chắc chắn, xem họ đỡ sao nào.", "Tốt lắm! Đợi cơ hội tung bài nhé~"])
		"inaccuracy":
			if is_en:
				pool.assign(["Hmm~ A bit tipsy with that choice?", "Wait... sure you didn't miss something?", "Careful, darling! A little shaky there~"])
			else:
				pool.assign(["Hửm~ Nước đó hơi run tay rồi nha?", "Khoan... có chắc là không bỏ lỡ gì không?", "Cẩn thận chút nhé, hơi bị động rồi đấy~"])
		"blunder":
			if is_en:
				pool.assign(["Ehh?! Are you gifting them pieces now?!", "Ouch! That's a drunk-goddess blunder~", "Oh nooo... please tell me that's a trap!"])
			else:
				pool.assign(["Ớ?! Định tặng không quân cho địch hả?!", "Ui da! Nước này đúng kiểu say rồi nha~", "Ôi trời ơi... bảo với tôi đó là bẫy đi!"])
		_:
			if is_en:
				pool.assign(["Show me something fun~"])
			else:
				pool.assign(["Đi nước nào hay ho xem nào~"])
	return pool[randi() % pool.size()]
