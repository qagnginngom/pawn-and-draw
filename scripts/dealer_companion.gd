class_name DealerCompanion
extends Node2D

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

## Independent anime Demon-Goddess Dealer companion & Chess.com move evaluator.
## - Loads real PNG sprites from res://assets/dealer/{normal,brilliant,blunder,shocked}.png
##   (supports both ResourceLoader and direct Image.load_from_file fallback).
## - When only normal.png exists, NEVER draws procedural geometry over it: differentiates
##   moods via Squash & Stretch, head tilt, hop/shake, and colored flash glow!
## Strictly typed GDScript (zero := operator).

const SPRITE_DIR: String = "res://assets/dealer/"

var mood: String = "normal" # "normal", "brilliant", "blunder", "shocked"
var badge_text: String = "DEALER"
var badge_color: Color = Color("#00d8ff")
var comment_text: String = ""
var facing_left: bool = false
var is_expanded: bool = false

var _sprites: Dictionary = {}
var _sway_time: float = 0.0
var _react_squash: Vector2 = Vector2.ONE
var _react_offset: Vector2 = Vector2.ZERO
var _react_tilt: float = 0.0
var _flash_color: Color = Color.WHITE
var _flash_amount: float = 0.0
var _bubble_scale: float = 1.0
var _react_tween: Tween = null
var _flash_tween: Tween = null
var _bubble_tween: Tween = null
var _comment_timer: float = 0.0


func _ready() -> void:
	_load_sprites()
	set_default_greeting()


func _load_sprites() -> void:
	_sprites.clear()
	for key: String in ["normal", "brilliant", "blunder", "shocked"]:
		var res_path: String = SPRITE_DIR + key + ".png"
		var loaded: Texture2D = _load_png_texture(res_path)
		if loaded != null:
			_sprites[key] = loaded


func _load_png_texture(res_path: String) -> Texture2D:
	# 1. Try Godot's imported resource loader first
	if ResourceLoader.exists(res_path):
		var res: Resource = ResourceLoader.load(res_path)
		if res is Texture2D:
			return res as Texture2D

	# 2. Fallback: load raw PNG directly from disk (works even before Editor re-import!)
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.new()
		var err: Error = img.load(abs_path)
		if err == OK and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func set_default_greeting() -> void:
	mood = "normal"
	badge_text = "DEALER"
	badge_color = Color("#00d8ff")
	comment_text = "Show me a dazzling move~" if GameSettings.is_en() else "Cho tôi xem nước đi đỉnh nào~"
	queue_redraw()


func set_facing_left(val: bool) -> void:
	facing_left = val
	queue_redraw()


func set_expanded(val: bool) -> void:
	is_expanded = val
	queue_redraw()


func show_evaluation(eval_result: Dictionary) -> void:
	var grade: String = str(eval_result["grade"])
	badge_text = str(eval_result["badge"])
	badge_color = eval_result["color"] as Color
	comment_text = str(eval_result["comment"])
	_comment_timer = 7.5

	match grade:
		"brilliant":
			mood = "brilliant"
			_play_joy_bounce()
			_play_mood_flash(Color("#00e5ff"), 0.72)
		"best":
			mood = "brilliant"
			_play_joy_bounce()
			_play_mood_flash(Color("#3dff96"), 0.48)
		"blunder":
			mood = "blunder"
			_play_tease_tilt()
			_play_mood_flash(Color("#ff1744"), 0.75)
		"inaccuracy":
			mood = "blunder"
			_play_tease_tilt()
			_play_mood_flash(Color("#ffc107"), 0.50)
		_:
			mood = "normal"
			_play_subtle_nod()
			_play_mood_flash(Color("#8bc34a"), 0.28)
	_pop_bubble()
	queue_redraw()


func react_shocked(custom_badge: String, custom_comment: String, col: Color) -> void:
	mood = "shocked"
	badge_text = custom_badge
	badge_color = col
	comment_text = custom_comment
	_comment_timer = 4.5
	_play_shock_shake()
	_play_mood_flash(Color("#ffe600"), 0.85)
	_pop_bubble()
	queue_redraw()


