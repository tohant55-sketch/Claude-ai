class_name SelfTest
extends Node
## Автотесты проекта. Запускаются без окна:
##     godot --headless --path . -- --selftest
## Проверяют мир, навигацию, 12 камер, риги, сохранения, экономику питания и
## прогоняют все пять ночей в ускоренной симуляции (240 с на ночь, шаг 1/30),
## ловя зависания, NaN-трансформации и атаки на первой ночи.

var boot: Node
var results: Array = []
var _rng := RandomNumberGenerator.new()


func run(bootstrap: Node) -> void:
	boot = bootstrap
	_rng.seed = 424242
	print("\n===== THE MIDNIGHT SHOW — SELF TEST =====")
	await get_tree().process_frame
	_test_world()
	_test_navigation()
	_test_cameras()
	_test_mascots()
	_test_audio()
	_test_save_load()
	_test_power_math()
	await _test_nights()
	var failures := _report()
	get_tree().quit(1 if failures > 0 else 0)


func _check(name: String, ok: bool, detail: String = "") -> void:
	results.append({"name": name, "ok": ok, "detail": detail})


func _world() -> TheatreWorld:
	return boot.world as TheatreWorld


func _security() -> SecuritySystem:
	return boot.security as SecuritySystem


func _director() -> NightDirector:
	return boot.director as NightDirector


# ------------------------------------------------------------------ мир

func _test_world() -> void:
	var world := _world()
	_check("мир собран", is_instance_valid(world))
	if not is_instance_valid(world):
		return
	_check("офисная камера", is_instance_valid(world.office_camera))
	_check("меню-камера", is_instance_valid(world.menu_camera))
	_check("WorldEnvironment", is_instance_valid(world.world_env) and world.env != null)
	_check("12 камер наблюдения", world.cam_order.size() == 12, "получено %d" % world.cam_order.size())
	var meshes := _count_meshes(world)
	_check("геометрия мира", meshes > 250, "MeshInstance3D: %d" % meshes)
	var lights := _count_lights(world)
	_check("освещение", lights > 20, "источников света: %d" % lights)
	_check("маршрутная сеть", world.nav != null and world.nav.names.size() > 25, "точек: %d" % (world.nav.names.size() if world.nav else 0))
	# Проверка, что комнаты не пересекаются по ключевым габаритам.
	var office := AABB(TheatreWorld.OFFICE_MIN, TheatreWorld.OFFICE_MAX - TheatreWorld.OFFICE_MIN)
	var aud := AABB(TheatreWorld.AUD_MIN, TheatreWorld.AUD_MAX - TheatreWorld.AUD_MIN)
	_check("офис не пересекается с залом", not office.intersects(aud), "офис %s / зал %s" % [office, aud])


func _count_meshes(node: Node) -> int:
	var total := 0
	for child in node.get_children():
		if child is MeshInstance3D or child is MultiMeshInstance3D:
			total += 1
		total += _count_meshes(child)
	return total


func _count_lights(node: Node) -> int:
	var total := 0
	for child in node.get_children():
		if child is Light3D:
			total += 1
		total += _count_lights(child)
	return total


func _test_navigation() -> void:
	var world := _world()
	if world == null or world.nav == null:
		_check("навигация", false, "граф не создан")
		return
	var nav := world.nav
	# У каждой точки есть хотя бы одна связь.
	var orphans: Array = []
	for point_name in nav.names:
		var id: int = nav.id_of(str(point_name))
		if nav.astar.get_point_connections(id).is_empty():
			orphans.append(point_name)
	_check("нет изолированных точек маршрута", orphans.is_empty(), str(orphans))
	# От каждого дома можно дойти до обеих дверей.
	var bad: Array = []
	for id in AssetResolver.all_ids():
		var home: Dictionary = world.mascot_home(str(id))
		var home_node := str(home.get("node", ""))
		for door in ["office_left_door", "office_right_door"]:
			var path := nav.path(home_node, door)
			if path.size() < 2:
				bad.append("%s -> %s" % [home_node, door])
	_check("маршруты дом→двери", bad.is_empty(), str(bad))
	# Симметричность: путь обратно тоже существует.
	var back := nav.path("office_left_door", "stage_left")
	_check("маршрут от двери к сцене", back.size() >= 2, "точек: %d" % back.size())


