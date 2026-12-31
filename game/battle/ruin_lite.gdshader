shader_type spatial;
render_mode unshaded;
// The same for Low: one photo, light worked out per corner.
uniform sampler2DArray surfaces : source_color, filter_linear_mipmap, repeat_enable;
global uniform vec3 rl_lite_sun_dir;
global uniform vec3 rl_lite_sun_col;
global uniform vec3 rl_lite_amb;
varying vec3 lit;
varying flat float layer;

void vertex() {
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	layer = floor(COLOR.a * 16.0);
	float open = UV2.x;
	lit = rl_lite_amb * (0.62 + 0.38 * n.y) * open * open + rl_lite_sun_col * max(dot(n, -rl_lite_sun_dir), 0.0) * open * 0.72;
	lit *= COLOR.rgb * 2.0 * mix(1.0, 0.16, UV2.y);
}

void fragment() {
	ALBEDO = texture(surfaces, vec3(UV, layer)).rgb * lit;
}
