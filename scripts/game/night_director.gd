class_name NightDirector
extends Node3D
## Режиссёр ночи: расписание, часы, агрессия, победа/поражение, сюжетные вставки.

signal hour_changed(hour: int)
signal night_started(night: int)
signal night_won(night: int, stats: Dictionary)
signal night_lost(night: int, mascot_id: String, stats: Dictionary)
signal warning(text: String)
signal jumpscare_shown(mascot_id: String, display_name: String)
signal stats_changed(stats: Dictionary)
signal subtitle(text: String)

const HOURS := 6

const NIGHT_CONFIG := {
	1: {
		"hour_seconds": 40.0,
		"drain": 0.19,
		"title": "НОЧЬ 1 — ПЕРВАЯ СМЕНА",
		"intro": "Театр «Полуночный». Ночная смена с 00:00 до 06:00.\nСегодня вы только знакомитесь с местом. Камеры и двери работают.",
		"aggression": {"owl_new": 0.12},
		"hints": [
			[6.0, "Tab — камеры. Смотрите, что происходит в зале."],
			[26.0, "A / D — шторки на дверях. Они тратят питание."],
			[54.0, "F — фонарь. Он помогает, если в коридоре кто-то стоит."],
			[86.0, "R — музыка-приманка. Отвлекает тех, кто любит шум."],
			[120.0, "Питание кончится, если держать всё включённым. Экономьте."],
		],
	},
	2: {
		"hour_seconds": 40.0,
		"drain": 0.2,
		"title": "НОЧЬ 2 — ПОВРЕЖДЁННЫЙ",
		"intro": "Из подвала подняли старого Филина. Он числится списанным.\nОн не любит, когда за ним наблюдают.",
		"aggression": {"owl_damaged": 0.3, "prompter": 0.22, "owl_new": 0.18},
		"hints": [
			[20.0, "Повреждённый Филин идёт, пока его не видно на камерах."],
			[70.0, "Суфлёр быстр. Закрывайте правую дверь заранее."],
		],
	},
	3: {
		"hour_seconds": 38.0,
		"drain": 0.21,
		"title": "НОЧЬ 3 — ШОРОХ ЗА СТЕНОЙ",
		"intro": "Портьеры в зале зашевелились сами.\nКулиса любит темноту: не выключайте фонарь надолго.",
		"aggression": {"owl_damaged": 0.45, "prompter": 0.4, "curtain": 0.35, "owl_new": 0.22},
		"hints": [
			[24.0, "Кулиса выходит, если фонарь долго не включать. Мигайте им в коридоре."],
			[96.0, "Прима в клетке. Долго на неё не смотрите."],
		],
	},
	4: {
		"hour_seconds": 36.0,
		"drain": 0.22,
		"title": "НОЧЬ 4 — ГАСТРОЛИ",
		"intro": "Программу расширили. Силач уже в левом коридоре.\nОн ломает двери, но не выносит музыку.",
		"aggression": {"owl_damaged": 0.55, "prompter": 0.5, "curtain": 0.45, "strongman": 0.4, "prima": 0.28, "owl_new": 0.3},
		"hints": [
			[18.0, "Силач бьёт в дверь и жрёт питание. Приманка уводит его."],
			[80.0, "Прима завораживает через камеры. Отводите взгляд."],
		],
	},
	5: {
		"hour_seconds": 34.0,
		"drain": 0.23,
		"title": "НОЧЬ 5 — ПРЕМЬЕРА",
		"intro": "Премьера. Все шестеро на местах.\nНовый Филин больше не наблюдатель — он ведёт программу.",
		"aggression": {"owl_damaged": 0.7, "prompter": 0.65, "curtain": 0.6, "strongman": 0.6, "prima": 0.5, "owl_new": 0.75},
		"hints": [
			[14.0, "Филин не любит, когда вы долго сидите в камерах."],
			[60.0, "Это последняя ночь смены. Держитесь до 06:00."],
		],
	},
}

