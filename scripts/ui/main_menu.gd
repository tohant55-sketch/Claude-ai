class_name MainMenu
extends CanvasLayer
## Главное меню: анимированный вход, выбор ночи, продолжение.

signal continue_pressed
signal new_game_pressed
signal night_pressed(night: int)
signal settings_pressed
signal quit_pressed

var _root: Control
var _title: Label
var _subtitle: Label
var _menu_box: VBoxContainer
var _nights_box: HBoxContainer
var _info: Label
var _continue_button: Button
var _buttons: Array = []
var _pulse_tween: Tween


func _ready() -> void:
	layer = 10
	_build()
	refresh()
	visible = false


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiTheme.make_theme()
	add_child(_root)

	# Затемнение слева: заголовок читается на любой картинке.
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0, 0, 0, 0.9), Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.width = 512
	grad_tex.height = 8
	grad_tex.fill_from = Vector2(0, 0.5)
	grad_tex.fill_to = Vector2(1, 0.5)
	var shade := TextureRect.new()
	shade.texture = grad_tex
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)

	var vignette := UiTheme.overlay_rect(UiTheme.overlay_material(1.15))
	vignette.modulate.a = 0.9
	_root.add_child(vignette)

	# Колонка меню.
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	col.offset_left = 96
	col.offset_top = -300
	col.offset_right = 96 + 620
	col.offset_bottom = 300
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 8)
	_root.add_child(col)

	_subtitle = UiTheme.label("Т Е А Т Р   « П О Л У Н О Ч Н Ы Й »", 18, UiTheme.GOLD)
	col.add_child(_subtitle)
	_title = UiTheme.outline_label("ПОЛУНОЧНЫЙ", UiTheme.FONT_TITLE, UiTheme.TEXT, 10)
	col.add_child(_title)
	var sub2 := UiTheme.label("THE MIDNIGHT SHOW", 16, UiTheme.TEXT_DIM)
	col.add_child(sub2)
	col.add_child(UiTheme.spacer(14))
	col.add_child(UiTheme.hline(UiTheme.GOLD_DIM, 2))
	col.add_child(UiTheme.spacer(18))

	_menu_box = VBoxContainer.new()
	_menu_box.add_theme_constant_override("separation", 8)
	col.add_child(_menu_box)

	_continue_button = _menu_button("ПРОДОЛЖИТЬ", func() -> void: continue_pressed.emit(), UiTheme.GOLD, true)
	_menu_button("НОВАЯ ИГРА", func() -> void: new_game_pressed.emit(), UiTheme.GOLD, true)
	var nights_label := UiTheme.label("НОЧЬ:", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	_menu_box.add_child(nights_label)
	_nights_box = HBoxContainer.new()
	_nights_box.add_theme_constant_override("separation", 6)
	_menu_box.add_child(_nights_box)
	for i in range(1, 6):
		var b := UiTheme.button(str(i), UiTheme.GOLD_DIM, UiTheme.FONT_BODY)
		b.custom_minimum_size = Vector2(56, 44)
		b.pressed.connect(_on_night.bind(i))
		_nights_box.add_child(b)
	_menu_button("НАСТРОЙКИ", func() -> void: settings_pressed.emit(), UiTheme.TEXT_DIM, true)
	_menu_button("ВЫХОД", func() -> void: quit_pressed.emit(), UiTheme.TEXT_DIM, true)

	col.add_child(UiTheme.spacer(18))
	_info = UiTheme.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM)
	col.add_child(_info)

	var footer := UiTheme.label("© Театр «Полуночный». Ночная смена 00:00 — 06:00", UiTheme.FONT_SMALL, Color(0.4, 0.39, 0.36))
	footer.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	footer.offset_left = 96
	footer.offset_top = -52
	footer.offset_bottom = -24
	_root.add_child(footer)


func _menu_button(text: String, action: Callable, accent: Color, enabled: bool) -> Button:
	var b := UiTheme.button(text, accent, 24)
	b.custom_minimum_size = Vector2(420, 52)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.disabled = not enabled
	b.pressed.connect(func() -> void:
		AudioDirector.play_ui("click", -8.0)
		action.call()
	)
	_menu_box.add_child(b)
	_buttons.append(b)
	return b


func _on_night(night: int) -> void:
	if not GameState.is_night_unlocked(night):
		AudioDirector.play_ui("deny", -8.0)
		return
	AudioDirector.play_ui("click", -8.0)
	night_pressed.emit(night)


func show_menu() -> void:
	visible = true
	refresh()
	_play_intro()
	if not _buttons.is_empty():
		(_buttons[0] as Button).grab_focus()


func refresh() -> void:
	var has_progress := GameState.has_any_progress()
	_continue_button.disabled = not has_progress
	var cont := GameState.continue_night()
	_continue_button.text = "ПРОДОЛЖИТЬ — НОЧЬ %d" % cont if has_progress else "ПРОДОЛЖИТЬ"
	var idx := 0
	for child in _nights_box.get_children():
		var b := child as Button
		var night := idx + 1
		b.disabled = not GameState.is_night_unlocked(night)
		b.text = str(night) if GameState.is_night_unlocked(night) else "×"
		idx += 1
	var completed: Array = GameState.progress.get("completed", [])
	var deaths := GameState.total_deaths()
	_info.text = "Пройдено ночей: %d из 5    ·    провалов: %d" % [completed.size(), deaths]


func _play_intro() -> void:
	_subtitle.modulate.a = 0.0
	_title.modulate.a = 0.0
	for b in _buttons:
		(b as Button).modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_subtitle, "modulate:a", 1.0, 0.5)
	tween.parallel().tween_property(_title, "modulate:a", 1.0, 0.9)
	var delay := 0.15
	for b in _buttons:
		var btn := b as Button
		tween.tween_property(btn, "modulate:a", 1.0, 0.25).set_delay(delay)
		delay += 0.05
	# Медленное «дыхание» заголовка (один tween на всё время жизни меню).
	if is_instance_valid(_pulse_tween):
		_pulse_tween.kill()
	_pulse_tween = create_tween().set_loops()
	_pulse_tween.tween_property(_title, "modulate", Color(1.0, 0.98, 0.94), 2.4).set_trans(Tween.TRANS_SINE)
	_pulse_tween.tween_property(_title, "modulate", Color(0.88, 0.86, 0.8), 2.4).set_trans(Tween.TRANS_SINE)
