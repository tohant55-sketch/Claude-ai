class_name TheatreWorld
extends Node3D
## Театр «Полуночный»: зрительный зал, сцена, кулисы, закулисье, два коридора,
## офис охранника, 12 камер наблюдения, свет и атмосфера.
##
## Геометрия строится кодом — это даёт полный контроль над пересечениями
## (все стены и перегородки состыкованы по одной сетке 0.25 м) и не требует
## бинарных ресурсов. Если в res://assets/stage/ появятся модели — они
## подхватываются AssetResolver (см. docs/03_ASSETS.md).

const STAGE_Y := 1.15
const OFFICE_MIN := Vector3(-3.4, 0.0, -4.6)
const OFFICE_MAX := Vector3(3.4, 3.2, 2.4)
const AUD_MIN := Vector3(-9.0, 0.0, 3.0)
const AUD_MAX := Vector3(9.0, 9.0, 28.6)
const COR_X := 11.3
const COR_MIN_Z := -3.6
const COR_MAX_Z := 28.6
const BACK_MIN_Z := 28.6
const BACK_MAX_Z := 32.6
const STAGE_MIN := Vector3(-8.4, STAGE_Y, 22.5)
const STAGE_MAX := Vector3(8.4, STAGE_Y, 28.4)

var quality := 2
var nav: TheatreNav
var cam_spots: Dictionary = {}
var cam_titles: Dictionary = {}
var cam_order: Array = []
var homes: Dictionary = {}
var world_env: WorldEnvironment
var env: Environment
var office_camera: Camera3D
var menu_camera: Camera3D
var office_position := Vector3(0.0, 1.72, -2.05)
var office_light: OmniLight3D
var stage_lights: Array = []
var chandelier_light: OmniLight3D
var monitor_materials: Array = []
var curtains: Array = []
var fan_rotor: Node3D
var clock_label: Label3D
var flicker_lights: Array = []
var silhouettes: Array = []
var dust_systems: Array = []
var prop_shaft_glow: MeshInstance3D
var _mats: Dictionary = {}
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _office_lights_on := true
var _stage_on := true
var _flash_until := 0.0


func build(quality_level: int) -> void:
	quality = clampi(quality_level, 0, 3)
	_rng.seed = 77123
	_make_materials()
	_build_environment()
	_build_floors_and_ceilings()
	_build_auditorium()
	_build_stage()
	_build_corridors()
	_build_backstage()
	_build_office()
	_build_cameras()
	_build_atmosphere()
	_build_nav()
	set_process(true)


func _process(delta: float) -> void:
	_time += delta
	# Вентилятор в офисе.
	if is_instance_valid(fan_rotor):
		fan_rotor.rotation.y += delta * 6.2
	# Дыхание портьер.
	for c in curtains:
		var entry: Dictionary = c
		var node := entry["node"] as Node3D
		if is_instance_valid(node):
			var phase: float = entry["phase"]
			node.rotation.z = sin(_time * 0.55 + phase) * 0.012
			node.rotation.x = sin(_time * 0.37 + phase * 1.7) * 0.008
	# Мерцание ламп.
	for f in flicker_lights:
		var entry: Dictionary = f
		var light := entry["light"] as Light3D
		if not is_instance_valid(light):
			continue
		var base: float = entry["base"]
		var phase: float = entry["phase"]
		var mode: String = entry["mode"]
		var value := 0.88 + 0.12 * sin(_time * 11.0 + phase)
		if mode == "old":
			value *= 0.8 + 0.2 * sin(_time * 2.3 + phase) * sin(_time * 7.1 + phase)
			if _rng.randf() < delta * 0.6:
				value *= 0.25
		elif mode == "failing":
			if _rng.randf() < delta * 0.35:
				value *= 0.1
		light.light_energy = base * value
	# Статика на мониторах.
	for m in monitor_materials:
		var mat := m as StandardMaterial3D
		if mat == null:
			continue
		var off := mat.uv1_offset
		off.x = fmod(off.x + delta * 0.35, 1.0)
		off.y = fmod(off.y + delta * 0.11, 1.0)
		mat.uv1_offset = off
	# Манекены в зале — едва заметное покачивание.
	for s in silhouettes:
		var entry: Dictionary = s
		var node := entry["node"] as Node3D
		if is_instance_valid(node):
			var phase: float = entry["phase"]
			node.rotation.z = sin(_time * 0.42 + phase) * 0.035
	# Аварийная вспышка (событие).
	if _flash_until > _time:
		var t := _flash_until - _time
		if is_instance_valid(chandelier_light):
			chandelier_light.light_energy = 1.4 + sin(_time * 40.0) * 0.6
		if t < 0.05:
			_flash_until = 0.0
			if is_instance_valid(chandelier_light):
				chandelier_light.light_energy = 0.55
	# Меню-камера: медленный проезд.
	if is_instance_valid(menu_camera) and menu_camera.current:
		var t2 := _time * 0.06
		menu_camera.position = Vector3(sin(t2) * 2.6, 2.85 + sin(t2 * 1.7) * 0.18, 6.2 + cos(t2) * 1.4)
		menu_camera.look_at(Vector3(sin(t2 * 0.7) * 1.2, 2.1, 26.0), Vector3.UP)


# ------------------------------------------------------------------ материалы

func _noise_tex(seed_value: int, freq: float, normal_map: bool, strength: float = 1.0) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = freq
	noise.fractal_octaves = 4
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	tex.as_normal_map = normal_map
	tex.bump_strength = strength
	tex.generate_mipmaps = true
	return tex


