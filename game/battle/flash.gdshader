shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Burning powder at the muzzle. Turns to the camera; every shot rolls its own shape.
uniform float roll = 0.0;

void vertex() {
	float k = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * k, INV_VIEW_MATRIX[1] * k, INV_VIEW_MATRIX[2] * k, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + roll;
	float tongue = 0.42 + 0.24 * sin(a * 3.0 + roll * 7.0) + 0.17 * sin(a * 7.0 - roll * 3.0) + 0.10 * sin(a * 13.0 + roll);
	float body = clamp(1.0 - r / max(tongue, 0.05), 0.0, 1.0);
	float heart = smoothstep(0.32, 0.0, r);
	float haze = smoothstep(1.0, 0.1, r) * 0.22;
	ALBEDO = vec3(2.2, 0.95, 0.28) * body + vec3(2.0, 1.8, 1.3) * heart + vec3(0.9, 0.35, 0.10) * haze;
	ALPHA = clamp(body + heart + haze, 0.0, 1.0);
}
