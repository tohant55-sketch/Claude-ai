class_name UiTheme
extends RefCounted
## Единый визуальный язык интерфейса: палитра, панели, кнопки, типографика.

const BG := Color(0.035, 0.038, 0.045)
const PANEL := Color(0.055, 0.058, 0.068, 0.94)
const PANEL_SOFT := Color(0.08, 0.084, 0.096, 0.88)
const GOLD := Color(0.80, 0.65, 0.34)
const GOLD_DIM := Color(0.42, 0.35, 0.20)
const TEXT := Color(0.87, 0.85, 0.79)
const TEXT_DIM := Color(0.56, 0.55, 0.51)
const RED := Color(0.66, 0.09, 0.12)
const DANGER := Color(0.92, 0.20, 0.14)
const GREEN := Color(0.58, 0.86, 0.48)
const MONITOR := Color(0.62, 0.82, 0.62)

const FONT_TITLE := 78
const FONT_H1 := 42
const FONT_H2 := 28
const FONT_BODY := 20
const FONT_SMALL := 15


static func style_panel(bg: Color = PANEL, border: Color = GOLD_DIM, border_width: int = 2, radius: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(18)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 12
	return sb


static func style_flat(bg: Color, radius: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	return sb


static func style_button(accent: Color = GOLD, filled: bool = false) -> Array:
	var normal := StyleBoxFlat.new()
	normal.bg_color = accent.darkened(0.82) if filled else Color(0.09, 0.09, 0.1, 0.85)
	normal.border_color = accent.darkened(0.35)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(2)
	normal.content_margin_left = 24
	normal.content_margin_right = 24
	normal.content_margin_top = 12
	normal.content_margin_bottom = 12
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = accent.darkened(0.45) if filled else Color(0.17, 0.15, 0.1, 0.95)
	hover.border_color = accent
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = accent.darkened(0.2)
	var focus := hover.duplicate() as StyleBoxFlat
	focus.border_color = accent.lightened(0.2)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.06, 0.06, 0.065, 0.7)
	disabled.border_color = Color(0.24, 0.23, 0.2)
	return [normal, hover, pressed, focus, disabled]


static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = FONT_BODY
	theme.set_font_size("font_size", "Label", FONT_BODY)
	theme.set_color("font_color", "Label", TEXT)
	theme.set_font_size("font_size", "Button", FONT_BODY)
	var styles := style_button(GOLD)
	theme.set_stylebox("normal", "Button", styles[0])
	theme.set_stylebox("hover", "Button", styles[1])
	theme.set_stylebox("pressed", "Button", styles[2])
	theme.set_stylebox("focus", "Button", styles[3])
	theme.set_stylebox("disabled", "Button", styles[4])
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", GOLD.lightened(0.25))
	theme.set_color("font_pressed_color", "Button", Color(1, 1, 1))
	theme.set_color("font_focus_color", "Button", GOLD.lightened(0.3))
	theme.set_color("font_disabled_color", "Button", Color(0.4, 0.39, 0.36))
	theme.set_stylebox("panel", "PanelContainer", style_panel())
	theme.set_stylebox("panel", "Panel", style_panel())
	theme.set_stylebox("background", "ProgressBar", style_flat(Color(0.1, 0.1, 0.11)))
	theme.set_stylebox("fill", "ProgressBar", style_flat(GOLD))
	theme.set_font_size("font_size", "ProgressBar", 13)
	theme.set_color("font_color", "ProgressBar", TEXT)
	# Ползунки: заметная «ручка» вместо дефолтной.
	theme.set_stylebox("slider", "HSlider", style_flat(Color(0.16, 0.15, 0.13), 3))
	theme.set_stylebox("grabber_area", "HSlider", style_flat(GOLD.darkened(0.25), 3))
	theme.set_stylebox("grabber_area_highlight", "HSlider", style_flat(GOLD, 3))
	theme.set_constant("separation", "VBoxContainer", 10)
	theme.set_constant("separation", "HBoxContainer", 12)
	return theme


static func label(text: String, size: int = FONT_BODY, color: Color = TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align as HorizontalAlignment
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


static func outline_label(text: String, size: int, color: Color, outline: int = 6) -> Label:
	var l := label(text, size, color)
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	return l


static func button(text: String, accent: Color = GOLD, size: int = FONT_BODY) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_ALL
	var styles := style_button(accent)
	b.add_theme_stylebox_override("normal", styles[0])
	b.add_theme_stylebox_override("hover", styles[1])
	b.add_theme_stylebox_override("pressed", styles[2])
	b.add_theme_stylebox_override("focus", styles[3])
	b.add_theme_stylebox_override("disabled", styles[4])
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			AudioDirector.play_ui("hover", -22.0)
	)
	return b


static func spacer(height: float = 16.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func hline(color: Color = GOLD_DIM, thickness: int = 2) -> Control:
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size = Vector2(0, thickness)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


static func overlay_material(intensity: float = 1.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/overlay.gdshader")
	mat.set_shader_parameter("vignette_strength", 0.9 * intensity)
	mat.set_shader_parameter("grain_amount", 0.05 * intensity)
	mat.set_shader_parameter("scanline_amount", 0.02)
	mat.set_shader_parameter("aberration", 0.0012)
	mat.set_shader_parameter("warp", 0.03)
	mat.set_shader_parameter("noise_tint", 0.0)
	mat.set_shader_parameter("brightness", 1.0)
	mat.set_shader_parameter("desaturate", 0.0)
	return mat


static func overlay_rect(material: ShaderMaterial) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = Color(1, 1, 1, 1)
	rect.material = material
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect


static func fade_rect(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect
