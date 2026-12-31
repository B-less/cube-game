shader_type spatial;
render_mode unshaded;
uniform sampler2DArray surfaces : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 pad = vec4(782.0, 34.0, 11.0, 23.0);
global uniform vec3 rl_lite_sun_dir;
global uniform vec3 rl_lite_sun_col;
global uniform vec3 rl_lite_amb;
varying vec3 pos;
varying vec3 lit;
varying float steep;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lit = (rl_lite_amb * COLOR.r + rl_lite_sun_col * max(dot(NORMAL, -rl_lite_sun_dir), 0.0) * 0.85) * mix(1.0, 0.12, COLOR.g);
	lit *= mix(0.45, 1.0, smoothstep(-0.1, 0.9, pos.y));
	steep = NORMAL.y;
}

void fragment() {
	vec2 p = pos.xz;
	float k = texture(noise, p * 0.027 + 0.4).r;
	float mud = smoothstep(1.45, 0.45, pos.y + (k - 0.5) * 1.6);
	float rock = smoothstep(0.90, 0.80, steep);
	float layer = rock > mud ? 3.0 : (mud > 0.01 ? 1.0 : 2.0);
	float much = max(max(rock, mud), smoothstep(0.52, 0.80, k) * 0.55);
	vec2 away = max(abs(p - pad.xy) - pad.zw, 0.0);
	if (length(away) < 0.1) { layer = 9.0; much = 1.0; }
	vec3 c = mix(texture(surfaces, vec3(p * 0.31, 0.0)).rgb, texture(surfaces, vec3(p * (layer == 2.0 ? 0.85 : 0.36), layer)).rgb * (layer == 2.0 ? 0.7 : 1.2), much);
	ALBEDO = c * lit * (0.66 + 0.68 * k);
}
