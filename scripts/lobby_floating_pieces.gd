class_name LobbyFloatingPieces
extends Node2D

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

## Interactive floating chess silhouettes for the Lobby background.
## - Hover enlarges slightly and highlights with a crisp cyan ring.
## - Click pops the piece into spinning polygon shards + shockwave + comic word,
##   pushes nearby pieces away (knockback), and floods 2–3 new pieces from edges!
## - Rare ~8% Gold King (#FFD447) & Neon Red Queen (#FF2A5F) trigger chain explosions!
## - Combo counter (1.5s window) flashes cyan every 10 pops.
## - Strict MAX_PIECES = 32 cap for rock-solid 60 FPS even under spam clicks.
## - Never intercepts UI buttons: caller passes input only from unhandled clicks.
## Strictly typed GDScript (zero := operator, zero GPUParticles2D).

const MAX_PIECES: int = 32
const INITIAL_COUNT: int = 12
const COMBO_WINDOW: float = 1.5

const COL_CYAN: Color = Color("#00d8ff")
const COL_WHITE: Color = Color("#ffffff")
const COL_NAVY: Color = Color("#061021")
const COL_GOLD: Color = Color("#ffd447")
const COL_RED: Color = Color("#ff2a5f")

var sfx: RetroSFX = null
var active: bool = true

var _pieces: Array[Dictionary] = []
var _shards: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _pop_texts: Array[Dictionary] = []
var _combo: int = 0
var _combo_timer: float = 0.0
var _combo_flash_alpha: float = 0.0
var _combo_scale: float = 1.0
var _hovered_idx: int = -1
var _next_uid: int = 1
var _time: float = 0.0


func _ready() -> void:
	z_index = 2
	for i: int in range(INITIAL_COUNT):
		_spawn_piece(Vector2(randf_range(80.0, 1200.0), randf_range(70.0, 620.0)), Vector2(randf_range(-18.0, 18.0), randf_range(-14.0, 14.0)), false)


