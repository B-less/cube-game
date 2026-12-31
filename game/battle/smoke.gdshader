shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// A column of black smoke that turns to the camera. INSTANCE_CUSTOM is not needed: the place decides the mood.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_tint = vec3(0.62, 0.42, 0.27);
varying float seed;

void vertex() {
	seed = fract(MODEL_MATRIX[3].x * 0.371 + MODEL_MATRIX[3].z * 0.137);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], vec4(0.0, 1.0, 0.0, 0.0), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float h = 1.0 - UV.y;
	vec2 p = vec2(UV.x - 0.30 - h * h * 0.38, h);
	float width = 0.055 + 0.27 * h;
	vec2 q = vec2(p.x * 0.42 + seed, h * 0.55 + seed * 3.0);
	float a = texture(noise, q - vec2(0.0, TIME * 0.022)).r;
	float b = texture(noise, q * 2.7 + vec2(a * 0.16, -TIME * 0.06)).r;
	float puff = a * 0.62 + b * 0.38;
	float x = (p.x + (a - 0.5) * 0.30 * h) / width;
	float body = 1.0 - x * x;
	float d = smoothstep(0.0, 0.55, body - (1.0 - puff) * 1.05 + 0.32);
	d *= smoothstep(0.0, 0.03, h) * (1.0 - smoothstep(0.35, 0.98, h));
	float light = smoothstep(0.35, 0.75, b + x * 0.16);
	vec3 c = mix(vec3(0.022, 0.020, 0.020), vec3(0.20, 0.17, 0.15), light * (0.35 + h * 0.65));
	c = mix(c, sun_tint * 0.6, h * h * 0.55);
	ALBEDO = c + vec3(1.0, 0.33, 0.06) * exp(-h * 38.0) * 0.9 * body;
	ALPHA = clamp(d, 0.0, 1.0) * mix(0.94, 0.55, h);
}
