class_name GameHud
extends CanvasLayer
## HUD ночной смены: часы, питание, двери, фонарь, приманка, подсказки.

var security: SecuritySystem
var director: NightDirector
var world: TheatreWorld

var _root: Control
var _night_label: Label
var _clock_label: Label
var _power_bar: ProgressBar
var _power_label: Label
var _usage_label: Label
var _door_left: Panel
var _door_right: Panel
var _door_left_label: Label
var _door_right_label: Label
var _battery_bar: ProgressBar
var _battery_label: Label
var _distract_label: Label
var _message: Label
var _message_time := 0.0
var _subtitle: Label
var _subtitle_time := 0.0
var _prompt: Label
var _vignette: ColorRect
var _danger_rect: ColorRect
var _danger_alpha := 0.0
var _hud_visible := true
var _last_power_int := -1
var _last_usage := -1.0
var _power_bucket := -1
var _last_battery_int := -1
var _last_flash_state := false


func setup(sec: SecuritySystem, dir: NightDirector, theatre: TheatreWorld) -> void:
	security = sec
	director = dir
	world = theatre
	layer = 5
	_build()
	_connect_signals()
	set_process(true)


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiTheme.make_theme()
	add_child(_root)

	_vignette = UiTheme.overlay_rect(UiTheme.overlay_material(1.0))
	_vignette.visible = bool(GameState.get_setting("film_grain", true))
	_root.add_child(_vignette)

	_danger_rect = UiTheme.fade_rect(Color(0.5, 0.02, 0.02, 0.0))
	_root.add_child(_danger_rect)

	# Верхняя полоса.
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 42
	top.offset_top = 26
	top.offset_right = -42
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(top)

	_night_label = UiTheme.label("НОЧЬ 1", UiTheme.FONT_H1, UiTheme.GOLD)
	_night_label.custom_minimum_size = Vector2(280, 0)
	top.add_child(_night_label)

	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(center)
	_clock_label = UiTheme.outline_label("00:00", 54, UiTheme.TEXT, 8)
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(_clock_label)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(300, 0)
	right.alignment = BoxContainer.ALIGNMENT_END
	top.add_child(right)
	_power_label = UiTheme.label("ПИТАНИЕ 100%", UiTheme.FONT_BODY, UiTheme.TEXT)
	_power_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_power_label)
	_power_bar = ProgressBar.new()
	_power_bar.max_value = 100.0
	_power_bar.value = 100.0
	_power_bar.show_percentage = false
	_power_bar.custom_minimum_size = Vector2(260, 10)
	right.add_child(_power_bar)
	_usage_label = UiTheme.label("расход ×1.0", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_usage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_usage_label)

	# Двери.
	var doors := HBoxContainer.new()
	doors.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	doors.offset_left = 42
	doors.offset_top = -190
	doors.offset_bottom = -42
	doors.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(doors)
	_door_left = _door_chip("ЛЕВАЯ\nA", doors)
	_door_right = _door_chip("ПРАВАЯ\nD", doors)
	_door_left_label = _door_left.get_child(0) as Label
	_door_right_label = _door_right.get_child(0) as Label

	# Правая нижняя колонка: фонарь, приманка.
	var bottom_right := VBoxContainer.new()
	bottom_right.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bottom_right.offset_left = -330
	bottom_right.offset_top = -170
	bottom_right.offset_right = -42
	bottom_right.offset_bottom = -42
	bottom_right.alignment = BoxContainer.ALIGNMENT_END
	bottom_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bottom_right)
	_battery_label = UiTheme.label("ФОНАРЬ — 100%", UiTheme.FONT_SMALL, UiTheme.TEXT)
	_battery_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bottom_right.add_child(_battery_label)
	_battery_bar = ProgressBar.new()
	_battery_bar.max_value = 100.0
	_battery_bar.value = 100.0
	_battery_bar.show_percentage = false
	_battery_bar.custom_minimum_size = Vector2(240, 8)
	bottom_right.add_child(_battery_bar)
	_distract_label = UiTheme.label("R — ПРИМАНКА ГОТОВА", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_distract_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bottom_right.add_child(_distract_label)

	# Подсказка снизу.
	_prompt = UiTheme.label("TAB камеры   ·   F фонарь   ·   A/D двери   ·   R приманка   ·   ESC пауза", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_prompt.offset_top = -34
	_prompt.offset_bottom = -10
	_root.add_child(_prompt)

	# Сообщения-предупреждения.
	_message = UiTheme.outline_label("", 24, UiTheme.DANGER, 8)
	_message.set_anchors_preset(Control.PRESET_CENTER)
	_message.offset_left = -520
	_message.offset_right = 520
	_message.offset_top = 210
	_message.offset_bottom = 250
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.modulate.a = 0.0
	_root.add_child(_message)

	# Субтитры.
	_subtitle = UiTheme.outline_label("", 22, UiTheme.TEXT, 8)
	_subtitle.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_subtitle.offset_left = -620
	_subtitle.offset_right = 620
	_subtitle.offset_top = -140
	_subtitle.offset_bottom = -60
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.modulate.a = 0.0
	_root.add_child(_subtitle)


func _door_chip(title: String, parent: HBoxContainer) -> Panel:
	var panel := Panel.new()
	panel.custom_minimum_size = Vector2(150, 84)
	panel.add_theme_stylebox_override("panel", UiTheme.style_panel(Color(0.07, 0.07, 0.08, 0.9), UiTheme.GOLD_DIM, 2, 3))
	var label := UiTheme.label(title, UiTheme.FONT_SMALL, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(label)
	parent.add_child(panel)
	return panel


func _connect_signals() -> void:
	security.power_changed.connect(_on_power)
	security.door_changed.connect(_on_door)
	security.flashlight_changed.connect(_on_flashlight)
	security.distraction_changed.connect(func(_active: bool) -> void: pass)
	security.power_failed.connect(_on_power_failed)
	security.cams_toggled.connect(_on_cams)
	director.hour_changed.connect(_on_hour)
	director.warning.connect(show_warning)
	director.subtitle.connect(show_subtitle)
	director.night_started.connect(_on_night_started)


func _on_night_started(night: int) -> void:
	_night_label.text = "НОЧЬ %d" % night
	_danger_alpha = 0.0
	_last_power_int = -1
	_last_battery_int = -1


func _on_hour(hour: int) -> void:
	_clock_label.text = "%02d:00" % hour
	_clock_label.modulate = UiTheme.GOLD
	var tween := create_tween()
	tween.tween_property(_clock_label, "modulate", UiTheme.TEXT, 1.2)


func _on_power(value: float, p_usage: float) -> void:
	_power_bar.value = value
	var percent := int(round(value))
	if percent != _last_power_int:
		_last_power_int = percent
		_power_label.text = "ПИТАНИЕ %d%%" % percent
		var bucket := 2 if value > 50.0 else (1 if value > 20.0 else 0)
		if bucket != _power_bucket:
			_power_bucket = bucket
			var col: Color = UiTheme.GREEN if bucket == 2 else (UiTheme.GOLD if bucket == 1 else UiTheme.DANGER)
			_power_label.add_theme_color_override("font_color", col)
			_power_bar.add_theme_stylebox_override("fill", UiTheme.style_flat(col.darkened(0.15)))
	if absf(p_usage - _last_usage) >= 0.05:
		_last_usage = p_usage
		_usage_label.text = "расход ×%.1f" % p_usage


func _on_door(side: String, closed: bool) -> void:
	var panel := _door_left if side == "left" else _door_right
	var label := _door_left_label if side == "left" else _door_right_label
	var border := UiTheme.DANGER if closed else UiTheme.GOLD_DIM
	panel.add_theme_stylebox_override("panel", UiTheme.style_panel(Color(0.07, 0.07, 0.08, 0.9), border, 2, 3))
	var base := "ЛЕВАЯ\nA" if side == "left" else "ПРАВАЯ\nD"
	label.text = base + ("\nЗАКРЫТА" if closed else "\nОТКРЫТА")
	label.add_theme_color_override("font_color", UiTheme.DANGER if closed else UiTheme.TEXT)


func _on_flashlight(on: bool, battery: float) -> void:
	_battery_bar.value = battery
	var percent := int(round(battery))
	if percent == _last_battery_int and on == _last_flash_state:
		return
	_last_battery_int = percent
	_last_flash_state = on
	_battery_label.text = "ФОНАРЬ %s — %d%%" % ["ВКЛ" if on else "ВЫКЛ", percent]
	_battery_label.add_theme_color_override("font_color", UiTheme.GOLD if on else UiTheme.TEXT_DIM)


func _on_power_failed() -> void:
	show_warning("ПИТАНИЕ 0% — ДВЕРИ ОТКРЫТЫ")
	_danger_alpha = 0.35


func _on_cams(open: bool) -> void:
	_hud_visible = not open
	_root.visible = _hud_visible


func show_warning(text: String) -> void:
	_message.text = text
	_message_time = 4.5
	_message.modulate.a = 1.0
	AudioDirector.play_ui("deny", -24.0)


func show_subtitle(text: String) -> void:
	_subtitle.text = text
	_subtitle_time = 6.0
	_subtitle.modulate.a = 1.0


func set_hud_visible(value: bool) -> void:
	_hud_visible = value
	_root.visible = value


func _process(delta: float) -> void:
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time < 0.8:
			_message.modulate.a = clampf(_message_time / 0.8, 0.0, 1.0)
	if _subtitle_time > 0.0:
		_subtitle_time -= delta
		if _subtitle_time < 1.0:
			_subtitle.modulate.a = clampf(_subtitle_time / 1.0, 0.0, 1.0)
	# Приманка.
	if is_instance_valid(security):
		if security.distraction_cooldown() > 0.0:
			_distract_label.text = "ПРИМАНКА — %d с" % int(ceil(security.distraction_cooldown()))
			_distract_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		else:
			_distract_label.text = "R — ПРИМАНКА ГОТОВА"
			_distract_label.add_theme_color_override("font_color", UiTheme.GOLD)
		# Красная пульсация при нулевом питании.
		if security.powered_down:
			_danger_alpha = 0.22 + 0.12 * sin(Time.get_ticks_msec() * 0.004)
	_danger_rect.color.a = lerpf(_danger_rect.color.a, _danger_alpha, clampf(delta * 2.5, 0.0, 1.0))