const STORY_LINES := {
	5: [
		[3.0, "Ты слышишь аплодисменты? Это не публика."],
		[42.0, "Мы не сломаны. Мы просто ждали, когда ты придёшь."],
		[110.0, "Первый ряд всегда был для тебя."],
	],
	4: [[60.0, "Силач помнит, как ты закрыл дверь в прошлый раз."]],
	3: [[75.0, "Кулиса уже за твоей спиной. Просто обернись."]],
	2: [[40.0, "Повреждённый Филин видит свет. И ненавидит его."]],
}

var night := 1
var hour := 0
var running := false
var finished := false
var world: TheatreWorld
var security: SecuritySystem
var brains: Dictionary = {}
var config: Dictionary = {}
var elapsed := 0.0
var time_played := 0.0

var _hour_timer := 0.0
var _hint_index := 0
var _story_index := 0
var _rng := RandomNumberGenerator.new()
var _attack_lock := false
var _power_out_timer := -1.0
var _power_out_limit := 16.0
var _breath_cd := 0.0
var _paused := false
var _stats_timer := 0.0
var _active_ids: Array = []


func setup(theatre_world: TheatreWorld, sec: SecuritySystem) -> void:
	world = theatre_world
	security = sec
	_rng.seed = 990331
	_spawn_mascots()
	security.power_failed.connect(_on_power_failed)
	set_process(false)


func _spawn_mascots() -> void:
	for id in AssetResolver.all_ids():
		var brain := MascotBrain.new()
		brain.name = "Mascot_" + str(id)
		add_child(brain)
		brain.setup(str(id), AssetResolver.profile(str(id)), world.nav, world, security, hash(str(id)) & 0x7fffffff)
		brain.attack_started.connect(_on_attack_started)
		brain.cue.connect(_on_cue)
		brain.reached_door.connect(_on_reached_door)
		brains[id] = brain
		brain.deactivate()


func start_night(night_number: int) -> void:
	night = clampi(night_number, 1, 5)
	config = NIGHT_CONFIG.get(night, NIGHT_CONFIG[1])
	hour = 0
	elapsed = 0.0
	time_played = 0.0
	_hour_timer = 0.0
	_hint_index = 0
	_story_index = 0
	_attack_lock = false
	finished = false
	_power_out_timer = -1.0
	_power_out_limit = _rng.randf_range(12.0, 20.0)
	running = true
	_paused = false
	security.set_drain_rate(float(config.get("drain", 0.2)))
	# Все возвращаются на свои места перед началом смены.
	for id in brains.keys():
		var brain := brains[id] as MascotBrain
		brain.reset_to_home()
		brain.active = false
	_active_ids.clear()
	var aggr: Dictionary = config.get("aggression", {})
	for id in aggr.keys():
		var brain := brains.get(id) as MascotBrain
		if brain == null:
			continue
		brain.activate(night, float(aggr[id]))
		_active_ids.append(id)
	set_process(true)
	night_started.emit(night)
	hour_changed.emit(0)
	world.set_clock_text("00:00")
	AudioDirector.music("music_tension", 3.0, -10.0)
	AudioDirector.ambience("hall_drone", 3.0)
	AudioDirector.ambience_layer("heartbeat", -26.0)
	var intro: String = str(config.get("intro", ""))
	if intro != "":
		subtitle.emit(intro)


func stop() -> void:
	running = false
	_paused = false
	set_process(false)
	if is_instance_valid(security):
		security.set_distortion(0.0)
	for id in brains.keys():
		var brain := brains[id] as MascotBrain
		if is_instance_valid(brain):
			brain.deactivate()


func reset_cast() -> void:
	for id in brains.keys():
		var brain := brains[id] as MascotBrain
		if is_instance_valid(brain):
			brain.reset_to_home()


func set_paused(value: bool) -> void:
	_paused = value