func _process(delta: float) -> void:
	if not active:
		return
	var dt: float = clampf(delta, 0.0, 0.05)
	_time += dt

	# Combo decay
	if _combo_timer > 0.0:
		_combo_timer -= dt
		if _combo_timer <= 0.0:
			_combo = 0
	if _combo_flash_alpha > 0.005:
		_combo_flash_alpha = maxf(0.0, _combo_flash_alpha - dt * 2.8)
	_combo_scale = lerpf(_combo_scale, 1.0, minf(1.0, dt * 12.0))

	# Update hover
	var mouse_pos: Vector2 = get_local_mouse_position()
	_hovered_idx = _find_piece_at(mouse_pos)

	# Step floating pieces
	var i: int = _pieces.size() - 1
	while i >= 0:
		var p: Dictionary = _pieces[i]
		var fading: bool = bool(p["fading"])
		if fading:
			var sc_f: float = float(p["scale"]) - dt * 2.6
			p["scale"] = sc_f
			p["alpha"] = maxf(0.0, float(p["alpha"]) - dt * 2.8)
			if sc_f <= 0.05 or float(p["alpha"]) <= 0.02:
				_pieces.remove_at(i)
				i -= 1
				continue
		else:
			var target_sc: float = 1.16 if (i == _hovered_idx) else 1.0
			p["scale"] = lerpf(float(p["scale"]), target_sc, minf(1.0, dt * 12.0))
			if bool(p["popping"]):
				var pop_t: float = float(p["pop_t"]) + dt
				p["pop_t"] = pop_t
				p["scale"] = 1.0 + pop_t * 4.5
				if pop_t >= 0.065:
					var pos_e: Vector2 = p["pos"] as Vector2
					var rare_kind: String = str(p["rare"])
					var rad_e: float = float(p["radius"])
					_pieces.remove_at(i)
					_detonate_piece(pos_e, rad_e, rare_kind, true)
					i -= 1
					continue

		var pos: Vector2 = p["pos"] as Vector2
		var vel: Vector2 = p["vel"] as Vector2
		var drift: Vector2 = p["drift"] as Vector2
		# Gentle damping back toward natural slow drift speed
		vel = vel.lerp(drift, minf(1.0, dt * 1.9))
		pos += vel * dt
		# Soft wrap around screen margins so pieces keep roaming beautifully
		if pos.x < -75.0:
			pos.x = 1355.0
		elif pos.x > 1355.0:
			pos.x = -75.0
		if pos.y < -75.0:
			pos.y = 795.0
		elif pos.y > 795.0:
			pos.y = -75.0
		p["pos"] = pos
		p["vel"] = vel
		var vrot: float = lerpf(float(p["vrot"]), float(p["base_vrot"]), minf(1.0, dt * 1.6))
		p["vrot"] = vrot
		p["rot"] = float(p["rot"]) + vrot * dt
		_pieces[i] = p
		i -= 1

	# Step shards
	var si: int = _shards.size() - 1
	while si >= 0:
		var s: Dictionary = _shards[si]
		var s_life: float = float(s["life"]) - dt
		if s_life <= 0.0:
			_shards.remove_at(si)
			si -= 1
			continue
		s["life"] = s_life
		var s_vel: Vector2 = s["vel"] as Vector2
		s_vel.y += 280.0 * dt
		s_vel *= pow(0.97, dt * 60.0)
		s["vel"] = s_vel
		s["pos"] = (s["pos"] as Vector2) + s_vel * dt
		s["rot"] = float(s["rot"]) + float(s["vrot"]) * dt
		_shards[si] = s
		si -= 1

	# Step rings
	var ri: int = _rings.size() - 1
	while ri >= 0:
		var r: Dictionary = _rings[ri]
		var r_life: float = float(r["life"]) - dt
		if r_life <= 0.0:
			_rings.remove_at(ri)
			ri -= 1
			continue
		r["life"] = r_life
		var t_prog: float = 1.0 - (r_life / float(r["max_life"]))
		r["cur_r"] = lerpf(float(r["start_r"]), float(r["end_r"]), 1.0 - pow(1.0 - t_prog, 3.0))
		_rings[ri] = r
		ri -= 1

	# Step comic pop texts
	var ti: int = _pop_texts.size() - 1
	while ti >= 0:
		var pt: Dictionary = _pop_texts[ti]
		var t_life: float = float(pt["life"]) - dt
		if t_life <= 0.0:
			_pop_texts.remove_at(ti)
			ti -= 1
			continue
		pt["life"] = t_life
		pt["pos"] = (pt["pos"] as Vector2) + (pt["vel"] as Vector2) * dt
		_pop_texts[ti] = pt
		ti -= 1

	queue_redraw()


func handle_click(screen_pos: Vector2) -> bool:
	if not active:
		return false
	var hit_idx: int = _find_piece_at(screen_pos)
	if hit_idx >= 0 and hit_idx < _pieces.size():
		var p: Dictionary = _pieces[hit_idx]
		if not bool(p["popping"]) and not bool(p["fading"]):
			p["popping"] = true
			p["pop_t"] = 0.0
			_pieces[hit_idx] = p
			return true
		return false
	# Empty space click -> neat cyan ripple + micro sparks!
	_rings.append({
		"pos": screen_pos,
		"start_r": 6.0,
		"end_r": 58.0,
		"cur_r": 6.0,
		"color": COL_CYAN,
		"width": 2.4,
		"life": 0.34,
		"max_life": 0.34,
	})
	for k: int in range(5):
		var a: float = randf() * TAU
		var v: Vector2 = Vector2(cos(a), sin(a)) * randf_range(55.0, 125.0)
		_shards.append({
			"pos": screen_pos,
			"vel": v,
			"rot": a,
			"vrot": randf_range(-10.0, 10.0),
			"sz": randf_range(3.0, 5.5),
			"color": COL_WHITE if (k % 2 == 0) else COL_CYAN,
			"life": 0.28,
			"max_life": 0.28,
		})
	if sfx != null:
		sfx.play_optional("pop", "hover")
	return true


