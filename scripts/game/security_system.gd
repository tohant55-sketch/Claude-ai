class_name SecuritySystem
extends Node3D
## Система охраны: питание, двери, фонарь, камеры, приманка, помехи.
## Все инструменты стоят энергии — как в реальной ночной смене.

signal power_changed(value: float, usage: float)
signal door_changed(side: String, closed: bool)
signal flashlight_changed(on: bool, battery: float)
signal cam_changed(cam_id: String)
signal cams_toggled(open: bool)
signal power_failed()
signal distraction_changed(active: bool)

const MAX_POWER := 100.0
const DOOR_COST := 0.9
const CAMS_COST := 0.55
const FLASHLIGHT_COST := 0.45
const DISTRACTION_COST := 5.0
const DISTRACTION_DURATION := 12.0
const DISTRACTION_COOLDOWN := 26.0

var world: TheatreWorld
var power := MAX_POWER
var battery := 100.0
var door_left := false
var door_right := false
var light_on := false
var cams_open := false
var current_cam := "CAM02"
var distortion := 0.0
var shake_amount := 0.0
var powered_down := false

var drain_rate := 0.26
var _cams_open_time := 0.0
var _dark_time := 0.0
var _flashlight_on_time := 0.0
var _distraction_time := 0.0
var _distraction_cd := 0.0
var _shutters: Dictionary = {}
var _flashlight: SpotLight3D
var _office_lamp: OmniLight3D
var _cam_hum: AudioStreamPlayer
var _feed_camera: Camera3D


func setup(theatre_world: TheatreWorld) -> void:
	world = theatre_world
	_build_shutters()
	_build_flashlight()
	_office_lamp = world.office_light
	current_cam = "CAM01"
	set_process(true)


func _build_shutters() -> void:
	for side in ["left", "right"]:
		var sign_x: float = -1.0 if side == "left" else 1.0
		var pivot := Node3D.new()
		pivot.name = "Shutter_" + side
		pivot.position = Vector3(sign_x * 3.4, 2.62, -1.7)
		add_child(pivot)
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.11, 2.6, 1.94)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = Vector3(0, -1.3, 0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.16, 0.17, 0.18)
		mat.metallic = 0.85
		mat.roughness = 0.45
		mi.material_override = mat
		pivot.add_child(mi)
		# Рёбра жёсткости.
		for i in 6:
			var rib := BoxMesh.new()
			rib.size = Vector3(0.13, 0.05, 1.96)
			var r := MeshInstance3D.new()
			r.mesh = rib
			r.position = Vector3(0, -0.2 - float(i) * 0.42, 0)
			r.material_override = mat
			pivot.add_child(r)
		pivot.scale.y = 0.02
		_shutters[side] = pivot


func _build_flashlight() -> void:
	_flashlight = SpotLight3D.new()
	_flashlight.light_color = Color(1.0, 0.94, 0.82)
	_flashlight.light_energy = 7.5
	_flashlight.spot_range = 24.0
	_flashlight.spot_angle = 24.0
	_flashlight.spot_angle_attenuation = 0.85
	_flashlight.spot_attenuation = 1.1
	_flashlight.shadow_enabled = true
	_flashlight.shadow_bias = 0.03
	_flashlight.light_volumetric_fog_energy = 2.4
	_flashlight.position = Vector3(0.22, -0.16, -0.25)
	_flashlight.visible = false
	if is_instance_valid(world) and is_instance_valid(world.office_camera):
		world.office_camera.add_child(_flashlight)
	else:
		add_child(_flashlight)
	_cam_hum = AudioStreamPlayer.new()
	_cam_hum.bus = "SFX"
	_cam_hum.volume_db = -22.0
	add_child(_cam_hum)


# ------------------------------------------------------------------ двери

func is_door_closed(side: String) -> bool:
	return door_left if side == "left" else door_right


func toggle_door(side: String) -> void:
	if powered_down:
		AudioDirector.play_ui("deny", -4.0)
		return
	var closed := not is_door_closed(side)
	if closed:
		door_left = door_left or side == "left"
		door_right = door_right or side == "right"
		AudioDirector.play_sfx("door_close", -3.0, 0.95)
	else:
		if side == "left":
			door_left = false
		else:
			door_right = false
		AudioDirector.play_sfx("door_open", -4.0, 1.0)
	door_changed.emit(side, closed)


func force_doors_open() -> void:
	door_left = false
	door_right = false
	door_changed.emit("left", false)
	door_changed.emit("right", false)


# ------------------------------------------------------------------ фонарь

func flashlight_on() -> bool:
	return flashlight


