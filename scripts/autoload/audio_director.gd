extends Node
## Звуковой режиссёр.
##
## Все звуки — оригинальные, синтезируются процедурно при первом обращении
## (никаких заимствованных семплов). Если в res://assets/audio/ появятся
## авторские файлы, stream_for() подхватит их автоматически (см. _external).

const MIX_RATE := 22050
const AUDIO_DIR := "res://assets/audio/"

var _streams: Dictionary = {}
var _external: Dictionary = {}
var _music_player: AudioStreamPlayer
var _amb_player: AudioStreamPlayer
var _amb_layer: AudioStreamPlayer
var _ui_player: AudioStreamPlayer
var _pool: Array = []
var _rng := RandomNumberGenerator.new()
var _bus_music := 0
var _bus_sfx := 0
var _current_music := ""
var _current_amb := ""
var _current_layer := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 20261229
	_setup_buses()
	_music_player = _make_player(_bus_music)
	_amb_player = _make_player(_bus_sfx)
	_amb_layer = _make_player(_bus_sfx)
	_ui_player = _make_player(_bus_sfx)
	for i in 6:
		_pool.append(_make_player(_bus_sfx))
	_scan_external()
	apply_volumes(
		float(GameState.get_setting("master_volume", 0.9)),
		float(GameState.get_setting("music_volume", 0.65)),
		float(GameState.get_setting("sfx_volume", 0.9))
	)


func _setup_buses() -> void:
	_bus_music = _ensure_bus("Music")
	_bus_sfx = _ensure_bus("SFX")


func _ensure_bus(bus_name: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx != -1:
		return idx
	AudioServer.add_bus()
	idx = AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")
	return idx


func _make_player(bus: int) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = AudioServer.get_bus_name(bus)
	add_child(p)
	return p


func _scan_external() -> void:
	if not DirAccess.dir_exists_absolute(AUDIO_DIR):
		return
	var dir := DirAccess.open(AUDIO_DIR)
	if dir == null:
		return
	for file in dir.get_files():
		var lower := file.to_lower()
		var base := file.get_basename()
		if lower.ends_with(".import"):
			base = lower.trim_suffix(".import").get_basename()
		elif lower.ends_with(".wav") or lower.ends_with(".ogg") or lower.ends_with(".mp3"):
			base = file.get_basename()
		else:
			continue
		var path := AUDIO_DIR + base + ".ogg"
		if not ResourceLoader.exists(path):
			path = AUDIO_DIR + base + ".wav"
		if not ResourceLoader.exists(path):
			path = AUDIO_DIR + base + ".mp3"
		if ResourceLoader.exists(path):
			_external[base] = path


# ---------------------------------------------------------------- громкость

func apply_volumes(master: float, music: float, sfx: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(master, 0.0001, 1.0)))
	AudioServer.set_bus_volume_db(_bus_music, linear_to_db(clampf(music * master, 0.0001, 1.0)))
	AudioServer.set_bus_volume_db(_bus_sfx, linear_to_db(clampf(sfx * master, 0.0001, 1.0)))


func duck_music(amount_db: float, time: float = 0.4) -> void:
	var target := linear_to_db(clampf(float(GameState.get_setting("music_volume", 0.65)), 0.0001, 1.0)) + amount_db
	var tween := create_tween()
	tween.tween_method(_set_music_bus_db, AudioServer.get_bus_volume_db(_bus_music), target, time)


func _set_music_bus_db(value: float) -> void:
	AudioServer.set_bus_volume_db(_bus_music, value)


# ---------------------------------------------------------------- воспроизведение

func play_ui(kind: String = "click", volume_db: float = -6.0) -> void:
	var stream := stream_for(kind)
	if stream == null:
		return
	_ui_player.stream = stream
	_ui_player.volume_db = volume_db
	_ui_player.pitch_scale = 1.0
	_ui_player.play()


func play_sfx(name: String, volume_db: float = -4.0, pitch: float = 1.0) -> void:
	var stream := stream_for(name)
	if stream == null:
		return
	for p in _pool:
		if not (p as AudioStreamPlayer).playing:
			var player := p as AudioStreamPlayer
			player.stream = stream
			player.volume_db = volume_db
			player.pitch_scale = pitch
			player.play()
			return
	# Все заняты — играем на первом (перебиваем, это короткие сигналы).
	var fallback := _pool[0] as AudioStreamPlayer
	fallback.stream = stream
	fallback.volume_db = volume_db
	fallback.pitch_scale = pitch
	fallback.play()


func play_at(name: String, parent: Node3D, volume_db: float = 0.0, pitch: float = 1.0, unit_size: float = 8.0) -> AudioStreamPlayer3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		play_sfx(name, volume_db - 6.0, pitch)
		return null
	var stream := stream_for(name)
	if stream == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = "SFX"
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.unit_size = unit_size
	p.max_distance = 45.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	parent.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p


func ambience(name: String, fade: float = 2.0) -> void:
	if name == _current_amb:
		return
	_current_amb = name
	var stream := stream_for(name) if name != "" else null
	var tween := create_tween()
	if _amb_player.playing:
		tween.tween_property(_amb_player, "volume_db", -60.0, fade)
	tween.tween_callback(func() -> void:
		if stream == null:
			_amb_player.stop()
		else:
			_amb_player.stream = stream
			_amb_player.volume_db = -60.0
			_amb_player.play()
	)
	tween.tween_property(_amb_player, "volume_db", -8.0, fade)


func ambience_layer(name: String, volume_db: float = -16.0) -> void:
	if name == _current_layer:
		return
	_current_layer = name
	var stream := stream_for(name) if name != "" else null
	if stream == null:
		_amb_layer.stop()
		return
	_amb_layer.stream = stream
	_amb_layer.volume_db = volume_db
	_amb_layer.play()


func music(name: String, fade: float = 1.4, volume_db: float = -6.0) -> void:
	if name == _current_music:
		return
	_current_music = name
	var stream := stream_for(name) if name != "" else null
	var tween := create_tween()
	if _music_player.playing:
		tween.tween_property(_music_player, "volume_db", -60.0, fade)
	tween.tween_callback(func() -> void:
		if stream == null:
			_music_player.stop()
		else:
			_music_player.stream = stream
			_music_player.volume_db = -60.0
			_music_player.play()
	)
	tween.tween_property(_music_player, "volume_db", volume_db, fade)


func stop_all(fade: float = 1.0) -> void:
	_current_music = ""
	_current_amb = ""
	_current_layer = ""
	var tween := create_tween()
	tween.tween_property(_music_player, "volume_db", -60.0, fade)
	tween.parallel().tween_property(_amb_player, "volume_db", -60.0, fade)
	tween.parallel().tween_property(_amb_layer, "volume_db", -60.0, fade)
	tween.tween_callback(func() -> void:
		_music_player.stop()
		_amb_player.stop()
		_amb_layer.stop()
	)


# ---------------------------------------------------------------- банк

func has_stream(name: String) -> bool:
	return _external.has(name) or _bank_has(name)


func stream_for(name: String) -> AudioStream:
	if _external.has(name):
		var res := load(_external[name])
		if res is AudioStream:
			return res
	if _streams.has(name):
		return _streams[name]
	var stream := _generate(name)
	if stream == null:
		push_warning("Звук не найден: " + name)
		return null
	_streams[name] = stream
	return stream


const LOOPING := ["hum", "static", "music_menu", "music_tension", "heartbeat", "vent_crawl", "hall_drone", "applause_loop"]

