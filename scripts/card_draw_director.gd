class_name CardDrawDirector
extends Node

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")
const CardUIScript: GDScript = preload("res://scripts/card_ui.gd")

## Yu-Gi-Oh! Master Duel–inspired Card Draw Animation System on dedicated CardFlyLayer.
## - Opening Hand Cascade: staggered Quadratic Bezier arcs (0.10s), motion trails,
##   crisp fake-3D scale.x flip mid-air (back -> face), dynamic domino hand reflow,
##   sparkle CPUParticles2D burst, and ascending-pitch SFX (0.95 -> 1.23)!
## - Symmetric Opponent Mirror Cascade: Card BACKS ONLY (100% Online/AI safe).
## - Single Turn / Replacement Draw: quick showcase pause beside board (never covers tiles!).
## - Fast-forward (2.5x) on Space / click during intro cascade, and clear_flying_cards() cleanup!
## Strictly typed GDScript (zero := operator, zero GPUParticles2D, zero 3D shaders).

const COL_CYAN: Color = Color("#00d8ff")
const COL_WHITE: Color = Color("#ffffff")
const COL_GOLD: Color = Color("#ffd447")
const COL_NAVY: Color = Color("#08152b")
const COL_RED: Color = Color("#ff2a5f")
const FLY_CARD_SIZE: Vector2 = Vector2(140.0, 184.0)

var fly_layer: CanvasLayer = null
var sfx: RetroSFX = null
var is_drawing_intro: bool = false

var _active_nodes: Array[Node] = []
var _active_tweens: Array[Tween] = []
var _seq_id: int = 0
var _speed_mult: float = 1.0


func setup(p_fly_layer: CanvasLayer, p_sfx: RetroSFX) -> void:
	fly_layer = p_fly_layer
	sfx = p_sfx


func fast_forward() -> void:
	if is_drawing_intro:
		_speed_mult = 2.5


func clear_flying_cards() -> void:
	_seq_id += 1
	is_drawing_intro = false
	_speed_mult = 1.0
	for tw: Tween in _active_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_active_tweens.clear()
	for n: Node in _active_nodes:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_active_nodes.clear()
	if fly_layer != null:
		for child: Node in fly_layer.get_children():
			# Keep DeckStackUI anchors alive; delete only transient flying VFX nodes!
			if not (child is DeckStackUI):
				child.queue_free()


func _scaled_time(base_sec: float) -> float:
	return maxf(0.025, base_sec / _speed_mult)


func _cost_color(cost: int) -> Color:
	if cost >= 6:
		return COL_RED
	if cost >= 5:
		return Color("#ff8f26")
	if cost >= 3:
		return COL_GOLD
	return COL_CYAN


