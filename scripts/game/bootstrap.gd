extends Node
## Точка входа: собирает мир, системы и интерфейс, ведёт машину состояний.
##
## Режимы:
##   MENU      — главное меню (3D-фон, камера едет по залу)
##   PLAYING   — ночная смена
##   PAUSED    — пауза (дерево остановлено)
##   NIGHT_END — экран конца ночи
##   CAPTURE   — автоматическая фотосессия для скриншотов (CI)

const MENU := "menu"
const PLAYING := "playing"
const PAUSED := "paused"
const NIGHT_END := "night_end"

var state := MENU
var night := 1

var world: TheatreWorld
var security: SecuritySystem
var director: NightDirector
var controller: OfficeController
var hud: GameHud
var cameras: CamerasUi
var menu: MainMenu
var settings_menu: SettingsMenu
var pause_menu: PauseMenu
var night_end: NightEndScreen
var fade: ColorRect
var fade_layer: CanvasLayer

var _settings_return := ""
var _busy := false
var _capture_mode := false
var _selftest_mode := false
var _capture_dir := ""
var _capture_failed := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_world()
	_build_ui()
	_parse_args()
	if _selftest_mode:
		var tester := SelfTest.new()
		tester.name = "SelfTest"
		add_child(tester)
		tester.run(self)
	elif _capture_mode:
		_run_capture()
	else:
		enter_menu()


# ------------------------------------------------------------------ сборка

func _build_world() -> void:
	world = TheatreWorld.new()
	world.name = "World"
	add_child(world)
	world.build(GameState.quality_level())

	security = SecuritySystem.new()
	security.name = "Security"
	add_child(security)
	security.setup(world)

	controller = OfficeController.new()
	controller.name = "OfficeController"
	add_child(controller)
	controller.setup(world, security)
	controller.set_enabled(false)

	director = NightDirector.new()
	director.name = "NightDirector"
	add_child(director)
	director.setup(world, security)


func _build_ui() -> void:
	hud = GameHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(security, director, world)
	hud.set_hud_visible(false)

	cameras = CamerasUi.new()
	cameras.name = "Cameras"
	add_child(cameras)
	cameras.setup(security, world)

	night_end = NightEndScreen.new()
	night_end.name = "NightEnd"
	add_child(night_end)

	pause_menu = PauseMenu.new()
	pause_menu.name = "Pause"
	add_child(pause_menu)

	settings_menu = SettingsMenu.new()
	settings_menu.name = "Settings"
	add_child(settings_menu)

	menu = MainMenu.new()
	menu.name = "MainMenu"
	add_child(menu)

	# Затемнение поверх всего.
	fade_layer = CanvasLayer.new()
	fade_layer.layer = 20
	add_child(fade_layer)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_layer.add_child(fade)

	controller.pause_requested.connect(_toggle_pause)
	director.night_won.connect(_on_night_won)
	director.night_lost.connect(_on_night_lost)
	director.hour_changed.connect(_on_hour_changed)
	director.jumpscare_shown.connect(_on_jumpscare)

	menu.continue_pressed.connect(_on_continue)
	menu.new_game_pressed.connect(_on_new_game)
	menu.night_pressed.connect(_on_night_selected)
	menu.settings_pressed.connect(_open_settings.bind("menu"))
	menu.quit_pressed.connect(_quit)

	settings_menu.back_pressed.connect(_close_settings)
	settings_menu.quality_changed.connect(func(level: int) -> void: world.apply_quality(level))

	pause_menu.resume_pressed.connect(_resume)
	pause_menu.settings_pressed.connect(_open_settings.bind("pause"))
	pause_menu.menu_pressed.connect(_to_menu)
	pause_menu.quit_pressed.connect(_quit)

	night_end.retry_pressed.connect(func() -> void: start_night(night))
	night_end.next_pressed.connect(func() -> void: start_night(mini(night + 1, 5)))
	night_end.menu_pressed.connect(_to_menu)


func _parse_args() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = OS.get_cmdline_args()
	for arg in args:
		var text := str(arg)
		if text.begins_with("--capture"):
			_capture_mode = true
			var parts := text.split("=")
			if parts.size() > 1:
				_capture_dir = parts[1]
			if _capture_dir == "":
				_capture_dir = "user://screenshots"
		elif text == "--selftest":
			_selftest_mode = true
		elif text == "--windowed":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


# ------------------------------------------------------------------ меню

