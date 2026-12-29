class_name MascotRig
extends Node3D
## Риг маскота: иерархия шарниров + процедурная анимация с честным смешиванием
## состояний (idle / walk / peek / attack / down). Никаких скачков: поза каждый
## кадр интерполируется, повороты сглаживаются по углу.
##
## Если для персонажа найден исходный FBX/GLB (AssetResolver.has_model),
## вместо этой куклы используется авторская модель вместе с её скелетом.
## Эта кукла — помеченная заглушка (см. docs/03_ASSETS.md).

var profile: Dictionary = {}
var joints: Dictionary = {}
var eye_materials: Array = []
var weights: Dictionary = {"idle": 1.0, "walk": 0.0, "peek": 0.0, "attack": 0.0, "down": 0.0}
var speed := 0.0
var target_speed := 0.0

var _target_state := "idle"
var _phase := 0.0
var _walk_phase := 0.0
var _look_target := Vector3.ZERO
var _look_weight := 0.0
var _blink := 0.0
var _blink_cd := 3.0
var _attack_t := 0.0
var _scale := 1.0
var _rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}
var _jaw_open := 0.0
var _lean := 0.0
var _jitter := 0.0


func setup(p: Dictionary) -> void:
	profile = p
	_rng.seed = hash(str(p.get("id", "x")))
	_scale = float(p.get("height", 2.4)) / 2.4
	_make_materials()
	_build_body()
	set_process(true)


func _make_materials() -> void:
	var body: Color = profile.get("body_color", Color(0.8, 0.8, 0.8))
	var accent: Color = profile.get("accent_color", Color(0.5, 0.4, 0.2))
	var damaged: bool = profile.get("damaged", false)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = body
	body_mat.roughness = 0.82 if damaged else 0.34
	body_mat.metallic = 0.05
	body_mat.clearcoat_enabled = not damaged
	body_mat.clearcoat = 0.45
	body_mat.rim_enabled = true
	body_mat.rim = 0.35
	_mats["body"] = body_mat
	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = accent
	accent_mat.roughness = 0.55
	accent_mat.metallic = 0.65
	_mats["accent"] = accent_mat
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.06, 0.07)
	dark.roughness = 0.45
	dark.metallic = 0.8
	_mats["metal"] = dark
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = accent.darkened(0.35)
	cloth.roughness = 0.95
	cloth.rim_enabled = true
	cloth.rim = 0.5
	_mats["cloth"] = cloth


func _eye_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = profile.get("eye_color", Color(1, 0.7, 0.2)).darkened(0.2)
	mat.emission_enabled = true
	mat.emission = profile.get("eye_color", Color(1, 0.7, 0.2))
	mat.emission_energy_multiplier = float(profile.get("eye_energy", 2.5))
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye_materials.append(mat)
	return mat


# ------------------------------------------------------------------ сборка

