shader_type spatial;
// Everything that stands on the Breakfield: photos of real surfaces, see tools/make_surfaces.py.
// COLOR.rgb * 2 is a tint, COLOR.a the layer. UV2.x: how open to the sky, UV2.y: soot.
uniform sampler2DArray surfaces : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray relief : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float bump = 1.0;
varying vec3 pos;
varying vec3 up;
varying flat float layer;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	layer = floor(COLOR.a * 16.0);
}

void fragment() {
	vec3 c = texture(surfaces, vec3(UV, layer)).rgb * COLOR.rgb * 2.0;
	vec3 r = texture(relief, vec3(UV, layer)).xyz;
	float big = texture(noise, (pos.xz + pos.y * vec2(0.31, 0.17)) * 0.021).r;
	float fine = texture(noise, vec2(pos.x + pos.z, pos.y * 0.09) * 0.16).r; // runs down walls like dirty rain
	float flatness = smoothstep(0.35, 0.8, up.y);
	c *= 0.74 + 0.52 * big;
	c *= mix(1.0, 0.62 + 0.5 * fine, (1.0 - flatness) * 0.8);
	c = mix(c, vec3(0.105, 0.080, 0.058) * (0.7 + r.z * 0.6), flatness * smoothstep(0.40, 0.72, big + fine * 0.3) * 0.75); // dust settles on top
	c = mix(c, vec3(0.10, 0.075, 0.055), smoothstep(0.75, -0.1, pos.y - 1.75) * (1.0 - flatness) * 0.18);
	c = mix(c, vec3(0.012, 0.011, 0.011), clamp(UV2.y * (0.35 + big), 0.0, 0.9));
	// the photo's relief, turned to lie on this face without stored tangents
	vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
	vec2 tx = dFdx(UV), ty = dFdy(UV);
	vec3 t = px * ty.y - py * tx.y, b = py * tx.x - px * ty.x;
	float s = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-20));
	vec2 n = (r.xy * 2.0 - 1.0) * bump;
	NORMAL = normalize(NORMAL + (t * n.x + b * n.y) * s * sign(tx.x * ty.y - tx.y * ty.x));
	float metal = step(5.5, layer) * step(layer, 8.5) * step(0.5, abs(layer - 7.0));
	ALBEDO = c * mix(0.55, 1.0, UV2.x);
	AO = UV2.x;
	AO_LIGHT_AFFECT = 0.35;
	METALLIC = metal * 0.25;
	ROUGHNESS = clamp(r.z, 0.0, 1.0);
	SPECULAR = 0.35;
}