func toggle_flashlight() -> void:
	if powered_down:
		AudioDirector.play_ui("deny", -4.0)
		return
	if battery <= 0.0:
		AudioDirector.play_ui("deny", -4.0)
		return
	flashlight = not flashlight
	_flashlight.visible = flashlight
	AudioDirector.play_sfx("flash_on" if flashlight else "flash_off", -5.0)
	flashlight_changed.emit(flashlight, battery)


func flashlight_sees(point: Vector3) -> bool:
	if not flashlight or not is_instance_valid(world) or not is_instance_valid(world.office_camera):
		return false
	var cam := world.office_camera
	var origin := cam.global_position
	var dir := point - origin
	var dist := dir.length()
	if dist < 0.4 or dist > 20.0:
		return false
	var forward := -cam.global_transform.basis.z
	return forward.normalized().dot(dir.normalized()) > 0.86


# ------------------------------------------------------------------ камеры

func open_cams() -> void:
	if powered_down:
		return
	cams_open = true
	AudioDirector.play_sfx("monitor_click", -6.0, 1.1)
	AudioDirector.play_sfx("static_burst", -16.0, 1.0)
	_apply_camera()
	cams_toggled.emit(true)


func close_cams() -> void:
	cams_open = false
	AudioDirector.play_sfx("monitor_click", -8.0, 0.9)
	if is_instance_valid(world) and is_instance_valid(world.office_camera):
		world.office_camera.current = true
	cams_toggled.emit(false)


func toggle_cams() -> void:
	if cams_open:
		close_cams()
	else:
		open_cams()


func select_cam(cam_id: String) -> void:
	if not world.cam_spots.has(cam_id):
		return
	current_cam = cam_id
	AudioDirector.play_sfx("static_burst", -18.0, 1.0)
	_apply_camera()
	cam_changed.emit(cam_id)


func cycle_cam(direction: int) -> void:
	var order: Array = world.cam_order
	if order.is_empty():
		return
	var idx: int = order.find(current_cam)
	if idx < 0:
		idx = 0
	idx = posmod(idx + direction, order.size())
	select_cam(str(order[idx]))


func _apply_camera() -> void:
	var cam := world.get_camera_view(current_cam)
	if cam == null:
		return
	for other in world.cam_spots.values():
		var c := other as Camera3D
		if is_instance_valid(c):
			c.current = false
	cam.current = true
	_feed_camera = cam


func camera_sees(point: Vector3) -> bool:
	if not cams_open:
		return false
	var cam := world.get_camera_view(current_cam)
	if cam == null:
		return false
	var dir := point - cam.global_position
	var dist := dir.length()
	if dist < 0.3 or dist > 34.0:
		return false
	var forward := -cam.global_transform.basis.z
	return forward.normalized().dot(dir.normalized()) > 0.80


func camera_id_at(point: Vector3) -> String:
	if not cams_open:
		return ""
	if camera_sees(point):
		return current_cam
	return ""


func cams_open_time() -> float:
	return _cams_open_time


# ------------------------------------------------------------------ приманка

func activate_distraction() -> bool:
	if powered_down or _distraction_cd > 0.0 or power < DISTRACTION_COST:
		AudioDirector.play_ui("deny", -5.0)
		return false
	_distraction_time = DISTRACTION_DURATION
	_distraction_cd = DISTRACTION_COOLDOWN
	drain_power(DISTRACTION_COST)
	AudioDirector.play_sfx("music_box", -5.0, 1.0)
	distraction_changed.emit(true)
	return true


func distraction_active() -> bool:
	return _distraction_time > 0.0


func distraction_cooldown() -> float:
	return _distraction_cd


# ------------------------------------------------------------------ питание

func drain_power(amount: float) -> void:
	if powered_down:
		return
	power = maxf(power - amount, 0.0)
	power_changed.emit(power, usage())
	if power <= 0.0:
		_trigger_power_fail()


func usage() -> float:
	var value := 1.0
	if door_left:
		value += DOOR_COST
	if door_right:
		value += DOOR_COST
	if cams_open:
		value += CAMS_COST
	if flashlight:
		value += FLASHLIGHT_COST
	return value


func _trigger_power_fail() -> void:
	if powered_down:
		return
	powered_down = true
	door_left = false
	door_right = false
	flashlight = false
	cams_open = false
	if is_instance_valid(_flashlight):
		_flashlight.visible = false
	AudioDirector.play_sfx("power_down", -1.0, 1.0)
	if is_instance_valid(world):
		world.set_office_lights(false)
		world.set_stage_lights(false)
		if is_instance_valid(world.office_camera):
			world.office_camera.current = true
	door_changed.emit("left", false)
	door_changed.emit("right", false)
	flashlight_changed.emit(false, battery)
	cams_toggled.emit(false)
	power_changed.emit(0.0, 1.0)
	power_failed.emit()


