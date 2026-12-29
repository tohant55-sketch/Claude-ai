class_name CameraMap
extends Control
## Схема театра для системы наблюдения: комнаты, точки камер, текущая камера.
## Рисуется кодом — никаких картинок, поэтому масштабируется без потерь.

signal cam_pressed(cam_id: String)

const ROOMS := [
	{"name": "ЗАКУЛИСЬЕ", "rect": Rect2(0.04, 0.03, 0.92, 0.10)},
	{"name": "СЦЕНА", "rect": Rect2(0.26, 0.155, 0.48, 0.14)},
	{"name": "ЗАЛ", "rect": Rect2(0.20, 0.32, 0.60, 0.45)},
	{"name": "ЛЕВ", "rect": Rect2(0.035, 0.155, 0.12, 0.62)},
	{"name": "ПРАВ", "rect": Rect2(0.845, 0.155, 0.12, 0.62)},
	{"name": "ОФИС", "rect": Rect2(0.40, 0.83, 0.20, 0.13)},
]

const CAMS := {
	"CAM01": Vector2(0.50, 0.895),
	"CAM02": Vector2(0.50, 0.74),
	"CAM03": Vector2(0.50, 0.225),
	"CAM04": Vector2(0.285, 0.205),
	"CAM05": Vector2(0.095, 0.28),
	"CAM06": Vector2(0.095, 0.70),
	"CAM07": Vector2(0.905, 0.70),
	"CAM08": Vector2(0.905, 0.28),
	"CAM09": Vector2(0.50, 0.075),
	"CAM10": Vector2(0.635, 0.895),
	"CAM11": Vector2(0.215, 0.175),
	"CAM12": Vector2(0.885, 0.075),
}

var current := ""
var buttons: Dictionary = {}
var _hovered := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false
	for id in CAMS.keys():
		var b := Button.new()
		b.text = str(id).substr(3, 2)
		b.custom_minimum_size = Vector2(38, 24)
		b.size = Vector2(38, 24)
		b.add_theme_font_size_override("font_size", 13)
		var styles := UiTheme.style_button(UiTheme.GOLD)
		for key in ["normal", "hover", "pressed", "focus"]:
			var sb := (styles[0] as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb.content_margin_left = 2
			sb.content_margin_right = 2
			sb.content_margin_top = 1
			sb.content_margin_bottom = 1
			if key == "hover" or key == "focus":
				sb.bg_color = Color(0.3, 0.24, 0.1, 0.95)
			sb.border_color = UiTheme.GOLD_DIM
			b.add_theme_stylebox_override(key, sb)
		b.pressed.connect(func() -> void: cam_pressed.emit(str(id)))
		b.mouse_entered.connect(func() -> void:
			_hovered = str(id)
			AudioDirector.play_ui("hover", -24.0)
			queue_redraw()
		)
		b.mouse_exited.connect(func() -> void:
			_hovered = ""
			queue_redraw()
		)
		add_child(b)
		buttons[id] = b
	resized.connect(_layout_buttons)
	_layout_buttons()
	queue_redraw()


func _layout_buttons() -> void:
	for id in buttons.keys():
		var b := buttons[id] as Button
		var p: Vector2 = CAMS[id]
		b.position = Vector2(p.x * size.x - b.size.x * 0.5, p.y * size.y - b.size.y * 0.5)
	queue_redraw()


func set_current(cam_id: String) -> void:
	current = cam_id
	for id in buttons.keys():
		var b := buttons[id] as Button
		var active: bool = str(id) == cam_id
		var sb := (b.get_theme_stylebox("normal") as StyleBoxFlat).duplicate() as StyleBoxFlat
		sb.bg_color = Color(0.55, 0.4, 0.12, 0.95) if active else Color(0.09, 0.09, 0.1, 0.9)
		sb.border_color = UiTheme.GOLD if active else UiTheme.GOLD_DIM
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_color_override("font_color", Color(0, 0, 0) if active else UiTheme.TEXT)
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var w := size.x
	var h := size.y
	# Фон-подложка.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.025, 0.85), true)
	for room in ROOMS:
		var r: Rect2 = room["rect"]
		var rect := Rect2(Vector2(r.position.x * w, r.position.y * h), Vector2(r.size.x * w, r.size.y * h))
		draw_rect(rect, Color(0.06, 0.09, 0.07, 0.9), true)
		draw_rect(rect, Color(0.4, 0.55, 0.4, 0.55), false, 1.5)
		var label: String = room["name"]
		var fs := 11
		var text_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var pos := Vector2(rect.position.x + rect.size.x * 0.5 - text_size.x * 0.5, rect.position.y + 13)
		draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.55, 0.75, 0.55, 0.75))
	# Соединительные линии (коридоры к офису).
	var office_center := Vector2(0.5 * w, 0.895 * h)
	draw_line(office_center, Vector2(0.09 * w, 0.775 * h), Color(0.35, 0.5, 0.35, 0.45), 1.5)
	draw_line(office_center, Vector2(0.91 * w, 0.775 * h), Color(0.35, 0.5, 0.35, 0.45), 1.5)
	# Метка «вы здесь».
	var pulse := 3.0 + sin(Time.get_ticks_msec() * 0.003) * 1.5
	draw_circle(office_center, pulse, Color(0.9, 0.85, 0.4, 0.9))
	draw_string(font, office_center + Vector2(-22, 26), "ВЫ ЗДЕСЬ", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.9, 0.85, 0.4, 0.8))
	# Точки камер.
	for id in CAMS.keys():
		if id == current:
			continue
		var p: Vector2 = CAMS[id]
		draw_circle(Vector2(p.x * w, p.y * h), 2.0, Color(0.4, 0.6, 0.4, 0.7))
	if _hovered != "" and CAMS.has(_hovered):
		var hp: Vector2 = CAMS[_hovered]
		draw_arc(Vector2(hp.x * w, hp.y * h), 24.0, 0.0, TAU, 24, Color(0.8, 0.7, 0.4, 0.8), 1.5)