func _make_materials() -> void:
	_mats["floor_aud"] = _mat("floor_aud", {
		"albedo": Color(0.17, 0.11, 0.08), "roughness": 0.52, "metallic": 0.05,
		"tex": _noise_tex(11, 0.055, false), "triplanar": 0.6, "normal": _noise_tex(12, 0.09, true, 0.7),
	})
	_mats["carpet"] = _mat("carpet", {
		"albedo": Color(0.22, 0.03, 0.05), "roughness": 0.95,
		"tex": _noise_tex(21, 0.35, false), "triplanar": 1.6,
	})
	_mats["wood_stage"] = _mat("wood_stage", {
		"albedo": Color(0.28, 0.17, 0.1), "roughness": 0.42, "metallic": 0.04,
		"tex": _noise_tex(31, 0.12, false), "triplanar": 0.5, "normal": _noise_tex(32, 0.2, true, 0.9),
	})
	_mats["wall_main"] = _mat("wall_main", {
		"albedo": Color(0.16, 0.19, 0.18), "roughness": 0.88,
		"tex": _noise_tex(41, 0.06, false), "triplanar": 0.35, "normal": _noise_tex(42, 0.14, true, 0.5),
	})
	_mats["wall_office"] = _mat("wall_office", {
		"albedo": Color(0.2, 0.22, 0.17), "roughness": 0.9,
		"tex": _noise_tex(51, 0.18, false), "triplanar": 1.1,
	})
	_mats["concrete"] = _mat("concrete", {
		"albedo": Color(0.19, 0.19, 0.2), "roughness": 0.92,
		"tex": _noise_tex(61, 0.08, false), "triplanar": 0.4, "normal": _noise_tex(62, 0.25, true, 0.7),
	})
	_mats["ceiling"] = _mat("ceiling", {
		"albedo": Color(0.11, 0.11, 0.12), "roughness": 0.95,
		"tex": _noise_tex(71, 0.05, false), "triplanar": 0.3,
	})
	_mats["brass"] = _mat("brass", {
		"albedo": Color(0.55, 0.42, 0.16), "roughness": 0.32, "metallic": 0.95,
	})
	_mats["wood_dark"] = _mat("wood_dark", {
		"albedo": Color(0.14, 0.09, 0.055), "roughness": 0.5,
		"tex": _noise_tex(81, 0.14, false), "triplanar": 0.7,
	})
	_mats["velvet"] = _mat("velvet", {
		"albedo": Color(0.3, 0.03, 0.06), "roughness": 0.94, "rim": true, "rim_amount": 0.7,
		"tex": _noise_tex(91, 0.5, false), "triplanar": 2.2,
	})
	_mats["velvet_dark"] = _mat("velvet_dark", {
		"albedo": Color(0.15, 0.015, 0.03), "roughness": 0.96, "rim": true, "rim_amount": 0.5,
		"tex": _noise_tex(92, 0.4, false), "triplanar": 1.8,
	})
	_mats["seat"] = _mat("seat", {
		"albedo": Color(0.24, 0.04, 0.07), "roughness": 0.9,
		"tex": _noise_tex(101, 0.6, false), "triplanar": 2.6,
	})
	_mats["black_metal"] = _mat("black_metal", {
		"albedo": Color(0.06, 0.065, 0.07), "roughness": 0.42, "metallic": 0.82,
	})
	_mats["dark_metal"] = _mat("dark_metal", {
		"albedo": Color(0.12, 0.125, 0.13), "roughness": 0.55, "metallic": 0.7,
	})
	_mats["plastic"] = _mat("plastic", {
		"albedo": Color(0.28, 0.27, 0.24), "roughness": 0.6,
	})
	_mats["plastic_dark"] = _mat("plastic_dark", {
		"albedo": Color(0.09, 0.09, 0.095), "roughness": 0.66,
	})
	_mats["paper"] = _mat("paper", {
		"albedo": Color(0.78, 0.75, 0.66), "roughness": 0.88,
	})
	_mats["silhouette"] = _mat("silhouette", {
		"albedo": Color(0.03, 0.03, 0.035), "roughness": 1.0,
	})
	_mats["screen"] = _mat("screen", {
		"albedo": Color(0.1, 0.16, 0.1), "roughness": 0.25, "emission": Color(0.35, 0.62, 0.38),
		"emission_energy": 1.25, "tex": _noise_tex(111, 0.9, false), "uv_scale": Vector2(1.0, 1.0),
	})
	_mats["led_red"] = _mat("led_red", {
		"albedo": Color(0.4, 0.03, 0.03), "emission": Color(1.0, 0.12, 0.1), "emission_energy": 4.5,
	})
	_mats["sign_exit"] = _mat("sign_exit", {
		"albedo": Color(0.05, 0.2, 0.07), "emission": Color(0.2, 1.0, 0.35), "emission_energy": 2.4,
	})
	_mats["lamp_warm"] = _mat("lamp_warm", {
		"albedo": Color(0.9, 0.72, 0.45), "emission": Color(1.0, 0.72, 0.4), "emission_energy": 2.6,
	})
	_mats["stone"] = _mat("stone", {
		"albedo": Color(0.2, 0.19, 0.18), "roughness": 0.85,
		"tex": _noise_tex(121, 0.2, false), "triplanar": 0.8,
	})
	_mats["glass"] = _mat("glass", {
		"albedo": Color(0.06, 0.09, 0.1), "roughness": 0.12, "metallic": 0.4,
	})
	_mats["gold_trim"] = _mat("gold_trim", {
		"albedo": Color(0.45, 0.35, 0.15), "roughness": 0.4, "metallic": 0.9,
	})


func _mat(key: String, params: Dictionary) -> StandardMaterial3D:
	if _mats.has(key) and _mats[key] is StandardMaterial3D:
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.albedo_color = params.get("albedo", Color(0.5, 0.5, 0.5))
	m.roughness = params.get("roughness", 0.8)
	m.metallic = params.get("metallic", 0.0)
	if params.has("emission"):
		m.emission_enabled = true
		m.emission = params["emission"]
		m.emission_energy_multiplier = params.get("emission_energy", 1.0)
	if params.has("tex"):
		m.albedo_texture = params["tex"]
		if params.get("triplanar", 0.0) > 0.0:
			m.uv1_triplanar = true
			var s: float = params["triplanar"]
			m.uv1_scale = Vector3(s, s, s)
		else:
			m.uv1_scale = Vector3(2.0, 2.0, 2.0)
	if params.has("normal"):
		m.normal_enabled = true
		m.normal_texture = params["normal"]
		m.normal_scale = 1.0
	if params.get("rim", false):
		m.rim_enabled = true
		m.rim = 0.6
		m.rim_tint = 0.4
	m.cull_mode = BaseMaterial3D.CULL_BACK
	return m


# ------------------------------------------------------------------ окружение

func _build_environment() -> void:
	world_env = WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.012, 0.017)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.14, 0.17, 0.24)
	env.ambient_light_energy = 0.28
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.18
	env.glow_hdr_threshold = 1.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = Color(0.16, 0.17, 0.21)
	env.fog_light_energy = 0.5
	env.fog_density = 0.006
	env.fog_aerial_perspective = 0.3
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.92
	if quality >= 1:
		env.ssao_enabled = true
		env.ssao_radius = 1.2
		env.ssao_intensity = 1.6
	if quality >= 2:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.008
		env.volumetric_fog_albedo = Color(0.6, 0.62, 0.7)
		env.volumetric_fog_emission = Color(0.05, 0.05, 0.07)
		env.volumetric_fog_emission_energy = 0.4
		env.volumetric_fog_length = 42.0
		env.volumetric_fog_anisotropy = 0.35
	if quality >= 3:
		env.sdfgi_enabled = true
		env.sdfgi_cascades = 4
		env.sdfgi_max_distance = 60.0
		env.ssr_enabled = true
	world_env.environment = env
	add_child(world_env)


# ------------------------------------------------------------------ помощники

func _box(pos: Vector3, size: Vector3, mat_key: String, parent: Node3D = null, node_name: String = "") -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mats[mat_key]
	mi.position = pos
	if node_name != "":
		mi.name = node_name
	(mi as Node3D).set_meta("auto", true)
	if parent == null:
		add_child(mi)
	else:
		parent.add_child(mi)
	return mi


func _plane(pos: Vector3, size: Vector2, mat_key: String, parent: Node3D = null) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mats[mat_key]
	mi.position = pos
	if parent == null:
		add_child(mi)
	else:
		parent.add_child(mi)
	return mi


func _cyl(pos: Vector3, radius: float, height: float, mat_key: String, parent: Node3D = null, segments: int = 16) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 2
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mats[mat_key]
	mi.position = pos
	if parent == null:
		add_child(mi)
	else:
		parent.add_child(mi)
	return mi


func _sphere(pos: Vector3, radius: float, mat_key: String, parent: Node3D = null) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 20
	mesh.rings = 10
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mats[mat_key]
	mi.position = pos
	if parent == null:
		add_child(mi)
	else:
		parent.add_child(mi)
	return mi