func _find_piece_at(pos: Vector2) -> int:
	# Check topmost (last drawn) first
	for i: int in range(_pieces.size() - 1, -1, -1):
		var p: Dictionary = _pieces[i]
		if bool(p["fading"]) or bool(p["popping"]):
			continue
		var rad: float = float(p["radius"]) * float(p["scale"]) * 1.12
		if pos.distance_to(p["pos"] as Vector2) <= rad:
			return i
	return -1


func _detonate_piece(pos: Vector2, rad: float, rare_kind: String, allow_flood: bool) -> void:
	# Combo update
	_combo += 1
	_combo_timer = COMBO_WINDOW
	_combo_scale = 1.48
	if _combo > 0 and (_combo % 10) == 0:
		_combo_flash_alpha = 0.42
		if sfx != null:
			sfx.play("overdrive", 0.04)

	var is_rare: bool = (rare_kind != "")
	var burst_col: Color = COL_CYAN
	if rare_kind == "gold_king":
		burst_col = COL_GOLD
	elif rare_kind == "red_queen":
		burst_col = COL_RED

	# Sound
	if sfx != null:
		if is_rare:
			sfx.play_optional("shatter", "capture")
		else:
			sfx.play_optional("crack", "select")

	# Shockwave ring
	_rings.append({
		"pos": pos,
		"start_r": rad * 0.45,
		"end_r": rad * (3.6 if is_rare else 2.6),
		"cur_r": rad * 0.45,
		"color": burst_col,
		"width": 5.5 if is_rare else 3.6,
		"life": 0.44 if is_rare else 0.34,
		"max_life": 0.44 if is_rare else 0.34,
	})
	_rings.append({
		"pos": pos,
		"start_r": rad * 0.2,
		"end_r": rad * 1.9,
		"cur_r": rad * 0.2,
		"color": COL_WHITE,
		"width": 2.2,
		"life": 0.26,
		"max_life": 0.26,
	})

	# Sharp polygon shards
	var shard_cnt: int = 24 if is_rare else 12
	for si: int in range(shard_cnt):
		var ang: float = randf() * TAU
		var spd: float = randf_range(110.0, 340.0 if is_rare else 240.0)
		var sc: Color = burst_col if (si % 2 == 0) else COL_WHITE
		_shards.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"rot": randf() * TAU,
			"vrot": randf_range(-14.0, 14.0),
			"sz": randf_range(5.0, 12.0 if is_rare else 9.0),
			"color": sc,
			"life": randf_range(0.35, 0.62 if is_rare else 0.48),
			"max_life": 0.62 if is_rare else 0.48,
		})

	# Comic pop text
	var words: Array[String] = []
	words.assign(["POP!", "BOOM!", "CRACK!", "NICE!"])
	var w_txt: String = "JACKPOT!" if rare_kind == "gold_king" else ("OVERKILL!" if rare_kind == "red_queen" else words[randi() % words.size()])
	_pop_texts.append({
		"pos": pos + Vector2(0.0, -10.0),
		"vel": Vector2(randf_range(-20.0, 20.0), -68.0),
		"text": w_txt,
		"color": burst_col if is_rare else COL_WHITE,
		"size": 24 if is_rare else 17,
		"life": 0.62 if is_rare else 0.48,
		"max_life": 0.62 if is_rare else 0.48,
	})

	# Knockback wave + rare chain reaction!
	var kb_radius: float = 280.0 if is_rare else 210.0
	for idx: int in range(_pieces.size() - 1, -1, -1):
		var other: Dictionary = _pieces[idx]
		var opos: Vector2 = other["pos"] as Vector2
		var dist: float = pos.distance_to(opos)
		if dist < kb_radius and dist > 0.1:
			if is_rare and dist < 135.0 and not bool(other["popping"]) and not bool(other["fading"]):
				other["popping"] = true
				other["pop_t"] = 0.01
				_pieces[idx] = other
			else:
				var push_dir: Vector2 = (opos - pos).normalized()
				var strength: float = (1.0 - dist / kb_radius) * (360.0 if is_rare else 240.0)
				other["vel"] = (other["vel"] as Vector2) + push_dir * strength
				other["vrot"] = float(other["vrot"]) + randf_range(-4.5, 4.5)
				_pieces[idx] = other

	# Flood 2–3 new pieces rushing in from edges or fanning out!
	if allow_flood:
		var spawn_cnt: int = randi_range(2, 3)
		for ni: int in range(spawn_cnt):
			if randf() < 0.55:
				var edge_pos: Vector2 = _random_edge_pos()
				var inward_vel: Vector2 = (Vector2(randf_range(220.0, 1080.0), randf_range(120.0, 600.0)) - edge_pos).normalized() * randf_range(240.0, 420.0)
				_spawn_piece(edge_pos, inward_vel, true)
			else:
				var fan_ang: float = randf() * TAU
				var fan_vel: Vector2 = Vector2(cos(fan_ang), sin(fan_ang)) * randf_range(190.0, 320.0)
				_spawn_piece(pos + Vector2(cos(fan_ang), sin(fan_ang)) * 18.0, fan_vel, true)
		_enforce_cap()


