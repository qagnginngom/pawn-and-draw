class_name FinisherDirector
extends Node2D

## Dedicated cinematic director for Pawn & Draw's 4 DISTINCT capture finishers:
## - Dynamic Camera2D zoom (1.12x / 1.22x / 1.32x), rotation tilt & Zoom Kick
## - Slanted P5R-style Letterbox bars (0.12s slide)
## - Two-beat Anime Impact Frames (B/W silhouette radial speedlines -> Accent Chromatic Aberration)
## - True Hit-Stop (0.08s–0.12s real time via ignore_time_scale timer)
## - Custom procedural physics debris array (gravity, drag, spin, single bounce — Web/Compatibility safe!)
## - Persistent Battle Scar & neighbor-quake callbacks
## - Mandatory _reset_cinematic_state() guarantee
## Strictly typed GDScript (zero := operator, zero GPUParticles2D).

var fx_layer: Node2D = null
var overlay_layer: CanvasLayer = null
var camera: Camera2D = null
var sfx: RetroSFX = null
var bgm_player: BGMPlayer = null
var cutin_callback: Callable = Callable()
var shake_callback: Callable = Callable()
var vertical_bounce_callback: Callable = Callable()
var floating_text_callback: Callable = Callable()
var battle_scar_callback: Callable = Callable()
var neighbor_quake_callback: Callable = Callable()

# Screen-space cinematic overlay (letterbox, vignette, speedlines, impact frames, chromatic ghosts)
var _overlay_node: Node2D = null
var _debris_node: Node2D = null
var _debris: Array[Dictionary] = []

var _letterbox_progress: float = 0.0
var _letterbox_accent: Color = Color("#00d8ff")
var _slowmo_alpha: float = 0.0
var _spotlight_alpha: float = 0.0
var _spotlight_pos: Vector2 = Vector2(640.0, 360.0)

# Two-beat anime impact frame state
var _impact_phase: int = 0 # 0 = off, 1 = B/W silhouette + radial speedlines, 2 = Accent flip + chroma
var _impact_alpha: float = 0.0
var _impact_accent: Color = Color("#00d8ff")
var _impact_center_screen: Vector2 = Vector2(640.0, 360.0)
var _impact_atk_screen: Vector2 = Vector2(580.0, 360.0)
var _impact_vic_screen: Vector2 = Vector2(680.0, 360.0)
var _impact_slash_ang: float = 0.0
var _chroma_alpha: float = 0.0
var _chroma_shift: float = 0.0

var _is_slowmo: bool = false
var _slowmo_seq_id: int = 0
var _cam_tween: Tween = null
var _lb_tween: Tween = null
var _chroma_tween: Tween = null
var _active_finisher_id: int = 0


func setup(
	p_fx_layer: Node2D,
	p_overlay_layer: CanvasLayer,
	p_camera: Camera2D,
	p_sfx: RetroSFX,
	p_bgm: BGMPlayer,
	p_cutin_cb: Callable,
	p_shake_cb: Callable,
	p_vbounce_cb: Callable,
	p_ftext_cb: Callable,
	p_scar_cb: Callable = Callable(),
	p_quake_cb: Callable = Callable()
) -> void:
	fx_layer = p_fx_layer
	overlay_layer = p_overlay_layer
	camera = p_camera
	if camera != null:
		camera.ignore_rotation = false
	sfx = p_sfx
	bgm_player = p_bgm
	cutin_callback = p_cutin_cb
	shake_callback = p_shake_cb
	vertical_bounce_callback = p_vbounce_cb
	floating_text_callback = p_ftext_cb
	battle_scar_callback = p_scar_cb
	neighbor_quake_callback = p_quake_cb

	_overlay_node = Node2D.new()
	_overlay_node.z_index = 12
	overlay_layer.add_child(_overlay_node)
	_overlay_node.draw.connect(_draw_screen_overlays)

	_debris_node = Node2D.new()
	_debris_node.z_index = 42
	fx_layer.add_child(_debris_node)
	_debris_node.draw.connect(_draw_debris)


func _process(delta: float) -> void:
	if _overlay_node != null:
		if _slowmo_alpha > 0.005 or _spotlight_alpha > 0.005 or _impact_alpha > 0.005 or _letterbox_progress > 0.005 or _chroma_alpha > 0.005:
			_overlay_node.queue_redraw()
	_step_debris(delta)


func force_reset_all() -> void:
	_active_finisher_id += 1
	_slowmo_seq_id += 1
	_debris.clear()
	if _debris_node != null:
		_debris_node.queue_redraw()
	_reset_cinematic_state(true)


