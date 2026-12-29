class_name PauseMenu
extends CanvasLayer
## Пауза: игра замирает (get_tree().paused), слой работает всегда.

signal resume_pressed
signal settings_pressed
signal menu_pressed
signal quit_pressed


func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false


func _build() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.make_theme()
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(root)
	root.add_child(UiTheme.fade_rect(Color(0.008, 0.009, 0.012, 0.82)))
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.style_panel(Color(0.05, 0.052, 0.06, 0.97), UiTheme.GOLD_DIM, 2, 4))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -230
	panel.offset_right = 230
	panel.offset_top = -240
	panel.offset_bottom = 240
	root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(UiTheme.label("ПАУЗА", UiTheme.FONT_H1, UiTheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(UiTheme.hline(UiTheme.GOLD_DIM, 2))
	box.add_child(UiTheme.spacer(8))
	_button(box, "ПРОДОЛЖИТЬ", func() -> void: resume_pressed.emit())
	_button(box, "НАСТРОЙКИ", func() -> void: settings_pressed.emit())
	_button(box, "В ГЛАВНОЕ МЕНЮ", func() -> void: menu_pressed.emit())
	_button(box, "ВЫХОД", func() -> void: quit_pressed.emit())
	box.add_child(UiTheme.spacer(8))
	var hint := UiTheme.label("Смена приостановлена. Часы стоят.", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(hint)


func _button(parent: VBoxContainer, text: String, action: Callable) -> void:
	var b := UiTheme.button(text, UiTheme.GOLD, UiTheme.FONT_BODY)
	b.custom_minimum_size = Vector2(400, 48)
	b.pressed.connect(func() -> void:
		AudioDirector.play_ui("click", -8.0)
		action.call()
	)
	parent.add_child(b)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause"):
		resume_pressed.emit()
		get_viewport().set_input_as_handled()


func open() -> void:
	visible = true
	AudioDirector.play_ui("click", -10.0)


func close() -> void:
	visible = false
