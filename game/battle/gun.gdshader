shader_type spatial;
// Weapons, close to the eye: photo of worn steel, polymer, wood or tape. COLOR.rgb * 2 is a tint,
// COLOR.a the surface (15 glows), UV2.x how open it is, UV2.y how metallic.
uniform sampler2DArray surfaces : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray relief : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform float rl_detail; // 0 on Low, where steel has no sky to reflect
varying flat float layer;
varying vec3 place;

void vertex() {
	layer = floor(COLOR.a * 16.0);
	place = VERTEX;
}

void fragment() {
	if (layer > 14.5) {
		ALBEDO = COLOR.rgb;
		EMISSION = COLOR.rgb * 2.2;
	} else {
		vec3 c = texture(surfaces, vec3(UV, layer)).rgb * COLOR.rgb * 2.0;
		vec3 r = texture(relief, vec3(UV, layer)).xyz;
		float smudge = texture(noise, place.zy * 2.3 + place.x).r;
		float metal = UV2.y * min(rl_detail, 1.0);
		c *= 1.0 + (UV2.y - metal) * 0.9;
		c = mix(c, vec3(0.10, 0.075, 0.052), smoothstep(0.50, 0.80, smudge) * 0.35 + (1.0 - UV2.x) * 0.25); // dust sits in the corners
		vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
		vec2 tx = dFdx(UV), ty = dFdy(UV);
		vec3 t = px * ty.y - py * tx.y, b = py * tx.x - px * ty.x;
		float s = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-20));
		vec2 n = (r.xy * 2.0 - 1.0) * mix(0.30, 0.55, metal);
		NORMAL = normalize(NORMAL + (t * n.x + b * n.y) * s * sign(tx.x * ty.y - tx.y * ty.x));
		ALBEDO = c * mix(0.30, 1.0, UV2.x);
		AO = UV2.x;
		AO_LIGHT_AFFECT = 0.45;
		METALLIC = metal * 0.75;
		ROUGHNESS = clamp(r.z * mix(0.85, 0.62, metal) + (smudge - 0.5) * 0.35, 0.18, 1.0);
		SPECULAR = 0.45;
	}
}
