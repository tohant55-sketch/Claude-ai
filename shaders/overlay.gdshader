# Экраны/оверлеи: виньетка, зерно, сканлайны, аберрация, лёгкое дрожание.
# Используется и в меню, и в HUD, и для картинки с камер наблюдения.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform float vignette_strength : hint_range(0.0, 2.0) = 0.85;
uniform float grain_amount : hint_range(0.0, 0.4) = 0.045;
uniform float scanline_amount : hint_range(0.0, 0.5) = 0.05;
uniform float aberration : hint_range(0.0, 0.02) = 0.0016;
uniform float warp : hint_range(0.0, 0.2) = 0.0;
uniform float brightness : hint_range(0.0, 2.0) = 1.0;
uniform float desaturate : hint_range(0.0, 1.0) = 0.0;
uniform float noise_tint : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(0.62, 0.78, 0.62);
uniform float time_scale = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;

	// Лёгкая бочка-дисторсия (старый монитор).
	vec2 centered = uv * 2.0 - 1.0;
	float r2 = dot(centered, centered);
	centered *= 1.0 + warp * r2;
	uv = centered * 0.5 + 0.5;

	// Хроматическая аберрация.
	float ab = aberration * (0.4 + r2);
	vec3 col;
	col.r = texture(screen_tex, uv + vec2(ab, 0.0)).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - vec2(ab, 0.0)).b;

	// Сканлайны + медленно ползущая полоса.
	float sl = sin(uv.y * 900.0) * 0.5 + 0.5;
	col *= 1.0 - scanline_amount * sl;
	float bar = smoothstep(0.0, 0.12, abs(fract(uv.y - TIME * 0.06 * time_scale) - 0.5));
	col *= mix(0.94, 1.0, bar);

	// Зерно.
	float g = hash21(uv * vec2(1920.0, 1080.0) + vec2(TIME * 37.0 * time_scale, TIME * 17.0 * time_scale));
	col += (g - 0.5) * grain_amount;

	// Тонирование (зелёный монитор наблюдения).
	col = mix(col, col * tint * 1.35, noise_tint);

	// Обесцвечивание (бледный ужас).
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(lum), desaturate);

	// Виньетка.
	float vig = smoothstep(1.25, 0.25, length(centered));
	col *= mix(1.0, vig, clamp(vignette_strength, 0.0, 1.0) * 0.9 + 0.1);

	col *= brightness;
	COLOR = vec4(clamp(col, vec3(0.0), vec3(4.0)), 1.0);
}