func _part(parent: Node3D, size: Vector3, pos: Vector3, mat_key: String, mesh_type: String = "box") -> MeshInstance3D:
	var mesh: Mesh
	match mesh_type:
		"box":
			var b := BoxMesh.new()
			b.size = size
			mesh = b
		"sphere":
			var s := SphereMesh.new()
			s.radius = size.x
			s.height = size.x * 2.0
			s.radial_segments = 20
			s.rings = 10
			mesh = s
		"cyl":
			var c := CylinderMesh.new()
			c.top_radius = size.x
			c.bottom_radius = size.y
			c.height = size.z
			c.radial_segments = 14
			mesh = c
		"cone":
			var c2 := CylinderMesh.new()
			c2.top_radius = size.x
			c2.bottom_radius = size.y
			c2.height = size.z
			c2.radial_segments = 12
			mesh = c2
		"torus":
			var t := TorusMesh.new()
			t.inner_radius = size.x
			t.outer_radius = size.y
			t.rings = 20
			t.ring_segments = 10
			mesh = t
		_:
			var b2 := BoxMesh.new()
			b2.size = size
			mesh = b2
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mats[mat_key]
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_body() -> void:
	var w: float = float(profile.get("width", 0.86))
	var d: float = float(profile.get("depth", 0.72))
	var build: String = str(profile.get("build", "owl"))

	var hips := Node3D.new()
	hips.name = "Hips"
	hips.position = Vector3(0, 0.98 * _scale, 0)
	add_child(hips)
	joints["hips"] = hips
	_part(hips, Vector3(w * 0.72, 0.3, d * 0.72), Vector3(0, 0, 0), "body")

	var spine := Node3D.new()
	spine.name = "Spine"
	spine.position = Vector3(0, 0.16, 0)
	hips.add_child(spine)
	joints["spine"] = spine
	_part(spine, Vector3(w * 0.8, 0.34, d * 0.8), Vector3(0, 0.16, 0), "body")

	var chest := Node3D.new()
	chest.name = "Chest"
	chest.position = Vector3(0, 0.36, 0)
	spine.add_child(chest)
	joints["chest"] = chest
	_part(chest, Vector3(w, 0.46, d), Vector3(0, 0.2, 0), "body")
	# Грудная панель / акцент.
	_part(chest, Vector3(w * 0.5, 0.24, 0.05), Vector3(0, 0.24, -d * 0.52), "accent")
	if build == "bulky":
		_part(chest, Vector3(w * 0.4, 0.16, d * 0.4), Vector3(0, 0.5, 0), "accent")
	# «Сердце» — лампочка за панелью.
	var core := _part(chest, Vector3(0.06, 0.06, 0.06), Vector3(0, 0.24, -d * 0.56), "accent")
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Шея и голова.
	var neck := Node3D.new()
	neck.name = "Neck"
	neck.position = Vector3(0, 0.46, 0)
	chest.add_child(neck)
	joints["neck"] = neck
	_part(neck, Vector3(0.16, 0.16, 0.16), Vector3(0, 0.05, 0), "metal", "cyl")

	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 0.14, 0)
	neck.add_child(head)
	joints["head"] = head
	_build_head(head, build)

	# Руки.
	for side in [-1.0, 1.0]:
		var tag: String = "l" if side < 0 else "r"
		var shoulder := Node3D.new()
		shoulder.name = "Shoulder_" + tag
		shoulder.position = Vector3(side * w * 0.52, 0.36, 0)
		chest.add_child(shoulder)
		joints["arm_" + tag] = shoulder
		_part(shoulder, Vector3(0.09, 0.09, 0.09), Vector3.ZERO, "metal", "sphere")
		_part(shoulder, Vector3(0.11, 0.1, 0.5), Vector3(0, -0.24, 0), "body", "cyl")
		var elbow := Node3D.new()
		elbow.position = Vector3(0, -0.48, 0)
		shoulder.add_child(elbow)
		joints["forearm_" + tag] = elbow
		_part(elbow, Vector3(0.075, 0.075, 0.075), Vector3.ZERO, "metal", "sphere")
		_part(elbow, Vector3(0.085, 0.075, 0.44), Vector3(0, -0.22, 0), "body", "cyl")
		_part(elbow, Vector3(0.1, 0.12, 0.1), Vector3(0, -0.46, 0), "accent", "sphere")
		if build == "bulky":
			_part(shoulder, Vector3(0.19, 0.19, 0.19), Vector3(0, -0.02, 0), "accent", "sphere")

	# Ноги.
	for side in [-1.0, 1.0]:
		var tag: String = "l" if side < 0 else "r"
		var hip := Node3D.new()
		hip.name = "Hip_" + tag
		hip.position = Vector3(side * w * 0.22, -0.06, 0)
		hips.add_child(hip)
		joints["leg_" + tag] = hip
		_part(hip, Vector3(0.13, 0.12, 0.46), Vector3(0, -0.24, 0), "body", "cyl")
		var knee := Node3D.new()
		knee.position = Vector3(0, -0.46, 0)
		hip.add_child(knee)
		joints["shin_" + tag] = knee
		_part(knee, Vector3(0.08, 0.08, 0.08), Vector3.ZERO, "metal", "sphere")
		_part(knee, Vector3(0.11, 0.095, 0.44), Vector3(0, -0.22, 0), "body", "cyl")
		_part(knee, Vector3(0.24, 0.1, 0.42), Vector3(0, -0.46, -0.08), "accent")

	if build == "ballerina":
		var tutu := _part(hips, Vector3(0.62, 0.06, 0.62), Vector3(0, 0.04, 0), "cloth", "cyl")
		tutu.rotation.y = 0.0
		for i in 3:
			_part(hips, Vector3(0.5, 0.16, 0.5), Vector3(0, 0.02 + float(i) * 0.03, 0), "cloth", "cyl")
	if build == "drape":
		for i in 3:
			var width := 0.28 - float(i) * 0.04
			_part(chest, Vector3(width, 0.9, 0.06), Vector3((float(i) - 1.0) * 0.24, -0.1, -d * 0.55), "cloth")
			_part(chest, Vector3(width, 0.9, 0.06), Vector3((float(i) - 1.0) * 0.24, -0.1, d * 0.55), "cloth")
	if bool(profile.get("damaged", false)):
		_add_damage_details(chest, head)


