class_name ArenaProps
extends Node2D

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

## Hearthstone-style interactive props placed cleanly in the empty margins right outside
## the 8x8 chessboard (completely independent of Left/Right side panels so they remain
## visible when Compact Mode / Hide Side Panels is ON!).
## 1) Poker Chip Stack (left bottom edge) — bounce/spin; spam 4x spills & regathers!
## 2) Chess Bell (left upper edge) — press/ring + wave + counter; spam overheats -> "CHILL!"
## 3) Neon Cocktail Glass (left mid edge) — ice clink + 3 sips -> auto refill flash!
## 4) Arena Mood Switch (right top edge) — cycles P3R Blue / P5R Phantom / Midnight Gold!
## 5) Mini Bobble Pawn (right lane beside board) — spring wobble; trembles & sweats in Check!
## Pure local visual fun (no RPCs, never modifies has_moved_piece or card selection).
## Strictly typed GDScript (zero := operator, zero GPUParticles2D).

signal mood_changed(mood_index: int)

const COL_NAVY: Color = Color("#061021")
const COL_CYAN: Color = Color("#00d8ff")
const COL_WHITE: Color = Color("#ffffff")
const COL_RED: Color = Color("#ff2a5f")
const COL_GOLD: Color = Color("#ffd447")

var sfx: RetroSFX = null
var is_in_check: bool = false
var mood_index: int = 0 # 0 = P3R Blue, 1 = P5R Phantom, 2 = Midnight Gold

# Positions calculated safely around BOARD_ORIGIN=(424,50), BOARD_PX=432
var _pos_bell: Vector2 = Vector2(344.0, 158.0)
var _pos_drink: Vector2 = Vector2(340.0, 300.0)
var _pos_chips: Vector2 = Vector2(342.0, 444.0)
var _pos_switch: Vector2 = Vector2(922.0, 88.0)
var _pos_bobble: Vector2 = Vector2(894.0, 344.0)

# Prop states
var _hovered_id: String = ""
var _time: float = 0.0
var _fx_particles: Array[Dictionary] = []
var _fx_rings: Array[Dictionary] = []

# 1. Poker Chips
var _chips_bounce: float = 0.0
var _chips_spin: float = 0.0
var _chips_spam: int = 0
var _chips_spam_timer: float = 0.0
var _chips_spilled: bool = false
var _chips_spill_t: float = 0.0
var _chip_offsets: Array[Dictionary] = []

# 2. Chess Bell
var _bell_press: float = 0.0
var _bell_shake: float = 0.0
var _bell_count: int = 0
var _bell_heat: int = 0
var _bell_cool_timer: float = 0.0
var _bell_overheat_timer: float = 0.0

# 3. Neon Cocktail
var _drink_level: int = 3 # 3 -> 2 -> 1 -> 0 (refill)
var _drink_ice_bounce: float = 0.0
var _drink_refill_flash: float = 0.0
var _bubbles: Array[Dictionary] = []

# 4. Arena Mood Switch
var _switch_spark_t: float = 0.0

# 5. Mini Bobble Pawn (spring physics)
var _bobble_angle: float = 0.0
var _bobble_vel: float = 0.0


func _ready() -> void:
	z_index = 4
	for i: int in range(5):
		_chip_offsets.append({"off": Vector2.ZERO, "vel": Vector2.ZERO, "rot": 0.0, "vrot": 0.0})
	for bi: int in range(6):
		_bubbles.append({"x": randf_range(-10.0, 10.0), "y": randf_range(-16.0, 12.0), "spd": randf_range(14.0, 26.0), "r": randf_range(1.4, 2.8)})