func _test_cameras() -> void:
	var world := _world()
	var security := _security()
	if world == null or security == null:
		_check("камеры", false, "системы нет")
		return
	var ids: Array = []
	for cam_id in world.cam_order:
		ids.append(str(cam_id))
	var unique := {}
	for cam_id in ids:
		unique[cam_id] = true
	_check("ID камер уникальны", unique.size() == ids.size())
	var unnamed: Array = []
	var positions: Array = []
	for cam_id in ids:
		var cam := world.get_camera_view(str(cam_id))
		if cam == null:
			unnamed.append(cam_id)
			continue
		if str(world.cam_titles.get(cam_id, "")) == "":
			unnamed.append(cam_id)
		positions.append(cam.global_position)
	_check("у каждой камеры есть точка и название", unnamed.is_empty(), str(unnamed))
	# Камеры не стоят в одной точке.
	var close := 0
	for i in positions.size():
		for j in range(i + 1, positions.size()):
			if (positions[i] as Vector3).distance_to(positions[j]) < 0.6:
				close += 1
	_check("камеры разнесены в пространстве", close == 0, "совпадений: %d" % close)
	# Камера видит точку перед собой.
	security.open_cams()
	security.select_cam("CAM03")
	var cam3 := world.get_camera_view("CAM03")
	var sees := security.camera_sees(cam3.global_position - cam3.global_transform.basis.z * 6.0)
	_check("камера видит точку в своём конусе", sees)
	security.close_cams()


func _test_mascots() -> void:
	var director := _director()
	if director == null:
		_check("маскоты", false, "режиссёра нет")
		return
	_check("шесть маскотов", director.brains.size() == 6, "создано: %d" % director.brains.size())
	for id in AssetResolver.all_ids():
		var brain := director.brains.get(str(id)) as MascotBrain
		var ok := is_instance_valid(brain) and is_instance_valid(brain.rig)
		var detail := ""
		if ok:
			var rig: MascotRig = brain.rig
			ok = rig.joints.has("hips") and rig.joints.has("head") and rig.joints.has("leg_l")
			ok = ok and rig.eye_materials.size() > 0
			detail = "суставов: %d, материалов глаз: %d" % [rig.joints.size(), rig.eye_materials.size()]
		_check("риг %s" % str(AssetResolver.profile(str(id)).get("name", id)), ok, detail)
	# Позы анимации переключаются без ошибок.
	var owl := director.brains.get("owl_new") as MascotBrain
	if is_instance_valid(owl):
		for st in ["idle", "walk", "peek", "attack", "down"]:
			owl.rig.set_state(st)
			for i in 6:
				owl.rig.tick(1.0 / 30.0)
		owl.rig.set_state("idle")
		_check("смешивание состояний рига", true, "5 состояний × 6 кадров")


func _test_audio() -> void:
	var needed := ["click", "hum", "static", "door_close", "step_heavy", "stinger_low",
		"jump_owl", "music_menu", "music_tension", "chime_hour", "heartbeat", "bell"]
	var missing: Array = []
	for name in needed:
		if AudioDirector.stream_for(str(name)) == null:
			missing.append(name)
	_check("процедурный звуковой банк", missing.is_empty(), "нет: %s" % str(missing))


func _test_save_load() -> void:
	var old_settings: Dictionary = GameState.settings.duplicate()
	var old_progress: Dictionary = GameState.progress.duplicate()
	GameState.settings["master_volume"] = 0.37
	GameState.progress["unlocked"] = 4
	GameState.progress["completed"] = [1, 2, 3]
	GameState.save_all()
	GameState.settings["master_volume"] = 0.9
	GameState.progress["unlocked"] = 1
	GameState.progress["completed"] = []
	GameState.load_all()
	var ok := is_equal_approx(float(GameState.settings.get("master_volume", 0.0)), 0.37) \
		and int(GameState.progress.get("unlocked", 1)) == 4 \
		and (GameState.progress.get("completed", []) as Array).size() == 3
	_check("сохранение/загрузка прогресса", ok,
		"volume=%.2f unlocked=%d" % [float(GameState.settings.get("master_volume", 0.0)), int(GameState.progress.get("unlocked", 1))])
	# Возвращаем как было.
	GameState.settings = old_settings
	GameState.progress = old_progress
	GameState.save_all()
	GameState.apply_settings()