func _bank_has(name: String) -> bool:
	return name in [
		"hum", "static", "static_burst", "step_heavy", "step_soft", "metal_scrape",
		"door_close", "door_open", "flash_on", "flash_off", "stinger_low", "stinger_high",
		"jump_owl", "jump_owl_damaged", "jump_strong", "jump_prompter", "jump_curtain",
		"jump_prima", "chime_hour", "click", "hover", "deny", "power_down", "applause",
		"music_menu", "music_tension", "whisper", "heartbeat", "bell", "vent_crawl",
		"owl_hoot", "screech_far", "hall_drone", "curtain_rustle", "monitor_click",
		"music_box", "applause_loop", "power_hum", "ghost_sting",
	]


func _generate(name: String) -> AudioStream:
	var samples := PackedFloat32Array()
	var loop := name in LOOPING
	match name:
		"hum":
			samples = _gen_hum(2.0)
		"static":
			samples = _gen_static(1.6, 0.16)
		"static_burst":
			samples = _gen_static(0.4, 0.32)
		"step_heavy":
			samples = _gen_step(0.42, 92.0, 0.55, 0.9)
		"step_soft":
			samples = _gen_step(0.26, 180.0, 0.4, 0.45)
		"metal_scrape":
			samples = _gen_scrape(0.95)
		"door_close":
			samples = _gen_door(0.75, true)
		"door_open":
			samples = _gen_door(0.9, false)
		"flash_on":
			samples = _gen_click(0.09, 1800.0, 0.5)
		"flash_off":
			samples = _gen_click(0.09, 1100.0, 0.4)
		"click", "monitor_click":
			samples = _gen_click(0.06, 2400.0, 0.32)
		"hover":
			samples = _gen_click(0.035, 3200.0, 0.14)
		"deny":
			samples = _gen_deny(0.26)
		"stinger_low":
			samples = _gen_stinger(1.5, 48.0, 1.0)
		"stinger_high":
			samples = _gen_stinger(1.2, 220.0, 0.7)
		"ghost_sting":
			samples = _gen_stinger(0.7, 640.0, 0.35)
		"jump_owl":
			samples = _gen_jumpscare(1.8, 300.0, 1200.0, 0.85)
		"jump_owl_damaged":
			samples = _gen_jumpscare(1.9, 210.0, 700.0, 0.95)
		"jump_strong":
			samples = _gen_growl(1.8, 62.0)
		"jump_prompter":
			samples = _gen_whisper_scare(1.7)
		"jump_curtain":
			samples = _gen_curtain_scare(1.8)
		"jump_prima":
			samples = _gen_musicbox_scare(1.9)
		"chime_hour", "bell":
			samples = _gen_bell(1.9 if name == "bell" else 1.2, 523.25 if name == "bell" else 659.25)
		"power_down":
			samples = _gen_power_down(2.0)
		"applause", "applause_loop":
			samples = _gen_applause(2.6, loop)
		"music_menu":
			samples = _gen_menu_music(8.0)
			loop = true
		"music_tension":
			samples = _gen_tension(6.0)
			loop = true
		"whisper":
			samples = _gen_whisper(1.6)
		"heartbeat":
			samples = _gen_heartbeat(1.15)
			loop = true
		"vent_crawl":
			samples = _gen_vent(1.4)
			loop = true
		"hall_drone":
			samples = _gen_drone(4.0, 43.0)
			loop = true
		"curtain_rustle":
			samples = _gen_rustle(0.9)
		"owl_hoot":
			samples = _gen_hoot(1.3)
		"screech_far":
			samples = _gen_screech(1.3)
		"music_box":
			samples = _gen_musicbox(3.2)
		"power_hum":
			samples = _gen_hum(2.0)
		_:
			return null
	if samples.is_empty():
		return null
	return _to_wav(samples, loop)


func _to_wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var frames := samples.size()
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var v := clampf(samples[i], -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = frames
	return wav


# ---------------------------------------------------------------- генераторы

func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * MIX_RATE))
	b.fill(0.0)
	return b


func _noise() -> float:
	return _rng.randf_range(-1.0, 1.0)


