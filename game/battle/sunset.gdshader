shader_type sky;
float hash(vec2 p){return fract(sin(dot(mod(p,77.),vec2(37.7,81.3)))*12345.67);}
float haze(vec2 p){
	vec2 i=floor(p),f=smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
void sky(){
	vec3 d=EYEDIR;
	float h=max(d.y,0.);
	float r=distance(d,normalize(vec3(1.,.31,-.4)));
	vec2 p=d.xz/(h+.09)*vec2(1.7,3.1);
	float cloud=haze(p)*.6+haze(2.4*p)*.29+haze(5.*p)*.11;
	vec3 c=mix(vec3(1.,.45,.16),vec3(.12,.09,.20),smoothstep(.01,.6,h));
	c+=vec3(.95,.48,.18)*exp(-4.*r);
	c=mix(c,vec3(.19,.105,.17),smoothstep(.38,.75,cloud)*smoothstep(.03,.24,h));
	c+=vec3(1.,.82,.49)*(1.-smoothstep(.075,.078,r));
	COLOR=c;
}