func play_opening_cascade(
	player_cards: Array[CardUI],
	player_deck: DeckStackUI,
	opp_deck: DeckStackUI,
	opp_target_pos: Vector2,
	opp_count: int,
	opp_accent: Color,
	player_deck_total: int,
	opp_deck_total: int,
	reflow_cb: Callable,
	on_finished_cb: Callable
) -> void:
	clear_flying_cards()
	_seq_id += 1
	var my_seq: int = _seq_id
	is_drawing_intro = true
	_speed_mult = 1.0

	# Hide real CardUI slots initially; they appear one by one with domino reflow!
	for cu: CardUI in player_cards:
		if cu != null and is_instance_valid(cu):
			cu.visible = false
			cu.locked = true

	var p_deck_pos: Vector2 = player_deck.position if player_deck != null else Vector2(306.0, 618.0)
	var o_deck_pos: Vector2 = opp_deck.position if opp_deck != null else Vector2(960.0, 48.0)

	# Show full deck count before cards peel off one by one
	if player_deck != null:
		player_deck.set_count(player_deck_total + player_cards.size())
	if opp_deck != null:
		opp_deck.set_count(opp_deck_total + opp_count)

	await get_tree().create_timer(_scaled_time(0.20), true, false, true).timeout
	if my_seq != _seq_id:
		return

	var revealed_count: int = 0
	var max_n: int = maxi(player_cards.size(), opp_count)
	for i: int in range(max_n):
		if my_seq != _seq_id:
			return

		# Player card flies from mini deck along Bezier arc & flips face-up mid-air!
		if i < player_cards.size():
			var cu: CardUI = player_cards[i]
			if cu != null and is_instance_valid(cu):
				if player_deck != null:
					player_deck.set_count(maxi(0, player_deck.count - 1))
					player_deck.pop(COL_CYAN)
				var pitch_i: float = 0.95 + float(i) * 0.07
				if sfx != null:
					sfx.play_with_pitch("card_draw", pitch_i, "draw")
				var land_center: Vector2 = cu.home_pos + FLY_CARD_SIZE * 0.5
				var land_rot: float = cu.home_rot
				var cd_ref: CardData = cu.card_data
				var idx_cap: int = i
				_launch_player_fly_card(p_deck_pos, land_center, land_rot, cd_ref, 0.42, my_seq, func() -> void:
					if my_seq != _seq_id:
						return
					if cu != null and is_instance_valid(cu):
						cu.visible = true
						cu.play_land_pop()
						cu.trigger_sheen()
					revealed_count = maxi(revealed_count, idx_cap + 1)
					if reflow_cb.is_valid():
						reflow_cb.call(revealed_count)
					_spawn_sparkle_burst(land_center, _cost_color(cd_ref.cost if cd_ref != null else 1), 10)
					if sfx != null:
						sfx.play_with_pitch("card_snap", 0.98 + float(idx_cap) * 0.03, "select")
				)

		# Opponent symmetric Card Back (ALWAYS face-down — zero info leak!)
		if i < opp_count:
			var opp_idx: int = i
			var opp_delay_tw: Tween = create_tween()
			_active_tweens.append(opp_delay_tw)
			opp_delay_tw.tween_interval(_scaled_time(0.04))
			opp_delay_tw.tween_callback(func() -> void:
				if my_seq != _seq_id:
					return
				if opp_deck != null:
					opp_deck.set_count(maxi(0, opp_deck.count - 1))
					opp_deck.pop(opp_accent)
				var slot_off: Vector2 = Vector2(float(opp_idx - 1) * 18.0, 0.0)
				_launch_opponent_fly_card(o_deck_pos, opp_target_pos + slot_off, opp_accent, 0.36, my_seq)
			)

		await get_tree().create_timer(_scaled_time(0.105), true, false, true).timeout

	# Wait cleanly for final card to finish landing
	await get_tree().create_timer(_scaled_time(0.48), true, false, true).timeout
	if my_seq != _seq_id:
		return

	if player_deck != null:
		player_deck.set_count(player_deck_total)
	if opp_deck != null:
		opp_deck.set_count(opp_deck_total)
	is_drawing_intro = false
	_speed_mult = 1.0
	for cu2: CardUI in player_cards:
		if cu2 != null and is_instance_valid(cu2):
			cu2.visible = true
	if on_finished_cb.is_valid():
		on_finished_cb.call()


