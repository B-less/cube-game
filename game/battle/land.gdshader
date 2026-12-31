shader_type spatial;
// The ground: trampled dirt, mud in the low parts, gravel, and rock where it is steep.
// COLOR.r: how open to the sky, COLOR.g: burnt.
uniform sampler2DArray surfaces : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray relief : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 pad = vec4(782.0, 34.0, 11.0, 23.0);
varying vec3 pos;
varying vec3 up;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = NORMAL;
}

void fragment() {
	vec2 p = pos.xz;
	vec4 far = texture(noise, p * 0.0061);
	float patchy = texture(noise, p * 0.027 + 0.4).r;
	float torn = texture(noise, p * 0.13).r;
	vec3 dirt = texture(surfaces, vec3(p * 0.31, 0.0)).rgb;
	vec3 wide_dirt = texture(surfaces, vec3(p.yx * 0.057, 0.0)).rgb;
	// one more surface at a time: rock, mud or gravel
	float steep = smoothstep(0.90, 0.80, up.y + (torn - 0.5) * 0.16);
	float wet = smoothstep(1.45, 0.25, pos.y + (patchy - 0.5) * 1.6);
	float stony = smoothstep(0.60, 0.80, patchy * 0.75 + torn * 0.25);
	float other = steep > max(wet, 0.01) ? 3.0 : (wet > stony ? 1.0 : 2.0);
	float much = other > 2.5 ? steep : (other < 1.5 ? wet : stony * 0.85);
	vec2 away = max(abs(p - pad.xy) - pad.zw, 0.0);
	float paved = 1.0 - smoothstep(0.05, 0.4, length(away) + (torn - 0.42) * 1.5 + (0.45 - patchy) * 1.1);
	if (paved > 0.5) { other = 9.0; much = 1.0; }
	float scale = other > 2.5 ? 0.24 : (other < 1.5 ? 0.42 : 0.9);
	vec3 c2 = texture(surfaces, vec3(p * scale, other)).rgb;
	float bite = clamp((much - 0.5) * 1.7 + 0.5 + (dot(c2, vec3(1.4)) - 0.42) * 1.2, 0.0, 1.0) * step(0.02, much);
	vec3 r = mix(texture(relief, vec3(p * 0.31, 0.0)).xyz, texture(relief, vec3(p * scale, other)).xyz, bite);
	vec3 c = mix(mix(vec3(dot(dirt, vec3(0.36, 0.36, 0.28))), dirt, 0.72) * (0.42 + wide_dirt * 3.6), mix(vec3(dot(c2, vec3(0.33))), c2, 0.8) * (other < 1.5 ? 1.35 : (other < 2.5 ? 0.80 : 0.95)), bite);
	c *= 0.50 + 0.56 * far.r;
	c = mix(c, c * vec3(1.05, 1.0, 0.92), smoothstep(0.4, 0.7, patchy) * 0.5);
	float shore = smoothstep(0.9, -0.1, pos.y);
	c *= mix(1.0, 0.45, shore);
	float burnt = clamp(COLOR.g * (0.55 + torn), 0.0, 1.0);
	c = mix(c, vec3(0.016, 0.014, 0.013), burnt * 0.92);
	vec2 n = (r.xy * 2.0 - 1.0) * (1.0 - smoothstep(40.0, 110.0, -VERTEX.z));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(up + vec3(n.x, 0.0, -n.y) * 0.34), 0.0)).xyz);
	ALBEDO = c * mix(0.6, 1.0, COLOR.r);
	AO = COLOR.r;
	ROUGHNESS = mix(r.z, 0.38, max(shore, (other < 1.5 ? bite * smoothstep(0.5, 0.75, far.r) : 0.0)));
	SPECULAR = 0.3;
}