func _random_edge_pos() -> Vector2:
	var side: int = randi() % 4
	match side:
		0: return Vector2(-46.0, randf_range(60.0, 660.0))
		1: return Vector2(1326.0, randf_range(60.0, 660.0))
		2: return Vector2(randf_range(80.0, 1200.0), -46.0)
	return Vector2(randf_range(80.0, 1200.0), 766.0)


func _spawn_piece(pos: Vector2, start_vel: Vector2, allow_rare: bool) -> void:
	var types: Array[String] = []
	types.assign(["pawn", "knight", "bishop", "rook", "queen", "king"])
	var ptype: String = types[randi() % types.size()]
	var rare_kind: String = ""
	if allow_rare and randf() < 0.08:
		if randf() < 0.5:
			rare_kind = "gold_king"
			ptype = "king"
		else:
			rare_kind = "red_queen"
			ptype = "queen"
	var rad: float = randf_range(24.0, 48.0)
	if rare_kind != "":
		rad = randf_range(38.0, 50.0)
	var drift: Vector2 = Vector2(randf_range(-20.0, 20.0), randf_range(-16.0, 16.0))
	var base_vrot: float = randf_range(-0.45, 0.45)
	_pieces.append({
		"uid": _next_uid,
		"type": ptype,
		"rare": rare_kind,
		"pos": pos,
		"vel": start_vel,
		"drift": drift,
		"radius": rad,
		"rot": randf() * TAU,
		"vrot": base_vrot + randf_range(-1.4, 1.4),
		"base_vrot": base_vrot,
		"scale": 0.45,
		"alpha": 1.0,
		"popping": false,
		"pop_t": 0.0,
		"fading": false,
	})
	_next_uid += 1


func _enforce_cap() -> void:
	var active_count: int = 0
	for p: Dictionary in _pieces:
		if not bool(p["fading"]):
			active_count += 1
	var excess: int = active_count - MAX_PIECES
	if excess <= 0:
		return
	for i: int in range(_pieces.size()):
		if excess <= 0:
			break
		var p: Dictionary = _pieces[i]
		if not bool(p["fading"]) and not bool(p["popping"]) and str(p["rare"]) == "":
			p["fading"] = true
			_pieces[i] = p
			excess -= 1


