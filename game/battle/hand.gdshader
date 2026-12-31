shader_type spatial;
// Gloves and sleeves, close to the eye. The numbers are those of ruin.gdshader.
uniform sampler2DArray surfaces : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray relief : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying flat float layer;
varying vec3 place;

void vertex() {
	layer = floor(COLOR.a * 16.0);
	place = VERTEX;
}

void fragment() {
	vec3 c = texture(surfaces, vec3(UV, layer)).rgb * COLOR.rgb * 2.0;
	vec3 r = texture(relief, vec3(UV, layer)).xyz;
	float dirt = texture(noise, place.xz * 1.9 + place.y).r;
	c = mix(c, vec3(0.085, 0.062, 0.043), smoothstep(0.42, 0.72, dirt) * 0.55); // it has been a long day
	vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
	vec2 tx = dFdx(UV), ty = dFdy(UV);
	vec3 t = px * ty.y - py * tx.y, b = py * tx.x - px * ty.x;
	float s = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-20));
	vec2 n = (r.xy * 2.0 - 1.0) * 0.7;
	NORMAL = normalize(NORMAL + (t * n.x + b * n.y) * s * sign(tx.x * ty.y - tx.y * ty.x));
	ALBEDO = c * mix(0.35, 1.0, UV2.x);
	AO = UV2.x;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = r.z * 0.95;
	SPECULAR = 0.3;
}
