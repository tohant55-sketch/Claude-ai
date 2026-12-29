class_name MascotBrain
extends Node3D
## Индивидуальный ИИ маскота.
##
## Общее: передвижение только по маршрутному графу (AStar3D), никакой
## телепортации; каждый кадр позиция и поворот сглаживаются.
##
## Различия:
##   owl_damaged — идёт, пока его точку НЕ видно на камерах; слепнет от фонаря
##   strongman   — медленный таран левой двери; уходит от музыки-приманки
##   prompter    — быстрый; ускоряется, когда охранник «залипает» в камерах
##   curtain     — движется в темноте; свет и фонарь её отгоняют
##   prima       — гипнотизирует, если смотреть на неё; блокирует двери
##   owl_new     — сюжетный наблюдатель, на пятой ночи охотится за «смотрящим»

signal attack_started(id: String)
signal reached_door(id: String, side: String)
signal retreated(id: String)
signal cue(id: String, cue_name: String, text: String)
signal state_changed(id: String, state: String)

const STATE_IDLE := "idle"
const STATE_MOVING := "moving"
const STATE_AT_DOOR := "at_door"
const STATE_RETREAT := "retreat"
const STATE_STUNNED := "stunned"
const STATE_ATTACK := "attack"
const STATE_DORMANT := "dormant"

var id := ""
var profile: Dictionary = {}
var rig: MascotRig
var nav: TheatreNav
var world: TheatreWorld
var security: SecuritySystem
var director: Node

var night := 1
var aggression := 0.0
var active := false
var attack_threshold := 1.1

var _state := STATE_DORMANT
var _node := ""
var _home_node := ""
var _door_node := "office_left_door"
var _door_side := "left"
var _path := PackedVector3Array()
var _path_i := 0
var _move_speed := 1.4
var _move_timer := 0.0
var _door_timer := 0.0
var _wait_timer := 0.0
var _stun_timer := 0.0
var _retreat_target := ""
var _step_cd := 0.0
var _cue_cd := 0.0
var _bang_cd := 0.0
var _hypno := 0.0
var _watch_target := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _peek_side := 0.0
var _has_attacked := false


func setup(mascot_id: String, mascot_profile: Dictionary, theatre_nav: TheatreNav, theatre_world: TheatreWorld, sec: SecuritySystem, seed_value: int) -> void:
	id = mascot_id
	profile = mascot_profile
	nav = theatre_nav
	world = theatre_world
	security = sec
	_rng.seed = seed_value
	_move_speed = float(profile.get("walk_speed", 1.4))
	var home: Dictionary = world.mascot_home(id)
	_home_node = str(home.get("node", "stage_center"))
	_node = _home_node
	position = home.get("pos", Vector3.ZERO)
	rotation.y = deg_to_rad(float(home.get("yaw", 0.0)))
	_door_side = "left" if id in ["owl_damaged", "strongman", "curtain"] else "right"
	_door_node = "office_left_door" if _door_side == "left" else "office_right_door"
	rig = MascotRig.new()
	rig.name = "Rig"
	add_child(rig)
	rig.setup(profile)
	rig.set_state("idle")
	set_process(true)


# ------------------------------------------------------------------ управление

func reset_to_home() -> void:
	var home: Dictionary = world.mascot_home(id)
	_node = str(home.get("node", "stage_center"))
	position = home.get("pos", Vector3.ZERO)
	rotation.y = deg_to_rad(float(home.get("yaw", 0.0)))
	_path = PackedVector3Array()
	_path_i = 0
	_state = STATE_IDLE
	_door_timer = 0.0
	_wait_timer = 0.0
	_hypno = 0.0
	_has_attacked = false
	active = false
	visible = true
	set_process(true)
	if is_instance_valid(rig):
		rig.set_state("idle")
		rig.clear_look()
		rig.set_gait(0.0)
	state_changed.emit(id, _state)


func activate(p_night: int, p_aggression: float) -> void:
	night = p_night
	aggression = clampf(p_aggression, 0.0, 1.0)
	active = true
	_has_attacked = false
	_state = STATE_IDLE
	_move_timer = _advance_interval() * _rng.randf_range(0.7, 1.25)
	_door_timer = 0.0


func deactivate() -> void:
	active = false
	_state = STATE_DORMANT
	if is_instance_valid(rig):
		rig.set_state("idle")
		rig.set_gait(0.0)


func current_node() -> String:
	return _node


func state() -> String:
	return _state


func is_at_door() -> bool:
	return _state == STATE_AT_DOOR


func door_side() -> String:
	return _door_side


func force_appear(node_name: String) -> void:
	if nav.has(node_name):
		_node = node_name
		global_position = nav.pos_of(node_name) + Vector3(0, 0, 0)
		_state = STATE_IDLE


func stun(seconds: float, retreat: bool = true) -> void:
	_stun_timer = seconds
	_state = STATE_STUNNED
	if is_instance_valid(rig):
		rig.set_state("idle")
		rig.set_gait(0.0)
	if retreat:
		_retreat_target = _home_node
	cue.emit(id, "stunned", "Свет отогнал его")


# ------------------------------------------------------------------ основной цикл

func _process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if not active:
		return
	_cue_cd = maxf(_cue_cd - delta, 0.0)
	_bang_cd = maxf(_bang_cd - delta, 0.0)
	_step_cd = maxf(_step_cd - delta, 0.0)
	match _state:
		STATE_IDLE:
			_tick_idle(delta)
		STATE_MOVING:
			_tick_move(delta)
		STATE_AT_DOOR:
			_tick_door(delta)
		STATE_RETREAT:
			_tick_retreat(delta)
		STATE_STUNNED:
			_tick_stunned(delta)
		_:
			pass
	# Позиционное дыхание и голова: смотрит на офис, когда близко.
	if is_instance_valid(rig):
		if (_state == STATE_AT_DOOR or _node == _door_node) and is_instance_valid(security):
			rig.set_look_at_world(security.player_position(), 1.0)
		elif _state == STATE_MOVING:
			rig.set_look_at_world(global_position + Vector3(sin(rotation.y), 0, cos(rotation.y)) * 2.0, 0.4)
		else:
			rig.set_look_at_world(security.player_position() if is_instance_valid(security) else global_position, 0.35)


func _tick_idle(delta: float) -> void:
	_move_timer -= delta
	if is_instance_valid(rig):
		rig.set_state("idle")
		rig.set_gait(0.0)
	if _move_timer > 0.0:
		# Редкий «фирменный» звук, привязанный к времени, а не к кадрам.
		if _cue_cd <= 0.0 and _rng.randf() < delta * 0.35:
			_cue_cd = 9.0
			_play_signature_sound(-11.0)
		return
	if not _can_advance():
		_move_timer = _advance_interval() * _rng.randf_range(0.5, 0.9)
		return
	_begin_step()


func _begin_step() -> void:
	if _node == _door_node:
		_arrive_at(_door_node)
		return
	# Планируем весь путь до двери, но идём через промежуточные точки —
	# это даёт естественные повороты в коридорах без рывков.
	_plan_path(_door_node)
	if _path.is_empty():
		_move_timer = _advance_interval()
		return
	_state = STATE_MOVING
	state_changed.emit(id, _state)
	if is_instance_valid(rig):
		rig.set_state("walk")
	if _cue_cd <= 0.0 and _rng.randf() < 0.55:
		_play_signature_sound(-4.0)
		_cue_cd = 6.0


func _plan_path(target_node: String) -> void:
	_path = nav.path(_node, target_node)
	_path_i = 0


func _tick_move(delta: float) -> void:
	if _path.is_empty() or _path_i >= _path.size():
		_arrive_at(_node)
		return
	var target: Vector3 = _path[_path_i]
	var to_target := target - global_position
	to_target.y = 0.0
	var dist := to_target.length()
	if dist < 0.18:
		_node = _path_node_name(target)
		_path_i += 1
		if _path_i >= _path.size():
			_arrive_at(_node)
		return
	var dir := to_target / maxf(dist, 0.001)
	var speed_now := _move_speed * _speed_modifier()
	global_position += dir * speed_now * delta
	global_position.y = lerpf(global_position.y, target.y, clampf(delta * 3.0, 0.0, 1.0))
	var yaw := atan2(dir.x, dir.z)
	rotation.y = lerp_angle(rotation.y, yaw, clampf(delta * 3.4, 0.0, 1.0))
	if is_instance_valid(rig):
		rig.set_state("walk")
		rig.set_gait(speed_now)
	# Шаги и скрип.
	if speed_now > 0.15 and _step_cd <= 0.0:
		_step_cd = clampf(0.62 / maxf(speed_now, 0.3), 0.25, 0.9)
		var sound := "step_heavy" if id in ["strongman", "owl_damaged"] else "step_soft"
		AudioDirector.play_at(sound, self, -7.0, _rng.randf_range(0.92, 1.08), 7.0)
		if id == "owl_damaged" and _rng.randf() < 0.35:
			AudioDirector.play_at("metal_scrape", self, -13.0, _rng.randf_range(0.9, 1.1), 6.0)
	# Реакция на свет/взгляд по ходу движения.
	_check_reactions()


func _arrive_at(node_name: String) -> void:
	if node_name == "":
		node_name = _node
	_node = node_name
	global_position = nav.pos_of(_node)
	_path = PackedVector3Array()
	_path_i = 0
	if _state == STATE_RETREAT:
		if _node == _retreat_target:
			retreat_finished()
		else:
			_plan_path(_retreat_target)
			if _path.is_empty():
				retreat_finished()
		return
	if _node == _door_node:
		_state = STATE_AT_DOOR
		_door_timer = 0.0
		_wait_timer = 9.0
		state_changed.emit(id, _state)
		reached_door.emit(id, _door_side)
		if is_instance_valid(rig):
			rig.set_state("peek")
		AudioDirector.play_at("whisper", self, -6.0, _rng.randf_range(0.9, 1.1), 9.0)
		return
	_state = STATE_IDLE
	_move_timer = _advance_interval() * _rng.randf_range(0.8, 1.2)
	state_changed.emit(id, _state)
	if is_instance_valid(rig):
		rig.set_state("idle")


func _tick_door(delta: float) -> void:
	# Сюжетный Филин до пятой ночи только наблюдает — он не убивает.
	if id == "owl_new" and night < 5:
		_wait_timer -= delta
		if is_instance_valid(rig):
			rig.set_state("peek")
			rig.set_gait(0.0)
		if _cue_cd <= 0.0:
			_cue_cd = 7.0
			cue.emit(id, "at_door", "Филин стоит в дверях и смотрит")
		if _wait_timer <= 0.0:
			_begin_retreat()
		return
	var door_closed := false
	if is_instance_valid(security):
		door_closed = security.is_door_closed(_door_side)
	if is_instance_valid(rig):
		rig.set_state("peek")
		rig.set_gait(0.0)
	if door_closed:
		_door_timer = 0.0
		_wait_timer -= delta
		# Силач бьёт в дверь, тратя питание.
		if id == "strongman" and _bang_cd <= 0.0:
			_bang_cd = 1.7
			if is_instance_valid(security):
				security.drain_power(1.6)
				security.shake(0.35)
			AudioDirector.play_at("door_close", self, -2.0, 0.82, 12.0)
			AudioDirector.play_sfx("stinger_low", -12.0, 0.8)
			cue.emit(id, "bang", "Силач бьёт в дверь")
		if _wait_timer <= 0.0:
			_begin_retreat()
		return
	# Дверь открыта — атака, но не мгновенно: у охранника есть секунда.
	_door_timer += delta
	if _door_timer >= attack_threshold:
		_attack()
	elif _door_timer > 0.25 and _cue_cd <= 0.0:
		_cue_cd = 2.0
		cue.emit(id, "at_door", "ОНО У ДВЕРИ")


func _attack() -> void:
	if _has_attacked:
		return
	_has_attacked = true
	_state = STATE_ATTACK
	state_changed.emit(id, _state)
	if is_instance_valid(rig):
		rig.play_jumpscare()
	attack_started.emit(id)


func _begin_retreat() -> void:
	_state = STATE_RETREAT
	_retreat_target = _home_node
	_plan_path(_retreat_target)
	if _path.is_empty():
		retreat_finished()
		return
	state_changed.emit(id, _state)
	if is_instance_valid(rig):
		rig.set_state("walk")
	AudioDirector.play_at(_signature_sound(), self, -8.0, 0.9, 8.0)


func _tick_retreat(delta: float) -> void:
	_tick_move(delta)


func retreat_finished() -> void:
	_state = STATE_IDLE
	_node = _home_node
	global_position = nav.pos_of(_home_node)
	_move_timer = _advance_interval() * 1.3
	state_changed.emit(id, _state)
	if is_instance_valid(rig):
		rig.set_state("idle")
		rig.set_gait(0.0)
	retreated.emit(id)


func _tick_stunned(delta: float) -> void:
	_stun_timer -= delta
	if is_instance_valid(rig):
		rig.set_state("idle")
		rig.set_gait(0.0)
	if _stun_timer <= 0.0:
		_begin_retreat()


# ------------------------------------------------------------------ решения

