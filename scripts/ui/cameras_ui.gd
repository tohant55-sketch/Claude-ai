class_name CamerasUi
extends CanvasLayer
## Интерфейс системы наблюдения: 12 камер, карта, помехи, зелёный монитор.

var security: SecuritySystem
var world: TheatreWorld

var _root: Control
var _feed: ColorRect
var _feed_material: ShaderMaterial
var _burst: ColorRect
var _title: Label
var _cam_name: Label
var _time_label: Label
var _map: CameraMap
var _hint: Label
var _distort_label: Label
var _burst_time := 0.0
var _open := false


func setup(sec: SecuritySystem, theatre: TheatreWorld) -> void:
	security = sec
	world = theatre
	layer = 6
	_build()
	security.cams_toggled.connect(_on_toggled)
	security.cam_changed.connect(_on_cam_changed)
	visible = false
	set_process(true)


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiTheme.make_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_feed_material = UiTheme.overlay_material(0.9)
	_feed_material.set_shader_parameter("noise_tint", 0.85)
	_feed_material.set_shader_parameter("scanline_amount", 0.1)
	_feed_material.set_shader_parameter("grain_amount", 0.09)
	_feed_material.set_shader_parameter("aberration", 0.0022)
	_feed_material.set_shader_parameter("vignette_strength", 1.0)
	_feed = UiTheme.overlay_rect(_feed_material)
	_root.add_child(_feed)

	_burst = UiTheme.fade_rect(Color(0.85, 0.9, 0.85, 0.0))
	_root.add_child(_burst)

	# Заголовок.
	var header := HBoxContainer.new()
	header.set_anchors_preset(Control.PRESET_TOP_WIDE)
	header.offset_left = 46
	header.offset_right = -46
	header.offset_top = 24
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(header)
	_title = UiTheme.outline_label("СИСТЕМА НАБЛЮДЕНИЯ", UiTheme.FONT_H2, UiTheme.MONITOR, 6)
	header.add_child(_title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_time_label = UiTheme.outline_label("00:00", UiTheme.FONT_H2, UiTheme.MONITOR, 6)
	header.add_child(_time_label)

	# Название камеры.
	_cam_name = UiTheme.outline_label("", 34, UiTheme.GOLD, 8)
	_cam_name.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_cam_name.offset_left = 46
	_cam_name.offset_top = 74
	_cam_name.offset_right = 900
	_root.add_child(_cam_name)

	# Карта справа.
	var map_panel := PanelContainer.new()
	map_panel.add_theme_stylebox_override("panel", UiTheme.style_panel(Color(0.02, 0.03, 0.025, 0.92), Color(0.35, 0.5, 0.35, 0.7), 2, 3))
	map_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	map_panel.offset_left = -520
	map_panel.offset_right = -46
	map_panel.offset_top = -240
	map_panel.offset_bottom = 240
	map_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(map_panel)
	_map = CameraMap.new()
	_map.custom_minimum_size = Vector2(440, 420)
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.cam_pressed.connect(_on_map_pressed)
	map_panel.add_child(_map)

	# Подсказка снизу.
	_hint = UiTheme.label("Клик по камере или Q / E — переключение   ·   TAB — выйти из камер", UiTheme.FONT_SMALL, UiTheme.MONITOR, HORIZONTAL_ALIGNMENT_CENTER)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -46
	_hint.offset_bottom = -18
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_root.add_child(_hint)

	_distort_label = UiTheme.outline_label("", 24, UiTheme.DANGER, 8)
	_distort_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_distort_label.offset_left = -520
	_distort_label.offset_right = 520
	_distort_label.offset_top = -120
	_distort_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_distort_label)


func _on_toggled(open: bool) -> void:
	_open = open
	visible = open
	if open:
		_burst_time = 0.32
		_on_cam_changed(security.current_cam)
		_map.set_current(security.current_cam)
		_distort_label.text = ""
	else:
		_distort_label.text = ""


func _on_cam_changed(cam_id: String) -> void:
	if not _open:
		return
	_burst_time = 0.22
	_cam_name.text = "%s — %s" % [cam_id, str(world.cam_titles.get(cam_id, ""))]
	_map.set_current(cam_id)


func _on_map_pressed(cam_id: String) -> void:
	if not _open:
		return
	AudioDirector.play_ui("click", -10.0)
	security.select_cam(cam_id)


func set_time_text(text: String) -> void:
	_time_label.text = text


func _process(delta: float) -> void:
	if not _open:
		return
	if _burst_time > 0.0:
		_burst_time -= delta
		_burst.color.a = clampf(_burst_time / 0.32, 0.0, 1.0) * 0.35
	else:
		_burst.color.a = 0.0
	var distortion: float = security.distortion
	_feed_material.set_shader_parameter("aberration", 0.0022 + distortion * 0.006)
	_feed_material.set_shader_parameter("warp", 0.05 + distortion * 0.12)
	_feed_material.set_shader_parameter("desaturate", distortion * 0.5)
	_feed_material.set_shader_parameter("scanline_amount", 0.1 + distortion * 0.08)
	if distortion > 0.35:
		_distort_label.text = "СИГНАЛ ИСКАЖЁН"
	else:
		_distort_label.text = ""
