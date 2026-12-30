class_name RetroSFX
extends Node

## Hybrid SFX Manager: prioritizes real audio files (.ogg / .wav / .mp3) from res://audio/sfx/
## and falls back cleanly to lightweight procedural AudioStreamWAV synths when absent.
## Full GL Compatibility / Web HTML5 support + Output diagnostic logs.
## Strictly typed GDScript (zero := operator).

const SAMPLE_RATE: int = 22050
const OPTIONAL_SFX_DIR: String = "res://audio/sfx/"

var _streams: Dictionary = {}
var _optional_streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var muted: bool = false
var volume_linear: float = 0.85


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	volume_linear = GameSettings.sfx_volume

	var master_idx: int = AudioServer.get_bus_index("Master")
	print("[SFX] Init RetroSFX | players=8 | bus=Master (idx=%d, mute=%s, bus_db=%.2f) | mix_rate=%.0f | device='%s'" % [
		master_idx,
		str(AudioServer.is_bus_mute(master_idx)) if master_idx >= 0 else "N/A",
		AudioServer.get_bus_volume_db(master_idx) if master_idx >= 0 else 0.0,
		AudioServer.get_mix_rate(),
		AudioServer.output_device,
	])

	for i: int in range(8):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = "Master"
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.volume_db = 0.0
		add_child(p)
		_players.append(p)

	# Built-in procedural retro synth fallbacks
	_streams["hover"] = _make_tone(640.0, 920.0, 0.038, 0.16, 0.0)
	_streams["select"] = _make_tone(420.0, 680.0, 0.065, 0.24, 0.0)
	_streams["move"] = _make_tone(210.0, 120.0, 0.085, 0.28, 0.18)
	_streams["capture"] = _make_noise_burst(0.18, 0.48, 240.0, 65.0)
	_streams["swap"] = _make_arpeggio([392.0, 587.33, 783.99], 0.055, 0.26)
	_streams["trap_place"] = _make_tone(280.0, 190.0, 0.09, 0.26, 0.15)
	_streams["trap_snap"] = _make_noise_burst(0.22, 0.54, 340.0, 80.0)
	_streams["mine_boom"] = _make_noise_burst(0.32, 0.66, 150.0, 38.0)
	_streams["wall"] = _make_noise_burst(0.16, 0.40, 180.0, 75.0)
	_streams["bribe"] = _make_arpeggio([523.25, 622.25, 783.99], 0.065, 0.26)
	_streams["promote"] = _make_arpeggio([440.0, 554.37, 659.25, 880.0], 0.075, 0.28)
	_streams["overdrive"] = _make_arpeggio([329.63, 493.88, 659.25, 987.77], 0.06, 0.28)
	_streams["check"] = _make_tone(780.0, 420.0, 0.20, 0.38, 0.12)
	_streams["win"] = _make_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.11, 0.32)
	_streams["finisher"] = _make_noise_burst(0.45, 0.68, 190.0, 32.0)
	_streams["checkmate"] = _make_noise_burst(0.45, 0.68, 190.0, 32.0)
	_streams["shoot"] = _make_noise_burst(0.24, 0.62, 220.0, 44.0)
	_streams["shell"] = _make_tone(2400.0, 1850.0, 0.045, 0.20, 0.08)
	_streams["slash"] = _make_tone(1600.0, 260.0, 0.16, 0.48, 0.55)
	_streams["execute"] = _make_noise_burst(0.32, 0.68, 140.0, 28.0)
	_streams["slam"] = _make_noise_burst(0.32, 0.68, 140.0, 28.0)
	_streams["crack"] = _make_noise_burst(0.14, 0.46, 520.0, 140.0)
	_streams["shatter"] = _make_noise_burst(0.26, 0.52, 920.0, 180.0)
	_streams["snipe"] = _make_tone(2100.0, 140.0, 0.28, 0.58, 0.38)
	_streams["charge"] = _make_tone(260.0, 1480.0, 0.24, 0.30, 0.08)
	_streams["draw"] = _make_tone(330.0, 560.0, 0.055, 0.18, 0.08)
	_streams["card_flip"] = _make_tone(620.0, 980.0, 0.045, 0.22, 0.06)
	_streams["card_snap"] = _make_noise_burst(0.05, 0.28, 420.0, 180.0)
	_streams["error"] = _make_tone(165.0, 115.0, 0.11, 0.26, 0.12)

	_load_optional_sfx_files()
	set_volume_linear(volume_linear)