func _can_advance() -> bool:
	if not is_instance_valid(security):
		return false
	match id:
		"owl_damaged":
			# Идёт только когда его точку не показывают камеры.
			return not security.camera_sees(_eye_point())
		"prompter":
			# Быстрый, но замирает, если камера смотрит прямо на него.
			return not security.camera_sees(_eye_point())
		"strongman":
			# Идёт всегда, кроме случая, когда играет музыка-приманка.
			return not security.distraction_active()
		"curtain":
			# Любит темноту: выходит, если фонарь давно не включали,
			# и при этом её не показывают на камерах.
			return security.dark_time() > 8.0 and not security.camera_sees(_eye_point())
		"prima":
			# Выходит из клетки, если на неё долго смотрели или время пришло.
			return _hypno > 0.45 or _rng.randf() < 0.45 * aggression
		"owl_new":
			if night < 5:
				return true
			return security.cams_open_time() > 5.0
		_:
			return true


func _check_reactions() -> void:
	if not is_instance_valid(security):
		return
	var eye := _eye_point()
	if security.flashlight_sees(eye):
		if id in ["owl_damaged", "curtain", "owl_new"] and _state == STATE_MOVING:
			stun(2.6)
			AudioDirector.play_at("screech_far", self, -5.0, 1.1, 14.0)
			return
	if id == "strongman" and security.distraction_active() and _state == STATE_MOVING:
		_begin_retreat()
		return
func _play_signature_sound(volume_db: float) -> void:
	var sound := _signature_sound()
	if sound != "":
		AudioDirector.play_at(sound, self, volume_db, _rng.randf_range(0.92, 1.06), 12.0)


func _signature_sound() -> String:
	match id:
		"owl_damaged":
			return "metal_scrape"
		"strongman":
			return "step_heavy"
		"prompter":
			return "whisper"
		"curtain":
			return "curtain_rustle"
		"prima":
			return "music_box"
		"owl_new":
			return "owl_hoot"
		_:
			return ""


func _signature_cue() -> String:
	match id:
		"owl_damaged":
			return "Где-то скребёт металл по бетону"
		"strongman":
			return "Тяжёлые шаги в левом коридоре"
		"prompter":
			return "Шёпот справа, очень близко"
		"curtain":
			return "Шорох портьер за стеной"
		"prima":
			return "Играет музыкальная шкатулка"
		"owl_new":
			return "Филин смотрит"
		_:
			return ""


func _speed_modifier() -> float:
	match id:
		"prompter":
			# Ускоряется, когда охранник залипает в камерах.
			return 1.0 + clampf(security.cams_open_time() / 8.0, 0.0, 0.6) if is_instance_valid(security) else 1.0
		"prima":
			return 1.0 + _hypno * 0.4
		"owl_new":
			return 1.0 + float(night) * 0.06
		_:
			return 1.0


func _advance_interval() -> float:
	var pair := _interval_range()
	var max_i: float = pair[0]
	var min_i: float = pair[1]
	var value: float = lerpf(max_i, min_i, aggression)
	return maxf(value, 2.5)


func _interval_range() -> Array:
	match id:
		"owl_damaged":
			return [24.0, 8.0]
		"strongman":
			return [30.0, 12.0]
		"prompter":
			return [20.0, 6.5]
		"curtain":
			return [22.0, 9.0]
		"prima":
			return [34.0, 13.0]
		"owl_new":
			return [30.0, 12.0]
		_:
			return [20.0, 10.0]


func _next_node_toward(target_node: String) -> String:
	var full := nav.path(_node, target_node)
	if full.size() < 2:
		return target_node if target_node != _node else ""
	# Первая точка пути — куда идти; находим её имя по позиции.
	var next_pos: Vector3 = full[0]
	return _path_node_name(next_pos)


func _path_node_name(pos: Vector3) -> String:
	var best := ""
	var best_d := 0.35
	for n in nav.names:
		var d: float = (nav.pos_of(n) as Vector3).distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = n
	if best == "":
		best = _node
	return best


func _eye_point() -> Vector3:
	return global_position + Vector3(0, float(profile.get("height", 2.4)) * 0.82, 0)


func set_hypnosis(value: float) -> void:
	_hypno = clampf(value, 0.0, 1.0)


func hypnosis() -> float:
	return _hypno


func force_attack() -> void:
	active = true
	_attack()


func send_home() -> void:
	if not active:
		return
	_retreat_target = _home_node
	_plan_path(_home_node)
	if _path.is_empty():
		retreat_finished()
		return
	_state = STATE_RETREAT
	_door_timer = 0.0
	if is_instance_valid(rig):
		rig.set_state("walk")
