class_name KingCutIn
extends CanvasLayer

## Persona 5 Royal–inspired Transparent Character Cut-In for King Capture & Checkmate.
## - Loads res://assets/cutins/cutin_<type>.png safely via ResourceLoader (+ Image fallback).
## - Displays ONLY the pure transparent TextureRect (zero background ColorRect, zero black
##   frame bars, zero Letterbox occlusion, zero drop shadow box behind the PNG!).
## - Runs strictly with CanvasLayer, TextureRect, ColorRect, Tween, CPUParticles2D
##   (100% GL Compatibility & Web HTML5 safe — zero GPUParticles2D, zero 3D shaders).
## Strictly typed GDScript (zero := operator).

const CUTIN_DIR: String = "res://assets/cutins/"
const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")
const COL_CYAN: Color = Color("#00d8ff")
const COL_RED: Color = Color("#ff2a5f")
const COL_WHITE: Color = Color("#ffffff")

var is_playing: bool = false

var _dim_rect: ColorRect = null
var _flash_rect: ColorRect = null
var _strip_root: Control = null
var _tex_rect: TextureRect = null
var _lbl_tag: Label = null
var _particles: CPUParticles2D = null

var _seq_id: int = 0
var _active_tweens: Array[Tween] = []
var _shake_active: bool = false
var _base_strip_pos: Vector2 = Vector2(640.0, 360.0)


func _ready() -> void:
	layer = 26 # Above board, cards, HUD (5), Dealer (12), CardFly (22), CutIn (25); below PauseMenu (30)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func _build_ui() -> void:
	# 1. Soft translucent dim strictly BEHIND the transparent cut-in (never clips or frames it)
	_dim_rect = ColorRect.new()
	_dim_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim_rect.color = Color(0.02, 0.04, 0.09, 0.0)
	_dim_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim_rect)

	# 2. Pure transparent container (no background ColorRect, no borders, no drop shadow!)
	var strip_w: float = 1280.0 * 1.12
	var strip_h: float = 720.0 * 0.44
	_strip_root = Control.new()
	_strip_root.size = Vector2(strip_w, strip_h)
	_strip_root.pivot_offset = Vector2(strip_w * 0.5, strip_h * 0.5)
	_strip_root.position = Vector2(-strip_w - 220.0, 360.0 - strip_h * 0.5)
	_strip_root.rotation = deg_to_rad(-4.5)
	_strip_root.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_strip_root.self_modulate = Color(1.0, 1.0, 1.0, 1.0)
	_strip_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_strip_root)

	# Horizontal streak CPUParticles2D flying Left -> Right BEHIND the transparent character
	_particles = CPUParticles2D.new()
	_particles.position = Vector2(80.0, strip_h * 0.5)
	_particles.emitting = false
	_particles.amount = 34
	_particles.lifetime = 0.28
	_particles.preprocess = 0.05
	_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_particles.emission_rect_extents = Vector2(40.0, strip_h * 0.36)
	_particles.direction = Vector2.RIGHT
	_particles.spread = 4.0
	_particles.initial_velocity_min = 950.0
	_particles.initial_velocity_max = 1650.0
	_particles.gravity = Vector2.ZERO
	_particles.scale_amount_min = 2.5
	_particles.scale_amount_max = 5.5
	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color.WHITE)
	grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	_particles.color_ramp = grad
	_strip_root.add_child(_particles)

	# Pure PNG TextureRect — full ragged transparent silhouette preserved!
	_tex_rect = TextureRect.new()
	_tex_rect.size = Vector2(strip_w, strip_h)
	_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tex_rect.clip_contents = false
	_tex_rect.material = null
	_tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_tex_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_tex_rect.self_modulate = Color(1.0, 1.0, 1.0, 1.0)
	_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_root.add_child(_tex_rect)

	# Crisp floating label (no box background behind text!)
	_lbl_tag = Label.new()
	_lbl_tag.position = Vector2(140.0, strip_h - 54.0)
	_lbl_tag.size = Vector2(680.0, 48.0)
	_lbl_tag.add_theme_font_override("font", GameFontsScript.get_accent_font())
	_lbl_tag.add_theme_font_size_override("font_size", 32)
	_lbl_tag.add_theme_color_override("font_color", COL_WHITE)
	_lbl_tag.add_theme_color_override("font_outline_color", Color("#000000"))
	_lbl_tag.add_theme_constant_override("outline_size", 6)
	_lbl_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_root.add_child(_lbl_tag)

	# 3. Crisp white impact flash rect (0.045s real time on lock!)
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash_rect)


func _process(_delta: float) -> void:
	if _shake_active and _strip_root != null:
		_strip_root.position = _base_strip_pos + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))


func load_cutin_texture(piece_type: String) -> Texture2D:
	var clean_t: String = piece_type.to_lower().strip_edges()
	var res_path: String = CUTIN_DIR + "cutin_" + clean_t + ".png"

	if ResourceLoader.exists(res_path):
		var res: Resource = ResourceLoader.load(res_path)
		if res is Texture2D:
			var t_res: Texture2D = res as Texture2D
			print("[CUTIN] LOADED '%s' via ResourceLoader (size=%dx%d)" % [res_path, t_res.get_width(), t_res.get_height()])
			return t_res

	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.new()
		var err: Error = img.load(abs_path)
		if err == OK and not img.is_empty():
			print("[CUTIN] LOADED '%s' via Image fallback (%dx%d, alpha_mode=%d)" % [res_path, img.get_width(), img.get_height(), int(img.detect_alpha())])
			return ImageTexture.create_from_image(img)

	print("[CUTIN] MISSING '%s' — will fallback to procedural CutInBanner" % res_path)
	return null