func _load_optional_sfx_files() -> void:
	_optional_streams.clear()
	var known_names: Array[String] = []
	known_names.assign([
		"pop", "chip", "bell", "clink", "switch", "boing",
		"card_draw", "card_flip", "card_snap",
		"piece_move", "piece_select", "piece_capture_move",
		"cutin", "shoot", "shell", "slash", "slam", "crack",
		"snipe", "charge", "shatter", "checkmate",
		"execute", "finisher", "win", "check", "promote",
		"overdrive", "swap", "bribe", "wall", "trap_place",
		"trap_snap", "mine_boom", "move", "capture", "hover",
		"select", "draw", "error",
	])
	var exts: Array[String] = []
	exts.assign([".ogg", ".wav", ".mp3"])

	# 1. Dynamic DirAccess scan catches ANY .ogg/.wav/.mp3 placed in res://audio/sfx/
	var dir: DirAccess = DirAccess.open(OPTIONAL_SFX_DIR)
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if not dir.current_is_dir():
				var clean: String = fname
				if clean.ends_with(".import"):
					clean = clean.trim_suffix(".import")
				elif clean.ends_with(".remap"):
					clean = clean.trim_suffix(".remap")
				var low: String = clean.to_lower()
				if low.ends_with(".ogg") or low.ends_with(".wav") or low.ends_with(".mp3"):
					var base: String = clean.get_basename().to_lower()
					var full: String = OPTIONAL_SFX_DIR + clean
					if not _optional_streams.has(base):
						_try_load_sfx_file(base, full)
			fname = dir.get_next()
		dir.list_dir_end()
	else:
		print("[SFX] DirAccess could not open '%s' (falling back to known list)" % OPTIONAL_SFX_DIR)

	# 2. Explicit ResourceLoader check ensures exported Web/Desktop builds find known assets
	for nm: String in known_names:
		if _optional_streams.has(nm):
			continue
		for ext: String in exts:
			var full_path: String = OPTIONAL_SFX_DIR + nm + ext
			if ResourceLoader.exists(full_path):
				_try_load_sfx_file(nm, full_path)
				break

	if not _optional_streams.has("piece_move"):
		print("[SFX] NOT FOUND 'piece_move' in %s (accepted: .ogg/.wav/.mp3) — using synth fallback 'move'" % OPTIONAL_SFX_DIR)
	if not _optional_streams.has("piece_select"):
		print("[SFX] NOT FOUND 'piece_select' in %s — using synth fallback 'select'" % OPTIONAL_SFX_DIR)
	print("[SFX] Finished loading optional SFX. Loaded keys: %s" % str(_optional_streams.keys()))


func _try_load_sfx_file(key: String, full_path: String) -> void:
	if not ResourceLoader.exists(full_path):
		print("[SFX] MISSING '%s' at %s" % [key, full_path])
		return
	var res: Resource = ResourceLoader.load(full_path)
	if res is AudioStream:
		var st: AudioStream = res as AudioStream
		_optional_streams[key] = st
		print("[SFX] LOADED '%s' <- %s (type=%s, len=%.2fs)" % [key, full_path, st.get_class(), st.get_length()])
	else:
		print("[SFX] FAILED '%s' <- %s (not an AudioStream)" % [key, full_path])


func _resolve_alias(sfx_name: String) -> String:
	if _optional_streams.has(sfx_name):
		return sfx_name
	match sfx_name:
		"move":
			if _optional_streams.has("piece_move"): return "piece_move"
		"execute":
			if _optional_streams.has("slam"): return "slam"
		"finisher":
			if _optional_streams.has("checkmate"): return "checkmate"
		"slam":
			if _optional_streams.has("execute"): return "execute"
		"checkmate":
			if _optional_streams.has("finisher"): return "finisher"
	return sfx_name