func react_event(event_key: String, accent_col: Color = Color("#00d8ff")) -> void:
	var en: bool = GameSettings.is_en()
	var pool: Array = []
	match event_key:
		"overdrive":
			mood = "brilliant"
			badge_text = "OVERDRIVE!"
			badge_color = Color("#ffd447")
			if en:
				pool.assign(["Whoa, double time!", "Combo energy spiking~!", "Go wild this turn!"])
			else:
				pool.assign(["Ái chà, tăng tốc rồi!", "Năng lượng bùng nổ~!", "Quẩy combo lượt này đi!"])
			_play_joy_bounce()
			_play_mood_flash(Color("#ffd447"), 0.72)
		"landmine_hit":
			mood = "shocked"
			badge_text = "BOOM!!"
			badge_color = Color("#ff2a5f")
			if en:
				pool.assign(["KABOOM! What a trap!", "Yikes! Pieces everywhere!", "Didn't see that mine~"])
			else:
				pool.assign(["BÙM!! Bẫy gắt quá!", "Úi trời! Bay màu luôn!", "Mìn nổ bất ngờ thật~"])
			_play_shock_shake()
			_play_mood_flash(Color("#ff2a5f"), 0.85)
		"bear_trap_hit":
			mood = "shocked"
			badge_text = "SNAP!!"
			badge_color = Color("#ff9838")
			if en:
				pool.assign(["Snapped! Frozen solid!", "Oops, stepped right in~", "Gotcha! Hold still!"])
			else:
				pool.assign(["Kẹp chặt! Đứng hình!", "Ái da, dẫm trúng rồi~", "Bắt được rồi nhé!"])
			_play_shock_shake()
			_play_mood_flash(Color("#ff9838"), 0.78)
		"bribe":
			mood = "blunder"
			badge_text = "BRIBE!!"
			badge_color = Color("#c86bff")
			if en:
				pool.assign(["Ooh, dirty money~", "Bribed! Locked tight!", "Cash beats chess today!"])
			else:
				pool.assign(["Ồ, dùng tiền mua chuộc~", "Khóa cứng 2 lượt luôn!", "Chiến thuật hơi bị khét!"])
			_play_tease_tilt()
			_play_mood_flash(Color("#c86bff"), 0.70)
		"timeout_win":
			mood = "brilliant"
			badge_text = "TIME WIN!" if en else "THẮNG GIỜ!"
			badge_color = Color("#00d8ff")
			if en:
				pool.assign(["Out-paced 'em! Nice!", "Tick-tock, you win!", "Pressure paid off~"])
			else:
				pool.assign(["Ép giờ quá đỉnh!", "Tích tắc... bạn thắng!", "Đối thủ hết giờ rồi~"])
			_play_joy_bounce()
			_play_mood_flash(Color("#00d8ff"), 0.78)
		"timeout_loss":
			mood = "blunder"
			badge_text = "TIME OUT!" if en else "HẾT GIỜ!"
			badge_color = Color("#ff2a5f")
			if en:
				pool.assign(["Too slow! Clock won!", "Oh no, out of time!", "Faster next match~"])
			else:
				pool.assign(["Chậm tay mất rồi!", "Ôi không, hết giờ rồi!", "Ván sau quyết đoán hơn nha~"])
			_play_tease_tilt()
			_play_mood_flash(Color("#ff2a5f"), 0.80)
		_:
			mood = "normal"
			badge_text = "DEALER"
			badge_color = accent_col
			pool.assign(["Interesting move~" if en else "Nước đi thú vị đấy~"])
			_play_subtle_nod()

	var pick_idx: int = randi() % maxi(1, pool.size())
	comment_text = str(pool[pick_idx])
	_comment_timer = 5.5
	_pop_bubble()
	queue_redraw()


func refresh_language_default() -> void:
	if _comment_timer <= 0.0:
		set_default_greeting()


func _process(delta: float) -> void:
	_sway_time += delta
	if _comment_timer > 0.0:
		_comment_timer -= delta
		if _comment_timer <= 0.0 and mood != "normal":
			mood = "normal"
	queue_redraw()