func reset_state() -> void:
	power = MAX_POWER
	battery = 100.0
	door_left = false
	door_right = false
	flashlight = false
	cams_open = false
	powered_down = false
	distortion = 0.0
	shake_amount = 0.0
	_cams_open_time = 0.0
	_dark_time = 0.0
	_flashlight_on_time = 0.0
	_distraction_time = 0.0
	_distraction_cd = 0.0
	current_cam = "CAM01"
	light_on = true
	if is_instance_valid(_flashlight):
		_flashlight.visible = false
	for side in _shutters.keys():
		var pivot := _shutters[side] as Node3D
		if is_instance_valid(pivot):
			pivot.scale.y = 0.02
	if is_instance_valid(world):
		world.set_office_lights(true)
		world.set_stage_lights(true)
		if is_instance_valid(world.office_camera):
			world.office_camera.current = true
	power_changed.emit(power, usage())
	door_changed.emit("left", false)
	door_changed.emit("right", false)
	flashlight_changed.emit(false, battery)


func set_drain_rate(value: float) -> void:
	drain_rate = maxf(value, 0.02)


func power_percent() -> float:
	return power


func shake(amount: float) -> void:
	shake_amount = maxf(shake_amount, amount)


func set_distortion(value: float) -> void:
	distortion = clampf(value, 0.0, 1.0)


func player_position() -> Vector3:
	if is_instance_valid(world) and is_instance_valid(world.office_camera):
		return world.office_camera.global_position
	return Vector3.ZERO


# ------------------------------------------------------------------ цикл

func _process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if powered_down:
		distortion = maxf(distortion - delta * 0.3, 0.0)
		shake_amount = maxf(shake_amount - delta * 1.4, 0.0)
		return
	# Расход питания.
	var load := usage()
	power = maxf(power - drain_rate * load * delta, 0.0)
	power_changed.emit(power, load)
	if power <= 0.0:
		_trigger_power_fail()
		return
	# Фонарь и батарея.
	if flashlight:
		_flashlight_on_time += delta
		battery = maxf(battery - delta * 2.6, 0.0)
		if battery <= 0.0:
			flashlight = false
			if is_instance_valid(_flashlight):
				_flashlight.visible = false
			AudioDirector.play_sfx("flash_off", -6.0)
			flashlight_changed.emit(false, battery)
		else:
			flashlight_changed.emit(true, battery)
	else:
		_flashlight_on_time = 0.0
		battery = minf(battery + delta * 1.1, 100.0)
	# Свет офиса: включается, если есть питание.
	var want_light := not powered_down
	if light_on != want_light:
		light_on = want_light
		if is_instance_valid(world):
			world.set_office_lights(light_on)
	# Тёмное время (для Кулисы): сколько секунд фонарь не выручал охранника.
	if flashlight:
		_dark_time = 0.0
	else:
		_dark_time += delta
	# Время в камерах (для Суфлёра / Филина).
	if cams_open:
		_cams_open_time = minf(_cams_open_time + delta, 30.0)
	else:
		_cams_open_time = maxf(_cams_open_time - delta * 2.0, 0.0)
	# Приманка.
	if _distraction_time > 0.0:
		_distraction_time -= delta
		if _distraction_time <= 0.0:
			distraction_changed.emit(false)
	_distraction_cd = maxf(_distraction_cd - delta, 0.0)
	# Двери: плавное опускание/подъём шторок.
	for side in _shutters.keys():
		var pivot := _shutters[side] as Node3D
		if not is_instance_valid(pivot):
			continue
		var target_scale := 1.0 if is_door_closed(str(side)) else 0.02
		pivot.scale.y = lerpf(pivot.scale.y, target_scale, clampf(delta * 5.5, 0.0, 1.0))
	# Помехи и тряска.
	distortion = maxf(distortion - delta * 0.22, 0.0)
	shake_amount = maxf(shake_amount - delta * 1.6, 0.0)
	# Шум камер.
	if cams_open and is_instance_valid(_cam_hum):
		if not _cam_hum.playing:
			_cam_hum.stream = AudioDirector.stream_for("static")
			_cam_hum.play()
		_cam_hum.volume_db = -24.0 + distortion * 6.0
	elif is_instance_valid(_cam_hum) and _cam_hum.playing:
		_cam_hum.stop()


func dark_time() -> float:
	return _dark_time