func send_everyone_home() -> void:
	# Маскоты уходят на свои места своим ходом (без телепортации) —
	# это видно на камерах во время финального затемнения.
	for id in brains.keys():
		var brain := brains[id] as MascotBrain
		if is_instance_valid(brain) and brain.active:
			brain.send_home()


func stats() -> Dictionary:
	return {
		"night": night,
		"power": int(round(security.power)) if is_instance_valid(security) else 0,
		"time": time_played,
		"deaths": GameState.total_deaths(),
		"stars": stars(),
	}


func stars() -> int:
	var power := security.power if is_instance_valid(security) else 0.0
	if power >= 55.0:
		return 3
	if power >= 25.0:
		return 2
	return 1


# ------------------------------------------------------------------ цикл

func _process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if not running or _paused:
		return
	time_played += delta
	_hour_timer += delta
	var hour_seconds: float = float(config.get("hour_seconds", 40.0))
	# Рост агрессии внутри ночи.
	var progress: float = clampf(_hour_timer / (hour_seconds * float(HOURS)), 0.0, 1.0)
	for id in _active_ids:
		var brain := brains.get(id) as MascotBrain
		if brain == null:
			continue
		var base: float = float(config.get("aggression", {}).get(id, 0.2))
		brain.aggression = clampf(base + (1.0 - base) * progress * 0.45, 0.0, 1.0)
	if _hour_timer >= hour_seconds:
		_hour_timer -= hour_seconds
		_advance_hour()
	# Подсказки обучения.
	var hints: Array = config.get("hints", [])
	while _hint_index < hints.size() and time_played >= float(hints[_hint_index][0]):
		warning.emit(str(hints[_hint_index][1]))
		_hint_index += 1
	# Сюжетные реплики.
	var lines: Array = STORY_LINES.get(night, [])
	while _story_index < lines.size() and time_played >= float(lines[_story_index][0]):
		subtitle.emit(str(lines[_story_index][1]))
		_story_index += 1
	# Кулиса и Прима: обратная связь.
	_update_special(delta)
	# Питание кончилось — тьма и неизбежное.
	if security.powered_down:
		_power_out_timer -= delta
		_breath_cd -= delta
		if _breath_cd <= 0.0:
			_breath_cd = _rng.randf_range(2.0, 4.0)
			AudioDirector.play_sfx("whisper", -10.0, _rng.randf_range(0.8, 1.1))
		if _power_out_timer <= 0.0:
			_power_out_timer = _power_out_limit
			var victim := _pick_attacker()
			if victim != "":
				_force_attack(victim)
	_stats_timer -= delta
	if _stats_timer <= 0.0:
		_stats_timer = 0.2
		stats_changed.emit(stats())


func _update_special(delta: float) -> void:
	# Прима: если камера смотрит на неё — растёт гипноз и помехи.
	var prima := brains.get("prima") as MascotBrain
	if is_instance_valid(prima) and prima.active:
		var looks := security.camera_sees(prima.global_position + Vector3(0, 1.2, 0))
		if looks:
			prima.set_hypnosis(minf(prima.hypnosis() + delta * 0.35, 1.0))
			security.set_distortion(minf(security.distortion + delta * 0.4, 1.0))
			if prima.hypnosis() > 0.5 and _rng.randf() < delta * 0.25:
				warning.emit("Не смотрите на Приму слишком долго")
		else:
			prima.set_hypnosis(maxf(prima.hypnosis() - delta * 0.25, 0.0))
	# Кулиса: шорох в шахте как предупреждение.
	var curtain := brains.get("curtain") as MascotBrain
	if is_instance_valid(curtain) and curtain.active:
		if security.dark_time() > 6.0 and _rng.randf() < delta * 0.15:
			warning.emit("Шорох в реквизитной шахте — включите свет")