func play_single_draw(
	card_data: CardData,
	target_card_ui: CardUI,
	player_deck: DeckStackUI,
	remaining_count: int,
	on_land_cb: Callable = Callable()
) -> void:
	if fly_layer == null or card_data == null or target_card_ui == null:
		return
	var my_seq: int = _seq_id
	var p0: Vector2 = player_deck.position if player_deck != null else Vector2(306.0, 618.0)
	if player_deck != null:
		player_deck.set_count(remaining_count)
		player_deck.pop(_cost_color(card_data.cost))
	if sfx != null:
		sfx.play_with_pitch("card_draw", 1.08, "draw")

	target_card_ui.visible = false
	var showcase_pos: Vector2 = Vector2(932.0, 424.0) # Right-bottom edge beside board — never covers tiles!
	var dest_center: Vector2 = target_card_ui.home_pos + FLY_CARD_SIZE * 0.5
	var dest_rot: float = target_card_ui.home_rot
	var accent: Color = _cost_color(card_data.cost)

	var fly: Node2D = _create_fly_card_visual(card_data, accent, false)
	fly.position = p0
	fly.scale = Vector2(0.50, 0.50)
	fly.rotation = -0.25
	fly_layer.add_child(fly)
	_active_nodes.append(fly)

	var state: Dictionary = {"face_up": false, "flash": 0.0, "sheen": -0.5}
	fly.draw.connect(func() -> void:
		_draw_fly_card(fly, card_data, accent, bool(state["face_up"]), float(state["flash"]), float(state["sheen"]))
	)

	# 1. Zip from Deck to showcase point
	var tw: Tween = create_tween()
	_active_tweens.append(tw)
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(fly):
			return
		var ctrl: Vector2 = Vector2(p0.x + 280.0, p0.y - 240.0)
		fly.position = _quad_bezier(p0, ctrl, showcase_pos, t)
		fly.rotation = lerpf(-0.25, -0.05, t)
		var sc: float = lerpf(0.50, 0.90, t)
		fly.scale = Vector2(sc, sc)
		if int(t * 10.0) != int((t - 0.05) * 10.0):
			_spawn_trail_ghost(fly.position, fly.rotation, fly.scale, accent)
	, 0.0, 1.0, 0.22).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)

	# 2. Fake-3D flip at showcase point + foil sheen!
	tw.tween_property(fly, "scale:x", 0.02, 0.055).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(fly) or my_seq != _seq_id:
			return
		state["face_up"] = true
		state["flash"] = 1.0
		if sfx != null:
			sfx.play_with_pitch("card_flip", 1.05, "hover")
		fly.queue_redraw()
	)
	tw.tween_property(fly, "scale:x", 1.02, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(func(v: float) -> void:
		state["sheen"] = v
		state["flash"] = maxf(0.0, 1.0 - v * 1.4)
		if is_instance_valid(fly):
			fly.queue_redraw()
	, -0.4, 1.6, 0.24)
	tw.tween_interval(0.22)

	# 3. Snap smoothly into rightmost hand slot
	tw.tween_property(fly, "position", dest_center, 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(fly, "rotation", dest_rot, 0.16)
	tw.parallel().tween_property(fly, "scale", Vector2.ONE, 0.16)
	tw.tween_callback(func() -> void:
		if my_seq != _seq_id:
			return
		if is_instance_valid(fly):
			fly.queue_free()
		if target_card_ui != null and is_instance_valid(target_card_ui):
			target_card_ui.visible = true
			target_card_ui.play_land_pop()
			target_card_ui.trigger_sheen()
		_spawn_sparkle_burst(dest_center, accent, 12)
		if sfx != null:
			sfx.play_with_pitch("card_snap", 1.04, "select")
		if on_land_cb.is_valid():
			on_land_cb.call()
	)


func play_opponent_single_draw(opp_deck: DeckStackUI, target_pos: Vector2, accent: Color, remaining_count: int) -> void:
	if fly_layer == null:
		return
	var p0: Vector2 = opp_deck.position if opp_deck != null else Vector2(960.0, 48.0)
	if opp_deck != null:
		opp_deck.set_count(remaining_count)
		opp_deck.pop(accent)
	_launch_opponent_fly_card(p0, target_pos, accent, 0.34, _seq_id)


func _launch_player_fly_card(
	p0: Vector2,
	p2: Vector2,
	end_rot: float,
	card_data: CardData,
	dur: float,
	my_seq: int,
	on_land: Callable
) -> void:
	var accent: Color = _cost_color(card_data.cost if card_data != null else 1)
	var fly: Node2D = _create_fly_card_visual(card_data, accent, false)
	fly.position = p0
	fly.scale = Vector2(0.55, 0.55)
	fly.rotation = -0.32
	fly_layer.add_child(fly)
	_active_nodes.append(fly)

	var state: Dictionary = {"face_up": false, "flash": 0.0, "sheen": -0.5, "flipped": false, "trail_step": -1}
	fly.draw.connect(func() -> void:
		_draw_fly_card(fly, card_data, accent, bool(state["face_up"]), float(state["flash"]), float(state["sheen"]))
	)

	var ctrl: Vector2 = Vector2((p0.x + p2.x) * 0.5, minf(p0.y, p2.y) - 185.0)
	var real_dur: float = _scaled_time(dur)
	var tw: Tween = create_tween()
	_active_tweens.append(tw)

	# Full Quadratic Bezier arc with crisp Fake-3D scale.x flip between 45% -> 65%!
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(fly) or my_seq != _seq_id:
			return
		fly.position = _quad_bezier(p0, ctrl, p2, t)
		fly.rotation = lerpf(-0.32, end_rot, t)
		var base_sc: float = lerpf(0.55, 1.0, clampf((t - 0.15) / 0.85, 0.0, 1.0))

		# Fake-3D horizontal scale flip
		var sc_x: float = base_sc
		if t >= 0.45 and t < 0.55:
			var ft: float = (t - 0.45) / 0.10
			sc_x = lerpf(base_sc, 0.02, ft * ft)
		elif t >= 0.55 and t < 0.65:
			if not bool(state["flipped"]):
				state["flipped"] = true
				state["face_up"] = true
				state["flash"] = 1.0
				if sfx != null:
					sfx.play_with_pitch("card_flip", 1.02 + randf_range(-0.04, 0.06), "hover")
			var bt: float = (t - 0.55) / 0.10
			sc_x = lerpf(0.02, base_sc * 1.10, 1.0 - pow(1.0 - bt, 2.5))
		elif t >= 0.65:
			var st: float = (t - 0.65) / 0.35
			sc_x = lerpf(base_sc * 1.10, base_sc, st)
			state["flash"] = maxf(0.0, 1.0 - st * 4.5)
			state["sheen"] = lerpf(-0.4, 1.6, st)

		fly.scale = Vector2(sc_x, base_sc)
		fly.queue_redraw()

		# 3 chamfered cyan/white motion trail ghosts!
		var step: int = int(t * 6.0)
		if step != int(state["trail_step"]) and t > 0.08 and t < 0.88:
			state["trail_step"] = step
			_spawn_trail_ghost(fly.position, fly.rotation, Vector2(maxf(0.25, sc_x), base_sc), accent)
	, 0.0, 1.0, real_dur).set_trans(Tween.TRANS_LINEAR)

	tw.tween_callback(func() -> void:
		if is_instance_valid(fly):
			fly.queue_free()
		if my_seq != _seq_id:
			return
		if on_land.is_valid():
			on_land.call()
	)


func _launch_opponent_fly_card(p0: Vector2, p2: Vector2, accent: Color, dur: float, my_seq: int) -> void:
	var fly: Node2D = Node2D.new()
	fly.position = p0
	fly.scale = Vector2(0.42, 0.42)
	fly.rotation = 0.25
	fly_layer.add_child(fly)
	_active_nodes.append(fly)

	fly.draw.connect(func() -> void:
		_draw_fly_card(fly, null, accent, false, 0.0, -1.0)
	)
	var ctrl: Vector2 = Vector2((p0.x + p2.x) * 0.5, maxf(p0.y, p2.y) + 75.0)
	var tw: Tween = create_tween()
	_active_tweens.append(tw)
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(fly) or my_seq != _seq_id:
			return
		fly.position = _quad_bezier(p0, ctrl, p2, t)
		fly.rotation = lerpf(0.25, 0.04, t)
		var sc: float = lerpf(0.42, 0.28, t)
		fly.scale = Vector2(sc, sc)
	, 0.0, 1.0, _scaled_time(dur))
	tw.parallel().tween_property(fly, "modulate:a", 0.0, _scaled_time(dur) * 0.35).set_delay(_scaled_time(dur) * 0.65)
	tw.tween_callback(func() -> void:
		if is_instance_valid(fly):
			fly.queue_free()
	)