func _build_head(head: Node3D, build: String) -> void:
	var hs: float = float(profile.get("head_scale", 1.0)) * _scale
	var eye_mat := _eye_material()
	var eye_color_mat := eye_mat
	match build:
		"owl":
			var skull := _part(head, Vector3(0.27 * hs, 0.27 * hs, 0.27 * hs), Vector3(0, 0.06, 0), "body", "sphere")
			skull.scale = Vector3(1.15, 1.0, 1.0)
			# Лицевой диск.
			var disc := _part(head, Vector3(0.23 * hs, 0.23 * hs, 0.05), Vector3(0, 0.02, -0.22 * hs), "cloth", "cyl")
			disc.rotation_degrees = Vector3(90, 0, 0)
			# Глаза.
			for side in [-1.0, 1.0]:
				var eye := _part(head, Vector3(0.072 * hs, 0.072, 0.072), Vector3(side * 0.1 * hs, 0.05, -0.26 * hs), "body", "sphere")
				eye.material_override = eye_color_mat
				eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_part(head, Vector3(0.088 * hs, 0.09, 0.03), Vector3(side * 0.1 * hs, 0.05, -0.29 * hs), "metal", "cyl").rotation_degrees = Vector3(90, 0, 0)
			# Клюв + нижняя челюсть.
			var beak := _part(head, Vector3(0.005, 0.07 * hs, 0.2 * hs), Vector3(0, -0.05, -0.3 * hs), "accent", "cone")
			beak.rotation_degrees = Vector3(-90, 0, 0)
			var jaw := Node3D.new()
			jaw.name = "Jaw"
			jaw.position = Vector3(0, -0.12 * hs, -0.08 * hs)
			head.add_child(jaw)
			joints["jaw"] = jaw
			_part(jaw, Vector3(0.05 * hs, 0.045 * hs, 0.11 * hs), Vector3(0, -0.03, -0.2 * hs), "accent", "cone").rotation_degrees = Vector3(-90, 0, 0)
			_part(jaw, Vector3(0.16 * hs, 0.07 * hs, 0.2 * hs), Vector3(0, 0, -0.14 * hs), "body")
			# Ушки-пучки.
			for side in [-1.0, 1.0]:
				var tuft := _part(head, Vector3(0.01, 0.09 * hs, 0.24 * hs), Vector3(side * 0.14 * hs, 0.26 * hs, 0.02), "body", "cone")
				tuft.rotation.z = side * 0.35
		"bulky":
			_part(head, Vector3(0.26 * hs, 0.22 * hs, 0.24 * hs), Vector3(0, 0.06, 0), "body")
			_part(head, Vector3(0.28 * hs, 0.06 * hs, 0.26 * hs), Vector3(0, 0.19 * hs, 0), "accent")
			for side in [-1.0, 1.0]:
				var eye := _part(head, Vector3(0.045 * hs, 0.045, 0.045), Vector3(side * 0.09 * hs, 0.08 * hs, -0.24 * hs), "body", "sphere")
				eye.material_override = eye_color_mat
				_part(head, Vector3(0.1 * hs, 0.03, 0.05), Vector3(side * 0.09 * hs, 0.15 * hs, -0.24 * hs), "metal")
			var jaw2 := Node3D.new()
			jaw2.name = "Jaw"
			jaw2.position = Vector3(0, -0.1 * hs, 0)
			head.add_child(jaw2)
			joints["jaw"] = jaw2
			_part(jaw2, Vector3(0.24 * hs, 0.1 * hs, 0.24 * hs), Vector3(0, -0.04, -0.02), "body")
			for i in 3:
				_part(jaw2, Vector3(0.03, 0.05, 0.03), Vector3((float(i) - 1.0) * 0.07 * hs, 0.01, -0.13 * hs), "paper")
		"slim":
			_part(head, Vector3(0.22 * hs, 0.24 * hs, 0.22 * hs), Vector3(0, 0.06, 0), "body", "sphere")
			for side in [-1.0, 1.0]:
				var eye := _part(head, Vector3(0.04 * hs, 0.04, 0.04), Vector3(side * 0.08 * hs, 0.08 * hs, -0.19 * hs), "body", "sphere")
				eye.material_override = eye_color_mat
				_part(head, Vector3(0.07 * hs, 0.09 * hs, 0.07 * hs), Vector3(side * 0.08 * hs, 0.08 * hs, -0.19 * hs), "metal", "torus").rotation_degrees = Vector3(0, 0, 0)
			var hat := _part(head, Vector3(0.15 * hs, 0.17 * hs, 0.36 * hs), Vector3(0, 0.3 * hs, 0), "cloth", "cyl")
			hat.rotation_degrees = Vector3(0, 0, 0)
			_part(head, Vector3(0.24 * hs, 0.24 * hs, 0.03), Vector3(0, 0.18 * hs, 0), "cloth", "cyl")
			var jaw3 := Node3D.new()
			jaw3.name = "Jaw"
			jaw3.position = Vector3(0, -0.1 * hs, 0)
			head.add_child(jaw3)
			joints["jaw"] = jaw3
			_part(jaw3, Vector3(0.16 * hs, 0.07 * hs, 0.16 * hs), Vector3(0, -0.02, -0.04), "body")
		"drape":
			_part(head, Vector3(0.2 * hs, 0.2 * hs, 0.2 * hs), Vector3(0, 0.06, 0), "metal", "sphere")
			var hood := _part(head, Vector3(0.02, 0.3 * hs, 0.6 * hs), Vector3(0, 0.08, 0), "cloth", "cone")
			hood.rotation_degrees = Vector3(0, 0, 0)
			for side in [-1.0, 1.0]:
				var eye := _part(head, Vector3(0.045 * hs, 0.045, 0.045), Vector3(side * 0.075 * hs, 0.06, -0.16 * hs), "body", "sphere")
				eye.material_override = eye_color_mat
				eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for i in 4:
				_part(head, Vector3(0.07, 0.6, 0.05), Vector3((float(i) - 1.5) * 0.11, -0.25, -0.1 + float(i) * 0.03), "cloth")
		"ballerina":
			_part(head, Vector3(0.24 * hs, 0.26 * hs, 0.23 * hs), Vector3(0, 0.06, 0), "body", "sphere")
			for side in [-1.0, 1.0]:
				var eye := _part(head, Vector3(0.05 * hs, 0.05, 0.05), Vector3(side * 0.085 * hs, 0.07, -0.19 * hs), "body", "sphere")
				eye.material_override = eye_color_mat
				eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_part(head, Vector3(0.05, 0.03, 0.02), Vector3(0, -0.02, -0.2 * hs), "accent")
			var crown := _part(head, Vector3(0.12 * hs, 0.14 * hs, 0.03), Vector3(0, 0.28 * hs, 0), "accent", "torus")
			crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var jaw4 := Node3D.new()
			jaw4.name = "Jaw"
			jaw4.position = Vector3(0, -0.1 * hs, 0)
			head.add_child(jaw4)
			joints["jaw"] = jaw4
			_part(jaw4, Vector3(0.14 * hs, 0.06 * hs, 0.14 * hs), Vector3(0, -0.02, -0.05), "body")
		_:
			_part(head, Vector3(0.25, 0.25, 0.25), Vector3(0, 0.06, 0), "body", "sphere")