func _label3d(pos: Vector3, text: String, size: int, color: Color, parent: Node3D = null, pixel: float = 0.006) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 0
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.position = pos
	l.double_sided = true
	l.no_depth_test = false
	if parent == null:
		add_child(l)
	else:
		parent.add_child(l)
	return l


func _omni(pos: Vector3, color: Color, energy: float, light_range: float, shadow: bool = true, parent: Node3D = null) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.4
	l.shadow_enabled = shadow
	l.light_volumetric_fog_energy = 0.8
	l.position = pos
	if parent == null:
		add_child(l)
	else:
		parent.add_child(l)
	return l


func _spot(pos: Vector3, target: Vector3, color: Color, energy: float, light_range: float, angle: float, shadow: bool = true) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.spot_range = light_range
	l.spot_angle = angle
	l.spot_angle_attenuation = 0.9
	l.spot_attenuation = 1.2
	l.shadow_enabled = shadow
	l.shadow_bias = 0.04
	l.light_volumetric_fog_energy = 1.4
	add_child(l)
	l.global_position = pos
	l.look_at(target, Vector3.UP)
	return l


# ------------------------------------------------------------------ полы/потолки

func _build_floors_and_ceilings() -> void:
	# Зрительный зал.
	_plane(Vector3(0, 0, 15.8), Vector2(18.0, 25.6), "floor_aud")
	_plane(Vector3(0, 0.01, 15.8), Vector2(4.2, 25.6), "carpet")
	_box(Vector3(0, 9.05, 15.8), Vector3(18.0, 0.3, 25.6), "ceiling")
	# Коридоры.
	for side in [-1.0, 1.0]:
		_plane(Vector3(side * COR_X, 0, 12.5), Vector2(3.4, 32.2), "concrete")
		_box(Vector3(side * COR_X, 3.62, 12.5), Vector3(3.4, 0.24, 32.2), "ceiling")
	# Переходы к офису (с торцевыми стенами, иначе получались проёмы в пустоту).
	for side in [-1.0, 1.0]:
		_plane(Vector3(side * 6.5, 0, -1.7), Vector2(6.2, 3.8), "concrete")
		_box(Vector3(side * 6.5, 3.24, -1.7), Vector3(6.2, 0.24, 3.8), "ceiling")
		_box(Vector3(side * 6.5, 1.62, -3.75), Vector3(6.2, 3.24, 0.28), "concrete")
		_box(Vector3(side * 6.5, 1.62, 0.35), Vector3(6.2, 3.24, 0.28), "concrete")
		# Плинтус перехода.
		_box(Vector3(side * 6.5, 0.12, -3.6), Vector3(6.0, 0.24, 0.05), "wood_dark")
	# Закулисье.
	_plane(Vector3(0, 0, 30.6), Vector2(26.0, 4.0), "concrete")
	_box(Vector3(0, 6.55, 30.6), Vector3(26.0, 0.3, 4.0), "ceiling")
	# Офис.
	_plane(Vector3(0, 0, -1.1), Vector2(6.8, 7.0), "carpet")
	_box(Vector3(0, 3.28, -1.1), Vector3(6.8, 0.24, 7.0), "ceiling")


# ------------------------------------------------------------------ зал

func _build_auditorium() -> void:
	# Стены зала (толщина 0.3).
	_box(Vector3(0, 4.5, 3.15), Vector3(18.0, 9.0, 0.3), "wall_main")             # задняя стена
	_box(Vector3(0, 4.5, 28.45), Vector3(18.0, 9.0, 0.3), "wall_main")            # стена за сценой
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 8.85, 4.5, 15.8), Vector3(0.3, 9.0, 25.6), "wall_main")
	# Плинтус и лепнина.
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 8.6, 0.22, 15.8), Vector3(0.22, 0.44, 25.4), "wood_dark")
		_box(Vector3(side * 8.62, 7.6, 15.8), Vector3(0.3, 0.35, 25.4), "gold_trim")
	_box(Vector3(0, 7.75, 3.4), Vector3(17.6, 0.4, 0.3), "gold_trim")
	# Балкон-парапет в глубине зала.
	_box(Vector3(0, 4.2, 6.6), Vector3(17.4, 0.35, 1.4), "wood_dark")
	_box(Vector3(0, 4.65, 6.6), Vector3(17.4, 0.5, 0.12), "gold_trim")
	for i in 9:
		var x := -7.6 + i * 1.9
		_cyl(Vector3(x, 4.55, 6.6), 0.06, 0.9, "gold_trim")
	# Боковые двери зала (декор, заперты).
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 8.68, 1.6, 8.0), Vector3(0.12, 3.2, 1.6), "wood_dark")
		_box(Vector3(side * 8.6, 3.3, 8.0), Vector3(0.2, 0.16, 1.9), "gold_trim")
		_label3d(Vector3(side * 8.58, 3.72, 8.0), "СЛУЖЕБНЫЙ ВХОД", 28, Color(0.7, 0.66, 0.55), null, 0.008)
	# Проходы между рядами.
	for x in [-2.6, 2.6]:
		_box(Vector3(x, 0.02, 12.6), Vector3(0.9, 0.04, 15.4), "carpet")
	# Кресла: 3 блока.
	var transforms := []
	var backs := []
	for block in [-1, 0, 1]:
		var block_x: float = float(block) * 5.9
		for row in 10:
			for seat in 5:
				var x := block_x + (float(seat) - 2.0) * 0.92
				var z := 5.4 + float(row) * 1.5
				if block == 0 and row > 7:
					continue
				transforms.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.44, z)))
				backs.append(Transform3D(Basis(Vector3.RIGHT, -0.13), Vector3(x, 0.86, z + 0.24)))
	_add_multimesh(transforms, Vector3(0.86, 0.16, 0.8), "seat", "SeatBases")
	_add_multimesh(backs, Vector3(0.86, 0.82, 0.16), "seat", "SeatBacks")
	# Одинокие фигуры в креслах (манекены-статисты).
	var rng := RandomNumberGenerator.new()
	rng.seed = 514
	for i in 11:
		var holder := Node3D.new()
		holder.position = Vector3(rng.randf_range(-7.6, 7.6), 0.0, rng.randf_range(5.0, 18.5))
		if absf(holder.position.x) < 2.2:
			holder.position.x += 3.0 * sign(holder.position.x + 0.01)
		add_child(holder)
		_cyl(Vector3(0, 0.62, 0), 0.24, 1.1, "silhouette", holder, 10)
		_sphere(Vector3(0.0, 1.32, 0.0), 0.17, "silhouette", holder)
		silhouettes.append({"node": holder, "phase": rng.randf_range(0.0, 10.0)})
	# Люстра.
	var chandelier := Node3D.new()
	chandelier.position = Vector3(0, 7.2, 11.5)
	add_child(chandelier)
	var torus := TorusMesh.new()
	torus.inner_radius = 1.1
	torus.outer_radius = 1.45
	torus.rings = 24
	torus.ring_segments = 12
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	ring.material_override = _mats["brass"]
	chandelier.add_child(ring)
	_cyl(Vector3(0, 0.85, 0), 0.03, 1.8, "brass", chandelier, 8)
	for i in 10:
		var a := TAU * float(i) / 10.0
		var px := cos(a) * 1.28
		var pz := sin(a) * 1.28
		_sphere(Vector3(px, 0.18, pz), 0.07, "lamp_warm", chandelier)
	chandelier_light = _omni(Vector3(0, 0.2, 0), Color(1.0, 0.78, 0.5), 0.55, 16.0, true, chandelier)
	flicker_lights.append({"light": chandelier_light, "base": 0.55, "phase": 1.2, "mode": "old"})
	# Настенные бра по залу.
	for side in [-1.0, 1.0]:
		for i in 5:
			var z := 5.5 + float(i) * 4.8
			var p := Vector3(side * 8.55, 3.4, z)
			_cyl(p, 0.09, 0.5, "brass", null, 8)
			_sphere(p + Vector3(-side * 0.12, 0.28, 0), 0.09, "lamp_warm")
			var l := _omni(p + Vector3(-side * 0.4, 0.2, 0), Color(1.0, 0.7, 0.42), 0.5, 6.5, false)
			flicker_lights.append({"light": l, "base": 0.5, "phase": float(i) * 1.7 + side, "mode": "soft"})