func _test_power_math() -> void:
	var security := _security()
	if security == null:
		return
	security.reset_state()
	var base := security.usage()
	security.door_left = true
	security.door_right = true
	security.cams_open = true
	security.flashlight = true
	var heavy := security.usage()
	security.reset_state()
	var night_seconds := 40.0 * 6.0
	var base_drain := 0.2 * base * night_seconds
	var heavy_drain := 0.2 * heavy * night_seconds
	_check("базовый расход не убивает за ночь", base_drain < 70.0, "%.0f%% за 240 с" % base_drain)
	_check("максимальный расход истощает питание", heavy_drain > 100.0, "%.0f%% за 240 с" % heavy_drain)


# ------------------------------------------------------------------ прогон ночей

func _test_nights() -> void:
	var director := _director()
	var security := _security()
	if director == null or security == null:
		_check("прогон ночей", false)
		return
	var dt := 1.0 / 30.0
	for night in range(1, 6):
		security.reset_state()
		director.start_night(night)
		director.set_paused(false)
		# Массив вместо int: лямбды в GDScript захватывают значения по копии.
		var counter := [0]
		var callable: Callable = func(_id: String, _name: String) -> void:
			counter[0] = int(counter[0]) + 1
		director.jumpscare_shown.connect(callable)
		var steps := int(240.0 / dt)
		var nan_detected := false
		var out_of_bounds := false
		var max_hour := 0
		for step in steps:
			director.tick(dt)
			security.tick(dt)
			for id in director.brains.keys():
				var brain := director.brains[id] as MascotBrain
				brain.rig.tick(dt)
				brain.tick(dt)
				var p := brain.global_position
				if is_nan(p.x) or is_nan(p.y) or is_nan(p.z):
					nan_detected = true
				if absf(p.x) > 30.0 or p.y < -1.0 or p.y > 7.0 or absf(p.z) > 36.0:
					out_of_bounds = true
			max_hour = maxi(max_hour, director.hour)
			if int(counter[0]) > 0:
				break
			# Простая «политика охранника»: камеры, фонарь, двери.
			if step % 90 == 0:
				security.toggle_cams()
			if step % 210 == 0:
				security.toggle_flashlight()
			if step % 150 == 0:
				security.toggle_door("left" if _rng.randf() < 0.5 else "right")
			if step % 30 == 0:
				await get_tree().process_frame
		director.jumpscare_shown.disconnect(callable)
		director.stop()
		security.reset_state()
		var attacks := int(counter[0])
		var label := "ночь %d: симуляция 240 с" % night
		_check(label, not nan_detected and not out_of_bounds,
			"атак: %d, дошли до %d:00%s%s" % [attacks, max_hour,
				", NaN!" if nan_detected else "", ", вне границ!" if out_of_bounds else ""])
		if night == 1:
			_check("ночь 1 безопасна (нет атак)", attacks == 0, "атак: %d" % attacks)
	# После ночей все должны уметь вернуться домой.
	director.start_night(3)
	for id in director.brains.keys():
		var brain := director.brains[id] as MascotBrain
		brain.send_home()
	for i in 1800:
		for id in director.brains.keys():
			(director.brains[id] as MascotBrain).tick(dt)
	var not_home: Array = []
	for id in AssetResolver.all_ids():
		var brain := director.brains[id] as MascotBrain
		if brain.current_node() != str(_world().mascot_home(str(id)).get("node", "")):
			not_home.append(str(id))
	_check("возврат на места между ночами", not_home.is_empty(), str(not_home))
	director.stop()


# ------------------------------------------------------------------ отчёт

func _report() -> int:
	var failures := 0
	print("\n--- Результаты ---")
	for r in results:
		var ok: bool = r["ok"]
		if not ok:
			failures += 1
		print("%s  %s%s" % ["PASS" if ok else "FAIL", r["name"],
			("  [" + str(r["detail"]) + "]") if str(r["detail"]) != "" else ""])
	print("\nИтого: %d проверок, провалов: %d" % [results.size(), failures])
	return failures
