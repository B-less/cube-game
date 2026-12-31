shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying float seed;

void vertex() {
	seed = fract(MODEL_MATRIX[3].x * 0.371 + MODEL_MATRIX[3].z * 0.137);
	float k = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * k, vec4(0.0, k, 0.0, 0.0), INV_VIEW_MATRIX[2] * k, MODEL_MATRIX[3]);
}

void fragment() {
	float h = 1.0 - UV.y;
	float x = UV.x * 2.0 - 1.0;
	float a = texture(noise, vec2(x * 0.16 + seed, h * 0.20 - TIME * 0.33)).r;
	float b = texture(noise, vec2(x * 0.42 + seed * 5.0 + a * 0.2, h * 0.36 - TIME * 0.62)).r;
	float tongue = a * 0.6 + b * 0.75;
	float heat = (1.0 - x * x * 1.25) * 1.25 - h * 1.5 + (tongue - 0.62) * 1.9;
	heat *= smoothstep(0.0, 0.10, h) * step(abs(x), 0.98);
	heat = clamp(heat, 0.0, 1.0);
	ALBEDO = vec3(2.1, 0.62, 0.10) * heat + vec3(0.9, 0.8, 0.45) * heat * heat * heat * 1.5;
	ALPHA = heat;
}