func _add_multimesh(transforms: Array, size: Vector3, mat_key: String, node_name: String) -> void:
	if transforms.is_empty():
		return
	var box := BoxMesh.new()
	box.size = size
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = _mats[mat_key]
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mmi)


# ------------------------------------------------------------------ сцена

func _build_stage() -> void:
	# Подиум.
	_box(Vector3(0, STAGE_Y * 0.5, 25.45), Vector3(16.8, STAGE_Y, 5.9), "wood_dark")
	_box(Vector3(0, STAGE_Y + 0.02, 25.45), Vector3(16.8, 0.06, 5.9), "wood_stage")
	# Ступени по центру: шаг 0.4 м при глубине 0.36 — без взаимных пересечений.
	for i in 4:
		var h := STAGE_Y * float(i + 1) / 4.0
		var z := 22.55 - float(4 - i) * 0.4
		_box(Vector3(0, h * 0.5, z), Vector3(4.6, h, 0.36), "stone")
	# Портал: колонны и арка.
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 8.2, 4.6, 22.3), Vector3(0.7, 9.2, 0.9), "wall_main")
		_box(Vector3(side * 8.2, 8.95, 22.3), Vector3(0.95, 0.4, 1.1), "gold_trim")
		_box(Vector3(side * 8.2, 0.35, 22.3), Vector3(0.95, 0.7, 1.1), "gold_trim")
	_box(Vector3(0, 8.6, 22.3), Vector3(16.4, 1.0, 0.9), "wall_main")
	_box(Vector3(0, 8.15, 22.3), Vector3(16.4, 0.24, 0.95), "gold_trim")
	# Название театра на портале.
	_label3d(Vector3(0, 8.62, 21.82), "ПОЛУНОЧНЫЙ", 90, Color(0.86, 0.72, 0.42), null, 0.0075)
	# Занавес: антрактный (свод) и кулисы.
	_box(Vector3(0, 8.0, 22.05), Vector3(15.6, 1.3, 0.22), "velvet")
	var drape_l := Node3D.new()
	drape_l.position = Vector3(-7.4, 4.4, 22.1)
	add_child(drape_l)
	_box(Vector3(0, 0, 0), Vector3(2.4, 7.4, 0.16), "velvet", drape_l)
	curtains.append({"node": drape_l, "phase": 0.4})
	var drape_r := Node3D.new()
	drape_r.position = Vector3(7.4, 4.4, 22.1)
	add_child(drape_r)
	_box(Vector3(0, 0, 0), Vector3(2.4, 7.4, 0.16), "velvet", drape_r)
	curtains.append({"node": drape_r, "phase": 2.1})
	# Кулисы (вертикальные полосы).
	for side in [-1.0, 1.0]:
		for i in 3:
			var x := side * (6.6 + float(i) * 0.9)
			var z := 23.0 + float(i) * 1.2
			var c := Node3D.new()
			c.position = Vector3(x, 4.2, z)
			add_child(c)
			_box(Vector3(0, 0, 0), Vector3(0.9, 8.0, 0.12), "velvet_dark", c)
			curtains.append({"node": c, "phase": float(i) * 1.3 + side * 0.7})
	# Задник-декорация: ночной лес (тёмные силуэты деревьев) + луна.
	_box(Vector3(0, 4.4, 28.15), Vector3(16.6, 8.8, 0.2), "velvet_dark")
	var moon := _cyl(Vector3(2.6, 6.2, 28.0), 1.15, 0.06, "paper")
	moon.rotation_degrees = Vector3(90, 0, 0)
	for i in 7:
		var x := -7.0 + float(i) * 2.3
		var h := 3.2 + float(i % 3) * 1.1
		_box(Vector3(x, h * 0.5 + 0.4, 27.95), Vector3(0.5, h, 0.12), "black_metal")
		_box(Vector3(x, h + 0.9, 27.95), Vector3(2.0, 1.4, 0.12), "black_metal")
	# Рампы (footlights).
	for i in 9:
		var x := -6.6 + float(i) * 1.65
		_sphere(Vector3(x, STAGE_Y + 0.12, 22.75), 0.075, "lamp_warm")
	var foot := _omni(Vector3(0, STAGE_Y + 0.3, 22.8), Color(1.0, 0.62, 0.32), 1.1, 9.0, false)
	flicker_lights.append({"light": foot, "base": 1.1, "phase": 3.3, "mode": "soft"})
	# Прожекторы сверху.
	stage_lights.clear()
	for i in 3:
		var x := -4.6 + float(i) * 4.6
		var s := _spot(Vector3(x, 8.2, 20.2), Vector3(x * 0.7, STAGE_Y + 0.8, 25.6), Color(0.95, 0.86, 0.72), 6.5, 18.0, 22.0)
		stage_lights.append(s)
	var rim := _spot(Vector3(0, 8.4, 27.8), Vector3(0, STAGE_Y, 24.0), Color(0.55, 0.68, 1.0), 3.6, 20.0, 26.0)
	stage_lights.append(rim)
	# Театральные тросы и колосники.
	for i in 5:
		var x := -6.0 + float(i) * 3.0
		_box(Vector3(x, 8.55, 25.5), Vector3(0.06, 0.9, 0.06), "black_metal")
	# Стойки с реквизитом на сцене.
	_box(Vector3(-7.4, STAGE_Y + 0.45, 27.2), Vector3(1.1, 0.9, 0.9), "wood_dark")
	_box(Vector3(6.9, STAGE_Y + 0.35, 27.4), Vector3(0.8, 0.7, 0.8), "wood_dark")
	_box(Vector3(6.9, STAGE_Y + 0.78, 27.4), Vector3(0.5, 0.16, 0.5), "paper")
	# Пюпитр суфлёра у рампы.
	_box(Vector3(-3.9, STAGE_Y + 0.55, 23.2), Vector3(0.5, 1.1, 0.4), "black_metal")


# ------------------------------------------------------------------ коридоры