func _add_damage_details(chest: Node3D, head: Node3D) -> void:
	# Сорванная панель, провода, сколы.
	var panel := _part(chest, Vector3(0.3, 0.2, 0.04), Vector3(0.18, 0.16, -float(profile.get("depth", 0.7)) * 0.5), "metal")
	panel.rotation.z = 0.22
	for i in 5:
		var wire := _part(chest, Vector3(0.012, 0.012, 0.3 + float(i) * 0.03), Vector3(-0.1 + float(i) * 0.06, 0.05, -float(profile.get("depth", 0.7)) * 0.52), "metal", "cyl")
		wire.rotation_degrees = Vector3(80.0 + float(i) * 9.0, float(i) * 28.0, 0.0)
	var crack := _part(head, Vector3(0.16, 0.02, 0.02), Vector3(0.05, 0.16, -0.2), "metal")
	crack.rotation.z = 0.6
	var tuft_missing := _part(head, Vector3(0.03, 0.03, 0.03), Vector3(-0.14, 0.22, -0.05), "metal", "sphere")


# ------------------------------------------------------------------ анимация

func set_state(state: String) -> void:
	if state == _target_state:
		return
	_target_state = state
	if state == "attack":
		_attack_t = 0.0


func state() -> String:
	return _target_state


func set_gait(current_speed: float) -> void:
	speed = current_speed