func _process(delta: float) -> void:
	if not visible:
		return
	var dt: float = clampf(delta, 0.0, 0.05)
	_time += dt

	# Hover state
	_hovered_id = _hit_test(get_local_mouse_position())

	# Chips animation
	_chips_bounce = maxf(0.0, _chips_bounce - dt * 4.5)
	_chips_spin = lerpf(_chips_spin, 0.0, minf(1.0, dt * 8.0))
	if _chips_spam_timer > 0.0:
		_chips_spam_timer -= dt
		if _chips_spam_timer <= 0.0:
			_chips_spam = 0
	if _chips_spilled:
		_chips_spill_t += dt
		for ci: int in range(_chip_offsets.size()):
			var cd: Dictionary = _chip_offsets[ci]
			if _chips_spill_t < 0.72:
				var cvel: Vector2 = cd["vel"] as Vector2
				cvel.y += 220.0 * dt
				cvel *= pow(0.95, dt * 60.0)
				var coff: Vector2 = (cd["off"] as Vector2) + cvel * dt
				# Clamp strictly inside safe left margin so chips NEVER enter board!
				coff.x = clampf(coff.x, -56.0, 46.0)
				coff.y = clampf(coff.y, -48.0, 26.0)
				cd["off"] = coff
				cd["vel"] = cvel
				cd["rot"] = float(cd["rot"]) + float(cd["vrot"]) * dt
			else:
				cd["off"] = (cd["off"] as Vector2).lerp(Vector2.ZERO, minf(1.0, dt * 9.0))
				cd["rot"] = lerpf(float(cd["rot"]), 0.0, minf(1.0, dt * 10.0))
			_chip_offsets[ci] = cd
		if _chips_spill_t >= 1.25:
			_chips_spilled = false
			_chips_spill_t = 0.0
			for ci2: int in range(_chip_offsets.size()):
				var cd2: Dictionary = _chip_offsets[ci2]
				cd2["off"] = Vector2.ZERO
				cd2["rot"] = 0.0
				_chip_offsets[ci2] = cd2

	# Bell animation & overheat
	_bell_press = maxf(0.0, _bell_press - dt * 6.5)
	_bell_shake = maxf(0.0, _bell_shake - dt * 5.0)
	if _bell_overheat_timer > 0.0:
		_bell_overheat_timer = maxf(0.0, _bell_overheat_timer - dt)
		if randf() < dt * 9.0:
			_spawn_puff(_pos_bell + Vector2(randf_range(-8.0, 8.0), -18.0), Color(0.92, 0.96, 1.0, 0.78), Vector2(randf_range(-16.0, 16.0), -46.0), 6.5, 0.55)
	elif _bell_cool_timer > 0.0:
		_bell_cool_timer -= dt
		if _bell_cool_timer <= 0.0:
			_bell_heat = 0

	# Drink bubbles & ice
	_drink_ice_bounce = maxf(0.0, _drink_ice_bounce - dt * 4.5)
	_drink_refill_flash = maxf(0.0, _drink_refill_flash - dt * 2.8)
	for bi: int in range(_bubbles.size()):
		var bd: Dictionary = _bubbles[bi]
		var by: float = float(bd["y"]) - float(bd["spd"]) * dt
		if by < -18.0:
			by = 12.0
			bd["x"] = randf_range(-10.0, 10.0)
		bd["y"] = by
		_bubbles[bi] = bd

	# Mood switch spark
	_switch_spark_t = maxf(0.0, _switch_spark_t - dt * 3.5)

	# Bobble Pawn spring physics
	var k_spring: float = 95.0
	var damp: float = 6.2
	_bobble_vel += (-k_spring * _bobble_angle - damp * _bobble_vel) * dt
	_bobble_angle += _bobble_vel * dt

	# Step fx particles
	var pi: int = _fx_particles.size() - 1
	while pi >= 0:
		var pt: Dictionary = _fx_particles[pi]
		var pl: float = float(pt["life"]) - dt
		if pl <= 0.0:
			_fx_particles.remove_at(pi)
			pi -= 1
			continue
		pt["life"] = pl
		pt["pos"] = (pt["pos"] as Vector2) + (pt["vel"] as Vector2) * dt
		pt["vel"] = (pt["vel"] as Vector2) + Vector2(0.0, float(pt["grav"])) * dt
		_fx_particles[pi] = pt
		pi -= 1

	# Step fx rings
	var ri: int = _fx_rings.size() - 1
	while ri >= 0:
		var rg: Dictionary = _fx_rings[ri]
		var rl: float = float(rg["life"]) - dt
		if rl <= 0.0:
			_fx_rings.remove_at(ri)
			ri -= 1
			continue
		rg["life"] = rl
		var prog: float = 1.0 - (rl / float(rg["max_life"]))
		rg["cur_r"] = lerpf(8.0, float(rg["end_r"]), 1.0 - pow(1.0 - prog, 3.0))
		_fx_rings[ri] = rg
		ri -= 1

	queue_redraw()


