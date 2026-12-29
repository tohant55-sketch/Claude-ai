extends Node
## Централизованный доступ к ресурсам персонажей.
##
## ВАЖНО (честность отчёта): исходные FBX/GLB модели, текстуры и звуки должны
## лежать в res://assets/. Если файла нет, персонаж строится процедурной
## куклой-заглушкой (см. MascotRig) с тем же силуэтом, массой и пластикой.
## Каждая такая замена попадает в missing_report(), который печатается при старте.

const CHARACTER_IDS := ["owl_new", "owl_damaged", "strongman", "prompter", "curtain", "prima"]
const CHARACTER_ROOT := "res://assets/characters/"
const MODEL_SUFFIXES := [".glb", ".gltf", ".fbx", ".tscn", ".scn"]

var _profiles: Dictionary = {}
var _model_paths: Dictionary = {}
var _scanned := false


func _ready() -> void:
	_build_profiles()
	scan()


func scan() -> void:
	_model_paths.clear()
	_scanned = true
	for id in CHARACTER_IDS:
		_model_paths[id] = ""
		var dir_path := CHARACTER_ROOT + id
		if not DirAccess.dir_exists_absolute(dir_path):
			continue
		for suffix in MODEL_SUFFIXES:
			var candidate := dir_path + "/" + id + suffix
			if ResourceLoader.exists(candidate):
				_model_paths[id] = candidate
				break
	var missing := missing_report()
	if not missing.is_empty():
		for line in missing:
			print("[AssetResolver] отсутствует: ", line)


func has_model(id: String) -> bool:
	if not _scanned:
		scan()
	return str(_model_paths.get(id, "")) != ""


func model_scene(id: String) -> PackedScene:
	if not has_model(id):
		return null
	var res := load(str(_model_paths[id]))
	if res is PackedScene:
		return res
	return null


func model_path(id: String) -> String:
	return str(_model_paths.get(id, ""))


func missing_report() -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute("res://assets"):
		out.append("res://assets/ (корневая папка ресурсов отсутствует целиком)")
	for id in CHARACTER_IDS:
		if not has_model(id):
			out.append(CHARACTER_ROOT + id + "/" + id + ".glb|gltf|fbx")
	var audio_dir := "res://assets/audio"
	if not DirAccess.dir_exists_absolute(audio_dir):
		out.append("res://assets/audio/ (используются процедурные звуки)")
	return out


func profile(id: String) -> Dictionary:
	if not _profiles.has(id):
		return _profiles["owl_new"]
	return _profiles[id]


func all_ids() -> Array:
	return CHARACTER_IDS.duplicate()


# ---------------------------------------------------------------- профили

func _build_profiles() -> void:
	_profiles["owl_new"] = {
		"id": "owl_new",
		"name": "Новый Филин",
		"role": "сюжетный антагонист / свидетель",
		"build": "owl",
		"height": 2.42,
		"width": 0.86,
		"depth": 0.72,
		"head_scale": 1.28,
		"body_color": Color(0.86, 0.82, 0.72),
		"accent_color": Color(0.58, 0.44, 0.19),
		"eye_color": Color(1.0, 0.72, 0.26),
		"eye_energy": 3.4,
		"voice_pitch": 0.82,
		"jumpscare": "jump_owl",
		"home": "stage_owl",
		"damaged": false,
		"walk_speed": 1.65,
	}
	_profiles["owl_damaged"] = {
		"id": "owl_damaged",
		"name": "Повреждённый Филин",
		"role": "сломанный дублёр, охотник за светом",
		"build": "owl",
		"height": 2.36,
		"width": 0.8,
		"depth": 0.66,
		"head_scale": 1.22,
		"body_color": Color(0.35, 0.32, 0.28),
		"accent_color": Color(0.24, 0.14, 0.1),
		"eye_color": Color(0.72, 0.1, 0.08),
		"eye_energy": 1.5,
		"voice_pitch": 0.62,
		"jumpscare": "jump_owl_damaged",
		"home": "alcove_damaged",
		"damaged": true,
		"walk_speed": 1.35,
	}
	_profiles["strongman"] = {
		"id": "strongman",
		"name": "Силач",
		"role": "таран левого крыла",
		"build": "bulky",
		"height": 2.55,
		"width": 1.34,
		"depth": 0.92,
		"head_scale": 0.9,
		"body_color": Color(0.42, 0.09, 0.11),
		"accent_color": Color(0.62, 0.48, 0.22),
		"eye_color": Color(0.95, 0.35, 0.12),
		"eye_energy": 2.2,
		"voice_pitch": 0.5,
		"jumpscare": "jump_strong",
		"home": "stage_strongman",
		"damaged": false,
		"walk_speed": 1.05,
	}
	_profiles["prompter"] = {
		"id": "prompter",
		"name": "Суфлёр",
		"role": "тихий гость правого крыла",
		"build": "slim",
		"height": 2.18,
		"width": 0.62,
		"depth": 0.54,
		"head_scale": 1.02,
		"body_color": Color(0.12, 0.2, 0.16),
		"accent_color": Color(0.74, 0.7, 0.56),
		"eye_color": Color(0.66, 0.92, 0.74),
		"eye_energy": 2.8,
		"voice_pitch": 1.35,
		"jumpscare": "jump_prompter",
		"home": "booth_prompter",
		"damaged": false,
		"walk_speed": 1.9,
	}
	_profiles["curtain"] = {
		"id": "curtain",
		"name": "Кулиса",
		"role": "тень за портьерой, любит темноту",
		"build": "drape",
		"height": 2.62,
		"width": 1.05,
		"depth": 0.62,
		"head_scale": 0.86,
		"body_color": Color(0.29, 0.06, 0.1),
		"accent_color": Color(0.52, 0.14, 0.16),
		"eye_color": Color(0.86, 0.86, 0.9),
		"eye_energy": 2.0,
		"voice_pitch": 0.9,
		"jumpscare": "jump_curtain",
		"home": "wing_curtain",
		"damaged": false,
		"walk_speed": 1.45,
	}
	_profiles["prima"] = {
		"id": "prima",
		"name": "Прима",
		"role": "прима-балерина, гипнотизёр",
		"build": "ballerina",
		"height": 2.24,
		"width": 0.7,
		"depth": 0.58,
		"head_scale": 0.94,
		"body_color": Color(0.87, 0.84, 0.83),
		"accent_color": Color(0.55, 0.05, 0.12),
		"eye_color": Color(0.98, 0.98, 1.0),
		"eye_energy": 4.2,
		"voice_pitch": 1.6,
		"jumpscare": "jump_prima",
		"home": "cage_prima",
		"damaged": false,
		"walk_speed": 1.5,
	}
