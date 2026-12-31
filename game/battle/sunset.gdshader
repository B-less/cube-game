shader_type sky;
// The picture from tools/make_sky.py, turned so that its sun is where the light comes from.
uniform sampler2D picture : source_color, filter_linear, repeat_enable;
uniform float turn = 0.0;

void sky() {
	float el = asin(clamp(EYEDIR.y, 0.0, 1.0)) / (0.5 * PI);
	float az = atan(EYEDIR.x, EYEDIR.z) - turn;
	COLOR = textureLod(picture, vec2(az / TAU + 0.5, clamp(1.0 - pow(el, 1.0 / 1.35), 0.002, 0.998)), 0.0).rgb * 2.0;
	COLOR *= mix(0.72, 1.0, smoothstep(-0.12, 0.0, EYEDIR.y));
}