func try_handle_click(pos: Vector2) -> bool:
	if not visible:
		return false
	var id: String = _hit_test(pos)
	if id == "":
		return false
	match id:
		"chips":
			_click_chips()
		"bell":
			_click_bell()
		"drink":
			_click_drink()
		"switch":
			_click_switch()
		"bobble":
			_click_bobble()
	return true


func _hit_test(pos: Vector2) -> String:
	if pos.distance_to(_pos_chips) <= 34.0:
		return "chips"
	if pos.distance_to(_pos_bell) <= 30.0:
		return "bell"
	if pos.distance_to(_pos_drink) <= 32.0:
		return "drink"
	if pos.distance_to(_pos_switch) <= 28.0:
		return "switch"
	if pos.distance_to(_pos_bobble) <= 30.0:
		return "bobble"
	return ""


func _click_chips() -> void:
	_chips_bounce = 1.0
	_chips_spin = 1.0
	_chips_spam += 1
	_chips_spam_timer = 1.2
	if sfx != null:
		sfx.play_optional("chip", "select")
	for k: int in range(6):
		var a: float = randf() * TAU
		_spawn_puff(_pos_chips, COL_GOLD if (k % 2 == 0) else COL_CYAN, Vector2(cos(a), sin(a)) * randf_range(40.0, 95.0), 3.6, 0.34)
	if _chips_spam >= 4 and not _chips_spilled:
		_chips_spam = 0
		_chips_spilled = true
		_chips_spill_t = 0.0
		for ci: int in range(_chip_offsets.size()):
			var cd: Dictionary = _chip_offsets[ci]
			cd["vel"] = Vector2(randf_range(-95.0, 75.0), randf_range(-130.0, -55.0))
			cd["vrot"] = randf_range(-11.0, 11.0)
			_chip_offsets[ci] = cd


func _click_bell() -> void:
	_bell_press = 1.0
	_bell_shake = 1.0
	_bell_count += 1
	_bell_heat += 1
	_bell_cool_timer = 1.4
	if sfx != null:
		sfx.play_optional("bell", "hover")
	_fx_rings.append({"pos": _pos_bell, "cur_r": 12.0, "end_r": 54.0, "color": COL_CYAN, "life": 0.38, "max_life": 0.38})
	if _bell_heat >= 6:
		_bell_heat = 0
		_bell_overheat_timer = 1.4
		for s: int in range(8):
			_spawn_puff(_pos_bell + Vector2(randf_range(-10.0, 10.0), -16.0), COL_WHITE, Vector2(randf_range(-32.0, 32.0), randf_range(-80.0, -35.0)), 6.0, 0.55)


func _click_drink() -> void:
	_drink_ice_bounce = 1.0
	if sfx != null:
		sfx.play_optional("clink", "draw")
	_drink_level -= 1
	if _drink_level <= 0:
		_drink_level = 3
		_drink_refill_flash = 1.0
		_fx_rings.append({"pos": _pos_drink, "cur_r": 10.0, "end_r": 48.0, "color": COL_CYAN, "life": 0.34, "max_life": 0.34})
		for k: int in range(8):
			var a: float = -PI * 0.5 + randf_range(-0.7, 0.7)
			_spawn_puff(_pos_drink + Vector2(0.0, -18.0), COL_CYAN if (k % 2 == 0) else COL_WHITE, Vector2(cos(a), sin(a)) * randf_range(55.0, 110.0), 3.8, 0.38)
	else:
		for k2: int in range(4):
			_spawn_puff(_pos_drink + Vector2(randf_range(-8.0, 8.0), -8.0), COL_WHITE, Vector2(randf_range(-28.0, 28.0), -46.0), 3.0, 0.28)


