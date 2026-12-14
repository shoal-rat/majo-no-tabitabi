shader_type canvas_item;
render_mode unshaded;

// A clear morning above the cloud deck. Leave the centre quiet for the targets.
float wave(float x) {
	return 0.53*sin(6.7*x)+0.23*sin(15.1*x+1.1)+0.11*sin(32.7*x)+0.06*sin(71.3*x+1.0);
}
void fragment() {
	vec2 uv=UV;
	vec2 p=(uv-vec2(0.73,0.22))*vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.0);
	float r=length(p);
	vec3 sky=mix(vec3(0.17,0.36,0.62),vec3(0.69,0.87,0.89),smoothstep(-0.02,0.44,uv.y));
	sky+=vec3(0.43,0.29,0.12)*exp(-r*5.7);
	float cloud = wave(uv.x*2.2+TIME*0.004)+0.4*wave(uv.x*3.1-uv.y*4.1);
	float band = (uv.y-0.20-0.055*sin(uv.x*7.0))*15.0;
	sky=mix(sky,vec3(1.,0.92,0.81),0.31*smoothstep(-0.2,0.52,cloud+0.3-band*band));
	sky=mix(sky,vec3(1.,0.94,0.75),0.87*(1.0-smoothstep(0.068,0.070,r)));
	sky+=vec3(0.20,0.16,0.07)*(1.0-smoothstep(0.,0.0015,abs(r-0.085)));
	for(int i=0;i<3;i++) {
		float k=float(i);
		float y=0.36+0.07*k-0.075*abs(uv.x-0.48)*2.0;
		float h=y+0.061*wave(uv.x*4.+3.7*k);
		vec3 layer=mix(vec3(0.58,0.71,0.82),vec3(0.21,0.44,0.55),k*0.5);
		layer+=vec3(0.18,0.17,0.11)*smoothstep(0.,0.11,uv.y-h);
		sky=mix(sky,layer,0.85*smoothstep(h-0.001,h+0.001,uv.y));
	}
	float mist=0.47+wave(uv.x*3.0+TIME*0.012)*0.024;
	sky=mix(sky,vec3(0.94,0.93,0.81),smoothstep(0.41,mist+0.015,uv.y));
	if(uv.y>mist) {
		float d=(uv.y-mist)/(1.0-mist);
		float v=wave(uv.x*4.+d*4.0+TIME*0.04)+0.26*wave(uv.x*5.-15.*d);
		sky=mix(vec3(0.86,0.91,0.89),vec3(0.31,0.62,0.76),sqrt(d));
		sky+=vec3(0.14,0.10,0.07)*v;
		sky+=vec3(0.26,0.16,0.08)*exp(-abs(uv.x-0.73)*17.0)*smoothstep(-0.1,0.24,v);
	}
	COLOR=vec4(sky,1.);
}