func _build_corridors() -> void:
	for side in [-1.0, 1.0]:
		var x: float = side * COR_X
		# Внешняя стена.
		_box(Vector3(side * 12.85, 1.8, 12.5), Vector3(0.3, 3.6, 32.2), "concrete")
		# Внутренняя стена, отделяющая зал.
		_box(Vector3(side * 9.45, 1.8, 16.2), Vector3(0.3, 3.6, 26.0), "concrete")
		_box(Vector3(side * 9.45, 1.8, 1.2), Vector3(0.3, 3.6, 4.6), "concrete")
		# Торец коридора.
		_box(Vector3(x, 1.8, COR_MAX_Z + 0.1), Vector3(3.4, 3.6, 0.3), "concrete")
		# Трубы под потолком и кабели.
		for i in 2:
			var pipe := _cyl(Vector3(x + float(i - 1) * 0.55, 3.28, 12.5), 0.09, 31.0, "dark_metal", null, 10)
			pipe.rotation_degrees = Vector3(90, 0, 0)
		# Братья-светильники.
		for i in 6:
			var z := 0.4 + float(i) * 5.0
			var p := Vector3(x + side * -1.3, 3.0, z)
			_box(p, Vector3(0.3, 0.1, 0.7), "dark_metal")
			var tube := _box(Vector3(x + side * -1.3, 2.86, z), Vector3(0.24, 0.07, 0.6), "lamp_warm")
			tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var l := _omni(p + Vector3(0, -0.35, 0), Color(0.78, 0.86, 1.0), 0.55, 5.6, false)
			flicker_lights.append({"light": l, "base": 0.55, "phase": float(i) * 2.3 + side, "mode": "failing" if i == 4 else "soft"})
		# Выход.
		_box(Vector3(x + side * -1.42, 2.35, 27.4), Vector3(0.06, 0.34, 0.7), "sign_exit")
		_label3d(Vector3(x + side * -1.44, 2.35, 27.4), "ВЫХОД", 40, Color(0.6, 1.0, 0.7), null, 0.006)
		# Хлам: ящики, стремянка, бочка.
		_box(Vector3(x + side * 0.9, 0.35, 6.2), Vector3(0.8, 0.7, 0.8), "wood_dark")
		_box(Vector3(x + side * 0.9, 0.88, 6.2), Vector3(0.6, 0.36, 0.6), "wood_dark")
		var barrel := _cyl(Vector3(x + side * 1.0, 0.5, 15.6), 0.34, 1.0, "dark_metal", null, 14)
		barrel.rotation_degrees = Vector3(0, 0, 0)
		# Постеры на стене.
		_box(Vector3(x + side * -1.02, 2.0, 10.4), Vector3(0.04, 0.9, 0.65), "paper")
		_box(Vector3(x + side * -1.02, 2.0, 20.8), Vector3(0.04, 1.1, 0.8), "paper")
		_label3d(Vector3(x + side * -1.06, 2.0, 20.8), "СЕГОДНЯ\n«ПОЛУНОЧНЫЙ\nПРИЁМ»", 34, Color(0.24, 0.22, 0.2), null, 0.004)
		# Петли и щиток.
		_box(Vector3(x + side * -1.05, 1.5, 1.2), Vector3(0.06, 0.8, 0.6), "dark_metal")
		# Камера-корпус на стене.
		var housing := _cyl(Vector3(x + side * 1.05, 2.9, 4.4), 0.11, 0.36, "plastic_dark", null, 10)
		housing.rotation_degrees = Vector3(0, 0, 90)
		_sphere(Vector3(x + side * 1.05, 2.9, 4.24), 0.035, "led_red")


# ------------------------------------------------------------------ закулисье

func _build_backstage() -> void:
	_box(Vector3(0, 3.25, 32.45), Vector3(26.0, 6.5, 0.3), "concrete")
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 12.85, 3.25, 30.6), Vector3(0.3, 6.5, 4.0), "concrete")
	# Старая стена за сценой.
	_box(Vector3(0, 3.2, 28.55), Vector3(1.6, 6.4, 0.4), "wall_main")
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 11.8, 3.2, 28.55), Vector3(2.2, 6.4, 0.4), "wall_main")
	# Проходы из коридоров в закулисье.
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 9.6, 3.6, 28.7), Vector3(0.4, 0.6, 0.4), "wall_main")
	# Канаты, противовесы, мешки с песком.
	for i in 4:
		var x := -5.5 + float(i) * 3.6
		_box(Vector3(x, 5.4, 30.4), Vector3(0.06, 2.2, 0.06), "black_metal")
		_box(Vector3(x, 4.25, 30.4), Vector3(0.4, 0.5, 0.3), "dark_metal")
	# Реквизит.
	_box(Vector3(-6.8, 0.5, 31.2), Vector3(1.6, 1.0, 1.1), "wood_dark")
	_box(Vector3(-4.6, 0.35, 31.6), Vector3(1.0, 0.7, 0.9), "wood_dark")
	_box(Vector3(4.2, 0.4, 31.4), Vector3(1.2, 0.8, 1.0), "wood_dark")
	_box(Vector3(0.4, 0.3, 31.8), Vector3(0.9, 0.6, 0.8), "wood_dark")
	# Клетка Примы.
	var cage := Node3D.new()
	cage.position = Vector3(COR_X, 0, 30.6)
	add_child(cage)
	_box(Vector3(0, 0.06, 0), Vector3(2.2, 0.12, 2.2), "dark_metal", cage)
	for i in 4:
		var a := TAU * float(i) / 4.0
		_cyl(Vector3(cos(a) * 1.05, 1.4, sin(a) * 1.05), 0.05, 2.8, "brass", cage, 8)
	_box(Vector3(0, 2.85, 0), Vector3(2.3, 0.12, 2.3), "brass", cage)
	for i in 6:
		var x := -0.9 + float(i) * 0.36
		_box(Vector3(x, 1.4, 1.0), Vector3(0.03, 2.7, 0.03), "brass", cage)
	_label3d(Vector3(0, 3.15, 0), "ПРИМА", 44, Color(0.8, 0.74, 0.6), cage, 0.006)
	var cage_light := _omni(Vector3(COR_X, 2.6, 30.6), Color(0.9, 0.86, 0.95), 1.2, 6.0, true)
	flicker_lights.append({"light": cage_light, "base": 1.2, "phase": 5.1, "mode": "soft"})
	# Ниша повреждённого Филина (левая сторона закулисья).
	_box(Vector3(-COR_X, 0.02, 30.6), Vector3(2.4, 0.04, 2.4), "concrete")
	_box(Vector3(-COR_X, 1.4, 31.9), Vector3(2.6, 2.8, 0.2), "wall_main")
	for side in [-1.0, 1.0]:
		_box(Vector3(-COR_X + side * 1.3, 1.4, 30.6), Vector3(0.2, 2.8, 2.6), "wall_main")
	_box(Vector3(-COR_X, 2.75, 30.6), Vector3(2.8, 0.2, 2.6), "wall_main")
	_label3d(Vector3(-COR_X, 2.95, 31.5), "СПИСАН", 34, Color(0.7, 0.2, 0.16), null, 0.006)
	# Зеркало и гримёрка.
	_box(Vector3(-1.8, 1.1, 32.2), Vector3(2.6, 0.1, 0.7), "wood_dark")
	_box(Vector3(-1.8, 2.2, 32.3), Vector3(2.4, 1.6, 0.08), "glass")
	for i in 5:
		_sphere(Vector3(-2.8 + float(i) * 0.5, 1.28, 32.1), 0.09, "lamp_warm")
	var makeup_light := _omni(Vector3(-1.8, 2.4, 31.6), Color(1.0, 0.86, 0.7), 1.4, 7.0, true)
	flicker_lights.append({"light": makeup_light, "base": 1.4, "phase": 2.7, "mode": "soft"})
	# Пыльные костюмы на вешалках.
	for i in 6:
		var x := 1.2 + float(i) * 0.55
		_box(Vector3(x, 1.85, 32.2), Vector3(0.06, 1.7, 0.06), "dark_metal")
		_box(Vector3(x, 1.2, 32.2), Vector3(0.5, 1.2, 0.3), "velvet_dark")