func _gen_hum(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		lp = lerpf(lp, _noise(), 0.02)
		var v := sin(TAU * 50.0 * t) * 0.22 + sin(TAU * 100.4 * t) * 0.08
		v += sin(TAU * 150.7 * t) * 0.03 + lp * 0.5
		b[i] = v * 0.35
	return b


func _gen_static(seconds: float, gain: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		lp = lerpf(lp, _noise(), 0.55)
		var crackle := 1.0
		if _rng.randf() < 0.002:
			crackle = 2.4
		b[i] = lp * gain * crackle
	return b


func _gen_step(seconds: float, thud_hz: float, gain: float, darkness: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var env := exp(-t / 0.09)
		var freq := thud_hz * (1.0 - 0.35 * minf(t / 0.2, 1.0))
		var v := sin(TAU * freq * t) * env
		lp = lerpf(lp, _noise(), 0.22)
		v += lp * env * darkness
		b[i] = v * gain
	return b


func _gen_scrape(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var wob := sin(TAU * 3.2 * t) * 0.5 + 0.5
		lp = lerpf(lp, _noise(), 0.32)
		var ring := sin(TAU * (420.0 + 90.0 * wob) * t) * 0.12
		var env := minf(t / 0.05, 1.0) * exp(-t / 0.55)
		b[i] = (lp * 0.5 + ring) * env * 0.8
	return b


func _gen_door(seconds: float, closing: bool) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var env := minf(t / 0.03, 1.0) * exp(-t / 0.28)
		lp = lerpf(lp, _noise(), 0.18)
		var motor := sin(TAU * (closing ? 68.0 : 52.0) * t) * 0.3
		var clank := sin(TAU * 880.0 * t) * 0.16 * exp(-t / 0.12)
		b[i] = (lp * 0.7 + motor + clank) * env * 0.85
	return b


func _gen_click(seconds: float, freq: float, gain: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var env := exp(-t / 0.012)
		b[i] = (sin(TAU * freq * t) * 0.4 + _noise() * 0.3) * env * gain
	return b


func _gen_deny(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var gate := 1.0 if fmod(t, 0.1) < 0.05 else 0.0
		var env := exp(-t / 0.2)
		b[i] = (sin(TAU * 140.0 * t) * 0.5 + sin(TAU * 98.0 * t) * 0.3) * gate * env * 0.7
	return b


func _gen_stinger(seconds: float, base_hz: float, gain: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var env := minf(t / 0.12, 1.0) * exp(-t / (seconds * 0.65))
		var v := 0.0
		for k in [1.0, 1.5, 2.02, 2.97]:
			v += sin(TAU * base_hz * k * t + sin(t * 5.0) * 0.4) / k
		v += _noise() * 0.18 * exp(-t / 0.06)
		b[i] = v * env * gain * 0.3
	return b


func _gen_jumpscare(seconds: float, hz_a: float, hz_b: float, gain: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var freq := lerpf(hz_a, hz_b, minf(t / seconds, 1.0))
		lp = lerpf(lp, _noise(), 0.5)
		var screech := sin(TAU * freq * t + sin(TAU * 11.0 * t) * 2.2)
		var square := sign(sin(TAU * freq * 0.5 * t))
		var env := minf(t / 0.02, 1.0) * exp(-maxf(t - 0.5, 0.0) / 0.5)
		b[i] = clampf((screech * 0.5 + square * 0.18 + lp * 0.55) * env * gain, -1.0, 1.0)
	return b


func _gen_growl(seconds: float, hz: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var trem := 0.6 + 0.4 * sin(TAU * 8.5 * t)
		lp = lerpf(lp, _noise(), 0.12)
		var v := sin(TAU * hz * t) * 0.5 + sin(TAU * hz * 2.02 * t) * 0.22 + lp * 0.6
		var env := minf(t / 0.08, 1.0) * exp(-maxf(t - 0.6, 0.0) / 0.45)
		b[i] = clampf(v * trem * env * 0.9, -1.0, 1.0)
	return b


func _gen_whisper_scare(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		lp = lerpf(lp, _noise(), 0.35)
		var mod := sin(TAU * 6.0 * t + sin(TAU * 1.3 * t) * 3.0)
		var sib := sin(TAU * (1400.0 + 200.0 * mod) * t) * 0.2
		var env := minf(t / 0.25, 1.0) * exp(-maxf(t - 0.7, 0.0) / 0.4)
		b[i] = clampf((lp * mod * 0.8 + sib) * env * 0.8, -1.0, 1.0)
	return b


func _gen_curtain_scare(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		lp = lerpf(lp, _noise(), 0.22 + 0.25 * absf(sin(TAU * 4.0 * t)))
		var shriek := sin(TAU * (900.0 - 400.0 * minf(t / seconds, 1.0)) * t) * 0.3
		var env := minf(t / 0.15, 1.0) * exp(-maxf(t - 0.6, 0.0) / 0.5)
		b[i] = clampf((lp * 0.7 + shriek) * env, -1.0, 1.0)
	return b


func _gen_musicbox_scare(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var notes := [880.0, 1046.5, 1318.5, 987.8]
	for i in b.size():
		var t := float(i) / MIX_RATE
		var v := 0.0
		for n in notes.size():
			var start := n * 0.22
			if t < start:
				continue
			var lt := t - start
			var detune := 1.0 - 0.03 * minf(t / seconds, 1.0)
			v += sin(TAU * float(notes[n]) * detune * lt) * exp(-lt / 0.35) * 0.18
		var env := minf(t / 0.1, 1.0) * exp(-maxf(t - 0.9, 0.0) / 0.45)
		b[i] = clampf((v + _noise() * 0.12 * exp(-maxf(t - 0.9, 0.0) / 0.2)) * env, -1.0, 1.0)
	return b


func _gen_bell(seconds: float, hz: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var v := 0.0
		v += sin(TAU * hz * t) * 0.32
		v += sin(TAU * hz * 2.01 * t) * 0.18
		v += sin(TAU * hz * 3.02 * t) * 0.1
		v += sin(TAU * hz * 4.11 * t) * 0.05
		var env := minf(t / 0.005, 1.0) * exp(-t / (seconds * 0.35))
		b[i] = v * env * 0.8
	return b


func _gen_power_down(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var freq := lerpf(120.0, 24.0, minf(t / seconds, 1.0))
		lp = lerpf(lp, _noise(), 0.05)
		var env := exp(-t / (seconds * 0.5))
		b[i] = (sin(TAU * freq * t) * 0.4 + lp * 0.4) * env
	return b


func _gen_applause(seconds: float, loop: bool) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var clap := 1.0 if _rng.randf() < 0.006 else 0.25
		lp = lerpf(lp, _noise(), 0.7)
		var swell := 1.0 if loop else minf(t / 0.3, 1.0) * exp(-maxf(t - seconds * 0.5, 0.0) / 0.4)
		b[i] = lp * clap * 0.5 * swell
	return b


func _gen_menu_music(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	# Медленная минорная тема: Am — F — Dm — E, колокольчики + низкий пад.
	var chords := [
		[220.0, 261.63, 329.63],
		[174.61, 220.0, 261.63],
		[196.0, 233.08, 293.66],
		[164.81, 207.65, 246.94],
	]
	var chord_len := seconds / float(chords.size())
	for i in b.size():
		var t := float(i) / MIX_RATE
		var ci := int(t / chord_len) % chords.size()
		var ct := fmod(t, chord_len)
		var chord: Array = chords[ci]
		var v := 0.0
		for k in chord.size():
			var f := float(chord[k])
			v += sin(TAU * f * t) * 0.07
			v += sin(TAU * f * 2.0 * t) * 0.02
		# Мелодия: редкие высокие ноты.
		var beat := fmod(t, chord_len * 0.5)
		var note_idx := int(t / (chord_len * 0.5)) % 8
		var melody := float(chord[note_idx % chord.size()]) * (2.0 if note_idx % 2 == 0 else 3.0)
		var menv := exp(-beat / 0.55) * 0.09
		v += sin(TAU * melody * beat) * menv
		var pad_env := minf(ct / 0.6, 1.0) * (1.0 - minf(maxf(ct - chord_len + 0.5, 0.0) / 0.5, 1.0))
		v += sin(TAU * 55.0 * t) * 0.08
		b[i] = v * (0.6 + 0.4 * pad_env)
	return b


func _gen_tension(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var pulse := 0.55 + 0.45 * sin(TAU * 0.8 * t)
		lp = lerpf(lp, _noise(), 0.02)
		var v := sin(TAU * 43.65 * t) * 0.2 + sin(TAU * 46.25 * t) * 0.12
		v += sin(TAU * 174.61 * t) * 0.03 * pulse
		v += lp * 0.35
		b[i] = v * 0.7
	return b


func _gen_whisper(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		lp = lerpf(lp, _noise(), 0.3)
		var mod := 0.5 + 0.5 * sin(TAU * 3.0 * t + sin(TAU * 0.7 * t) * 2.0)
		var env := minf(t / 0.2, 1.0) * exp(-maxf(t - 0.8, 0.0) / 0.5)
		b[i] = lp * mod * env * 0.5
	return b


func _gen_heartbeat(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var phase := fmod(t, 0.85)
		var v := 0.0
		if phase < 0.18:
			v += sin(TAU * 62.0 * phase) * exp(-phase / 0.05) * 0.7
		elif phase > 0.28 and phase < 0.46:
			var p2 := phase - 0.28
			v += sin(TAU * 55.0 * p2) * exp(-p2 / 0.05) * 0.45
		b[i] = v
	return b


func _gen_vent(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		lp = lerpf(lp, _noise(), 0.18)
		var rattle := 0.6 + 0.4 * sin(TAU * 7.3 * t) * sin(TAU * 2.1 * t)
		b[i] = lp * rattle * 0.35
	return b


func _gen_drone(seconds: float, hz: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var v := sin(TAU * hz * t) * 0.2 + sin(TAU * hz * 1.503 * t) * 0.12
		v += sin(TAU * hz * 2.01 * t) * 0.05
		b[i] = v * (0.7 + 0.3 * sin(TAU * 0.25 * t))
	return b


func _gen_rustle(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		lp = lerpf(lp, _noise(), 0.4 + 0.3 * sin(TAU * 6.0 * t))
		var env := minf(t / 0.1, 1.0) * exp(-t / 0.5)
		b[i] = lp * env * 0.45
	return b


func _gen_hoot(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var freq := 320.0 + 40.0 * sin(TAU * 5.0 * t) - 30.0 * minf(t / seconds, 1.0)
		var env := minf(t / 0.12, 1.0) * exp(-maxf(t - 0.5, 0.0) / 0.35)
		b[i] = (sin(TAU * freq * t) * 0.4 + sin(TAU * freq * 0.5 * t) * 0.18) * env
	return b


func _gen_screech(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var freq := 1600.0 - 900.0 * minf(t / seconds, 1.0)
		var env := minf(t / 0.08, 1.0) * exp(-t / 0.6)
		b[i] = (sin(TAU * freq * t + sin(TAU * 9.0 * t)) * 0.3 + _noise() * 0.1) * env * 0.6
	return b


func _gen_musicbox(seconds: float) -> PackedFloat32Array:
	var b := _buf(seconds)
	var notes := [659.25, 784.0, 987.77, 880.0, 659.25, 523.25]
	for i in b.size():
		var t := float(i) / MIX_RATE
		var v := 0.0
		var step := seconds / float(notes.size())
		for n in notes.size():
			var start := n * step
			if t < start:
				continue
			var lt := t - start
			v += sin(TAU * float(notes[n]) * lt) * exp(-lt / 0.4) * 0.14
		b[i] = v
	return b
