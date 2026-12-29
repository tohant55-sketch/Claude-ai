class_name NightEndScreen
extends CanvasLayer
## Экран конца ночи: победа (06:00) и поражение (вас нашли).

signal retry_pressed
signal next_pressed
signal menu_pressed

const DEATH_HINTS := {
	"owl_damaged": "Повреждённый Филин идёт, пока его точку не видно на камерах. Проверяйте CAM06 и CAM05.",
	"strongman": "Силач ломает левую дверь. Держите её закрытой и включайте приманку (R).",
	"prompter": "Суфлёр ускоряется, когда вы залипаете в камерах. Закрывайте правую дверь заранее.",
	"curtain": "Кулиса выходит в темноте. Включайте фонарь или свет офиса.",
	"prima": "Не смотрите на Приму в камерах дольше пары секунд — она завораживает.",
	"owl_new": "На пятой ночи Новый Филин не любит долгих сеансов наблюдения.",
}

var _root: Control
var _title: Label
var _subtitle: Label
var _stars: Label
var _stats_box: VBoxContainer
var _hint: Label
var _next_button: Button
var _retry_button: Button
var _accent: Color = Color(0.6, 0.6, 0.6)


func _ready() -> void:
	layer = 9
	_build()
	visible = false


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiTheme.make_theme()
	add_child(_root)
	var bg := UiTheme.fade_rect(Color(0.01, 0.01, 0.014, 0.0))
	bg.name = "Bg"
	_root.add_child(bg)
	_root.add_child(UiTheme.overlay_rect(UiTheme.overlay_material(1.2)))

	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.offset_left = -480
	col.offset_right = 480
	col.offset_top = -320
	col.offset_bottom = 320
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	_root.add_child(col)

	_title = UiTheme.outline_label("06:00", 110, UiTheme.GOLD, 12)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	_subtitle = UiTheme.label("СМЕНА ОКОНЧЕНА", UiTheme.FONT_H1, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_subtitle)
	_stars = UiTheme.label("★★★", 44, UiTheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_stars)
	col.add_child(UiTheme.spacer(10))
	col.add_child(UiTheme.hline(UiTheme.GOLD_DIM, 2))
	col.add_child(UiTheme.spacer(10))
	_stats_box = VBoxContainer.new()
	_stats_box.add_theme_constant_override("separation", 6)
	col.add_child(_stats_box)
	_hint = UiTheme.label("", UiTheme.FONT_SMALL, UiTheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(900, 0)
	col.add_child(_hint)
	col.add_child(UiTheme.spacer(16))

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	col.add_child(buttons)
	_retry_button = UiTheme.button("ПОПРОБОВАТЬ СНОВА", UiTheme.GOLD, UiTheme.FONT_BODY)
	_retry_button.custom_minimum_size = Vector2(300, 50)
	_retry_button.pressed.connect(func() -> void:
		AudioDirector.play_ui("click", -8.0)
		retry_pressed.emit()
	)
	buttons.add_child(_retry_button)
	_next_button = UiTheme.button("СЛЕДУЮЩАЯ НОЧЬ", UiTheme.GOLD, UiTheme.FONT_BODY)
	_next_button.custom_minimum_size = Vector2(300, 50)
	_next_button.pressed.connect(func() -> void:
		AudioDirector.play_ui("click", -8.0)
		next_pressed.emit()
	)
	buttons.add_child(_next_button)
	var menu_button := UiTheme.button("В ГЛАВНОЕ МЕНЮ", UiTheme.TEXT_DIM, UiTheme.FONT_BODY)
	menu_button.custom_minimum_size = Vector2(260, 50)
	menu_button.pressed.connect(func() -> void:
		AudioDirector.play_ui("click", -8.0)
		menu_pressed.emit()
	)
	buttons.add_child(menu_button)


func show_win(night: int, stats: Dictionary) -> void:
	_accent = UiTheme.GOLD
	_title.text = "06:00"
	_title.add_theme_color_override("font_color", UiTheme.GOLD)
	_subtitle.text = "СМЕНА ОКОНЧЕНА" if night < 5 else "ВЫ ПРОШЛИ ВСЕ ПЯТЬ НОЧЕЙ"
	_stars.text = "★".repeat(int(stats.get("stars", 1))) + "☆".repeat(3 - int(stats.get("stars", 1)))
	_fill_stats(night, stats)
	_hint.text = "Театр отпускает вас до следующей полуночи." if night < 5 else "Вы выжили там, где не выживал никто. Но Филин ещё смотрит."
	_retry_button.visible = false
	_next_button.visible = night < 5
	if night >= 5:
		_next_button.visible = false
	show_screen(1.2)


func show_loss(night: int, mascot_id: String, mascot_name: String, stats: Dictionary) -> void:
	_accent = UiTheme.DANGER
	_title.text = "ВАС НАШЛИ"
	_title.add_theme_font_size_override("font_size", 84)
	_title.add_theme_color_override("font_color", UiTheme.DANGER)
	_subtitle.text = mascot_name.to_upper()
	_stars.text = ""
	_fill_stats(night, stats)
	_hint.text = str(DEATH_HINTS.get(mascot_id, "Проверяйте камеры чаще и не тратьте питание."))
	_retry_button.visible = true
	_next_button.visible = false
	show_screen(0.6)


func _fill_stats(night: int, stats: Dictionary) -> void:
	for child in _stats_box.get_children():
		child.queue_free()
	_add_stat("Ночь", "%d из 5" % night)
	_add_stat("Питание на конец смены", "%d%%" % int(stats.get("power", 0)))
	_add_stat("Время в смене", _format_time(float(stats.get("time", 0.0))))
	_add_stat("Всего провалов", str(GameState.total_deaths()))


func _add_stat(title: String, value: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var l := UiTheme.label(title, UiTheme.FONT_BODY, UiTheme.TEXT_DIM)
	l.custom_minimum_size = Vector2(360, 0)
	row.add_child(l)
	var v := UiTheme.label(value, UiTheme.FONT_BODY, UiTheme.TEXT)
	row.add_child(v)
	_stats_box.add_child(row)


func _format_time(seconds: float) -> String:
	var total := int(seconds)
	return "%d:%02d" % [total / 60, total % 60]


func show_screen(fade_time: float) -> void:
	visible = true
	var bg := _root.get_node_or_null("Bg") as ColorRect
	if is_instance_valid(bg):
		bg.color = Color(0.01, 0.01, 0.014, 0.0)
		var tween := create_tween()
		tween.tween_property(bg, "color", Color(0.01, 0.01, 0.014, 0.92), fade_time)
	_root.modulate.a = 0.0
	var t2 := create_tween()
	t2.tween_interval(fade_time)
	t2.tween_property(_root, "modulate:a", 1.0, 0.5)
	if _retry_button.visible:
		_retry_button.grab_focus()
	elif _next_button.visible:
		_next_button.grab_focus()


func hide_screen() -> void:
	visible = false
	if is_instance_valid(_root):
		_root.modulate.a = 1.0