func _click_switch() -> void:
	mood_index = (mood_index + 1) % 3
	_switch_spark_t = 1.0
	if sfx != null:
		sfx.play_optional("switch", "select")
	var accent: Color = COL_CYAN if mood_index == 0 else (COL_RED if mood_index == 1 else COL_GOLD)
	_fx_rings.append({"pos": _pos_switch, "cur_r": 10.0, "end_r": 50.0, "color": accent, "life": 0.30, "max_life": 0.30})
	for k: int in range(8):
		var a: float = randf() * TAU
		_spawn_puff(_pos_switch, accent if (k % 2 == 0) else COL_WHITE, Vector2(cos(a), sin(a)) * randf_range(60.0, 125.0), 3.4, 0.26)
	mood_changed.emit(mood_index)


func _click_bobble() -> void:
	var push_sign: float = -1.0 if (randf() < 0.5) else 1.0
	_bobble_vel += push_sign * randf_range(10.0, 15.0)
	if sfx != null:
		sfx.play_optional("boing", "move")
	_spawn_puff(_pos_bobble + Vector2(0.0, -24.0), COL_GOLD, Vector2(push_sign * 40.0, -55.0), 3.6, 0.30)


func _spawn_puff(pos: Vector2, col: Color, vel: Vector2, sz: float, life: float) -> void:
	_fx_particles.append({
		"pos": pos,
		"vel": vel,
		"grav": 180.0,
		"sz": sz,
		"color": col,
		"life": life,
		"max_life": life,
	})


func _draw() -> void:
	if not visible:
		return
	_draw_bell()
	_draw_drink()
	_draw_chips()
	_draw_switch()
	_draw_bobble_pawn()

	for rg: Dictionary in _fx_rings:
		var ra: float = clampf(float(rg["life"]) / float(rg["max_life"]), 0.0, 1.0)
		var rc: Color = rg["color"] as Color
		rc.a *= ra
		draw_arc(rg["pos"] as Vector2, float(rg["cur_r"]), 0.0, TAU, 24, rc, 2.8 * ra)

	for pt: Dictionary in _fx_particles:
		var pa: float = clampf(float(pt["life"]) / float(pt["max_life"]), 0.0, 1.0)
		var pc: Color = pt["color"] as Color
		pc.a *= pa
		draw_circle(pt["pos"] as Vector2, float(pt["sz"]) * pa, pc)


func _draw_hover_halo(pos: Vector2, rad: float, active_id: String, col: Color) -> void:
	if _hovered_id == active_id:
		draw_arc(pos, rad, 0.0, TAU, 24, Color(col.r, col.g, col.b, 0.72), 2.2)


func _draw_chips() -> void:
	_draw_hover_halo(_pos_chips, 33.0, "chips", COL_GOLD)
	var chip_cols: Array[Color] = [COL_RED, COL_CYAN, COL_WHITE, COL_GOLD, COL_RED]
	for i: int in range(5):
		var cd: Dictionary = _chip_offsets[i]
		var lift: float = _chips_bounce * (float(i) * 4.5 + 8.0)
		var pos: Vector2 = _pos_chips + Vector2(0.0, 12.0 - float(i) * 6.5 - lift) + (cd["off"] as Vector2)
		var rot: float = float(cd["rot"]) + (_chips_spin * 0.25 * (1.0 if i % 2 == 0 else -1.0))
		draw_set_transform(pos, rot, Vector2(1.0, 0.44))
		draw_circle(Vector2(0.0, 6.0), 21.0, COL_NAVY)
		draw_circle(Vector2.ZERO, 21.0, chip_cols[i])
		draw_arc(Vector2.ZERO, 21.0, 0.0, TAU, 20, COL_NAVY, 3.0)
		draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 16, COL_WHITE if chip_cols[i] != COL_WHITE else COL_NAVY, 2.2)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_bell() -> void:
	_draw_hover_halo(_pos_bell, 30.0, "bell", COL_CYAN)
	var jx: float = sin(_time * 48.0) * _bell_shake * 4.5
	var pos: Vector2 = _pos_bell + Vector2(jx, 0.0)
	# Hard shadow base
	draw_rect(Rect2(pos + Vector2(-24.0, 10.0), Vector2(52.0, 10.0)), COL_NAVY, true)
	draw_rect(Rect2(pos + Vector2(-26.0, 7.0), Vector2(52.0, 9.0)), Color("#1d3252"), true)
	draw_rect(Rect2(pos + Vector2(-26.0, 7.0), Vector2(52.0, 9.0)), COL_WHITE, false, 1.8)
	# Dome (crisp semicircle flush on base)
	var dome_col: Color = COL_RED if _bell_overheat_timer > 0.0 else COL_GOLD
	var dome_pts: PackedVector2Array = PackedVector2Array()
	for di: int in range(17):
		var a_d: float = PI + (PI * float(di) / 16.0)
		dome_pts.append(pos + Vector2(cos(a_d) * 18.5, 6.5 + sin(a_d) * 18.5))
	draw_colored_polygon(dome_pts, dome_col)
	draw_arc(pos + Vector2(0.0, 6.5), 18.5, PI, TAU, 18, COL_WHITE, 2.0)
	draw_line(pos + Vector2(-18.5, 6.5), pos + Vector2(18.5, 6.5), COL_NAVY, 2.0)
	# Top plunger button
	var py: float = -17.0 + _bell_press * 6.5
	draw_rect(Rect2(pos + Vector2(-6.0, py), Vector2(12.0, 6.0)), COL_WHITE, true)
	draw_rect(Rect2(pos + Vector2(-6.0, py), Vector2(12.0, 6.0)), COL_NAVY, false, 1.5)
	# Mini counter badge
	var font: Font = GameFontsScript.get_display_font()
	if _bell_overheat_timer > 0.0:
		draw_rect(Rect2(pos + Vector2(-22.0, -40.0), Vector2(44.0, 17.0)), COL_RED, true)
		draw_rect(Rect2(pos + Vector2(-22.0, -40.0), Vector2(44.0, 17.0)), COL_WHITE, false, 1.5)
		draw_string(font, pos + Vector2(-17.0, -27.0), "CHILL!", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_WHITE)
	elif _bell_count > 0:
		var ct: String = str(_bell_count)
		draw_string(font, pos + Vector2(16.0, -10.0), ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_CYAN)