func _play_stream_internal(requested_name: String, exact_pitch: float, fallback_name: String) -> void:
	if muted:
		print("[SFX] SKIP '%s' (muted=true)" % requested_name)
		return
	if _players.is_empty():
		print("[SFX] ERROR '%s' (no AudioStreamPlayers)" % requested_name)
		return

	var resolved: String = _resolve_alias(requested_name)
	var chosen_stream: AudioStream = null
	var source_tag: String = "MISSING"

	if _optional_streams.has(resolved):
		chosen_stream = _optional_streams[resolved] as AudioStream
		source_tag = "FILE(" + resolved + ")"
	elif _streams.has(requested_name):
		chosen_stream = _streams[requested_name] as AudioStream
		source_tag = "SYNTH(" + requested_name + ")"
	elif fallback_name != "" and _optional_streams.has(fallback_name):
		chosen_stream = _optional_streams[fallback_name] as AudioStream
		source_tag = "FILE_FB(" + fallback_name + ")"
	elif fallback_name != "" and _streams.has(fallback_name):
		chosen_stream = _streams[fallback_name] as AudioStream
		source_tag = "SYNTH_FB(" + fallback_name + ")"

	if chosen_stream == null:
		print("[SFX] PLAY '%s' -> NONE (no file and no synth fallback)" % requested_name)
		return

	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = chosen_stream
	p.pitch_scale = exact_pitch
	p.play()
	print("[SFX] PLAY '%s' -> %s | pitch=%.2f | vol_db=%.2f | bus=%s" % [requested_name, source_tag, exact_pitch, p.volume_db, p.bus])


func play_optional(sfx_name: String, fallback_name: String = "") -> void:
	_play_stream_internal(sfx_name, randf_range(0.90, 1.12), fallback_name)


func play_with_pitch(sfx_name: String, exact_pitch: float, fallback_name: String = "") -> void:
	_play_stream_internal(sfx_name, exact_pitch, fallback_name)


func play_piece_move(is_capture_fallback: bool = false) -> void:
	var jitter_pitch: float = randf_range(0.93, 1.07)
	if is_capture_fallback:
		_play_stream_internal("piece_capture_move", jitter_pitch, "piece_move")
	else:
		_play_stream_internal("piece_move", jitter_pitch, "move")


func set_volume_linear(val: float) -> void:
	volume_linear = clampf(val, 0.0, 1.0)
	var db: float = -80.0 if volume_linear <= 0.01 else linear_to_db(volume_linear)
	for p: AudioStreamPlayer in _players:
		p.volume_db = db
	print("[SFX] Volume set: linear=%.2f -> %.2f dB" % [volume_linear, db])


func play(sfx_name: String, pitch_jitter: float = 0.04) -> void:
	_play_stream_internal(sfx_name, randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter), "")


func _make_tone(freq_start: float, freq_end: float, duration: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var count: int = maxi(1, int(SAMPLE_RATE * duration))
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var env: float = (1.0 - t) * (1.0 - t)
		var freq: float = lerpf(freq_start, freq_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var wave: float = sin(phase)
		if noise_mix > 0.0:
			wave = lerpf(wave, randf_range(-1.0, 1.0), noise_mix)
		var s: int = clampi(int(wave * env * amp * 32767.0), -32767, 32767)
		data.encode_s16(i * 2, s)
	return _wrap_wav(data)


func _make_noise_burst(duration: float, amp: float, bass_start: float, bass_end: float) -> AudioStreamWAV:
	var count: int = maxi(1, int(SAMPLE_RATE * duration))
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	var phase: float = 0.0
	var last_n: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var env: float = pow(1.0 - t, 1.7)
		var freq: float = lerpf(bass_start, bass_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var raw_n: float = randf_range(-1.0, 1.0)
		last_n = lerpf(last_n, raw_n, 0.45)
		var wave: float = (sin(phase) * 0.55) + (last_n * 0.65)
		var s: int = clampi(int(clampf(wave, -1.0, 1.0) * env * amp * 32767.0), -32767, 32767)
		data.encode_s16(i * 2, s)
	return _wrap_wav(data)


func _make_arpeggio(freqs: Array[float], note_dur: float, amp: float) -> AudioStreamWAV:
	var per_note: int = maxi(1, int(SAMPLE_RATE * note_dur))
	var count: int = per_note * freqs.size()
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	var phase: float = 0.0
	for n: int in range(freqs.size()):
		var freq: float = freqs[n]
		for i: int in range(per_note):
			var idx: int = n * per_note + i
			var t: float = float(i) / float(per_note)
			var env: float = sin(t * PI) * (1.0 - t * 0.35)
			phase += TAU * freq / float(SAMPLE_RATE)
			var wave: float = sin(phase) * 0.75 + sin(phase * 2.0) * 0.25
			var s: int = clampi(int(wave * env * amp * 32767.0), -32767, 32767)
			data.encode_s16(idx * 2, s)
	return _wrap_wav(data)


func _wrap_wav(data: PackedByteArray) -> AudioStreamWAV:
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream
