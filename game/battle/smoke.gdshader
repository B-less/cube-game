shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
void vertex(){
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],vec4(0.,1.,0.,0.),INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment(){
	float h=1.-UV.y;
	float a=TIME*1.6+h*24.+MODEL_MATRIX[3].x;
	float w=.12+.39*h+.05*sin(a)+.056*sin(2.46*a);
	float x=abs(UV.x-.33-h*.28-.045*cos(a*.58));
	float fire=(1.-smoothstep(0.,.23+.035*sin(a),h))*(1.-smoothstep(.0,.19,x));
	ALBEDO=mix(vec3(.105,.08,.12),vec3(2.7,.78,.06),fire);
	ALPHA=(1.-smoothstep(.0,w,x))*(1.-smoothstep(.18,1.,h))*.87;
}