# ------------------------------------------------------------------ офис

func _build_office() -> void:
	var w := 3.4
	# Пол и потолок уже созданы. Стены с проёмами под двери.
	# Задняя стена (за спиной охранника).
	_box(Vector3(0, 1.6, 2.55), Vector3(6.8, 3.2, 0.3), "wall_office")
	# Передняя стена (с мониторами) — с окном-нишей.
	_box(Vector3(0, 1.6, -4.75), Vector3(6.8, 3.2, 0.3), "wall_office")
	# Боковые стены: сегменты вокруг проёмов (ширина проёма 1.9, z от -2.65 до -0.75).
	for side in [-1.0, 1.0]:
		var x: float = side * w
		_box(Vector3(x, 1.6, -3.95), Vector3(0.3, 3.2, 1.6), "wall_office")
		_box(Vector3(x, 1.6, 0.9), Vector3(0.3, 3.2, 3.0), "wall_office")
		_box(Vector3(x, 2.85, -1.7), Vector3(0.3, 0.7, 1.9), "wall_office")
		# Наличники.
		_box(Vector3(x - side * 0.02, 1.35, -2.62), Vector3(0.1, 2.7, 0.12), "wood_dark")
		_box(Vector3(x - side * 0.02, 1.35, -0.78), Vector3(0.1, 2.7, 0.12), "wood_dark")
		_box(Vector3(x - side * 0.02, 2.66, -1.7), Vector3(0.1, 0.14, 1.9), "wood_dark")
	# Стол.
	_box(Vector3(0, 0.74, -3.0), Vector3(4.6, 0.1, 1.3), "wood_dark")
	for sx in [-2.1, 2.1]:
		for sz in [-3.55, -2.45]:
			_box(Vector3(sx, 0.37, sz), Vector3(0.1, 0.74, 0.1), "dark_metal")
	# Три монитора.
	var mon_positions := [Vector3(-1.35, 1.32, -3.55), Vector3(0.0, 1.38, -3.55), Vector3(1.35, 1.32, -3.55)]
	for i in 3:
		var pos: Vector3 = mon_positions[i]
		_box(pos + Vector3(0, 0, 0.1), Vector3(1.05, 0.86, 0.55), "plastic_dark")
		var screen_mat := StandardMaterial3D.new()
		screen_mat.albedo_color = Color(0.08, 0.12, 0.09)
		screen_mat.emission_enabled = true
		screen_mat.emission = Color(0.42, 0.66, 0.42)
		screen_mat.emission_energy_multiplier = 1.1
		screen_mat.albedo_texture = _noise_tex(200 + i, 0.85, false)
		screen_mat.uv1_scale = Vector3(1.0, 1.0, 1.0)
		screen_mat.uv1_offset = Vector3(_rng.randf(), _rng.randf(), 0)
		screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		monitor_materials.append(screen_mat)
		var quad := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.86, 0.66)
		quad.mesh = qm
		quad.material_override = screen_mat
		quad.position = pos + Vector3(0, 0, -0.2)
		add_child(quad)
		# Цоколь монитора.
		_box(pos + Vector3(0, -0.5, 0.16), Vector3(0.4, 0.18, 0.4), "plastic_dark")
		_box(pos + Vector3(0, -0.37, 0.18), Vector3(0.14, 0.22, 0.14), "plastic")
	# Клавиатура, мышь, чашка, бумаги.
	_box(Vector3(0, 0.81, -2.55), Vector3(1.15, 0.05, 0.36), "plastic")
	_box(Vector3(1.0, 0.81, -2.5), Vector3(0.16, 0.05, 0.24), "plastic")
	_cyl(Vector3(-1.9, 0.86, -2.6), 0.08, 0.14, "paper", null, 12)
	_box(Vector3(1.9, 0.8, -3.0), Vector3(0.5, 0.03, 0.7), "paper")
	_box(Vector3(1.86, 0.82, -3.02), Vector3(0.46, 0.02, 0.66), "paper")
	# Кресло охранника.
	_box(Vector3(0, 0.46, -1.55), Vector3(0.85, 0.16, 0.85), "plastic_dark")
	_box(Vector3(0, 1.05, -1.1), Vector3(0.85, 0.95, 0.14), "plastic_dark")
	_cyl(Vector3(0, 0.22, -1.55), 0.09, 0.44, "dark_metal", null, 10)
	# Панель управления дверями (справа от стола).
	for i in 2:
		var side: float = -1.0 if i == 0 else 1.0
		var px: float = side * 2.35
		_box(Vector3(px, 1.05, -3.62), Vector3(0.5, 0.62, 0.16), "dark_metal")
		_box(Vector3(px, 1.18, -3.52), Vector3(0.16, 0.1, 0.06), "led_red")
		_box(Vector3(px, 0.92, -3.52), Vector3(0.34, 0.08, 0.05), "paper")
	# Фонарь на столе.
	_cyl(Vector3(-2.35, 0.83, -2.35), 0.06, 0.24, "black_metal", null, 12)
	_sphere(Vector3(-2.35, 0.95, -2.35), 0.07, "lamp_warm")
	# Шкаф с бумагами и доска с расписанием.
	_box(Vector3(-2.95, 1.1, 0.4), Vector3(0.6, 2.2, 1.2), "dark_metal")
	_box(Vector3(2.8, 1.2, 1.9), Vector3(1.5, 1.0, 0.1), "wood_dark")
	for i in 4:
		_box(Vector3(2.8, 1.42 - float(i) * 0.2, 1.96), Vector3(1.3, 0.12, 0.02), "paper")
	# Лампы офиса.
	_box(Vector3(0, 3.12, -1.1), Vector3(2.4, 0.08, 0.6), "plastic")
	_box(Vector3(0, 3.05, -1.1), Vector3(2.2, 0.05, 0.5), "lamp_warm")
	office_light = _omni(Vector3(0, 2.85, -1.1), Color(1.0, 0.86, 0.7), 1.9, 9.0, true)
	flicker_lights.append({"light": office_light, "base": 1.9, "phase": 0.7, "mode": "soft"})
	var desk_lamp := _omni(Vector3(-2.0, 1.2, -3.1), Color(1.0, 0.7, 0.42), 0.7, 4.0, false)
	flicker_lights.append({"light": desk_lamp, "base": 0.7, "phase": 4.4, "mode": "soft"})
	# Настенный светильник у двери.
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 3.1, 2.5, -1.7), Vector3(0.16, 0.1, 0.3), "lamp_warm")
	# Часы.
	_cyl(Vector3(0, 2.5, 2.32), 0.32, 0.08, "plastic_dark", null, 24).rotation_degrees = Vector3(90, 0, 0)
	clock_label = _label3d(Vector3(0, 2.5, 2.27), "02:00", 48, Color(0.85, 0.82, 0.7), null, 0.004)
	# Постеры.
	_box(Vector3(-2.2, 1.9, 2.34), Vector3(0.9, 1.3, 0.04), "paper")
	_label3d(Vector3(-2.2, 1.95, 2.3), "НЕ\nОБОРАЧИВАЙСЯ", 40, Color(0.35, 0.08, 0.08), null, 0.004)
	# Подпорка и пыль.
	_box(Vector3(2.95, 1.55, -1.9), Vector3(0.07, 2.9, 0.07), "dark_metal")
	# Реквизитная шахта в полу (правая сторона).
	_box(Vector3(2.9, 0.02, -1.9), Vector3(1.1, 0.06, 1.1), "dark_metal")
	for i in 4:
		var x := 2.9 - 0.4 + float(i) * 0.27
		_box(Vector3(x, 0.06, -1.9), Vector3(0.05, 0.02, 1.0), "brass")
	prop_shaft_glow = _box(Vector3(2.9, 0.1, -1.9), Vector3(0.5, 0.02, 0.5), "led_red")
	prop_shaft_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Вентилятор на столе.
	var fan_base := Node3D.new()
	fan_base.position = Vector3(-2.55, 1.24, -3.25)
	add_child(fan_base)
	_cyl(Vector3(0, 0, 0), 0.12, 0.06, "dark_metal", fan_base, 12)
	_cyl(Vector3(0, 0.16, 0), 0.03, 0.3, "dark_metal", fan_base, 8)
	fan_rotor = Node3D.new()
	fan_rotor.position = Vector3(0, 0.36, 0)
	fan_base.add_child(fan_rotor)
	for i in 3:
		var blade := _box(Vector3(0, 0, 0), Vector3(0.06, 0.4, 0.02), "plastic", fan_rotor)
		blade.rotation.z = TAU * float(i) / 3.0
	# Офисная камера (глаза охранника).
	office_camera = Camera3D.new()
	office_camera.name = "OfficeCamera"
	office_camera.fov = float(GameState.get_setting("fov", 72.0))
	office_camera.near = 0.05
	office_camera.far = 120.0
	office_camera.position = office_position
	add_child(office_camera)
	# Меню-камера.
	menu_camera = Camera3D.new()
	menu_camera.name = "MenuCamera"
	menu_camera.fov = 62.0
	menu_camera.near = 0.05
	menu_camera.far = 140.0
	menu_camera.position = Vector3(0, 2.85, 6.2)
	add_child(menu_camera)
	menu_camera.look_at(Vector3(0, 2.1, 26.0), Vector3.UP)