func enter_menu() -> void:
	_busy = false
	state = MENU
	get_tree().paused = false
	director.stop()
	director.reset_cast()
	security.reset_state()
	world.set_office_lights(true)
	world.set_stage_lights(true)
	if is_instance_valid(world.menu_camera):
		world.menu_camera.current = true
	controller.set_enabled(false)
	controller.set_mouse_captured(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_hud_visible(false)
	cameras.visible = false
	pause_menu.close()
	settings_menu.close()
	night_end.hide_screen()
	menu.show_menu()
	night = GameState.continue_night()
	AudioDirector.music("music_menu", 2.5, -11.0)
	AudioDirector.ambience("hall_drone", 2.5)
	AudioDirector.ambience_layer("", -60.0)
	await _fade_to(0.0, 0.8)


func _on_continue() -> void:
	start_night(GameState.continue_night())


func _on_new_game() -> void:
	GameState.reset_progress()
	start_night(1)


func _on_night_selected(n: int) -> void:
	start_night(n)


# ------------------------------------------------------------------ ночь

func start_night(night_number: int) -> void:
	if _busy:
		return
	_busy = true
	await _fade_to(1.0, 0.45)
	night = clampi(night_number, 1, 5)
	state = PLAYING
	menu.visible = false
	night_end.hide_screen()
	pause_menu.close()
	settings_menu.close()
	get_tree().paused = false
	security.reset_state()
	if is_instance_valid(world.office_camera):
		world.office_camera.current = true
	controller.set_enabled(true)
	hud.set_hud_visible(true)
	cameras.visible = false
	director.start_night(night)
	GameState.set_night(night)
	controller.yaw = 0.0
	controller.pitch = -0.02
	controller.set_mouse_captured(true)
	_busy = false
	await _fade_to(0.0, 0.7)


func _on_hour_changed(hour: int) -> void:
	cameras.set_time_text("%02d:00" % hour)


func _on_jumpscare(mascot_id: String, display_name: String) -> void:
	hud.set_hud_visible(false)
	cameras.visible = false
	security.set_distortion(0.9)
	var flash := ColorRect.new()
	flash.color = Color(0.9, 0.1, 0.08, 0.45)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_layer.add_child(flash)
	var tween := create_tween()
	tween.tween_property(flash, "color:a", 0.0, 0.9)
	tween.tween_callback(flash.queue_free)


func _on_night_won(night_number: int, stats: Dictionary) -> void:
	if state != PLAYING:
		return
	state = NIGHT_END
	GameState.complete_night(night_number, int(stats.get("stars", 1)))
	controller.set_enabled(false)
	controller.set_mouse_captured(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(world.office_camera):
		world.office_camera.current = true
	await get_tree().create_timer(1.5).timeout
	hud.set_hud_visible(false)
	cameras.visible = false
	night_end.show_win(night_number, stats)
	AudioDirector.music("music_menu", 2.0, -15.0)


func _on_night_lost(night_number: int, mascot_id: String, stats: Dictionary) -> void:
	if state != PLAYING and state != PAUSED:
		return
	state = NIGHT_END
	controller.set_enabled(false)
	controller.set_mouse_captured(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var profile := AssetResolver.profile(mascot_id)
	await get_tree().create_timer(0.6).timeout
	hud.set_hud_visible(false)
	cameras.visible = false
	night_end.show_loss(night_number, mascot_id, str(profile.get("name", "???")), stats)
	AudioDirector.music("", 1.5)


# ------------------------------------------------------------------ пауза

func _toggle_pause() -> void:
	if state == PLAYING:
		_pause()
	elif state == PAUSED:
		_resume()


func _pause() -> void:
	state = PAUSED
	get_tree().paused = true
	pause_menu.open()
	director.set_paused(true)
	controller.set_enabled(false)
	controller.set_mouse_captured(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _resume() -> void:
	if state != PAUSED:
		return
	state = PLAYING
	pause_menu.close()
	settings_menu.close()
	get_tree().paused = false
	director.set_paused(false)
	controller.set_enabled(true)
	controller.set_mouse_captured(not security.cams_open)


func _open_settings(return_to: String) -> void:
	_settings_return = return_to
	settings_menu.open()
	pause_menu.visible = false
	menu.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close_settings() -> void:
	settings_menu.close()
	if _settings_return == "pause":
		pause_menu.visible = true
	elif _settings_return == "menu":
		menu.visible = true
	_settings_return = ""


func _to_menu() -> void:
	if _busy:
		return
	_busy = true
	await _fade_to(1.0, 0.4)
	await enter_menu()
	_busy = false


func _quit() -> void:
	GameState.save_all()
	get_tree().quit()


# ------------------------------------------------------------------ утилиты

func _fade_to(alpha: float, time: float) -> void:
	var tween := create_tween()
	tween.tween_property(fade, "color:a", alpha, time)
	await tween.finished


# ------------------------------------------------------------------ скриншоты

func _run_capture() -> void:
	_capture_mode = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().process_frame
	await get_tree().process_frame
	# Первый кадр нужен, чтобы окно получило реальный размер.
	if DisplayServer.window_get_size().x < 1280:
		DisplayServer.window_set_size(Vector2i(1920, 1080))
	await get_tree().process_frame
	_dir_make(_capture_dir)

	# 1. Главное меню.
	enter_menu()
	await _wait(1.8)
	await _shot("01_main_menu.png")

	# 2. Офис охранника, ночь 2.
	start_night(2)
	director.set_paused(true)
	await _wait(1.6)
	controller.yaw = deg_to_rad(-8.0)
	controller.pitch = -0.05
	await _wait(0.5)
	await _shot("02_office_night2.png")

	# 3. Камеры: сцена.
	security.open_cams()
	security.select_cam("CAM03")
	await _wait(1.0)
	await _shot("03_cameras_stage.png")

	# 4. Камеры: левый коридор.
	security.select_cam("CAM05")
	await _wait(0.8)
	await _shot("04_cameras_corridor.png")

	# 5. Премьера: вся труппа на сцене.
	security.close_cams()
	director.stop()
	security.reset_state()
	director.start_night(5)
	director.set_paused(true)
	_pose_cast_on_stage()
	if is_instance_valid(world.menu_camera):
		world.menu_camera.fov = 54.0
		world.menu_camera.global_position = Vector3(0.0, 3.4, 17.5)
		world.menu_camera.current = true
		world.menu_camera.look_at(Vector3(0, 1.9, 26.0), Vector3.UP)
	await _wait(1.2)
	await _shot("05_cast_on_stage.png")

	# 6. Джумгскейр: Филин у самой камеры.
	security.reset_state()
	if is_instance_valid(world.office_camera):
		world.office_camera.current = true
	var brain := director.brains.get("owl_new") as MascotBrain
	if is_instance_valid(brain):
		director._place_jumpscare(brain)
		security.shake(1.2)
	await _wait(0.35)
	await _shot("06_jumpscare_owl.png")

	# 7. Настройки.
	director.stop()
	enter_menu()
	_open_settings("menu")
	await _wait(0.9)
	await _shot("07_settings.png")
	_close_settings()

	# 8. Экран победы.
	night_end.show_win(3, {"stars": 3, "power": 63, "time": 218.0, "night": 3})
	await _wait(2.0)
	await _shot("08_night_won.png")

	# 9. Поражение.
	night_end.show_loss(4, "prima", "Прима", {"stars": 1, "power": 12, "time": 96.0, "night": 4})
	await _wait(1.6)
	await _shot("09_night_lost.png")

	print("[Capture] готово, папка: ", _capture_dir)
	get_tree().quit()


func _pose_cast_on_stage() -> void:
	var ids := AssetResolver.all_ids()
	var count := ids.size()
	for i in count:
		var id := str(ids[i])
		var brain := director.brains.get(id) as MascotBrain
		if not is_instance_valid(brain):
			continue
		brain.active = false
		brain.set_process(false)
		var x := (float(i) - float(count - 1) * 0.5) * 2.35
		brain.global_position = Vector3(x, 1.15, 26.4 + absf(x) * 0.06)
		brain.rotation.y = 0.0
		if is_instance_valid(brain.rig):
			brain.rig.set_state("idle")
			brain.rig.set_gait(0.0)
			brain.rig.clear_look()


func _dir_make(path: String) -> void:
	if path.begins_with("user://") or path.begins_with("res://"):
		DirAccess.make_dir_recursive_absolute(path)
	elif path.begins_with("/"):
		DirAccess.make_dir_recursive_absolute(path)
	else:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		push_warning("Не удалось захватить кадр: " + file_name)
		return
	if image.get_width() != 1920 or image.get_height() != 1080:
		image.resize(1920, 1080, Image.INTERPOLATE_LANCZOS)
	var path := _capture_dir.path_join(file_name)
	if not path.contains("://"):
		path = ProjectSettings.globalize_path(path)
	var err := image.save_png(path)
	if err != OK:
		push_warning("Ошибка сохранения кадра %s: %s" % [path, err])
		if not _capture_failed:
			_capture_failed = true
	else:
		print("[Capture] ", path, "  ", image.get_width(), "x", image.get_height())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if settings_menu.visible:
			_close_settings()
			get_viewport().set_input_as_handled()
		elif state == MENU:
			pass
