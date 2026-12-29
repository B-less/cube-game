shader_type spatial;
// A whole character in one draw call. tools/pack_character.py says what each number means.

uniform vec3 trim : source_color = vec3(0.3, 0.9, 1.0); // a friend's colour
uniform float own_trim = 0.0; // 1: use it where the character glows
uniform float wind = 0.2;

varying vec2 surface;

void vertex() {
	surface = vec2(UV.y, UV2.x);
	// the skeleton lies on its back: x is sideways, y is ahead and z is up
	float k = UV2.y * wind;
	VERTEX.x += k * 0.10 * sin(TIME * 7.0 + VERTEX.z * 9.0);
	VERTEX.z += k * 0.05 * sin(TIME * 5.3 + VERTEX.z * 7.0);
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(1.75)); // a little lighter than true, so navy does not turn black at dusk
	c = mix(c, trim, own_trim * step(COLOR.a, 0.5));
	ALBEDO = c;
	ROUGHNESS = surface.x;
	METALLIC = surface.y;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// a soft edge of light keeps dark clothes readable at dusk
	EMISSION = c * (UV.x * 2.4 + 0.10) + (c + 0.03) * edge * edge * edge * 0.45;
}
