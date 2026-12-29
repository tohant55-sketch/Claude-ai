class_name OfficeController
extends Node
## Охранник за столом: обзор, ввод, тряска, дыхание камеры.
## В камерах мышь освобождается — можно кликать по списку камер.

signal pause_requested
signal look_changed(yaw: float, pitch: float)

const YAW_LIMIT := deg_to_rad(80.0)
const PITCH_MIN := deg_to_rad(-38.0)
const PITCH_MAX := deg_to_rad(32.0)

var world: TheatreWorld
var security: SecuritySystem
var enabled := true
var yaw := 0.0
var pitch := -0.03
var sensitivity := 0.22

var _bob := 0.0
var _shake := Vector3.ZERO
var _base_position := Vector3.ZERO
var _mouse_captured := false


func setup(theatre_world: TheatreWorld, sec: SecuritySystem) -> void:
	world = theatre_world
	security = sec
	sensitivity = float(GameState.get_setting("mouse_sensitivity", 0.22))
	if is_instance_valid(world) and is_instance_valid(world.office_camera):
		_base_position = world.office_position
		world.office_camera.position = _base_position
		world.office_camera.rotation = Vector3(pitch, yaw, 0)
	set_process(true)
	set_process_unhandled_input(true)


func set_enabled(value: bool) -> void:
	enabled = value


func set_mouse_captured(value: bool) -> void:
	_capture_mouse(value)


func _capture_mouse(capture: bool) -> void:
	_mouse_captured = capture
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseMotion and _mouse_captured:
		var motion := event as InputEventMouseMotion
		yaw = clampf(yaw - motion.relative.x * 0.0022 * sensitivity * 4.0, -YAW_LIMIT, YAW_LIMIT)
		pitch = clampf(pitch - motion.relative.y * 0.0018 * sensitivity * 4.0, PITCH_MIN, PITCH_MAX)
		look_changed.emit(yaw, pitch)
		return
	if event.is_action_pressed("pause"):
		pause_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if not is_instance_valid(security):
		return
	if event.is_action_pressed("toggle_cameras"):
		security.toggle_cams()
		_capture_mouse(not security.cams_open)
		get_viewport().set_input_as_handled()
		return
	if security.cams_open:
		if event.is_action_pressed("cam_prev"):
			security.cycle_cam(-1)
		elif event.is_action_pressed("cam_next"):
			security.cycle_cam(1)
		return
	if event.is_action_pressed("flashlight"):
		security.toggle_flashlight()
	elif event.is_action_pressed("door_left"):
		security.toggle_door("left")
	elif event.is_action_pressed("door_right"):
		security.toggle_door("right")
	elif event.is_action_pressed("distraction"):
		security.activate_distraction()


func _process(delta: float) -> void:
	if not is_instance_valid(world) or not is_instance_valid(world.office_camera):
		return
	var cam := world.office_camera
	# Клавиатурный обзор (для тех, кому неудобна мышь).
	var key_yaw := 0.0
	if Input.is_action_pressed("look_left"):
		key_yaw += 1.0
	if Input.is_action_pressed("look_right"):
		key_yaw -= 1.0
	if key_yaw != 0.0 and not (is_instance_valid(security) and security.cams_open):
		yaw = clampf(yaw + key_yaw * delta * 1.9, -YAW_LIMIT, YAW_LIMIT)
	# Дыхание и шаги.
	_bob += delta * 1.35
	var bob_amount := 0.0
	if bool(GameState.get_setting("head_bob", true)):
		bob_amount = sin(_bob) * 0.009 + sin(_bob * 2.1) * 0.003
	# Тряска от ударов в дверь.
	var shake_target := Vector3.ZERO
	if is_instance_valid(security) and security.shake_amount > 0.0:
		var s: float = security.shake_amount
		shake_target = Vector3(sin(_bob * 44.0) * 0.06 * s, cos(_bob * 37.0) * 0.05 * s, 0)
	_shake = _shake.lerp(shake_target, clampf(delta * 16.0, 0.0, 1.0))
	# Мягкое покачивание при повороте.
	var roll := -yaw * 0.045
	cam.position = _base_position + Vector3(0, bob_amount, 0) + _shake
	cam.rotation = Vector3(pitch, yaw, roll)
	cam.fov = lerpf(cam.fov, float(GameState.get_setting("fov", 72.0)), clampf(delta * 3.0, 0.0, 1.0))


func look_side() -> String:
	if yaw > deg_to_rad(35.0):
		return "left"
	if yaw < deg_to_rad(-35.0):
		return "right"
	return "center"