func _draw_drink() -> void:
	_draw_hover_halo(_pos_drink, 32.0, "drink", COL_CYAN)
	var p: Vector2 = _pos_drink
	# Glass outer shadow
	var glass: PackedVector2Array = PackedVector2Array([
		p + Vector2(-18.0, -22.0),
		p + Vector2(18.0, -22.0),
		p + Vector2(13.0, 22.0),
		p + Vector2(-13.0, 22.0),
	])
	draw_colored_polygon(PackedVector2Array([glass[0] + Vector2(4.0, 4.0), glass[1] + Vector2(4.0, 4.0), glass[2] + Vector2(4.0, 4.0), glass[3] + Vector2(4.0, 4.0)]), COL_NAVY)
	draw_colored_polygon(glass, Color(0.06, 0.14, 0.28, 0.85))
	# Liquid level
	if _drink_level > 0:
		var frac: float = float(_drink_level) / 3.0
		var top_y: float = lerpf(18.0, -14.0, frac)
		var top_hw: float = lerpf(12.0, 16.0, frac)
		var liq_col: Color = Color("#00d8ff").lerp(COL_WHITE, _drink_refill_flash * 0.7)
		var liq: PackedVector2Array = PackedVector2Array([
			p + Vector2(-top_hw, top_y),
			p + Vector2(top_hw, top_y),
			p + Vector2(12.0, 20.0),
			p + Vector2(-12.0, 20.0),
		])
		draw_colored_polygon(liq, Color(liq_col.r, liq_col.g, liq_col.b, 0.82))
		# Ice cube bouncing gently
		var iy: float = top_y + 4.0 - _drink_ice_bounce * 8.0 + sin(_time * 3.0) * 1.5
		draw_set_transform(p + Vector2(-3.0, iy), 0.28, Vector2.ONE)
		draw_rect(Rect2(-5.5, -5.5, 11.0, 11.0), Color(0.85, 0.98, 1.0, 0.88), true)
		draw_rect(Rect2(-5.5, -5.5, 11.0, 11.0), COL_CYAN, false, 1.2)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# Floating bubbles
		for bd: Dictionary in _bubbles:
			var by: float = float(bd["y"])
			if by >= top_y and by <= 18.0:
				draw_circle(p + Vector2(float(bd["x"]), by), float(bd["r"]), Color(1.0, 1.0, 1.0, 0.65))
	# Neon straw
	draw_line(p + Vector2(4.0, 16.0), p + Vector2(14.0, -30.0), COL_RED, 3.2)
	draw_polyline(PackedVector2Array([glass[0], glass[1], glass[2], glass[3], glass[0]]), COL_WHITE, 2.2, false)


