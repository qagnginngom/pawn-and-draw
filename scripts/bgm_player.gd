class_name BGMPlayer
extends Node

## Background music manager that scans res://audio/bgm/ for .ogg / .mp3 tracks.
## Loops automatically and fails silently if no audio files exist yet.

const BGM_DIR: String = "res://audio/bgm/"

var _player: AudioStreamPlayer = null
var has_track: bool = false
var track_name: String = ""
var is_enabled: bool = true
var volume_linear: float = 0.55
var _pitch_tween: Tween = null


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.bus = "Master"
	add_child(_player)
	_apply_volume()
	_load_and_play_first_track()


func _load_and_play_first_track() -> void:
	var found_path: String = _find_bgm_file()
	if found_path == "":
		has_track = false
		return

	if not ResourceLoader.exists(found_path):
		has_track = false
		return

	var res: Resource = ResourceLoader.load(found_path)
	if res is AudioStream:
		var stream: AudioStream = res as AudioStream
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		elif stream is AudioStreamMP3:
			(stream as AudioStreamMP3).loop = true
		_player.stream = stream
		track_name = found_path.get_file()
		has_track = true
		if is_enabled:
			_player.play()
	else:
		has_track = false


func _find_bgm_file() -> String:
	var dir: DirAccess = DirAccess.open(BGM_DIR)
	if dir == null:
		return ""

	var candidates: Array[String] = []
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir():
			var clean_name: String = fname
			if clean_name.ends_with(".import"):
				clean_name = clean_name.trim_suffix(".import")
			var lower: String = clean_name.to_lower()
			if lower.ends_with(".ogg") or lower.ends_with(".mp3"):
				var full: String = BGM_DIR + clean_name
				if not (full in candidates):
					candidates.append(full)
		fname = dir.get_next()
	dir.list_dir_end()

	# Prefer explicit bgm.ogg or bgm.mp3
	for preferred: String in [BGM_DIR + "bgm.ogg", BGM_DIR + "bgm.mp3"]:
		for cand: String in candidates:
			if cand.to_lower() == preferred:
				return cand

	if not candidates.is_empty():
		candidates.sort()
		return candidates[0]
	return ""


func set_enabled(enabled: bool) -> void:
	is_enabled = enabled
	if not has_track:
		return
	if is_enabled:
		if not _player.playing:
			_player.play()
	else:
		_player.stop()


func toggle() -> bool:
	set_enabled(not is_enabled)
	return is_enabled


func set_volume_linear(val: float) -> void:
	volume_linear = clampf(val, 0.0, 1.0)
	_apply_volume()


func _apply_volume() -> void:
	if _player == null:
		return
	if volume_linear <= 0.01:
		_player.volume_db = -80.0
	else:
		_player.volume_db = linear_to_db(volume_linear) - 4.0


func set_pitch_target(target_pitch: float, duration: float = 0.14) -> void:
	if _player == null:
		return
	if _pitch_tween != null and _pitch_tween.is_valid():
		_pitch_tween.kill()
	_pitch_tween = create_tween()
	_pitch_tween.set_ignore_time_scale(true)
	_pitch_tween.tween_property(_player, "pitch_scale", clampf(target_pitch, 0.4, 2.0), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func set_ducking(duck_db: float, target_pitch: float, duration: float = 0.10) -> void:
	if _player == null:
		return
	if _pitch_tween != null and _pitch_tween.is_valid():
		_pitch_tween.kill()
	var base_db: float = -80.0 if volume_linear <= 0.01 else (linear_to_db(volume_linear) - 4.0)
	var target_db: float = maxf(-80.0, base_db + duck_db)
	_pitch_tween = create_tween()
	_pitch_tween.set_ignore_time_scale(true)
	_pitch_tween.tween_property(_player, "volume_db", target_db, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_pitch_tween.parallel().tween_property(_player, "pitch_scale", clampf(target_pitch, 0.4, 2.0), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func restore_ducking(duration: float = 0.24) -> void:
	if _player == null:
		return
	if _pitch_tween != null and _pitch_tween.is_valid():
		_pitch_tween.kill()
	var base_db: float = -80.0 if volume_linear <= 0.01 else (linear_to_db(volume_linear) - 4.0)
	_pitch_tween = create_tween()
	_pitch_tween.set_ignore_time_scale(true)
	_pitch_tween.tween_property(_player, "volume_db", base_db, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_pitch_tween.parallel().tween_property(_player, "pitch_scale", 1.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func reset_pitch_immediate() -> void:
	reset_audio_state_immediate()


func reset_audio_state_immediate() -> void:
	if _pitch_tween != null and _pitch_tween.is_valid():
		_pitch_tween.kill()
	if _player != null:
		_player.pitch_scale = 1.0
		_apply_volume()