# ------------------------------------------------------------------ камеры наблюдения

func _build_cameras() -> void:
	var defs := [
		["CAM01", "ОФИС ОХРАННИКА", Vector3(0.0, 3.05, 2.2), Vector3(0.0, 1.0, -3.2)],
		["CAM02", "ЗРИТЕЛЬНЫЙ ЗАЛ", Vector3(0.0, 7.7, 3.7), Vector3(0.0, 2.4, 24.0)],
		["CAM03", "СЦЕНА", Vector3(0.0, 4.5, 20.1), Vector3(0.0, 2.2, 26.6)],
		["CAM04", "ЛЕВОЕ КРЫЛО", Vector3(-7.9, 4.3, 23.0), Vector3(-11.3, 1.5, 24.2)],
		["CAM05", "ЛЕВЫЙ КОРИДОР — СЕВЕР", Vector3(-11.3, 3.0, 24.0), Vector3(-11.3, 1.4, 6.0)],
		["CAM06", "ЛЕВЫЙ КОРИДОР — ЮГ", Vector3(-11.3, 3.0, 5.0), Vector3(-11.3, 1.2, -3.0)],
		["CAM07", "ПРАВЫЙ КОРИДОР — ЮГ", Vector3(11.3, 3.0, 2.0), Vector3(11.3, 1.2, 14.0)],
		["CAM08", "ПРАВЫЙ КОРИДОР — СЕВЕР", Vector3(11.3, 3.0, 18.0), Vector3(11.3, 1.4, 30.0)],
		["CAM09", "ЗАКУЛИСЬЕ", Vector3(0.0, 5.4, 31.8), Vector3(0.0, 1.4, 27.0)],
		["CAM10", "РЕКВИЗИТНАЯ ШАХТА", Vector3(3.85, 2.35, -0.95), Vector3(2.55, -0.55, -2.15)],
		["CAM11", "ПОРТЬЕРЫ", Vector3(-6.4, 4.7, 20.2), Vector3(-11.0, 1.6, 23.4)],
		["CAM12", "КЛЕТКА ПРИМЫ", Vector3(9.3, 4.0, 27.9), Vector3(11.3, 1.5, 30.6)],
	]
	cam_order.clear()
	for d in defs:
		var id: String = d[0]
		var cam := Camera3D.new()
		cam.name = id
		cam.fov = 64.0
		cam.near = 0.05
		cam.far = 90.0
		cam.current = false
		add_child(cam)
		cam.global_position = d[2]
		cam.look_at(d[3], Vector3.UP)
		cam_spots[id] = cam
		cam_titles[id] = d[1]
		cam_order.append(id)
		# Корпус камеры и ИК-подсветка.
		var housing := _cyl(cam.global_position + Vector3(0, 0.08, 0), 0.08, 0.3, "plastic_dark", null, 10)
		housing.rotation_degrees = Vector3(0, 0, 90)
		_sphere(cam.global_position + Vector3(0, -0.02, 0), 0.03, "led_red")
		var ir := _omni(cam.global_position + Vector3(0, -0.1, 0), Color(0.7, 0.05, 0.05), 0.12, 1.6, false)
		ir.light_volumetric_fog_energy = 0.0
	# Начальная позиция точек появления.
	homes["owl_new"] = {"pos": Vector3(-2.6, STAGE_Y, 26.2), "node": "stage_left", "yaw": 0.0}
	homes["owl_damaged"] = {"pos": Vector3(-COR_X, 0.0, 30.6), "node": "backstage_left", "yaw": 90.0}
	homes["strongman"] = {"pos": Vector3(3.4, STAGE_Y, 25.8), "node": "stage_right", "yaw": 0.0}
	homes["prompter"] = {"pos": Vector3(COR_X, 0.0, 20.2), "node": "prompter_booth", "yaw": 180.0}
	homes["curtain"] = {"pos": Vector3(-COR_X, 0.0, 21.4), "node": "wing_curtain", "yaw": 180.0}
	homes["prima"] = {"pos": Vector3(COR_X, 0.0, 30.6), "node": "cage_prima", "yaw": 90.0}


# ------------------------------------------------------------------ атмосфера

func _build_atmosphere() -> void:
	# Пыль в луче прожектора над сценой.
	_add_dust(Vector3(0, 5.0, 24.5), 90, Vector3(6.0, 3.4, 4.0), 0.02)
	# Пыль в коридорах.
	_add_dust(Vector3(-COR_X, 1.8, 12.0), 45, Vector3(2.6, 2.4, 14.0), 0.016)
	_add_dust(Vector3(COR_X, 1.8, 12.0), 45, Vector3(2.6, 2.4, 14.0), 0.016)
	# Пыль в офисе.
	_add_dust(Vector3(0, 1.6, -1.6), 35, Vector3(5.6, 2.4, 5.6), 0.012)
	# Аварийное освещение проходов (красное).
	for side in [-1.0, 1.0]:
		var l := _omni(Vector3(side * 3.3, 3.05, -1.7), Color(0.8, 0.08, 0.06), 0.28, 2.6, false)
		flicker_lights.append({"light": l, "base": 0.28, "phase": float(side) * 3.0, "mode": "soft"})


func _add_dust(pos: Vector3, amount: int, extents: Vector3, scale: float) -> void:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = amount if quality >= 1 else int(amount * 0.5)
	p.lifetime = 12.0
	p.preprocess = 6.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.direction = Vector3(0, -1, 0)
	p.spread = 180.0
	p.gravity = Vector3(0, -0.02, 0)
	p.initial_velocity_min = 0.01
	p.initial_velocity_max = 0.07
	p.scale_amount_min = scale * 0.5
	p.scale_amount_max = scale
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1, 1)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.82, 0.72, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.emission_enabled = true
	mat.emission = Color(0.8, 0.75, 0.6)
	mat.emission_energy_multiplier = 0.6
	mesh.material = mat
	p.mesh = mesh
	add_child(p)
	dust_systems.append(p)


# ------------------------------------------------------------------ навигация

func _build_nav() -> void:
	nav = TheatreNav.new()
	var pts := {
		"office_left_door": Vector3(-4.6, 0, -1.7),
		"office_right_door": Vector3(4.6, 0, -1.7),
		"pass_left_in": Vector3(-6.0, 0, -1.7),
		"pass_left_out": Vector3(-9.2, 0, -1.7),
		"pass_right_in": Vector3(6.0, 0, -1.7),
		"pass_right_out": Vector3(9.2, 0, -1.7),
		"cor_left_s": Vector3(-COR_X, 0, -1.7),
		"cor_left_1": Vector3(-COR_X, 0, 4.5),
		"cor_left_2": Vector3(-COR_X, 0, 11.0),
		"cor_left_3": Vector3(-COR_X, 0, 17.5),
		"cor_left_4": Vector3(-COR_X, 0, 22.5),
		"wing_curtain": Vector3(-COR_X, 0, 21.4),
		"cor_left_n": Vector3(-COR_X, 0, 27.5),
		"backstage_left": Vector3(-COR_X, 0, 30.6),
		"backstage_center": Vector3(0.0, 0, 30.6),
		"backstage_right": Vector3(COR_X, 0, 30.6),
		"cage_prima": Vector3(COR_X, 0, 30.6),
		"cor_right_n": Vector3(COR_X, 0, 27.5),
		"cor_right_4": Vector3(COR_X, 0, 22.5),
		"prompter_booth": Vector3(COR_X, 0, 20.2),
		"cor_right_3": Vector3(COR_X, 0, 17.5),
		"cor_right_2": Vector3(COR_X, 0, 11.0),
		"cor_right_1": Vector3(COR_X, 0, 4.5),
		"cor_right_s": Vector3(COR_X, 0, -1.7),
		"aisle_back": Vector3(0.0, 0, 4.6),
		"aisle_mid": Vector3(0.0, 0, 12.0),
		"stage_front": Vector3(0.0, 0, 21.4),
		"stage_center": Vector3(0.0, STAGE_Y, 25.4),
		"stage_left": Vector3(-2.6, STAGE_Y, 26.2),
		"stage_right": Vector3(3.4, STAGE_Y, 25.8),
		"stage_left_edge": Vector3(-7.6, STAGE_Y, 25.0),
		"stage_right_edge": Vector3(7.6, STAGE_Y, 25.0),
	}
	for point_name in pts.keys():
		nav.add(point_name, pts[point_name])
	# Связи.
	nav.link("office_left_door", "pass_left_in")
	nav.link("pass_left_in", "pass_left_out")
	nav.link("pass_left_out", "cor_left_s")
	nav.link("cor_left_s", "cor_left_1")
	nav.link("cor_left_1", "cor_left_2")
	nav.link("cor_left_2", "cor_left_3")
	nav.link("cor_left_3", "cor_left_4")
	nav.link("cor_left_4", "wing_curtain")
	nav.link("cor_left_4", "cor_left_n")
	nav.link("cor_left_n", "backstage_left")
	nav.link("backstage_left", "backstage_center")
	nav.link("backstage_center", "backstage_right")
	nav.link("backstage_right", "cage_prima")
	nav.link("backstage_right", "cor_right_n")
	nav.link("cor_right_n", "cor_right_4")
	nav.link("cor_right_4", "prompter_booth")
	nav.link("cor_right_4", "cor_right_3")
	nav.link("cor_right_3", "cor_right_2")
	nav.link("cor_right_2", "cor_right_1")
	nav.link("cor_right_1", "cor_right_s")
	nav.link("cor_right_s", "pass_right_out")
	nav.link("pass_right_out", "pass_right_in")
	nav.link("pass_right_in", "office_right_door")
	# Сцена и зал.
	nav.link("stage_front", "aisle_mid")
	nav.link("aisle_mid", "aisle_back")
	nav.link("stage_front", "stage_center")
	nav.link("stage_center", "stage_left")
	nav.link("stage_center", "stage_right")
	nav.link("stage_left", "stage_left_edge")
	nav.link("stage_right", "stage_right_edge")
	nav.link("stage_left_edge", "cor_left_4")
	nav.link("stage_right_edge", "prompter_booth")
	nav.link("stage_front", "stage_left")
	nav.link("stage_front", "stage_right")
	# Задний проход по залу.
	nav.link("aisle_back", "cor_left_1")
	nav.link("aisle_back", "cor_right_1")


# ------------------------------------------------------------------ сервис

func get_camera_view(id: String) -> Camera3D:
	return cam_spots.get(id, null) as Camera3D


func mascot_home(id: String) -> Dictionary:
	return homes.get(id, {"pos": Vector3.ZERO, "node": "stage_center", "yaw": 0.0})


func set_office_lights(on: bool) -> void:
	_office_lights_on = on
	if is_instance_valid(office_light):
		office_light.visible = on


func office_lights_are_on() -> bool:
	return _office_lights_on


func set_stage_lights(on: bool) -> void:
	_stage_on = on
	for s in stage_lights:
		var l := s as Light3D
		if is_instance_valid(l):
			l.visible = on
	if is_instance_valid(chandelier_light):
		chandelier_light.visible = on


func stage_lights_are_on() -> bool:
	return _stage_on


func trigger_light_flash(seconds: float = 0.6) -> void:
	_flash_until = _time + seconds


func set_clock_text(text: String) -> void:
	if is_instance_valid(clock_label):
		clock_label.text = text


func set_player_fov(value: float) -> void:
	if is_instance_valid(office_camera):
		office_camera.fov = value


func apply_quality(q: int) -> void:
	quality = clampi(q, 0, 3)
	if env == null:
		return
	env.ssao_enabled = quality >= 1
	env.volumetric_fog_enabled = quality >= 2
	env.sdfgi_enabled = quality >= 3
	env.ssr_enabled = quality >= 3
	env.glow_enabled = true
	for p in dust_systems:
		var particles := p as CPUParticles3D
		if is_instance_valid(particles):
			particles.emitting = quality >= 1
	# Тени декоративных ламп — только на «Высоком» и выше (экономия под слабые GPU).
	for f in flicker_lights:
		var entry: Dictionary = f
		var light := entry["light"] as Light3D
		if is_instance_valid(light):
			light.shadow_enabled = quality >= 2