func _draw() -> void:
	if not active:
		return

	# Milestone cyan flash every 10 combo pops
	if _combo_flash_alpha > 0.01:
		draw_rect(Rect2(0.0, 0.0, 1280.0, 720.0), Color(0.0, 0.85, 1.0, _combo_flash_alpha * 0.45), true)

	# Floating chess silhouettes
	for i: int in range(_pieces.size()):
		var p: Dictionary = _pieces[i]
		var pos: Vector2 = p["pos"] as Vector2
		var rad: float = float(p["radius"])
		var sc: float = float(p["scale"])
		var alpha: float = float(p["alpha"])
		var rare_kind: String = str(p["rare"])
		var is_hov: bool = (i == _hovered_idx)
		var fill_col: Color = Color(0.0, 0.85, 1.0, 0.16 * alpha)
		var edge_col: Color = Color(0.55, 0.94, 1.0, (0.85 if is_hov else 0.28) * alpha)
		if rare_kind == "gold_king":
			fill_col = Color(1.0, 0.83, 0.28, 0.34 * alpha)
			edge_col = Color(1.0, 0.90, 0.45, 0.95 * alpha)
		elif rare_kind == "red_queen":
			fill_col = Color(1.0, 0.16, 0.37, 0.34 * alpha)
			edge_col = Color(1.0, 0.35, 0.54, 0.95 * alpha)

		draw_set_transform(pos, float(p["rot"]), Vector2(sc, sc))
		if is_hov or rare_kind != "":
			draw_arc(Vector2.ZERO, rad * 1.12, 0.0, TAU, 24, Color(edge_col.r, edge_col.g, edge_col.b, 0.55 * alpha), 2.2)
		_draw_piece_silhouette(str(p["type"]), rad, fill_col, edge_col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Shockwave rings
	for r: Dictionary in _rings:
		var ra: float = clampf(float(r["life"]) / float(r["max_life"]), 0.0, 1.0)
		var rc: Color = r["color"] as Color
		rc.a *= ra
		draw_arc(r["pos"] as Vector2, float(r["cur_r"]), 0.0, TAU, 28, rc, float(r["width"]) * ra)

	# Sharp polygon shards
	for s: Dictionary in _shards:
		var sa: float = clampf(float(s["life"]) / float(s["max_life"]), 0.0, 1.0)
		var sc_col: Color = s["color"] as Color
		sc_col.a *= sa
		var ssz: float = float(s["sz"])
		draw_set_transform(s["pos"] as Vector2, float(s["rot"]), Vector2.ONE)
		var tri: PackedVector2Array = PackedVector2Array([
			Vector2(0.0, -ssz),
			Vector2(ssz * 0.8, ssz * 0.65),
			Vector2(-ssz * 0.72, ssz * 0.5),
		])
		draw_colored_polygon(tri, sc_col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Comic pop texts
	var font: Font = GameFontsScript.get_accent_font()
	for pt: Dictionary in _pop_texts:
		var ta: float = clampf(float(pt["life"]) / float(pt["max_life"]), 0.0, 1.0)
		var tc: Color = pt["color"] as Color
		tc.a = ta
		var tpos: Vector2 = pt["pos"] as Vector2
		var tsz: int = int(pt["size"])
		var tstr: String = str(pt["text"])
		var w: float = font.get_string_size(tstr, HORIZONTAL_ALIGNMENT_LEFT, -1, tsz).x
		draw_string(font, tpos + Vector2(-w * 0.5 + 2.0, 2.0), tstr, HORIZONTAL_ALIGNMENT_LEFT, -1, tsz, Color(0.02, 0.03, 0.06, ta * 0.9))
		draw_string(font, tpos + Vector2(-w * 0.5, 0.0), tstr, HORIZONTAL_ALIGNMENT_LEFT, -1, tsz, tc)

	# Top-right Comic Combo Counter when combo >= 2!
	if _combo >= 2 and _combo_timer > 0.0:
		var c_str: String = "POP x%d!" % _combo
		var c_col: Color = COL_GOLD if (_combo % 10 == 0 or _combo >= 10) else COL_CYAN
		draw_set_transform(Vector2(1145.0, 62.0), -0.09, Vector2(_combo_scale, _combo_scale))
		var cw: float = font.get_string_size(c_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		var bg: PackedVector2Array = PackedVector2Array([
			Vector2(-cw * 0.5 - 12.0, -24.0),
			Vector2(cw * 0.5 + 18.0, -24.0),
			Vector2(cw * 0.5 + 8.0, 12.0),
			Vector2(-cw * 0.5 - 22.0, 12.0),
		])
		draw_colored_polygon(bg, COL_NAVY)
		draw_polyline(PackedVector2Array([bg[0], bg[1], bg[2], bg[3], bg[0]]), c_col, 2.6, false)
		draw_string(font, Vector2(-cw * 0.5 + 2.0, 5.0), c_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color.BLACK)
		draw_string(font, Vector2(-cw * 0.5, 3.0), c_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, c_col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_piece_silhouette(ptype: String, r: float, fill_col: Color, edge_col: Color) -> void:
	var s: float = r / 34.0
	var poly: PackedVector2Array
	match ptype:
		"king":
			poly = PackedVector2Array([
				Vector2(-18.0 * s, 26.0 * s), Vector2(18.0 * s, 26.0 * s),
				Vector2(14.0 * s, -4.0 * s), Vector2(20.0 * s, -14.0 * s),
				Vector2(6.0 * s, -12.0 * s), Vector2(3.0 * s, -22.0 * s),
				Vector2(10.0 * s, -22.0 * s), Vector2(10.0 * s, -28.0 * s),
				Vector2(3.0 * s, -28.0 * s), Vector2(3.0 * s, -34.0 * s),
				Vector2(-3.0 * s, -34.0 * s), Vector2(-3.0 * s, -28.0 * s),
				Vector2(-10.0 * s, -28.0 * s), Vector2(-10.0 * s, -22.0 * s),
				Vector2(-3.0 * s, -22.0 * s), Vector2(-6.0 * s, -12.0 * s),
				Vector2(-20.0 * s, -14.0 * s), Vector2(-14.0 * s, -4.0 * s),
			])
		"queen":
			poly = PackedVector2Array([
				Vector2(-18.0 * s, 26.0 * s), Vector2(18.0 * s, 26.0 * s),
				Vector2(22.0 * s, -14.0 * s), Vector2(10.0 * s, -4.0 * s),
				Vector2(0.0, -28.0 * s), Vector2(-10.0 * s, -4.0 * s),
				Vector2(-22.0 * s, -14.0 * s),
			])
		"rook":
			poly = PackedVector2Array([
				Vector2(-16.0 * s, 26.0 * s), Vector2(16.0 * s, 26.0 * s),
				Vector2(13.0 * s, -8.0 * s), Vector2(18.0 * s, -12.0 * s),
				Vector2(18.0 * s, -24.0 * s), Vector2(9.0 * s, -24.0 * s),
				Vector2(9.0 * s, -17.0 * s), Vector2(4.0 * s, -17.0 * s),
				Vector2(4.0 * s, -24.0 * s), Vector2(-4.0 * s, -24.0 * s),
				Vector2(-4.0 * s, -17.0 * s), Vector2(-9.0 * s, -17.0 * s),
				Vector2(-9.0 * s, -24.0 * s), Vector2(-18.0 * s, -24.0 * s),
				Vector2(-18.0 * s, -12.0 * s), Vector2(-13.0 * s, -8.0 * s),
			])
		"bishop":
			poly = PackedVector2Array([
				Vector2(-16.0 * s, 26.0 * s), Vector2(16.0 * s, 26.0 * s),
				Vector2(11.0 * s, -2.0 * s), Vector2(15.0 * s, -14.0 * s),
				Vector2(0.0, -30.0 * s), Vector2(-15.0 * s, -14.0 * s),
				Vector2(-11.0 * s, -2.0 * s),
			])
		"knight":
			poly = PackedVector2Array([
				Vector2(-16.0 * s, 26.0 * s), Vector2(16.0 * s, 26.0 * s),
				Vector2(12.0 * s, -6.0 * s), Vector2(20.0 * s, -14.0 * s),
				Vector2(4.0 * s, -26.0 * s), Vector2(-10.0 * s, -28.0 * s),
				Vector2(-16.0 * s, -10.0 * s), Vector2(-4.0 * s, -4.0 * s),
				Vector2(-14.0 * s, 12.0 * s),
			])
		_:
			# Pawn
			draw_circle(Vector2(0.0, -14.0 * s), 12.0 * s, fill_col)
			draw_arc(Vector2(0.0, -14.0 * s), 12.0 * s, 0.0, TAU, 18, edge_col, 2.0)
			poly = PackedVector2Array([
				Vector2(-15.0 * s, 26.0 * s), Vector2(15.0 * s, 26.0 * s),
				Vector2(9.0 * s, -2.0 * s), Vector2(-9.0 * s, -2.0 * s),
			])
	draw_colored_polygon(poly, fill_col)
	var closed: PackedVector2Array = PackedVector2Array(poly)
	closed.append(poly[0])
	draw_polyline(closed, edge_col, 2.0, false)
