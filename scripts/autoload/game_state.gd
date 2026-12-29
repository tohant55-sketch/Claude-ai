extends Node
## Сохранения, настройки, прогресс.
## Всё хранится в одном ConfigFile в user:// — переживает перезапуск и падение.

signal settings_changed
signal progress_changed

const SAVE_PATH := "user://midnight_show.cfg"
const MAX_NIGHT := 5
const SAVE_VERSION := 3

const QUALITY_NAMES := ["Низкое", "Среднее", "Высокое", "Кинематографичное"]

var settings: Dictionary = {}
var progress: Dictionary = {}


func _ready() -> void:
	load_all()
	apply_settings()


# ---------------------------------------------------------------- умолчания

func default_settings() -> Dictionary:
	return {
		"graphics_quality": 2,
		"fov": 72.0,
		"mouse_sensitivity": 0.22,
		"master_volume": 0.9,
		"music_volume": 0.65,
		"sfx_volume": 0.9,
		"fullscreen": false,
		"vsync": true,
		"film_grain": true,
		"screen_shake": true,
		"language": "ru",
	}


func default_progress() -> Dictionary:
	return {
		"night": 1,
		"unlocked": 1,
		"completed": [],
		"deaths": 0,
		"intro_seen": false,
		"best_stars": {},
		"save_version": SAVE_VERSION,
	}


# ---------------------------------------------------------------- загрузка/сохранение

func load_all() -> void:
	settings = default_settings()
	progress = default_progress()
	var cfg := ConfigFile.new()
	var err := cfg.load(SAVE_PATH)
	if err != OK:
		apply_settings()
		return
	for key in settings.keys():
		var stored: Variant = cfg.get_value("settings", key, settings[key])
		if _compatible(settings[key], stored):
			settings[key] = stored
	for key in progress.keys():
		var stored: Variant = cfg.get_value("progress", key, progress[key])
		if _compatible(progress[key], stored):
			progress[key] = stored
	progress["unlocked"] = clampi(int(progress.get("unlocked", 1)), 1, MAX_NIGHT)
	progress["night"] = clampi(int(progress.get("night", 1)), 1, MAX_NIGHT)
	var done: Array = progress.get("completed", [])
	var clean: Array = []
	for n in done:
		if int(n) >= 1 and int(n) <= MAX_NIGHT:
			clean.append(int(n))
	progress["completed"] = clean


func _compatible(reference: Variant, value: Variant) -> bool:
	if value == null:
		return false
	if typeof(reference) == TYPE_INT and typeof(value) == TYPE_INT:
		return true
	if typeof(reference) == TYPE_FLOAT and (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT):
		return true
	if typeof(reference) == TYPE_STRING and typeof(value) == TYPE_STRING:
		return true
	if typeof(reference) == TYPE_BOOL and typeof(value) == TYPE_BOOL:
		return true
	return false


func save_all() -> void:
	var cfg := ConfigFile.new()
	for key in settings.keys():
		cfg.set_value("settings", key, settings[key])
	for key in progress.keys():
		cfg.set_value("progress", key, progress[key])
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Не удалось сохранить прогресс: %s" % err)


# ---------------------------------------------------------------- настройки

func set_setting(key: String, value: Variant) -> void:
	if not settings.has(key):
		return
	settings[key] = value
	apply_settings()
	save_all()
	settings_changed.emit()


func get_setting(key: String, fallback: Variant = null) -> Variant:
	return settings.get(key, fallback)


func quality_level() -> int:
	return clampi(int(settings.get("graphics_quality", 2)), 0, 3)


func apply_settings() -> void:
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if bool(settings.get("fullscreen", false)) else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if bool(settings.get("vsync", true)) else DisplayServer.VSYNC_DISABLED
	)
	var audio := get_node_or_null("/root/AudioDirector")
	if audio != null and audio.has_method("apply_volumes"):
		audio.apply_volumes(
			float(settings.get("master_volume", 0.9)),
			float(settings.get("music_volume", 0.65)),
			float(settings.get("sfx_volume", 0.9))
		)


func quality_label() -> String:
	return QUALITY_NAMES[quality_level()]


# ---------------------------------------------------------------- прогресс

func is_night_unlocked(night: int) -> bool:
	return night >= 1 and night <= int(progress.get("unlocked", 1))


func continue_night() -> int:
	var night := clampi(int(progress.get("night", 1)), 1, MAX_NIGHT)
	while night < MAX_NIGHT and is_night_completed(night):
		night += 1
	return night


func is_night_completed(night: int) -> bool:
	var done: Array = progress.get("completed", [])
	return done.has(night)


func set_night(night: int) -> void:
	progress["night"] = clampi(night, 1, MAX_NIGHT)
	progress_changed.emit()


func complete_night(night: int, stars: int = 3) -> void:
	var done: Array = progress.get("completed", [])
	if not done.has(night):
		done.append(night)
	progress["completed"] = done
	var unlocked := clampi(max(int(progress.get("unlocked", 1)), mini(night + 1, MAX_NIGHT)), 1, MAX_NIGHT)
	progress["unlocked"] = unlocked
	progress["night"] = mini(night + 1, MAX_NIGHT)
	var stars_map: Dictionary = progress.get("best_stars", {})
	stars_map[str(night)] = maxi(int(stars_map.get(str(night), 0)), stars)
	progress["best_stars"] = stars_map
	save_all()
	progress_changed.emit()


func record_death() -> void:
	progress["deaths"] = int(progress.get("deaths", 0)) + 1
	save_all()
	progress_changed.emit()


func mark_intro_seen() -> void:
	progress["intro_seen"] = true
	save_all()


func intro_seen() -> bool:
	return bool(progress.get("intro_seen", false))


func reset_progress() -> void:
	progress = default_progress()
	save_all()
	progress_changed.emit()


func has_any_progress() -> bool:
	return int(progress.get("unlocked", 1)) > 1 or not (progress.get("completed", []) as Array).is_empty()


func total_deaths() -> int:
	return int(progress.get("deaths", 0))
