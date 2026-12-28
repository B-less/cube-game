// Leaves and grass: a colour per plant and a gentle sway in the wind.
shader_type spatial;
render_mode cull_disabled;
uniform vec3 col_a : source_color;
uniform vec3 col_b : source_color;
uniform float sway = 0.3;
varying float v_mix;
varying float v_shade;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_mix = fract(sin(dot(wp.xz, vec2(12.9898, 78.233))) * 43758.5453);
	v_shade = 0.62 + 0.45 * smoothstep(-0.6, 0.9, NORMAL.y) + 0.12 * sin(VERTEX.x * 9.0 + VERTEX.y * 7.0 + VERTEX.z * 8.0);
	float w = sin(TIME * 1.6 + wp.x * 0.3 + wp.z * 0.2) * sway * max(VERTEX.y, 0.0) * 0.03;
	VERTEX.x += w;
	VERTEX.z += w * 0.6;
}
void fragment() {
	ALBEDO = mix(col_a, col_b, v_mix) * v_shade;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
}