func _advance_hour() -> void:
	hour += 1
	var clock := "%02d:00" % (hour if hour < 6 else 6)
	world.set_clock_text(clock)
	hour_changed.emit(hour)
	AudioDirector.play_sfx("chime_hour", -8.0, 1.0 if hour < 6 else 0.8)
	if hour >= HOURS:
		_win()
		return
	warning.emit("%d:00 — до конца смены %d ч." % [hour, HOURS - hour])


func _win() -> void:
	if finished:
		return
	finished = true
	running = false
	AudioDirector.play_sfx("applause", -6.0, 1.0)
	AudioDirector.music("", 2.0)
	send_everyone_home()
	night_won.emit(night, stats())


func _on_attack_started(mascot_id: String) -> void:
	if finished or _attack_lock:
		return
	_attack_lock = true
	finished = true
	running = false
	var brain := brains.get(mascot_id) as MascotBrain
	if is_instance_valid(brain):
		_place_jumpscare(brain)
	var profile := AssetResolver.profile(mascot_id)
	AudioDirector.stop_all(0.25)
	AudioDirector.play_sfx(str(profile.get("jumpscare", "jump_owl")), 0.0, 1.0)
	if is_instance_valid(security):
		security.shake(1.4)
		security.set_distortion(0.9)
	if is_instance_valid(world):
		world.trigger_light_flash(1.4)
	jumpscare_shown.emit(mascot_id, str(profile.get("name", "???")))
	GameState.record_death()
	await get_tree().create_timer(1.35).timeout
	night_lost.emit(night, mascot_id, stats())


func _place_jumpscare(brain: MascotBrain) -> void:
	if not is_instance_valid(world) or not is_instance_valid(world.office_camera):
		return
	# Атака всегда видна из офиса — даже если открыт терминал камер.
	if is_instance_valid(security) and security.cams_open:
		security.close_cams()
	var cam := world.office_camera
	var forward := -cam.global_transform.basis.z
	var target := cam.global_position + forward * 0.95 + Vector3(0, -0.12, 0)
	brain.active = false
	brain.set_process(false)
	brain.global_position = target
	var look_pos := cam.global_position
	var flat := look_pos - target
	if Vector2(flat.x, flat.z).length() > 0.01:
		brain.rotation.y = atan2(flat.x, flat.z)
	brain.rotation.x = 0.0
	brain.rotation.z = 0.0
	if is_instance_valid(brain.rig):
		brain.rig.play_jumpscare()
	cam.fov = 92.0
	var tween := create_tween()
	tween.tween_property(cam, "fov", 74.0, 1.2)


func _force_attack(mascot_id: String) -> void:
	var brain := brains.get(mascot_id) as MascotBrain
	if not is_instance_valid(brain):
		return
	brain.force_attack()


func _pick_attacker() -> String:
	var pool: Array = _active_ids.duplicate()
	if pool.is_empty():
		pool = ["owl_damaged", "prompter", "curtain"]
	return str(pool[_rng.randi_range(0, pool.size() - 1)]) if not pool.is_empty() else "owl_damaged"


func _on_power_failed() -> void:
	running = true
	_power_out_timer = _power_out_limit
	warning.emit("ПИТАНИЕ 0%. Всё погасло.")
	AudioDirector.ambience_layer("heartbeat", -12.0)
	AudioDirector.music("", 1.5)


func _on_cue(mascot_id: String, cue_name: String, text: String) -> void:
	if cue_name == "stunned":
		warning.emit(text)
	elif cue_name == "at_door":
		warning.emit(text)
		if is_instance_valid(security):
			security.shake(0.22)
	elif cue_name == "bang":
		warning.emit(text)


func _on_reached_door(mascot_id: String, side: String) -> void:
	var brain := brains.get(mascot_id) as MascotBrain
	if not is_instance_valid(brain):
		return
	if mascot_id == "owl_new" and night < 5:
		# Сюжетный Филин просто смотрит.
		AudioDirector.play_sfx("stinger_low", -12.0, 0.8)
		subtitle.emit("Филин остановился у двери. Он не заходит.")