func _create_fly_card_visual(_card_data: CardData, _accent: Color, _face_up: bool) -> Node2D:
	var n: Node2D = Node2D.new()
	n.z_index = 20
	n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return n


func _spawn_trail_ghost(pos: Vector2, rot: float, sc: Vector2, accent: Color) -> void:
	if fly_layer == null:
		return
	var g: Node2D = Node2D.new()
	g.position = pos
	g.rotation = rot
	g.scale = sc
	g.z_index = 14
	g.draw.connect(func() -> void:
		var hw: float = FLY_CARD_SIZE.x * 0.5
		var hh: float = FLY_CARD_SIZE.y * 0.5
		var pts: PackedVector2Array = _chamfer(Rect2(-hw, -hh, FLY_CARD_SIZE.x, FLY_CARD_SIZE.y), 12.0)
		g.draw_colored_polygon(pts, Color(accent.r, accent.g, accent.b, 0.24))
		var cl: PackedVector2Array = PackedVector2Array(pts)
		cl.append(pts[0])
		g.draw_polyline(cl, Color(1.0, 1.0, 1.0, 0.36), 2.0, false)
	)
	fly_layer.add_child(g)
	_active_nodes.append(g)
	g.queue_redraw()
	var tw: Tween = create_tween()
	tw.tween_property(g, "modulate:a", 0.0, 0.16)
	tw.tween_callback(func() -> void:
		if is_instance_valid(g):
			g.queue_free()
	)