func _play_mood_flash(col: Color, strength: float) -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_color = col
	_flash_amount = strength
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "_flash_amount", 0.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _play_joy_bounce() -> void:
	if _react_tween != null and _react_tween.is_valid():
		_react_tween.kill()
	_react_tween = create_tween()
	_react_tween.tween_property(self, "_react_squash", Vector2(0.86, 1.18), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_react_tween.parallel().tween_property(self, "_react_offset:y", -18.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_react_tween.tween_property(self, "_react_squash", Vector2(1.13, 0.89), 0.09)
	_react_tween.parallel().tween_property(self, "_react_offset:y", 0.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_react_tween.tween_property(self, "_react_squash", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _play_tease_tilt() -> void:
	if _react_tween != null and _react_tween.is_valid():
		_react_tween.kill()
	_react_tween = create_tween()
	_react_tween.tween_property(self, "_react_tilt", 0.15, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_react_tween.parallel().tween_property(self, "_react_squash", Vector2(1.10, 0.91), 0.09)
	_react_tween.tween_property(self, "_react_tilt", -0.10, 0.13)
	_react_tween.tween_property(self, "_react_tilt", 0.0, 0.18).set_trans(Tween.TRANS_CUBIC)
	_react_tween.parallel().tween_property(self, "_react_squash", Vector2.ONE, 0.18)


func _play_subtle_nod() -> void:
	if _react_tween != null and _react_tween.is_valid():
		_react_tween.kill()
	_react_tween = create_tween()
	_react_tween.tween_property(self, "_react_offset:y", 5.0, 0.08)
	_react_tween.tween_property(self, "_react_offset:y", 0.0, 0.14).set_trans(Tween.TRANS_BACK)


func _play_shock_shake() -> void:
	if _react_tween != null and _react_tween.is_valid():
		_react_tween.kill()
	_react_tween = create_tween()
	_react_tween.tween_property(self, "_react_squash", Vector2(1.20, 0.84), 0.05)
	_react_tween.tween_property(self, "_react_offset:x", -9.0, 0.04)
	_react_tween.tween_property(self, "_react_offset:x", 9.0, 0.05)
	_react_tween.tween_property(self, "_react_offset:x", -6.0, 0.04)
	_react_tween.tween_property(self, "_react_offset:x", 0.0, 0.06)
	_react_tween.parallel().tween_property(self, "_react_squash", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK)


func _pop_bubble() -> void:
	if _bubble_tween != null and _bubble_tween.is_valid():
		_bubble_tween.kill()
	_bubble_scale = 0.72
	_bubble_tween = create_tween()
	_bubble_tween.tween_property(self, "_bubble_scale", 1.08, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bubble_tween.tween_property(self, "_bubble_scale", 1.0, 0.10)


func _draw() -> void:
	var breath: float = sin(_sway_time * 2.2) * 3.0
	var idle_tilt: float = sin(_sway_time * 1.45) * 0.035

	var tex_key: String = ""
	if _sprites.has(mood):
		tex_key = mood
	elif _sprites.has("normal"):
		tex_key = "normal"

	var max_h: float = 248.0 if is_expanded else 118.0
	var max_w: float = 216.0 if is_expanded else 98.0

	if tex_key != "":
		var tex: Texture2D = _sprites[tex_key] as Texture2D
		var raw_sz: Vector2 = tex.get_size()
		var scale_fit: float = minf(max_w / maxf(1.0, raw_sz.x), max_h / maxf(1.0, raw_sz.y))
		var draw_sz: Vector2 = raw_sz * scale_fit

		var base_anchor: Vector2 = Vector2(180.0, 260.0) if is_expanded else Vector2(262.0 if facing_left else 56.0, 108.0)
		var pivot_pt: Vector2 = base_anchor + _react_offset + Vector2(0.0, breath * 0.6)

		# Soft glowing aura behind portrait when reacting to a move!
		if _flash_amount > 0.02:
			draw_circle(pivot_pt + Vector2(0.0, -draw_sz.y * 0.48), draw_sz.y * 0.48, Color(_flash_color.r, _flash_color.g, _flash_color.b, _flash_amount * 0.38))

		# Render real PNG cleanly preserving exact aspect ratio (NO _draw() face on top!)
		var tint: Color = Color.WHITE.lerp(_flash_color, _flash_amount * 0.52)
		var flip_x: float = -1.0 if facing_left else 1.0
		draw_set_transform(pivot_pt, idle_tilt + _react_tilt, Vector2(_react_squash.x * flip_x, _react_squash.y))
		draw_texture_rect(tex, Rect2(-draw_sz.x * 0.5, -draw_sz.y, draw_sz.x, draw_sz.y), false, tint)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Draw crisp P3R speech bubble
		if is_expanded:
			_draw_speech_bubble(Vector2(28.0, 266.0), 300.0, 82.0)
		else:
			_draw_speech_bubble(Vector2(4.0 if facing_left else 108.0, 14.0), 204.0, 82.0)
		return

	# Clean minimal fallback only if NO PNG exists at all in res://assets/dealer/
	var fb_pos: Vector2 = Vector2(150.0, 160.0) if is_expanded else Vector2(262.0 if facing_left else 52.0, 56.0)
	draw_circle(fb_pos + _react_offset, 34.0, Color("#102542"))
	draw_arc(fb_pos + _react_offset, 34.0, 0.0, TAU, 24, badge_color, 2.4)
	if is_expanded:
		_draw_speech_bubble(Vector2(28.0, 266.0), 300.0, 82.0)
	else:
		_draw_speech_bubble(Vector2(4.0 if facing_left else 108.0, 14.0), 204.0, 82.0)


func _draw_speech_bubble(pos: Vector2, w: float, h: float) -> void:
	var center: Vector2 = pos + Vector2(w * 0.5, h * 0.5)
	draw_set_transform(center, -0.02, Vector2(_bubble_scale, _bubble_scale))
	var r: Rect2 = Rect2(-w * 0.5, -h * 0.5, w, h)
	var poly: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + 10.0, r.position.y),
		Vector2(r.end.x, r.position.y),
		Vector2(r.end.x - 10.0, r.end.y),
		Vector2(r.position.x, r.end.y),
	])
	var sh: PackedVector2Array = PackedVector2Array([
		poly[0] + Vector2(4.0, 4.0),
		poly[1] + Vector2(4.0, 4.0),
		poly[2] + Vector2(4.0, 4.0),
		poly[3] + Vector2(4.0, 4.0),
	])
	draw_colored_polygon(sh, badge_color)
	draw_colored_polygon(poly, Color("#061224"))
	var cl: PackedVector2Array = PackedVector2Array(poly)
	cl.append(poly[0])
	draw_polyline(cl, Color("#ffffff"), 2.0, false)

	var font: Font = GameFontsScript.get_display_font()
	var body_font: Font = GameFontsScript.get_body_font()
	var bp: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + 12.0, r.position.y + 6.0),
		Vector2(r.position.x + 150.0, r.position.y + 6.0),
		Vector2(r.position.x + 144.0, r.position.y + 25.0),
		Vector2(r.position.x + 6.0, r.position.y + 25.0),
	])
	draw_colored_polygon(bp, badge_color)
	draw_string(font, Vector2(r.position.x + 14.0, r.position.y + 20.0), badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#061021"))

	var max_chars: int = 34 if w > 250.0 else 23
	var words: PackedStringArray = comment_text.split(" ")
	var line1: String = ""
	var line2: String = ""
	for word: String in words:
		if line1.length() + word.length() <= max_chars:
			line1 = word if line1 == "" else (line1 + " " + word)
		else:
			line2 = word if line2 == "" else (line2 + " " + word)
	draw_string(body_font, Vector2(r.position.x + 12.0, r.position.y + 46.0), line1, HORIZONTAL_ALIGNMENT_LEFT, w - 24.0, 11, Color("#eaf6ff"))
	if line2 != "":
		draw_string(body_font, Vector2(r.position.x + 12.0, r.position.y + 64.0), line2, HORIZONTAL_ALIGNMENT_LEFT, w - 24.0, 11, Color("#eaf6ff"))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