func set_look_at_world(world_pos: Vector3, weight: float = 1.0) -> void:
	_look_target = world_pos
	_look_weight = clampf(weight, 0.0, 1.0)


func clear_look() -> void:
	_look_weight = 0.0


func play_jumpscare() -> void:
	_target_state = "attack"
	_attack_t = 0.0
	_jitter = 1.0


func blink_now() -> void:
	_blink = 1.0


func head_world_position() -> Vector3:
	if joints.has("head"):
		return (joints["head"] as Node3D).global_position
	return global_position + Vector3(0, float(profile.get("height", 2.4)) * 0.86, 0)


func _process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if joints.is_empty():
		return
	for key in weights.keys():
		var target: float = 1.0 if key == _target_state else 0.0
		weights[key] = lerpf(float(weights[key]), target, clampf(delta * 5.5, 0.0, 1.0))
	# Частоты: спокойное дыхание + шаг.
	_phase += delta * 1.4
	_walk_phase += delta * (2.2 + speed * 2.8)
	if speed > 0.05:
		_walk_phase += delta * 2.0
	var idle: float = weights["idle"]
	var walk: float = weights["walk"]
	var peek: float = weights["peek"]
	var attack: float = weights["attack"]
	var down: float = weights["down"]
	var total := maxf(idle + walk + peek + attack + down, 0.001)
	idle /= total
	walk /= total
	peek /= total
	attack /= total
	down /= total

	# Моргание.
	_blink_cd -= delta
	if _blink_cd <= 0.0:
		_blink = 1.0
		_blink_cd = _rng.randf_range(2.5, 6.0)
	_blink = maxf(_blink - delta * 6.0, 0.0)

	# Дыхание.
	var breath := sin(_phase * 1.35) * 0.018
	var sway := sin(_phase * 0.53) * 0.02
	# Ходьба.
	var leg_swing := sin(_walk_phase) * 0.62 * walk
	var arm_swing := -sin(_walk_phase) * 0.42 * walk
	var bob := absf(sin(_walk_phase)) * 0.045 * walk

	# Наклон/осмотр.
	_lean = lerpf(_lean, peek * 1.0 + attack * 0.55, clampf(delta * 4.0, 0.0, 1.0))
	_jaw_open = lerpf(_jaw_open, attack * 1.0 + (0.05 if peek > 0.5 else 0.0), clampf(delta * 6.0, 0.0, 1.0))

	var hips := joints["hips"] as Node3D
	hips.position.y = 0.98 * _scale - down * 0.55 * _scale + bob - attack * 0.12
	hips.rotation = Vector3(-_lean * 0.16, sway, 0)

	var spine := joints["spine"] as Node3D
	spine.rotation = Vector3(breath - _lean * 0.1, sin(_phase * 0.41) * 0.03, down * 0.24)

	var chest := joints["chest"] as Node3D
	chest.rotation = Vector3(breath * 0.8 + down * 0.35 - attack * 0.18, sin(_phase * 0.37) * 0.04, 0)

	# Ноги.
	var leg_l := joints["leg_l"] as Node3D
	var leg_r := joints["leg_r"] as Node3D
	leg_l.rotation = Vector3(leg_swing - _lean * 0.1, 0, 0.03 + down * 0.15)
	leg_r.rotation = Vector3(-leg_swing - _lean * 0.1, 0, -0.03 - down * 0.15)
	var shin_l := joints["shin_l"] as Node3D
	var shin_r := joints["shin_r"] as Node3D
	shin_l.rotation = Vector3(maxf(-leg_swing, 0.0) * 1.2 + 0.05 + down * 0.5, 0, 0)
	shin_r.rotation = Vector3(maxf(leg_swing, 0.0) * 1.2 + 0.05 + down * 0.5, 0, 0)

	# Руки.
	var arm_l := joints["arm_l"] as Node3D
	var arm_r := joints["arm_r"] as Node3D
	var arm_lift := attack * 1.15
	arm_l.rotation = Vector3(arm_swing - arm_lift, sway * 1.5, 0.1 + attack * 0.35)
	arm_r.rotation = Vector3(-arm_swing - arm_lift, -sway * 1.5, -0.1 - attack * 0.35)
	var fore_l := joints["forearm_l"] as Node3D
	var fore_r := joints["forearm_r"] as Node3D
	fore_l.rotation = Vector3(-0.22 - arm_swing * 0.5 - attack * 0.9, 0, 0)
	fore_r.rotation = Vector3(-0.22 + arm_swing * 0.5 - attack * 0.9, 0, 0)

	# Голова: слежение + микро-повороты.
	var head := joints["head"] as Node3D
	var look_yaw := 0.0
	var look_pitch := 0.0
	if _look_weight > 0.01 and is_inside_tree():
		var local_target := to_local(_look_target)
		if local_target.length() > 0.4:
			look_yaw = clampf(atan2(-local_target.x, -local_target.z), -0.9, 0.9) * _look_weight
			look_pitch = clampf(atan2(local_target.y - 0.4, Vector2(local_target.x, local_target.z).length()), -0.45, 0.45) * _look_weight
	head.rotation = Vector3(
		look_pitch * -0.7 + sin(_phase * 0.61) * 0.03 * idle + down * 0.5,
		look_yaw + sin(_phase * 0.31) * 0.06 * idle,
		sin(_phase * 0.47) * 0.02 * idle + down * 0.1
	)

	# Челюсть.
	if joints.has("jaw"):
		var jaw := joints["jaw"] as Node3D
		jaw.rotation.x = -_jaw_open * 0.55
		if attack > 0.3:
			_attack_t += delta
			jaw.rotation.x = -_jaw_open * 0.55 - sin(_attack_t * 34.0) * 0.05

	# Дрожь в атаке.
	if _jitter > 0.0:
		_jitter = maxf(_jitter - delta * 0.6, 0.0)
		head.rotation.x += sin(_phase * 40.0) * 0.03 * _jitter

	# Глаза: приглушаем при простое, вспыхивают в атаке.
	var glow := 0.65 + 0.35 * sin(_phase * 1.1) + attack * 1.4
	if down > 0.5:
		glow = 0.08
	for mat in eye_materials:
		var m := mat as StandardMaterial3D
		if m == null:
			continue
		m.emission_energy_multiplier = float(profile.get("eye_energy", 2.5)) * glow


func set_eye_intensity(value: float) -> void:
	for mat in eye_materials:
		var m := mat as StandardMaterial3D
		if m == null:
			continue
		m.emission_energy_multiplier = value