func _draw_switch() -> void:
	var accent: Color = COL_CYAN if mood_index == 0 else (COL_RED if mood_index == 1 else COL_GOLD)
	_draw_hover_halo(_pos_switch, 28.0, "switch", accent)
	var p: Vector2 = _pos_switch
	# Switch plate
	draw_rect(Rect2(p + Vector2(-18.0, -20.0), Vector2(40.0, 44.0)), COL_NAVY, true)
	draw_rect(Rect2(p + Vector2(-20.0, -22.0), Vector2(40.0, 44.0)), Color("#102542"), true)
	draw_rect(Rect2(p + Vector2(-20.0, -22.0), Vector2(40.0, 44.0)), accent, false, 2.2)
	# Rocker lever
	var lever_y: float = -12.0 if mood_index == 0 else (0.0 if mood_index == 1 else 12.0)
	draw_rect(Rect2(p + Vector2(-11.0, -14.0), Vector2(22.0, 28.0)), Color("#071120"), true)
	draw_rect(Rect2(p + Vector2(-9.0, lever_y - 6.0), Vector2(18.0, 12.0)), accent, true)
	draw_rect(Rect2(p + Vector2(-9.0, lever_y - 6.0), Vector2(18.0, 12.0)), COL_WHITE, false, 1.4)
	if _switch_spark_t > 0.05:
		draw_line(p + Vector2(-22.0, -18.0), p + Vector2(-12.0, -8.0), COL_WHITE, 2.2)
		draw_line(p + Vector2(22.0, 14.0), p + Vector2(12.0, 4.0), COL_WHITE, 2.2)


func _draw_bobble_pawn() -> void:
	_draw_hover_halo(_pos_bobble, 28.0, "bobble", COL_GOLD)
	var p: Vector2 = _pos_bobble
	var check_jx: float = sin(_time * 42.0) * 2.2 if is_in_check else 0.0
	var tilt: float = _bobble_angle + (sin(_time * 28.0) * 0.08 if is_in_check else 0.0)
	# Base pedestal
	draw_rect(Rect2(p + Vector2(-15.0, 12.0), Vector2(34.0, 10.0)), COL_NAVY, true)
	draw_rect(Rect2(p + Vector2(-17.0, 10.0), Vector2(34.0, 8.0)), Color("#21385e"), true)
	draw_rect(Rect2(p + Vector2(-17.0, 10.0), Vector2(34.0, 8.0)), COL_WHITE, false, 1.5)
	# Spring-pivoting pawn body
	draw_set_transform(p + Vector2(check_jx, 10.0), tilt, Vector2.ONE)
	var body: PackedVector2Array = PackedVector2Array([
		Vector2(-10.0, 0.0),
		Vector2(10.0, 0.0),
		Vector2(5.0, -20.0),
		Vector2(-5.0, -20.0),
	])
	var pcol: Color = COL_RED if is_in_check else COL_WHITE
	draw_colored_polygon(body, pcol)
	draw_polyline(PackedVector2Array([body[0], body[1], body[2], body[3], body[0]]), COL_NAVY, 1.8, false)
	draw_circle(Vector2(0.0, -27.0), 11.0, pcol)
	draw_arc(Vector2(0.0, -27.0), 11.0, 0.0, TAU, 16, COL_NAVY, 1.8)
	# Cute expressive eyes
	draw_circle(Vector2(-3.5, -28.0), 1.8, COL_NAVY)
	draw_circle(Vector2(3.5, -28.0), 1.8, COL_NAVY)
	# Chibi sweat drop when in Check!
	if is_in_check:
		var sy: float = -34.0 + fmod(_time * 28.0, 10.0)
		draw_circle(Vector2(10.0, sy), 3.2, COL_CYAN)
		draw_colored_polygon(PackedVector2Array([Vector2(10.0, sy - 6.0), Vector2(7.0, sy - 1.0), Vector2(13.0, sy - 1.0)]), COL_CYAN)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
