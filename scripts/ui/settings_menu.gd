class_name SettingsMenu
extends CanvasLayer
## Настройки графики и звука. Все изменения применяются сразу и сохраняются.

signal back_pressed
signal quality_changed(level: int)

var _root: Control
var _reset_button: Button
var _reset_armed := false
var _reset_timer := 0.0


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false
	set_process(true)


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiTheme.make_theme()
	_root.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_root)
	_root.add_child(UiTheme.fade_rect(Color(0.01, 0.012, 0.016, 0.86)))

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.style_panel(Color(0.05, 0.052, 0.06, 0.97), UiTheme.GOLD_DIM, 2, 4))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -520
	panel.offset_right = 520
	panel.offset_top = -350
	panel.offset_bottom = 350
	_root.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	box.add_child(UiTheme.label("НАСТРОЙКИ", UiTheme.FONT_H1, UiTheme.GOLD))
	box.add_child(UiTheme.hline(UiTheme.GOLD_DIM, 2))
	box.add_child(UiTheme.spacer(6))

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 36)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(columns)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	columns.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	columns.add_child(right)

	left.add_child(UiTheme.label("ГРАФИКА", UiTheme.FONT_H2, UiTheme.TEXT))
	var quality_row := _row(left, "Качество")
	var quality := OptionButton.new()
	quality.add_theme_font_size_override("font_size", UiTheme.FONT_SMALL)
	for name in GameState.QUALITY_NAMES:
		quality.add_item(name)
	quality.selected = GameState.quality_level()
	quality.item_selected.connect(func(idx: int) -> void:
		GameState.set_setting("graphics_quality", idx)
		quality_changed.emit(idx)
		AudioDirector.play_ui("click", -8.0)
	)
	quality_row.add_child(quality)
	_add_slider(left, "Угол обзора", "fov", 60.0, 95.0, 1.0, "°")
	_add_slider(left, "Чувствительность мыши", "mouse_sensitivity", 0.05, 0.6, 0.01, "")
	_add_check(left, "Полный экран", "fullscreen")
	_add_check(left, "Вертикальная синхронизация", "vsync")
	_add_check(left, "Плёночное зерно", "film_grain")
	_add_check(left, "Покачивание камеры", "head_bob")

	right.add_child(UiTheme.label("ЗВУК", UiTheme.FONT_H2, UiTheme.TEXT))
	_add_slider(right, "Общая громкость", "master_volume", 0.0, 1.0, 0.01, "")
	_add_slider(right, "Музыка", "music_volume", 0.0, 1.0, 0.01, "")
	_add_slider(right, "Звуки", "sfx_volume", 0.0, 1.0, 0.01, "")
	right.add_child(UiTheme.spacer(10))
	right.add_child(UiTheme.label("УПРАВЛЕНИЕ", UiTheme.FONT_H2, UiTheme.TEXT))
	var controls := UiTheme.label(
		"Tab — камеры\nF — фонарь\nA / D — левая / правая дверь\nR — музыка-приманка\nQ / E — переключение камер\nEsc — пауза",
		UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	right.add_child(controls)

	box.add_child(UiTheme.spacer(6))
	box.add_child(UiTheme.hline(Color(0.3, 0.28, 0.24), 1))
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	box.add_child(bottom)
	_reset_button = UiTheme.button("СБРОСИТЬ ПРОГРЕСС", UiTheme.DANGER, UiTheme.FONT_SMALL)
	_reset_button.pressed.connect(_on_reset)
	bottom.add_child(_reset_button)
	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(grow)
	var back := UiTheme.button("НАЗАД", UiTheme.GOLD, UiTheme.FONT_BODY)
	back.custom_minimum_size = Vector2(180, 46)
	back.pressed.connect(func() -> void:
		AudioDirector.play_ui("click", -8.0)
		back_pressed.emit()
	)
	bottom.add_child(back)


func _row(parent: VBoxContainer, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := UiTheme.label(title, UiTheme.FONT_SMALL, UiTheme.TEXT)
	l.custom_minimum_size = Vector2(240, 0)
	row.add_child(l)
	parent.add_child(row)
	return row


func _add_slider(parent: VBoxContainer, title: String, key: String, min_value: float, max_value: float, step: float, suffix: String) -> void:
	var row := _row(parent, title)
	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = float(GameState.get_setting(key, min_value))
	slider.custom_minimum_size = Vector2(220, 24)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value_label := UiTheme.label(_format_value(slider.value, suffix), UiTheme.FONT_SMALL, UiTheme.GOLD)
	value_label.custom_minimum_size = Vector2(60, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = _format_value(value, suffix)
		GameState.set_setting(key, value)
	)
	row.add_child(slider)
	row.add_child(value_label)


func _format_value(value: float, suffix: String) -> String:
	if suffix == "":
		return "%d%%" % int(round(value * 100.0)) if value <= 1.0 else "%.2f" % value
	if suffix == "°":
		return "%d%s" % [int(round(value)), suffix]
	return "%.2f%s" % [value, suffix]


func _add_check(parent: VBoxContainer, title: String, key: String) -> void:
	var row := _row(parent, title)
	var check := CheckButton.new()
	check.button_pressed = bool(GameState.get_setting(key, false))
	check.focus_mode = Control.FOCUS_ALL
	check.toggled.connect(func(pressed: bool) -> void:
		GameState.set_setting(key, pressed)
		AudioDirector.play_ui("click", -10.0)
	)
	row.add_child(check)


func _on_reset() -> void:
	if not _reset_armed:
		_reset_armed = true
		_reset_timer = 4.0
		_reset_button.text = "ТОЧНО? НАЖМИТЕ ЕЩЁ РАЗ"
		AudioDirector.play_ui("deny", -6.0)
		return
	GameState.reset_progress()
	_reset_armed = false
	_reset_button.text = "ПРОГРЕСС СБРОШЕН"
	AudioDirector.play_ui("click", -6.0)


func open() -> void:
	visible = true
	_reset_armed = false
	if is_instance_valid(_reset_button):
		_reset_button.text = "СБРОСИТЬ ПРОГРЕСС"


func close() -> void:
	visible = false


func _process(delta: float) -> void:
	if _reset_armed:
		_reset_timer -= delta
		if _reset_timer <= 0.0:
			_reset_armed = false
			_reset_button.text = "СБРОСИТЬ ПРОГРЕСС"
