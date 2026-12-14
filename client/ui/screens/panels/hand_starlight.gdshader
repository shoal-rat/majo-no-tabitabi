shader_type canvas_item;
render_mode unshaded;
float rnd(vec2 p) {
	vec3 b=fract(vec3(p.xyx)*vec3(.1031,.103,.0973));
	b+=dot(b,b.yzx+33.33);
	return fract((b.x+b.y)*b.z);
}
float twinkle(vec2 v) {
	vec2 i=floor(v);
	vec2 d=fract(v)-.18-.64*vec2(rnd(i+5.),rnd(i+23.));
	float n=rnd(i+31.);
	float pulse=.53+.44*sin(1.92*TIME+41.*n);
	float r=length(d);
	float star=exp(-r*22.)*.93+exp(-r*r*830.);
	vec2 a=abs(d);
	star+=.9*exp(-min(a.x,a.y)*182.-r*8.6);
	return star*pulse*smoothstep(.65,.97,n);
}
void fragment() {
	vec2 scale=vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.);
	vec2 p=UV*scale;
	vec3 col=texture(TEXTURE,UV).rgb;
	col+=vec3(.75,.95,1.)*twinkle(p*12.8);
	col+=vec3(1.,.83,.56)*twinkle(p*19.7+4.);
	for(int i=0;i<3;i++) {
		float k=float(i);
		float phase=(TIME+4.8*k)/(12.8+1.4*k);
		float t=fract(phase)*5.8;
		if(t<1.) {
			float h=rnd(vec2(floor(phase),k));
			vec2 dir=normalize(vec2(-1.,.32+.34*h));
			vec2 q=p-vec2((.35+h*.75)*scale.x,.076+.12*k)-dir*t*.67;
			float a=dot(q,dir);
			float b=abs(dot(q,vec2(dir.y,-dir.x)));
			col+=vec3(.58,.8,1.)*sin(t*3.14159)*(exp(-length(q)*143.)+exp(-b*810.-abs(a)*11.)*step(a,0.));
		}
	}
	COLOR=vec4(col,1.);
}
