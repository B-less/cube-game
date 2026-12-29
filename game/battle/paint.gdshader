shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform bool ground = false;
varying vec3 pos;
void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
float grain(vec2 p){
	vec3 v=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
void fragment(){
	vec3 c=COLOR.rgb;
	if(ground){
		c *= .89+.14*grain(floor(pos.xz*3.))+.13*grain(floor(pos.xz*12.));
	} else {
		c=sqrt(max(c,vec3(.0)));
		c *= .68+.32*smoothstep(-.25,1.6,pos.y);
	}
	ALBEDO=c;
	EMISSION=c*(.23+1.05*smoothstep(.77,.99,max(c.r,c.b)));
	ROUGHNESS=1.;
}