func play_king_cutin(piece_type: String, team: int, sfx: RetroSFX, bgm_player: BGMPlayer, fallback_cb: Callable = Callable()) -> void:
	var tex: Texture2D = load_cutin_texture(piece_type)
	var accent: Color = COL_CYAN if team == ChessRules.TEAM_WHITE else COL_RED
	if tex == null:
		if fallback_cb.is_valid():
			fallback_cb.call(piece_type.to_upper() + " FINISH!", "CHECKMATE!", accent, 0.58, true)
		if sfx != null:
			sfx.play("cutin", 0.04)
		await get_tree().create_timer(0.32, true, false, true).timeout
		return

	force_reset(bgm_player)
	_seq_id += 1
	var my_seq: int = _seq_id
	is_playing = true
	visible = true

	var strip_w: float = _strip_root.size.x
	var strip_h: float = _strip_root.size.y
	var center_pos: Vector2 = Vector2(640.0 - strip_w * 0.5, 360.0 - strip_h * 0.5)
	_base_strip_pos = center_pos

	_tex_rect.texture = tex
	_tex_rect.material = null
	_tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_tex_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_tex_rect.self_modulate = Color(1.0, 1.0, 1.0, 1.0)

	_particles.color = accent
	var team_lbl: String = "WHITE" if team == ChessRules.TEAM_WHITE else "BLACK"
	_lbl_tag.text = "%s %s  //  CHECKMATE!" % [team_lbl, piece_type.to_upper()]
	_lbl_tag.add_theme_color_override("font_color", COL_WHITE)
	_lbl_tag.add_theme_color_override("font_outline_color", accent.darkened(0.65))

	_dim_rect.color = Color(0.02, 0.04, 0.09, 0.0)
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_strip_root.position = Vector2(-strip_w - 220.0, center_pos.y)
	_strip_root.scale = Vector2.ONE
	_strip_root.modulate = Color(1.0, 1.0, 1.0, 1.0)

	# --- 1. Soft background dim behind transparent art (0.0s -> 0.08s real) ---
	var tw1: Tween = create_tween()
	tw1.set_ignore_time_scale(true)
	_active_tweens.append(tw1)
	tw1.tween_property(_dim_rect, "color:a", 0.50, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.08, true, false, true).timeout
	if my_seq != _seq_id:
		return

	# --- 2. Whip transparent Cut-In from LEFT -> CENTER (0.08s -> 0.22s real) ---
	var tw2: Tween = create_tween()
	tw2.set_ignore_time_scale(true)
	_active_tweens.append(tw2)
	tw2.tween_property(_strip_root, "position:x", center_pos.x, 0.14).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.14, true, false, true).timeout
	if my_seq != _seq_id:
		return

	# Lock-in Impact Flash (0.045s) + Audio Ducking (-8dB, pitch 0.78) + Cut-In SFX!
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.85)
	if bgm_player != null:
		bgm_player.set_ducking(-8.0, 0.78, 0.08)
	if sfx != null:
		sfx.play("cutin", 0.04)
	await get_tree().create_timer(0.045, true, false, true).timeout
	if my_seq != _seq_id:
		return
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)

	# --- 3. Slow-Motion dramatic hold (~0.75s real) ---
	Engine.time_scale = 0.15
	_shake_active = true
	_particles.emitting = true
	var tw3: Tween = create_tween()
	tw3.set_ignore_time_scale(true)
	_active_tweens.append(tw3)
	tw3.tween_property(_strip_root, "scale", Vector2(1.05, 1.05), 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.75, true, false, true).timeout
	if my_seq != _seq_id:
		Engine.time_scale = 1.0
		return

	# --- 4. Whip exit to RIGHT (0.18s real) & hand off to King Explosion! ---
	_shake_active = false
	_particles.emitting = false
	Engine.time_scale = 1.0
	var tw4: Tween = create_tween()
	tw4.set_ignore_time_scale(true)
	_active_tweens.append(tw4)
	tw4.tween_property(_strip_root, "position:x", 1560.0, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw4.parallel().tween_property(_dim_rect, "color:a", 0.0, 0.18)
	await get_tree().create_timer(0.18, true, false, true).timeout
	if my_seq != _seq_id:
		return

	if bgm_player != null:
		bgm_player.restore_ducking(0.28)
	visible = false
	is_playing = false


func force_reset(bgm_player: BGMPlayer = null) -> void:
	_seq_id += 1
	is_playing = false
	_shake_active = false
	for tw: Tween in _active_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_active_tweens.clear()
	Engine.time_scale = 1.0
	if _particles != null:
		_particles.emitting = false
	if _flash_rect != null:
		_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	if _dim_rect != null:
		_dim_rect.color = Color(0.02, 0.04, 0.09, 0.0)
	if bgm_player != null:
		bgm_player.reset_audio_state_immediate()
	visible = false