func _spawn_sparkle_burst(pos: Vector2, col: Color, amount: int) -> void:
	if fly_layer == null:
		return
	var p: CPUParticles2D = CPUParticles2D.new()
	p.position = pos
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 0.36
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 45.0
	p.initial_velocity_max = 155.0
	p.gravity = Vector2(0.0, 90.0)
	p.scale_amount_min = 3.5
	p.scale_amount_max = 6.0
	p.color = col
	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color.WHITE)
	grad.set_color(1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = grad
	fly_layer.add_child(p)
	_active_nodes.append(p)
	p.emitting = true
	get_tree().create_timer(0.55, true, false, true).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free()
	)


func _draw_fly_card(node: Node2D, card_data: CardData, accent: Color, face_up: bool, flash: float, sheen: float) -> void:
	var hw: float = FLY_CARD_SIZE.x * 0.5
	var hh: float = FLY_CARD_SIZE.y * 0.5
	var rect: Rect2 = Rect2(-hw, -hh, FLY_CARD_SIZE.x, FLY_CARD_SIZE.y)
	var poly: PackedVector2Array = _chamfer(rect, 12.0)

	# Hard offset shadow
	var sh: PackedVector2Array = PackedVector2Array()
	for pt: Vector2 in poly:
		sh.append(pt + Vector2(6.0, 7.0))
	node.draw_colored_polygon(sh, Color(0.01, 0.02, 0.05, 0.72))

	if not face_up or card_data == null:
		# Card Back (uses res://assets/cards/card_back.webp, fallback .png / vector)
		var back_tex: Texture2D = CardUIScript.load_card_back_texture()
		node.draw_colored_polygon(poly, COL_NAVY)
		if back_tex != null:
			var back_r: Rect2 = rect.grow(-4.0)
			var back_src: Rect2 = CardUIScript.compute_cropped_cover_src_rect(back_tex, back_r.size, 0.0, 0.0)
			node.draw_texture_rect_region(back_tex, back_r, back_src)
		else:
			var inner: PackedVector2Array = _chamfer(rect.grow(-9.0), 8.0)
			node.draw_colored_polygon(inner, Color("#0f2447"))
			var cl_in: PackedVector2Array = PackedVector2Array(inner)
			cl_in.append(inner[0])
			node.draw_polyline(cl_in, COL_GOLD, 1.8, true)
			var dm: PackedVector2Array = PackedVector2Array([
				Vector2(0.0, -44.0),
				Vector2(30.0, 0.0),
				Vector2(0.0, 44.0),
				Vector2(-30.0, 0.0),
			])
			node.draw_colored_polygon(dm, Color(accent.r, accent.g, accent.b, 0.30))
			node.draw_polyline(PackedVector2Array([dm[0], dm[1], dm[2], dm[3], dm[0]]), accent, 2.2, true)
			var dm2: PackedVector2Array = PackedVector2Array([
				Vector2(0.0, -22.0),
				Vector2(15.0, 0.0),
				Vector2(0.0, 22.0),
				Vector2(-15.0, 0.0),
			])
			node.draw_colored_polygon(dm2, COL_GOLD)
	else:
		# Crisp Card Front preview during flip/showcase (tinted bg_color + cropped art!)
		var f_bg: Color = card_data.bg_color
		node.draw_colored_polygon(poly, f_bg.darkened(0.42))
		var inner_f: PackedVector2Array = _chamfer(rect.grow(-6.0), 9.0)
		node.draw_colored_polygon(inner_f, f_bg.darkened(0.14))
		# Accent top ribbon
		var banner: PackedVector2Array = PackedVector2Array([
			Vector2(-hw + 12.0, -hh + 18.0),
			Vector2(hw - 12.0, -hh + 12.0),
			Vector2(hw - 16.0, -hh + 42.0),
			Vector2(-hw + 8.0, -hh + 48.0),
		])
		node.draw_colored_polygon(banner, accent)
		var font: Font = GameFontsScript.get_display_font()
		var title_s: String = GameSettings.get_card_title(card_data.id, card_data.title)
		var tw: float = font.get_string_size(title_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		node.draw_string(font, Vector2(-tw * 0.5, -hh + 37.0), title_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#061021"))
		var art_tex: Texture2D = CardUIScript.load_card_texture(card_data.id)
		var fly_art_rect: Rect2 = Rect2(-hw + 12.0, -hh + 56.0, FLY_CARD_SIZE.x - 24.0, 68.0)
		if art_tex != null:
			var f_src: Rect2 = CardUIScript.compute_cropped_cover_src_rect(art_tex, fly_art_rect.size, CardUIScript.ART_CROP_RIGHT_RATIO, CardUIScript.ART_CROP_BOTTOM_RATIO)
			node.draw_texture_rect_region(art_tex, fly_art_rect, f_src)
			node.draw_rect(fly_art_rect, COL_GOLD, false, 1.6)
		else:
			node.draw_circle(Vector2(0.0, 12.0), 28.0, Color(accent.r, accent.g, accent.b, 0.22))
			node.draw_arc(Vector2(0.0, 12.0), 28.0, 0.0, TAU, 24, accent, 2.4, true)
		var c_str: String = str(card_data.cost)
		var csz: Vector2 = font.get_string_size(c_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
		var c_pos: Vector2 = Vector2(0.0, 48.0) if art_tex != null else Vector2(0.0, 12.0)
		if art_tex != null:
			node.draw_circle(c_pos, 18.0, Color("#061021"))
			node.draw_arc(c_pos, 18.0, 0.0, TAU, 20, COL_GOLD, 2.0, true)
		node.draw_string(font, c_pos + Vector2(-csz.x * 0.5, 8.5), c_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, COL_WHITE)
		# Foil sheen sweep
		if sheen > -0.35 and sheen < 1.55:
			var sx: float = -hw + FLY_CARD_SIZE.x * sheen
			var sh_p: PackedVector2Array = PackedVector2Array([
				Vector2(sx, -hh),
				Vector2(sx + 28.0, -hh),
				Vector2(sx - 6.0, hh),
				Vector2(sx - 34.0, hh),
			])
			node.draw_colored_polygon(sh_p, Color(1.0, 1.0, 1.0, 0.34))

	# Outer rim border + flip white flash
	var cl: PackedVector2Array = PackedVector2Array(poly)
	cl.append(poly[0])
	node.draw_polyline(cl, COL_WHITE if flash > 0.2 else accent, 3.0 if flash > 0.2 else 2.2, true)
	if flash > 0.05:
		node.draw_colored_polygon(poly, Color(1.0, 1.0, 1.0, flash * 0.55))


func _chamfer(r: Rect2, cut: float) -> PackedVector2Array:
	var x0: float = r.position.x
	var y0: float = r.position.y
	var x1: float = r.end.x
	var y1: float = r.end.y
	return PackedVector2Array([
		Vector2(x0 + cut, y0),
		Vector2(x1 - cut, y0),
		Vector2(x1, y0 + cut),
		Vector2(x1, y1 - cut),
		Vector2(x1 - cut, y1),
		Vector2(x0 + cut, y1),
		Vector2(x0, y1 - cut),
		Vector2(x0, y0 + cut),
	])


func _quad_bezier(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var u: float = 1.0 - t
	return (u * u) * p0 + (2.0 * u * t) * p1 + (t * t) * p2
