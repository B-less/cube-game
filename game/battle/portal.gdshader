shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The light inside a portal: a slow whirl that is pulled towards the middle.

uniform vec3 near_color : source_color = vec3(1.0, 0.45, 0.12);
uniform vec3 far_color : source_color = vec3(0.45, 0.05, 0.30);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float whirl = sin(a * 3.0 + r * 9.0 - TIME * 2.2) * 0.5 + 0.5;
	float fine = sin(a * 8.0 - r * 17.0 + TIME * 3.4) * 0.5 + 0.5;
	float k = whirl * 0.65 + fine * 0.35;
	ALBEDO = mix(far_color, near_color, k) * (0.55 + 1.1 * k) + vec3(1.0, 0.9, 0.7) * smoothstep(0.32, 0.0, r) * 0.9;
	ALPHA = smoothstep(1.0, 0.86, r) * (0.72 + 0.28 * k);
}