func _reset_cinematic_state(immediate: bool = false) -> void:
	Engine.time_scale = 1.0
	_is_slowmo = false
	_impact_phase = 0
	_impact_alpha = 0.0
	_chroma_alpha = 0.0
	_chroma_shift = 0.0
	_spotlight_alpha = 0.0

	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
		_cam_tween = null
	if _lb_tween != null and _lb_tween.is_valid():
		_lb_tween.kill()
		_lb_tween = null
	if _chroma_tween != null and _chroma_tween.is_valid():
		_chroma_tween.kill()
		_chroma_tween = null

	if immediate:
		_letterbox_progress = 0.0
		_slowmo_alpha = 0.0
		if bgm_player != null:
			bgm_player.reset_pitch_immediate()
		if camera != null:
			camera.zoom = Vector2.ONE
			camera.position = Vector2(640.0, 360.0)
			camera.rotation = 0.0
			camera.offset = Vector2.ZERO
		if _overlay_node != null:
			_overlay_node.queue_redraw()
		return

	if bgm_player != null:
		bgm_player.set_pitch_target(1.0, 0.16)
	if camera != null:
		var tw: Tween = create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_property(camera, "zoom", Vector2.ONE, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(camera, "position", Vector2(640.0, 360.0), 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(camera, "rotation", 0.0, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(camera, "offset", Vector2.ZERO, 0.12)
		_cam_tween = tw
	_set_letterbox(0.0, _letterbox_accent, 0.14)
	var fade_tw: Tween = create_tween()
	fade_tw.set_ignore_time_scale(true)
	fade_tw.tween_property(self, "_slowmo_alpha", 0.0, 0.16)
	fade_tw.tween_callback(func() -> void:
		if _overlay_node != null:
			_overlay_node.queue_redraw()
	)


func _get_target_zoom_for_victim(victim: ChessPiece) -> float:
	if victim == null or not is_instance_valid(victim):
		return 1.12
	match victim.piece_type:
		"king":
			return 1.32
		"queen", "rook":
			return 1.22
	return 1.12


func _set_letterbox(target: float, accent: Color, dur: float) -> void:
	_letterbox_accent = accent
	if _lb_tween != null and _lb_tween.is_valid():
		_lb_tween.kill()
	_lb_tween = create_tween()
	_lb_tween.set_ignore_time_scale(true)
	_lb_tween.tween_property(self, "_letterbox_progress", target, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	if _overlay_node != null:
		_overlay_node.queue_redraw()


func _frame_camera(target_zoom: float, target_pos: Vector2, rot_rad: float, dur: float) -> void:
	if camera == null:
		return
	camera.ignore_rotation = false
	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
	_cam_tween = create_tween()
	_cam_tween.set_ignore_time_scale(true)
	_cam_tween.tween_property(camera, "zoom", Vector2(target_zoom, target_zoom), dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_cam_tween.parallel().tween_property(camera, "position", target_pos, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_cam_tween.parallel().tween_property(camera, "rotation", rot_rad, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


func _zoom_kick(kick_amount: float, settle_zoom: float, settle_rot: float) -> void:
	if camera == null:
		return
	camera.ignore_rotation = false
	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
	var peak_z: float = maxf(1.02, settle_zoom + kick_amount)
	_cam_tween = create_tween()
	_cam_tween.set_ignore_time_scale(true)
	_cam_tween.tween_property(camera, "zoom", Vector2(peak_z, peak_z), 0.05).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_cam_tween.tween_property(camera, "zoom", Vector2(settle_zoom, settle_zoom), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_cam_tween.parallel().tween_property(camera, "rotation", settle_rot, 0.14).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


func _world_to_screen(world_pt: Vector2) -> Vector2:
	if camera == null:
		return world_pt
	var rel: Vector2 = world_pt - camera.position
	rel = rel.rotated(-camera.rotation)
	rel *= camera.zoom
	return rel + Vector2(640.0, 360.0)


func trigger_slowmo(target_scale: float, real_duration: float) -> void:
	_slowmo_seq_id += 1
	var my_seq: int = _slowmo_seq_id
	_is_slowmo = true
	Engine.time_scale = clampf(target_scale, 0.12, 0.35)
	_slowmo_alpha = 1.0
	if bgm_player != null:
		bgm_player.set_pitch_target(0.72, 0.10)
	if _overlay_node != null:
		_overlay_node.queue_redraw()

	await get_tree().create_timer(real_duration, true, false, true).timeout

	if my_seq != _slowmo_seq_id:
		return
	Engine.time_scale = 1.0
	_is_slowmo = false
	if bgm_player != null:
		bgm_player.set_pitch_target(1.0, 0.18)
	var fade_tw: Tween = create_tween()
	fade_tw.set_ignore_time_scale(true)
	fade_tw.tween_property(self, "_slowmo_alpha", 0.0, 0.18)
	fade_tw.tween_callback(func() -> void:
		if _overlay_node != null:
			_overlay_node.queue_redraw()
	)


func _play_impact_frames(atk_w: Vector2, vic_w: Vector2, accent_col: Color, slash_ang: float, hitstop_sec: float, my_fin_id: int) -> void:
	_impact_center_screen = _world_to_screen(vic_w)
	_impact_atk_screen = _world_to_screen(atk_w)
	_impact_vic_screen = _impact_center_screen
	_impact_accent = accent_col
	_impact_slash_ang = slash_ang

	# BEAT 1 (~0.045s real): High-contrast B/W silhouettes + radial manga speedlines!
	_impact_phase = 1
	_impact_alpha = 1.0
	_chroma_alpha = 0.0
	if _overlay_node != null:
		_overlay_node.queue_redraw()
	await get_tree().create_timer(0.045, true, false, true).timeout
	if my_fin_id != _active_finisher_id:
		return

	# BEAT 2 (~0.045s real): Signature Accent flip + simulated Chromatic Aberration (Red/Cyan ±6px)!
	_impact_phase = 2
	_impact_alpha = 1.0
	_chroma_alpha = 1.0
	_chroma_shift = 6.0
	if _chroma_tween != null and _chroma_tween.is_valid():
		_chroma_tween.kill()
	_chroma_tween = create_tween()
	_chroma_tween.set_ignore_time_scale(true)
	_chroma_tween.tween_property(self, "_chroma_shift", 0.0, 0.10).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_chroma_tween.parallel().tween_property(self, "_chroma_alpha", 0.0, 0.12)
	if _overlay_node != null:
		_overlay_node.queue_redraw()
	await get_tree().create_timer(0.045, true, false, true).timeout
	if my_fin_id != _active_finisher_id:
		return

	_impact_phase = 0
	_impact_alpha = 0.0
	if _overlay_node != null:
		_overlay_node.queue_redraw()

	# TRUE HIT-STOP (complete board freeze for crisp impact weight!)
	var saved_scale: float = Engine.time_scale
	Engine.time_scale = 0.0
	await get_tree().create_timer(hitstop_sec, true, false, true).timeout
	if my_fin_id != _active_finisher_id:
		Engine.time_scale = 1.0
		return
	Engine.time_scale = saved_scale if saved_scale > 0.01 else 1.0


func _draw_screen_overlays() -> void:
	# 1. Slow-mo dark vignette + edge speed lines
	if _slowmo_alpha > 0.01:
		var va: float = _slowmo_alpha * 0.48
		_overlay_node.draw_rect(Rect2(0.0, 0.0, 1280.0, 96.0), Color(0.02, 0.04, 0.10, va), true)
		_overlay_node.draw_rect(Rect2(0.0, 624.0, 1280.0, 96.0), Color(0.02, 0.04, 0.10, va), true)
		_overlay_node.draw_rect(Rect2(0.0, 0.0, 92.0, 720.0), Color(0.02, 0.04, 0.10, va * 0.85), true)
		_overlay_node.draw_rect(Rect2(1188.0, 0.0, 92.0, 720.0), Color(0.02, 0.04, 0.10, va * 0.85), true)
		var center: Vector2 = Vector2(640.0, 360.0)
		for i: int in range(22):
			var ang: float = float(i) * (TAU / 22.0) + 0.09
			var dir: Vector2 = Vector2(cos(ang), sin(ang))
			_overlay_node.draw_line(center + dir * 760.0, center + dir * 490.0, Color(0.84, 0.96, 1.0, _slowmo_alpha * 0.25), 2.4 if (i % 2 == 0) else 1.4)

	# 2. Snipe spotlight dimming everything except target circle
	if _spotlight_alpha > 0.01:
		var sa: float = _spotlight_alpha * 0.70
		var sp: Vector2 = _world_to_screen(_spotlight_pos)
		var r: float = 82.0 * (camera.zoom.x if camera != null else 1.0)
		_overlay_node.draw_rect(Rect2(0.0, 0.0, 1280.0, maxf(0.0, sp.y - r)), Color(0.02, 0.01, 0.06, sa), true)
		_overlay_node.draw_rect(Rect2(0.0, sp.y + r, 1280.0, maxf(0.0, 720.0 - (sp.y + r))), Color(0.02, 0.01, 0.06, sa), true)
		_overlay_node.draw_rect(Rect2(0.0, sp.y - r, maxf(0.0, sp.x - r), r * 2.0), Color(0.02, 0.01, 0.06, sa), true)
		_overlay_node.draw_rect(Rect2(sp.x + r, sp.y - r, maxf(0.0, 1280.0 - (sp.x + r)), r * 2.0), Color(0.02, 0.01, 0.06, sa), true)
		_overlay_node.draw_arc(sp, r, 0.0, TAU, 36, Color(0.78, 0.38, 1.0, _spotlight_alpha * 0.88), 3.0)

	# 3. Two-beat Anime Impact Frames
	if _impact_alpha > 0.01 and _impact_phase > 0:
		var bg_c: Color = Color(0.98, 0.98, 1.0, 0.92 * _impact_alpha) if _impact_phase == 1 else Color(_impact_accent.r, _impact_accent.g, _impact_accent.b, 0.88 * _impact_alpha)
		var fg_c: Color = Color(0.03, 0.03, 0.05, 0.96) if _impact_phase == 1 else Color(0.04, 0.02, 0.06, 0.94)
		_overlay_node.draw_rect(Rect2(0.0, 0.0, 1280.0, 720.0), bg_c, true)

		# Radial manga speedline wedges bursting outward from impact tile!
		var ic: Vector2 = _impact_center_screen
		for wi: int in range(28):
			var ang_w: float = float(wi) * (TAU / 28.0) + float(_impact_phase) * 0.11
			var d_w: Vector2 = Vector2(cos(ang_w), sin(ang_w))
			var p_w: Vector2 = Vector2(-d_w.y, d_w.x)
			var inner_r: float = 95.0 if (wi % 3 == 0) else 145.0
			var outer_r: float = 980.0
			var half_base: float = 16.0 if (wi % 2 == 0) else 8.5
			var wedge: PackedVector2Array = PackedVector2Array([
				ic + d_w * inner_r,
				ic + d_w * outer_r + p_w * half_base,
				ic + d_w * outer_r - p_w * half_base,
			])
			_overlay_node.draw_colored_polygon(wedge, fg_c if (wi % 3 != 1) else Color(1.0, 1.0, 1.0, 0.85))

		# Stark attacker & victim silhouettes!
		_draw_impact_silhouette(_impact_atk_screen, fg_c, 1.15)
		_draw_impact_silhouette(_impact_vic_screen, fg_c, 1.0)

		# Razor cross-slash flash line through impact
		var sdir: Vector2 = Vector2(cos(_impact_slash_ang), sin(_impact_slash_ang))
		_overlay_node.draw_line(ic - sdir * 680.0, ic + sdir * 680.0, Color.WHITE if _impact_phase == 2 else fg_c, 10.0)

	# 4. Simulated Chromatic Aberration (Red / Cyan X-offset ghost silhouettes — no shader!)
	if _chroma_alpha > 0.01:
		var ox: float = _chroma_shift
		var ca: float = _chroma_alpha * 0.45
		_draw_impact_silhouette(_impact_vic_screen + Vector2(-ox, 0.0), Color(1.0, 0.12, 0.25, ca), 1.06)
		_draw_impact_silhouette(_impact_vic_screen + Vector2(ox, 0.0), Color(0.0, 0.94, 1.0, ca), 1.06)
		var sd: Vector2 = Vector2(cos(_impact_slash_ang), sin(_impact_slash_ang))
		_overlay_node.draw_line(_impact_center_screen - sd * 420.0 + Vector2(-ox, 0.0), _impact_center_screen + sd * 420.0 + Vector2(-ox, 0.0), Color(1.0, 0.12, 0.25, ca * 0.9), 4.0)
		_overlay_node.draw_line(_impact_center_screen - sd * 420.0 + Vector2(ox, 0.0), _impact_center_screen + sd * 420.0 + Vector2(ox, 0.0), Color(0.0, 0.94, 1.0, ca * 0.9), 4.0)

	# 5. Slanted P5R Cinema Letterbox Bars (top & bottom edges)
	if _letterbox_progress > 0.01:
		var h: float = 68.0 * _letterbox_progress
		var skew: float = 12.0 * _letterbox_progress
		var top_poly: PackedVector2Array = PackedVector2Array([
			Vector2(-20.0, -20.0),
			Vector2(1300.0, -20.0),
			Vector2(1300.0, h - skew),
			Vector2(-20.0, h + skew),
		])
		var bot_poly: PackedVector2Array = PackedVector2Array([
			Vector2(-20.0, 720.0 - h + skew),
			Vector2(1300.0, 720.0 - h - skew),
			Vector2(1300.0, 740.0),
			Vector2(-20.0, 740.0),
		])
		_overlay_node.draw_colored_polygon(top_poly, Color(0.02, 0.02, 0.04, 0.96))
		_overlay_node.draw_colored_polygon(bot_poly, Color(0.02, 0.02, 0.04, 0.96))
		_overlay_node.draw_line(Vector2(-20.0, h + skew), Vector2(1300.0, h - skew), _letterbox_accent, 2.5)
		_overlay_node.draw_line(Vector2(-20.0, 720.0 - h + skew), Vector2(1300.0, 720.0 - h - skew), _letterbox_accent, 2.5)


func _draw_impact_silhouette(pos: Vector2, col: Color, sc: float) -> void:
	_overlay_node.draw_circle(pos + Vector2(0.0, -14.0 * sc), 13.0 * sc, col)
	var body: PackedVector2Array = PackedVector2Array([
		pos + Vector2(-17.0 * sc, 22.0 * sc),
		pos + Vector2(17.0 * sc, 22.0 * sc),
		pos + Vector2(10.0 * sc, -4.0 * sc),
		pos + Vector2(-10.0 * sc, -4.0 * sc),
	])
	_overlay_node.draw_colored_polygon(body, col)


# ==============================================================================
# 1. SHOOT — Shotgun King Style (Orange / Gold / Bouncing Casings / Ember Trail)
# ==============================================================================

func play_shoot(from_w: Vector2, to_w: Vector2, mover: ChessPiece, victim: ChessPiece, victim_color: Color) -> void:
	_active_finisher_id += 1
	var my_fin_id: int = _active_finisher_id
	var dir_v: Vector2 = (to_w - from_w).normalized()
	if dir_v.length_squared() < 0.01:
		dir_v = Vector2.UP
	var aim_ang: float = dir_v.angle()
	var mid_pt: Vector2 = (from_w + to_w) * 0.5
	var target_z: float = _get_target_zoom_for_victim(victim)
	var tilt_rad: float = deg_to_rad(2.4) * signf(dir_v.x if absf(dir_v.x) > 0.1 else 1.0)
	var target_cell: Vector2i = victim.grid_pos if is_instance_valid(victim) else Vector2i(-1, -1)

	_set_letterbox(1.0, Color("#ff6a26"), 0.12)
	if cutin_callback.is_valid():
		cutin_callback.call("TAKEOVER!", "BUCKSHOT BLAST", Color("#ff6a26"), 0.42, true)

	_frame_camera(target_z, Vector2(640.0, 360.0).lerp(mid_pt, 0.30), tilt_rad, 0.16)

	var recoil_pos: Vector2 = from_w - dir_v * 14.0
	if is_instance_valid(mover):
		var tw_pull: Tween = create_tween()
		tw_pull.set_ignore_time_scale(true)
		tw_pull.tween_property(mover, "position", recoil_pos, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_pull.parallel().tween_property(mover, "rotation", -0.22 * signf(dir_v.x if absf(dir_v.x) > 0.1 else 1.0), 0.14)

	var shotgun: Node2D = _spawn_shotgun(recoil_pos + dir_v * 14.0, aim_ang)
	await get_tree().create_timer(0.16, true, false, true).timeout
	if my_fin_id != _active_finisher_id:
		if is_instance_valid(shotgun): shotgun.queue_free()
		_reset_cinematic_state(true)
		return

	# FIRE 5-pellet buckshot cone!
	if sfx != null:
		sfx.play("shoot", 0.04)
		sfx.play("shell", 0.07)
	var muzzle: Vector2 = recoil_pos + dir_v * 38.0
	_spawn_muzzle_flash(muzzle, Color("#ffae33"), 30.0)
	for pi: int in range(5):
		var spread_a: float = -0.26 + float(pi) * 0.13
		var ray_dir: Vector2 = dir_v.rotated(spread_a)
		var ray_len: float = from_w.distance_to(to_w) + randf_range(24.0, 74.0)
		_spawn_line_fx(muzzle, muzzle + ray_dir * ray_len, Color("#ff6a26").lerp(Color("#ffe600"), float(pi) * 0.2), randf_range(5.0, 9.5), 0.26)
		_spawn_line_fx(muzzle, muzzle + ray_dir * (ray_len * 0.85), Color.WHITE, 2.5, 0.16)

	# 4 bouncing brass shotgun shells!
	var perp: Vector2 = Vector2(-dir_v.y, dir_v.x)
	for si: int in range(4):
		var eject_v: Vector2 = (perp * randf_range(95.0, 175.0)) - dir_v * randf_range(30.0, 70.0) + Vector2(0.0, randf_range(-165.0, -95.0))
		_add_debris(recoil_pos + dir_v * 18.0, eject_v, 520.0, 0.9, "casing", 1.0, Color("#ffcb3a"), Color("#e62e3a"), 0.85, recoil_pos.y + 24.0)

	# Expanding ring smoke puffs + fiery sparks
	for sm: int in range(4):
		_spawn_shockwave_ring(muzzle + dir_v * float(sm * 12), Color(0.86, 0.88, 0.92, 0.65), 24.0 + float(sm) * 14.0, 0.38)
	_spawn_polygon_burst(muzzle, Color("#e4e8ee"), 12, dir_v, 50.0, 180.0, "quad", 6.5, 0.52, muzzle.y + 28.0)
	_spawn_polygon_burst(to_w, Color("#ffae33"), 18, dir_v, 70.0, 340.0, "spark", 7.0, 0.42, to_w.y + 28.0)
	_spawn_polygon_burst(to_w, victim_color, 18, dir_v, 80.0, 310.0, "tri", 7.5, 0.54, to_w.y + 28.0)

	# Zoom kick + impact frames + true hit-stop!
	_zoom_kick(0.08, target_z, -tilt_rad * 0.45)
	if shake_callback.is_valid():
		shake_callback.call(18.0)
	if sfx != null:
		sfx.play("shatter", 0.06)
	await _play_impact_frames(from_w, to_w, Color("#ff9838"), aim_ang, 0.09, my_fin_id)
	if my_fin_id != _active_finisher_id:
		if is_instance_valid(shotgun): shotgun.queue_free()
		_reset_cinematic_state(true)
		return

	# Shooter heavy kickback recoil
	if is_instance_valid(mover):
		var tw_kick: Tween = create_tween()
		tw_kick.set_ignore_time_scale(true)
		tw_kick.tween_property(mover, "position", recoil_pos - dir_v * 20.0, 0.08).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	# Blast victim spinning off board leaving a burning ember trail!
	var victim_end: Vector2 = to_w + dir_v * 430.0 + Vector2(0.0, -135.0)
	_spawn_burning_trail(to_w, victim_end, Color("#ff5a1f"), 0.52)
	if is_instance_valid(victim):
		victim.flash_hit(1.0)
		var vtw: Tween = create_tween()
		vtw.tween_property(victim, "position", victim_end, 0.46).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		vtw.parallel().tween_property(victim, "rotation", 12.0 * signf(dir_v.x if absf(dir_v.x) > 0.1 else 1.0), 0.46)
		vtw.parallel().tween_property(victim, "modulate:a", 0.0, 0.46)
		vtw.tween_callback(victim.queue_free)

	if floating_text_callback.is_valid():
		floating_text_callback.call(to_w + Vector2(0.0, -24.0), "BLASTED!", Color("#ff9838"), 30)

	await trigger_slowmo(0.20, 0.30)
	if my_fin_id != _active_finisher_id:
		if is_instance_valid(shotgun): shotgun.queue_free()
		_reset_cinematic_state(true)
		return

	# Persist battle scar on tile (charred mark + 2 spent brass shells)
	if battle_scar_callback.is_valid() and ChessRules.is_valid(target_cell):
		battle_scar_callback.call(target_cell, "shoot", aim_ang)

	if is_instance_valid(shotgun):
		shotgun.queue_free()
	if is_instance_valid(mover):
		var tw_end: Tween = create_tween()
		tw_end.set_ignore_time_scale(true)
		tw_end.tween_property(mover, "rotation", 0.0, 0.14)
		mover.move_to_world(to_w, 0.18, 6.0)
	_reset_cinematic_state(false)


# ==============================================================================
# 2. SLASH — Anime Iaijutsu (White / Cyan / Delayed Split Halves / Blade Aura)
# ==============================================================================

func play_slash(from_w: Vector2, to_w: Vector2, mover: ChessPiece, victim: ChessPiece, victim_color: Color) -> void:
	_active_finisher_id += 1
	var my_fin_id: int = _active_finisher_id
	var dir_v: Vector2 = (to_w - from_w).normalized()
	if dir_v.length_squared() < 0.01:
		dir_v = Vector2.UP
	var slash_ang: float = dir_v.angle() - 0.36
	var cut_dir: Vector2 = Vector2(cos(slash_ang), sin(slash_ang))
	var behind_w: Vector2 = to_w + dir_v * 68.0
	var mid_pt: Vector2 = (from_w + to_w) * 0.5
	var target_z: float = _get_target_zoom_for_victim(victim)
	var tilt_rad: float = clampf(sin(slash_ang) * deg_to_rad(4.0), deg_to_rad(-4.0), deg_to_rad(4.0))
	if absf(tilt_rad) < deg_to_rad(2.0):
		tilt_rad = deg_to_rad(3.2)
	var target_cell: Vector2i = victim.grid_pos if is_instance_valid(victim) else Vector2i(-1, -1)

	_set_letterbox(1.0, Color("#00d8ff"), 0.12)
	if cutin_callback.is_valid():
		cutin_callback.call("CRITICAL!", "IAIJUTSU SLASH", Color("#00d8ff"), 0.44, true)
	_frame_camera(target_z, Vector2(640.0, 360.0).lerp(mid_pt, 0.32), tilt_rad, 0.14)

	# 1. Hyper dash past victim leaving 5 cyan afterimages
	if is_instance_valid(mover):
		mover.scale = Vector2(1.22, 0.78)
	if sfx != null:
		sfx.play("slash", 0.04)
	for i: int in range(5):
		_spawn_afterimage(from_w.lerp(behind_w, float(i) / 4.0), Color("#00d8ff"), 0.38)
	if is_instance_valid(mover):
		var dash_tw: Tween = create_tween()
		dash_tw.set_ignore_time_scale(true)
		dash_tw.tween_property(mover, "position", behind_w, 0.09).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		dash_tw.parallel().tween_property(mover, "scale", Vector2.ONE, 0.10)
	await get_tree().create_timer(0.09, true, false, true).timeout
	if my_fin_id != _active_finisher_id:
		_reset_cinematic_state(true)
		return

	# 2. Lingering blade aura & razor diagonal cut + Zoom Kick + Impact Frames + Hit-Stop!
	_spawn_line_fx(to_w - cut_dir * 340.0, to_w + cut_dir * 340.0, Color("#00d8ff"), 11.0, 0.65)
	_spawn_line_fx(to_w - cut_dir * 340.0, to_w + cut_dir * 340.0, Color.WHITE, 4.0, 0.50)
	_zoom_kick(0.09, target_z, -tilt_rad * 0.55)
	await _play_impact_frames(from_w, to_w, Color("#00d8ff"), slash_ang, 0.11, my_fin_id)
	if my_fin_id != _active_finisher_id:
		_reset_cinematic_state(true)
		return

	# 3. Split victim cleanly — PAUSE briefly before sliding apart! + falling sparks along slash!
	if sfx != null:
		sfx.play("crack", 0.06)
	var v_team_col: Color = Color.WHITE if (is_instance_valid(victim) and victim.team == ChessRules.TEAM_WHITE) else Color("#121218")
	var v_outline: Color = Color("#0d0d0d") if (is_instance_valid(victim) and victim.team == ChessRules.TEAM_WHITE) else Color.WHITE
	if is_instance_valid(victim):
		victim.queue_free()
	_spawn_split_halves_delayed(to_w, slash_ang, v_team_col, v_outline)
	for sp_i: int in range(10):
		var sp_pos: Vector2 = to_w + cut_dir * randf_range(-90.0, 90.0)
		_add_debris(sp_pos, Vector2(randf_range(-40.0, 40.0), randf_range(35.0, 115.0)), 260.0, 0.96, "spark", 6.0, Color("#ffe600"), Color.WHITE, 0.55, to_w.y + 30.0)
	_spawn_polygon_burst(to_w, Color("#00d8ff"), 18, cut_dir, 45.0, 310.0, "tri", 6.5, 0.52, to_w.y + 28.0)
	_spawn_polygon_burst(to_w, victim_color, 14, -cut_dir, 60.0, 260.0, "spark", 6.0, 0.46, to_w.y + 28.0)
	if shake_callback.is_valid():
		shake_callback.call(15.0)
	if floating_text_callback.is_valid():
		floating_text_callback.call(to_w + Vector2(0.0, -28.0), "SEVERED!", Color("#00d8ff"), 32)

	await trigger_slowmo(0.16, 0.36)
	if my_fin_id != _active_finisher_id:
		_reset_cinematic_state(true)
		return

	if battle_scar_callback.is_valid() and ChessRules.is_valid(target_cell):
		battle_scar_callback.call(target_cell, "slash", slash_ang)

	if is_instance_valid(mover):
		mover.move_to_world(to_w, 0.14, 4.0)
	_reset_cinematic_state(false)


# ==============================================================================
# 3. SLAM — Meteor Ground Slam (Crimson / Brass / Elliptical Double Shockwave!)
# ==============================================================================

func play_slam(from_w: Vector2, to_w: Vector2, mover: ChessPiece, victim: ChessPiece, victim_color: Color) -> void:
	_active_finisher_id += 1
	var my_fin_id: int = _active_finisher_id
	var target_z: float = _get_target_zoom_for_victim(victim)
	var target_cell: Vector2i = victim.grid_pos if is_instance_valid(victim) else Vector2i(-1, -1)

	_set_letterbox(1.0, Color("#ff2e55"), 0.12)
	if cutin_callback.is_valid():
		cutin_callback.call("FINISH!", "METEOR SLAM", Color("#ffe600"), 0.44, true)
	# Tilt camera slightly upward as attacker leaps into the sky
	_frame_camera(target_z * 0.96, Vector2(640.0, 360.0).lerp(to_w, 0.25) + Vector2(0.0, -28.0), deg_to_rad(-2.6), 0.20)

	var shadow_node: Node2D = _spawn_ground_shadow(to_w)
	if is_instance_valid(mover):
		var leap_tw: Tween = create_tween()
		leap_tw.set_ignore_time_scale(true)
		leap_tw.tween_property(mover, "scale", Vector2(2.8, 2.8), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		leap_tw.parallel().tween_property(mover, "position", Vector2(to_w.x, minf(from_w.y, to_w.y) - 180.0), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var sh_tw1: Tween = create_tween()
	sh_tw1.set_ignore_time_scale(true)
	sh_tw1.tween_property(shadow_node, "scale", Vector2(0.42, 0.42), 0.24)
	await get_tree().create_timer(0.26, true, false, true).timeout
	if my_fin_id != _active_finisher_id:
		if is_instance_valid(shadow_node): shadow_node.queue_free()
		_reset_cinematic_state(true)
		return

	# Vertical plunge + speedlines!
	_spawn_vertical_speedlines(to_w, Color("#ff3b4f"), 0.24)
	if is_instance_valid(mover):
		var plunge_tw: Tween = create_tween()
		plunge_tw.set_ignore_time_scale(true)
		plunge_tw.tween_property(mover, "position", to_w, 0.10).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	var sh_tw2: Tween = create_tween()
	sh_tw2.set_ignore_time_scale(true)
	sh_tw2.tween_property(shadow_node, "scale", Vector2(1.45, 1.45), 0.10)
	await get_tree().create_timer(0.10, true, false, true).timeout
	if is_instance_valid(shadow_node):
		shadow_node.queue_free()
	if my_fin_id != _active_finisher_id:
		_reset_cinematic_state(true)
		return

	# Snap camera downward + Zoom Kick + Impact Frames + Hit-Stop!
	if sfx != null:
		sfx.play("slam", 0.04)
	_zoom_kick(0.11, target_z, deg_to_rad(3.4))
	await _play_impact_frames(to_w + Vector2(0.0, -48.0), to_w, Color("#ff2e55"), PI * 0.5, 0.12, my_fin_id)
	if my_fin_id != _active_finisher_id:
		_reset_cinematic_state(true)
		return

	# CRUSH: Double elliptical perspective shockwaves + tremor neighboring pieces + stone debris!
	if sfx != null:
		sfx.play("crack", 0.06)
		sfx.play("shatter", 0.06)
	if vertical_bounce_callback.is_valid():
		vertical_bounce_callback.call(28.0)
	if neighbor_quake_callback.is_valid() and ChessRules.is_valid(target_cell):
		neighbor_quake_callback.call(target_cell, 11.0)
	_spawn_persistent_cracks(to_w, Color("#d9a845"), 9, 2.0)
	_spawn_elliptical_shockwave(to_w + Vector2(0.0, 12.0), Color("#ff2e55"), 122.0, 0.42, 0.40)
	_spawn_elliptical_shockwave(to_w + Vector2(0.0, 12.0), Color("#ffe600"), 84.0, 0.30, 0.40)
	_spawn_polygon_burst(to_w, Color("#8b7d6b"), 18, Vector2.UP, 68.0, 290.0, "stone", 8.5, 0.72, to_w.y + 24.0)
	_spawn_polygon_burst(to_w, Color("#ff2e55"), 16, Vector2.UP, 75.0, 320.0, "tri", 7.0, 0.56, to_w.y + 24.0)
	_spawn_polygon_burst(to_w, Color("#ffe600"), 12, Vector2.UP, 82.0, 260.0, "spark", 6.5, 0.44, to_w.y + 24.0)

	if is_instance_valid(victim):
		var sq_tw: Tween = create_tween()
		sq_tw.set_ignore_time_scale(true)
		sq_tw.tween_property(victim, "scale", Vector2(2.05, 0.14), 0.09)
		sq_tw.parallel().tween_property(victim, "modulate", Color("#ff5060"), 0.09)
		sq_tw.tween_interval(0.11)
		sq_tw.tween_callback(func() -> void:
			if is_instance_valid(victim):
				_spawn_polygon_burst(to_w, victim_color, 18, Vector2.UP, 85.0, 290.0, "tri", 7.0, 0.52, to_w.y + 24.0)
				victim.queue_free()
		)

	if floating_text_callback.is_valid():
		floating_text_callback.call(to_w + Vector2(0.0, -34.0), "SMASH!", Color("#ffe600"), 36)

	await trigger_slowmo(0.18, 0.28)
	if my_fin_id != _active_finisher_id:
		_reset_cinematic_state(true)
		return

	if battle_scar_callback.is_valid() and ChessRules.is_valid(target_cell):
		battle_scar_callback.call(target_cell, "slam", 0.0)

	if is_instance_valid(mover):
		var back_tw: Tween = create_tween()
		back_tw.set_ignore_time_scale(true)
		back_tw.tween_property(mover, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		mover.position = to_w
	_reset_cinematic_state(false)


# ==============================================================================
# 4. SNIPE — Spotlight Railgun (Violet / Double Pulse / Rising Neon Voxels!)
# ==============================================================================

func play_snipe(from_w: Vector2, to_w: Vector2, mover: ChessPiece, victim: ChessPiece, _victim_color: Color) -> void:
	_active_finisher_id += 1
	var my_fin_id: int = _active_finisher_id
	var dir_v: Vector2 = (to_w - from_w).normalized()
	if dir_v.length_squared() < 0.01:
		dir_v = Vector2.UP
	var aim_ang: float = dir_v.angle()
	var mid_pt: Vector2 = (from_w + to_w) * 0.5
	var target_z: float = _get_target_zoom_for_victim(victim)
	var tilt_rad: float = deg_to_rad(-2.8) * signf(dir_v.x if absf(dir_v.x) > 0.1 else 1.0)
	var target_cell: Vector2i = victim.grid_pos if is_instance_valid(victim) else Vector2i(-1, -1)

	_set_letterbox(1.0, Color("#c85eff"), 0.12)
	if cutin_callback.is_valid():
		cutin_callback.call("LOCK ON!", "RAILGUN SNIPE", Color("#c85eff"), 0.44, true)
	_frame_camera(target_z, Vector2(640.0, 360.0).lerp(mid_pt, 0.28), tilt_rad, 0.20)

	_spotlight_pos = to_w
	_spotlight_alpha = 1.0
	if _overlay_node != null:
		_overlay_node.queue_redraw()

	_spawn_railgun_crosshair(to_w, 0.52)
	if floating_text_callback.is_valid():
		floating_text_callback.call(to_w + Vector2(0.0, -44.0), "LOCK!", Color("#c85eff"), 20)

	var aim_laser: Line2D = Line2D.new()
	aim_laser.points = PackedVector2Array([from_w, to_w])
	aim_laser.width = 2.0
	aim_laser.default_color = Color("#e08aff")
	fx_layer.add_child(aim_laser)
	if sfx != null:
		sfx.play("charge", 0.03)
	_spawn_implosion_particles(from_w, Color("#c85eff"), 16, 0.25)
	await get_tree().create_timer(0.25, true, false, true).timeout
	if is_instance_valid(aim_laser):
		aim_laser.queue_free()
	if my_fin_id != _active_finisher_id:
		_reset_cinematic_state(true)
		return

	# FIRE 2-pulse Railgun column + traveling electric charge rings!
	if sfx != null:
		sfx.play("snipe", 0.03)
	var far_end: Vector2 = from_w + dir_v * 1400.0
	_spawn_railgun_pulse(from_w, far_end, Color("#b84dff"), 36.0, 0.44)
	_spawn_railgun_pulse(from_w, far_end, Color.WHITE, 14.0, 0.36)
	for ri: int in range(6):
		var start_r: Vector2 = from_w + dir_v * (float(ri) * 28.0)
		var end_r: Vector2 = from_w + dir_v * (140.0 + float(ri) * 90.0)
		_spawn_traveling_ring(start_r, end_r, Color("#f2d0ff"), 24.0 + float(ri) * 6.0, 0.26, float(ri) * 0.025)

	_zoom_kick(0.09, target_z, -tilt_rad * 0.4)
	if shake_callback.is_valid():
		shake_callback.call(20.0)
	await _play_impact_frames(from_w, to_w, Color("#c85eff"), aim_ang, 0.10, my_fin_id)
	if my_fin_id != _active_finisher_id:
		_reset_cinematic_state(true)
		return

	# Victim vaporizes into 36 glowing neon voxels drifting straight upward!
	if sfx != null:
		sfx.play("shatter", 0.06)
	if is_instance_valid(victim):
		var vap_tw: Tween = create_tween()
		vap_tw.set_ignore_time_scale(true)
		vap_tw.tween_property(victim, "position:y", victim.position.y - 68.0, 0.28)
		vap_tw.parallel().tween_property(victim, "scale", Vector2(0.18, 2.3), 0.28)
		vap_tw.parallel().tween_property(victim, "modulate:a", 0.0, 0.28)
		vap_tw.tween_callback(victim.queue_free)
	for vi: int in range(36):
		var vpos: Vector2 = to_w + Vector2(randf_range(-18.0, 18.0), randf_range(-14.0, 18.0))
		var vvel: Vector2 = Vector2(randf_range(-65.0, 65.0), randf_range(-270.0, -75.0))
		var vcol: Color = Color("#e39bff") if (vi % 3 == 0) else (Color.WHITE if (vi % 3 == 1) else Color("#00f0ff"))
		_add_debris(vpos, vvel, -40.0, 0.985, "voxel", randf_range(4.0, 8.5), vcol, Color("#200038"), randf_range(0.50, 0.85), 9999.0)

	if floating_text_callback.is_valid():
		floating_text_callback.call(to_w + Vector2(0.0, -32.0), "CRITICAL!", Color("#ffe600"), 34)

	await trigger_slowmo(0.18, 0.32)
	if my_fin_id != _active_finisher_id:
		_reset_cinematic_state(true)
		return

	if battle_scar_callback.is_valid() and ChessRules.is_valid(target_cell):
		battle_scar_callback.call(target_cell, "snipe", aim_ang)

	if is_instance_valid(mover):
		mover.move_to_world(to_w, 0.18, 6.0)
	_reset_cinematic_state(false)


# ==============================================================================
# 5. PROMOTION AWAKENING — Light Pillar + Spin Overshoot + Safe Slow-Mo
# ==============================================================================

func play_promotion(cell_w: Vector2, piece_node: ChessPiece, new_type: String, accent_col: Color) -> void:
	_active_finisher_id += 1
	var my_fin_id: int = _active_finisher_id
	_set_letterbox(0.85, accent_col, 0.12)
	if cutin_callback.is_valid():
		var title_txt: String = "PROMOTION!" if GameSettings.is_en() else "THỨC TỈNH!"
		cutin_callback.call(title_txt, new_type.to_upper(), accent_col, 0.46, true)
	_frame_camera(1.18, Vector2(640.0, 360.0).lerp(cell_w, 0.25), deg_to_rad(1.6), 0.16)

	if sfx != null:
		sfx.play("promote", 0.03)

	_spawn_line_fx(Vector2(cell_w.x, -40.0), cell_w + Vector2(0.0, 24.0), accent_col, 56.0, 0.50)
	_spawn_line_fx(Vector2(cell_w.x, -40.0), cell_w + Vector2(0.0, 24.0), Color.WHITE, 22.0, 0.36)
	_spawn_elliptical_shockwave(cell_w + Vector2(0.0, 12.0), accent_col, 86.0, 0.38, 0.42)
	_spawn_polygon_burst(cell_w, accent_col, 20, Vector2.UP, 75.0, 280.0, "tri", 6.5, 0.58, 9999.0)
	_spawn_polygon_burst(cell_w, Color("#ffe600"), 14, Vector2.UP, 80.0, 220.0, "voxel", 5.5, 0.52, 9999.0)

	if is_instance_valid(piece_node):
		var spin_tw: Tween = create_tween()
		spin_tw.set_ignore_time_scale(true)
		spin_tw.tween_property(piece_node, "rotation", TAU, 0.24).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		spin_tw.parallel().tween_property(piece_node, "scale", Vector2(1.48, 1.48), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		spin_tw.tween_callback(func() -> void:
			if is_instance_valid(piece_node):
				piece_node.piece_type = new_type
				piece_node.flash_hit(1.0)
				piece_node.queue_redraw()
		)
		spin_tw.tween_property(piece_node, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		spin_tw.parallel().tween_property(piece_node, "rotation", 0.0, 0.05)

	if floating_text_callback.is_valid():
		floating_text_callback.call(cell_w + Vector2(0.0, -32.0), new_type.to_upper() + "!", accent_col, 30)

	await trigger_slowmo(0.25, 0.30)
	if my_fin_id != _active_finisher_id:
		_reset_cinematic_state(true)
		return
	_reset_cinematic_state(false)


# ==============================================================================
# PROCEDURAL PHYSICS DEBRIS SYSTEM (Compatibility / Web Safe!)
# ==============================================================================

func _add_debris(
	pos: Vector2,
	vel: Vector2,
	gravity: float,
	drag: float,
	shape: String,
	sz: float,
	col: Color,
	outline: Color,
	life: float,
	ground_y: float
) -> void:
	_debris.append({
		"pos": pos,
		"vel": vel,
		"gravity": gravity,
		"drag": drag,
		"rot": randf() * TAU,
		"vrot": randf_range(-12.0, 12.0),
		"shape": shape,
		"size": sz,
		"color": col,
		"outline": outline,
		"life": life,
		"max_life": life,
		"ground_y": ground_y,
		"bounced": false,
	})


func _spawn_polygon_burst(
	pos_w: Vector2,
	col: Color,
	count: int,
	dir: Vector2,
	spread_deg: float,
	speed_max: float,
	shape: String,
	sz: float,
	life: float,
	ground_y: float
) -> void:
	var base_ang: float = dir.angle()
	var spread_rad: float = deg_to_rad(spread_deg)
	for i: int in range(count):
		var ang: float = base_ang + randf_range(-spread_rad, spread_rad)
		var spd: float = randf_range(speed_max * 0.35, speed_max)
		var vel: Vector2 = Vector2(cos(ang), sin(ang)) * spd
		var grav: float = 420.0 if shape == "stone" else (320.0 if shape != "voxel" else -35.0)
		var drag_v: float = 0.96 if shape == "spark" else 0.985
		var s: float = randf_range(sz * 0.65, sz * 1.25)
		var out_c: Color = Color(0.05, 0.05, 0.08, 0.85) if shape != "spark" else Color.WHITE
		_add_debris(pos_w, vel, grav, drag_v, shape, s, col, out_c, randf_range(life * 0.72, life), ground_y)


func _step_debris(delta: float) -> void:
	if _debris.is_empty():
		return
	var dt: float = clampf(delta, 0.0, 0.05)
	var i: int = _debris.size() - 1
	while i >= 0:
		var d: Dictionary = _debris[i]
		var life_left: float = float(d["life"]) - dt
		if life_left <= 0.0:
			_debris.remove_at(i)
			i -= 1
			continue
		d["life"] = life_left
		var vel: Vector2 = d["vel"] as Vector2
		vel.y += float(d["gravity"]) * dt
		var drag: float = float(d["drag"])
		vel *= pow(drag, dt * 60.0)
		var pos: Vector2 = (d["pos"] as Vector2) + vel * dt
		var gy: float = float(d["ground_y"])
		if pos.y > gy and vel.y > 0.0:
			pos.y = gy
			if not bool(d["bounced"]):
				d["bounced"] = true
				vel.y = -vel.y * (0.48 if str(d["shape"]) == "casing" else 0.34)
				vel.x *= 0.62
				d["vrot"] = float(d["vrot"]) * 0.55
			else:
				vel = Vector2.ZERO
				d["vrot"] = 0.0
		d["pos"] = pos
		d["vel"] = vel
		d["rot"] = float(d["rot"]) + float(d["vrot"]) * dt
		_debris[i] = d
		i -= 1
	if _debris_node != null:
		_debris_node.queue_redraw()


func _draw_debris() -> void:
	for d: Dictionary in _debris:
		var pos: Vector2 = d["pos"] as Vector2
		var vel: Vector2 = d["vel"] as Vector2
		var rot: float = float(d["rot"])
		var sz: float = float(d["size"])
		var alpha: float = clampf(float(d["life"]) / maxf(0.01, float(d["max_life"])), 0.0, 1.0)
		var col: Color = d["color"] as Color
		col.a *= alpha
		var out_c: Color = d["outline"] as Color
		out_c.a *= alpha
		var shape: String = str(d["shape"])

		match shape:
			"casing":
				_debris_node.draw_set_transform(pos, rot, Vector2.ONE)
				_debris_node.draw_rect(Rect2(-5.5, -2.6, 11.0, 5.2), col, true)
				_debris_node.draw_rect(Rect2(-5.5, -2.6, 3.2, 5.2), out_c, true)
				_debris_node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"spark":
				var spd_dir: Vector2 = vel.normalized() if vel.length_squared() > 4.0 else Vector2(cos(rot), sin(rot))
				var tail: Vector2 = pos - spd_dir * clampf(vel.length() * 0.06, sz, sz * 3.5)
				_debris_node.draw_line(tail, pos, col, maxf(1.8, sz * 0.35))
				_debris_node.draw_circle(pos, 1.8, Color(1.0, 1.0, 1.0, alpha))
			"stone":
				_debris_node.draw_set_transform(pos, rot, Vector2.ONE)
				var sp: PackedVector2Array = PackedVector2Array([
					Vector2(-sz * 0.9, -sz * 0.4),
					Vector2(sz * 0.5, -sz * 0.8),
					Vector2(sz * 0.9, sz * 0.5),
					Vector2(-sz * 0.4, sz * 0.9),
				])
				_debris_node.draw_colored_polygon(sp, col)
				_debris_node.draw_polyline(PackedVector2Array([sp[0], sp[1], sp[2], sp[3], sp[0]]), out_c, 1.4, false)
				_debris_node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"quad":
				_debris_node.draw_set_transform(pos, rot, Vector2.ONE)
				var qp: PackedVector2Array = PackedVector2Array([
					Vector2(-sz, -sz * 0.55),
					Vector2(sz, -sz * 0.7),
					Vector2(sz * 0.7, sz * 0.8),
					Vector2(-sz * 0.8, sz * 0.6),
				])
				_debris_node.draw_colored_polygon(qp, col)
				_debris_node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"voxel":
				_debris_node.draw_set_transform(pos, rot * 0.35, Vector2.ONE)
				var hs: float = sz * 0.5
				_debris_node.draw_rect(Rect2(-hs, -hs, sz, sz), col, true)
				_debris_node.draw_rect(Rect2(-hs, -hs, sz, sz), out_c, false, 1.0)
				_debris_node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_:
				# Sharp triangle shard
				_debris_node.draw_set_transform(pos, rot, Vector2.ONE)
				var tp: PackedVector2Array = PackedVector2Array([
					Vector2(0.0, -sz),
					Vector2(sz * 0.82, sz * 0.75),
					Vector2(-sz * 0.72, sz * 0.55),
				])
				_debris_node.draw_colored_polygon(tp, col)
				_debris_node.draw_polyline(PackedVector2Array([tp[0], tp[1], tp[2], tp[0]]), out_c, 1.2, false)
				_debris_node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ==============================================================================
# LOW-LEVEL FX PRIMITIVES
# ==============================================================================

func _spawn_line_fx(from_w: Vector2, to_w: Vector2, col: Color, width: float, duration: float) -> void:
	var line: Line2D = Line2D.new()
	line.points = PackedVector2Array([from_w, to_w])
	line.width = width
	line.default_color = col
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	fx_layer.add_child(line)
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(line, "width", 0.0, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(line, "modulate:a", 0.0, duration)
	tw.tween_callback(line.queue_free)


func _spawn_railgun_pulse(from_w: Vector2, to_w: Vector2, col: Color, width: float, duration: float) -> void:
	var line: Line2D = Line2D.new()
	line.points = PackedVector2Array([from_w, to_w])
	line.width = width
	line.default_color = col
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	fx_layer.add_child(line)
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	# Two-beat pulse: expand -> pinch -> expand -> vanish!
	tw.tween_property(line, "width", width * 0.42, duration * 0.22)
	tw.tween_property(line, "width", width * 1.18, duration * 0.20).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(line, "width", 0.0, duration * 0.58).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(line, "modulate:a", 0.0, duration * 0.58)
	tw.tween_callback(line.queue_free)


func _spawn_traveling_ring(start_w: Vector2, end_w: Vector2, col: Color, rad: float, dur: float, delay: float) -> void:
	var ring: Node2D = Node2D.new()
	ring.position = start_w
	ring.scale = Vector2(0.3, 0.3)
	ring.draw.connect(func() -> void:
		ring.draw_arc(Vector2.ZERO, rad, 0.0, TAU, 28, col, 4.0)
	)
	fx_layer.add_child(ring)
	ring.queue_redraw()
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(ring, "position", end_w, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(ring, "scale", Vector2(1.15, 1.15), dur)
	tw.parallel().tween_property(ring, "modulate:a", 0.0, dur)
	tw.tween_callback(ring.queue_free)


func _spawn_burning_trail(start_w: Vector2, end_w: Vector2, col: Color, dur: float) -> void:
	var trail: Line2D = Line2D.new()
	trail.points = PackedVector2Array([start_w, end_w])
	trail.width = 18.0
	trail.default_color = col
	trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	fx_layer.add_child(trail)
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(trail, "width", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(trail, "modulate:a", 0.0, dur)
	tw.tween_callback(trail.queue_free)


func _spawn_muzzle_flash(pos_w: Vector2, col: Color, rad: float) -> void:
	var node: Node2D = Node2D.new()
	node.position = pos_w
	node.draw.connect(func() -> void:
		node.draw_circle(Vector2.ZERO, rad, col)
		node.draw_circle(Vector2.ZERO, rad * 0.55, Color.WHITE)
	)
	fx_layer.add_child(node)
	node.queue_redraw()
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(node, "scale", Vector2(1.45, 1.45), 0.10)
	tw.parallel().tween_property(node, "modulate:a", 0.0, 0.12)
	tw.tween_callback(node.queue_free)


func _spawn_shotgun(pos_w: Vector2, angle_rad: float) -> Node2D:
	var gun: Node2D = Node2D.new()
	gun.position = pos_w
	gun.rotation = angle_rad
	gun.draw.connect(func() -> void:
		gun.draw_colored_polygon(PackedVector2Array([Vector2(-18.0, 2.0), Vector2(0.0, 0.0), Vector2(-2.0, 9.0), Vector2(-18.0, 11.0)]), Color("#9e6234"))
		gun.draw_rect(Rect2(-2.0, -5.0, 38.0, 9.0), Color("#20242c"), true)
		gun.draw_rect(Rect2(10.0, -2.0, 12.0, 6.0), Color("#7a4a24"), true)
		gun.draw_rect(Rect2(-2.0, -5.0, 38.0, 9.0), Color("#ffd24c"), false, 1.4)
	)
	fx_layer.add_child(gun)
	gun.queue_redraw()
	return gun


func _spawn_afterimage(pos_w: Vector2, col: Color, dur: float) -> void:
	var g: Node2D = Node2D.new()
	g.position = pos_w
	g.draw.connect(func() -> void:
		g.draw_circle(Vector2(0.0, -6.0), 15.0, Color(col.r, col.g, col.b, 0.52))
		g.draw_colored_polygon(PackedVector2Array([Vector2(-13.0, 18.0), Vector2(13.0, 18.0), Vector2(8.0, -6.0), Vector2(-8.0, -6.0)]), Color(col.r, col.g, col.b, 0.45))
	)
	fx_layer.add_child(g)
	g.queue_redraw()
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(g, "modulate:a", 0.0, dur)
	tw.tween_callback(g.queue_free)


func _spawn_split_halves_delayed(center_w: Vector2, cut_angle: float, fill_col: Color, outline_col: Color) -> void:
	var perp: Vector2 = Vector2(-sin(cut_angle), cos(cut_angle))
	var slide: Vector2 = Vector2(cos(cut_angle), sin(cut_angle)) * 22.0

	var top_half: Node2D = Node2D.new()
	top_half.position = center_w
	top_half.draw.connect(func() -> void:
		var pts: PackedVector2Array = PackedVector2Array([Vector2(-14.0, 0.0), Vector2(14.0, 0.0), Vector2(10.0, -20.0), Vector2(-10.0, -20.0)])
		top_half.draw_colored_polygon(pts, fill_col)
		top_half.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), outline_col, 2.0, false)
	)
	var bot_half: Node2D = Node2D.new()
	bot_half.position = center_w
	bot_half.draw.connect(func() -> void:
		var pts: PackedVector2Array = PackedVector2Array([Vector2(-16.0, 18.0), Vector2(16.0, 18.0), Vector2(14.0, 0.0), Vector2(-14.0, 0.0)])
		bot_half.draw_colored_polygon(pts, fill_col)
		bot_half.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), outline_col, 2.0, false)
	)
	fx_layer.add_child(top_half)
	fx_layer.add_child(bot_half)
	top_half.queue_redraw()
	bot_half.queue_redraw()

	# Pause dramatically for 0.16s real time before sliding apart!
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(0.16)
	tw.tween_property(top_half, "position", center_w + slide - perp * 14.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(top_half, "modulate:a", 0.0, 0.44)
	tw.parallel().tween_property(bot_half, "position", center_w - slide + perp * 12.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(bot_half, "modulate:a", 0.0, 0.44)
	tw.tween_callback(func() -> void:
		if is_instance_valid(top_half): top_half.queue_free()
		if is_instance_valid(bot_half): bot_half.queue_free()
	)


func _spawn_ground_shadow(pos_w: Vector2) -> Node2D:
	var sh: Node2D = Node2D.new()
	sh.position = pos_w + Vector2(0.0, 14.0)
	sh.draw.connect(func() -> void:
		sh.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.36))
		sh.draw_circle(Vector2.ZERO, 24.0, Color(0.0, 0.0, 0.0, 0.65))
		sh.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	)
	fx_layer.add_child(sh)
	sh.queue_redraw()
	return sh


func _spawn_vertical_speedlines(target_w: Vector2, col: Color, dur: float) -> void:
	for i: int in range(6):
		var ox: float = -34.0 + float(i) * 14.0
		_spawn_line_fx(Vector2(target_w.x + ox, target_w.y - 240.0), Vector2(target_w.x + ox, target_w.y), col, 3.0, dur)


func _spawn_persistent_cracks(center_w: Vector2, col: Color, rays: int, hold_sec: float) -> void:
	for i: int in range(rays):
		var ang: float = float(i) * (TAU / float(rays)) + randf_range(-0.22, 0.22)
		var pts: PackedVector2Array = PackedVector2Array([center_w])
		var cur: Vector2 = center_w
		for seg: int in range(3):
			cur += Vector2(cos(ang), sin(ang)) * randf_range(16.0, 28.0)
			ang += randf_range(-0.45, 0.45)
			pts.append(cur)
		var line: Line2D = Line2D.new()
		line.points = pts
		line.width = 4.2
		line.default_color = col
		line.z_index = -1
		fx_layer.add_child(line)
		var tw: Tween = create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_interval(hold_sec)
		tw.tween_property(line, "modulate:a", 0.0, 0.45)
		tw.tween_callback(line.queue_free)


func _spawn_shockwave_ring(pos_w: Vector2, col: Color, end_radius: float, dur: float) -> void:
	var ring: Node2D = Node2D.new()
	ring.position = pos_w
	ring.scale = Vector2(0.2, 0.2)
	ring.draw.connect(func() -> void:
		ring.draw_arc(Vector2.ZERO, end_radius, 0.0, TAU, 32, col, 5.0)
	)
	fx_layer.add_child(ring)
	ring.queue_redraw()
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(ring, "scale", Vector2.ONE, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(ring, "modulate:a", 0.0, dur)
	tw.tween_callback(ring.queue_free)


func _spawn_elliptical_shockwave(pos_w: Vector2, col: Color, end_radius: float, dur: float, squash_y: float) -> void:
	var ring: Node2D = Node2D.new()
	ring.position = pos_w
	ring.scale = Vector2(0.2, 0.2 * squash_y)
	ring.draw.connect(func() -> void:
		ring.draw_arc(Vector2.ZERO, end_radius, 0.0, TAU, 36, col, 6.0)
	)
	fx_layer.add_child(ring)
	ring.queue_redraw()
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(ring, "scale", Vector2(1.0, squash_y), dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(ring, "modulate:a", 0.0, dur)
	tw.tween_callback(ring.queue_free)


func _spawn_railgun_crosshair(pos_w: Vector2, dur: float) -> void:
	var outer: Node2D = Node2D.new()
	outer.position = pos_w
	outer.scale = Vector2(2.8, 2.8)
	outer.draw.connect(func() -> void:
		outer.draw_arc(Vector2.ZERO, 28.0, 0.0, PI * 0.75, 16, Color("#c85eff"), 3.2)
		outer.draw_arc(Vector2.ZERO, 28.0, PI, PI * 1.75, 16, Color("#c85eff"), 3.2)
		outer.draw_line(Vector2(-38.0, 0.0), Vector2(-10.0, 0.0), Color.WHITE, 2.4)
		outer.draw_line(Vector2(10.0, 0.0), Vector2(38.0, 0.0), Color.WHITE, 2.4)
		outer.draw_line(Vector2(0.0, -38.0), Vector2(0.0, -10.0), Color.WHITE, 2.4)
		outer.draw_line(Vector2(0.0, 10.0), Vector2(0.0, 38.0), Color.WHITE, 2.4)
	)
	var inner: Node2D = Node2D.new()
	inner.position = pos_w
	inner.scale = Vector2(2.0, 2.0)
	inner.draw.connect(func() -> void:
		inner.draw_arc(Vector2.ZERO, 15.0, 0.0, TAU, 24, Color("#ffe600"), 2.2)
	)
	fx_layer.add_child(outer)
	fx_layer.add_child(inner)
	outer.queue_redraw()
	inner.queue_redraw()

	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(outer, "scale", Vector2(0.95, 0.95), 0.24).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(outer, "rotation", PI * 0.65, 0.24)
	tw.parallel().tween_property(inner, "scale", Vector2(0.95, 0.95), 0.24).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(inner, "rotation", -PI * 0.85, 0.24)
	tw.tween_interval(maxf(0.08, dur - 0.30))
	tw.tween_property(outer, "modulate:a", 0.0, 0.08)
	tw.parallel().tween_property(inner, "modulate:a", 0.0, 0.08)
	tw.tween_callback(func() -> void:
		if is_instance_valid(outer): outer.queue_free()
		if is_instance_valid(inner): inner.queue_free()
	)


func _spawn_implosion_particles(target_w: Vector2, col: Color, count: int, dur: float) -> void:
	for i: int in range(count):
		var ang: float = randf() * TAU
		var dist: float = randf_range(46.0, 88.0)
		var dot: Node2D = Node2D.new()
		dot.position = target_w + Vector2(cos(ang), sin(ang)) * dist
		dot.draw.connect(func() -> void:
			dot.draw_circle(Vector2.ZERO, 4.0, col)
		)
		fx_layer.add_child(dot)
		dot.queue_redraw()
		var tw: Tween = create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_property(dot, "position", target_w, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(dot, "scale", Vector2(0.2, 0.2), dur)
		tw.tween_callback(dot.queue_free)
