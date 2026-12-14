shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 gem = vec3(.24,.88,1.);
uniform float seed = 0.0;
uniform float forming = 1.0;
uniform float flash = -1.;
uniform bool burst = false;
float sq(float x){return x*x;}
float band(float x,float w){return 1.-smoothstep(w,w+.026,abs(x));}
float star(vec2 p) {
	vec2 a=abs(p);
	return exp(-6.*length(p))+.67*exp(-min(a.x,a.y)*65.-length(p)*4.4);
}
void fragment(){
	vec2 p=(UV-.5)*(burst?5.8:3.64);
	float r=length(p);
	float a=atan(p.y,p.x+.00001);
	float time=TIME+seed;
	vec3 gold=vec3(1.,.819,.478);
	vec3 col=vec3(0.);
	float alpha=0.;
	if(!burst) {
		float turn=a-time*.32;
		float petal=pow(abs(cos(turn*3.)),5.);
		float petals=band(r-.69+.17*petal,.011)+.5*band(r-.72+.16*petal,.006);
		float crown=band(r-1.11,.009)*smoothstep(-.47,.1,cos(4.*a+time*1.17));
		float ticks=band(r-.92,.043)*band(sin(24.*turn),.34);
		float dial=band(r-.45,.015)+band(r-.83,.011)+petals*.75+.55*ticks;
		float rim=exp(-abs(r-1.)*7.);
		float iris=star(p*1.32);
		float halo=.36*rim+1.15*exp(-r*r*5.)+.13*exp(-r*r);
		float body=1.-smoothstep(.94,1.,r);
		col=mix(gem*.63,vec3(.018,.026,.13)+gem*(.22+.12*cos(6.*turn)*sin(9.*r)),body);
		col+=gem*(halo*.66+dial)+gold*(crown+iris);
		col+=vec3(.66,.8,.93)*max(0.,1.-forming)*exp(-r*r);
		alpha=max(body*.95,clamp(halo*.56+crown,0.,1.));
	} else {
		float t=clamp(flash,0.,1.);
		float front=1.-pow(1.-t,3.);
		float trail=exp(-abs(r-front*2.39)*14.)+.55*band(r-front*1.89,.01);
		float light=star(p/(.24+front))*(1.-t)*3.1;
		float rays=pow(abs(sin(a*11.+seed)),12.)*exp(-sq((r-front*1.4)*1.95));
		float sparks=0.;
		for(int i=0;i<3;i++) {
			float k=float(i);
			float q=a*(4.+k)+k*5.7+seed+t*.54;
			float d=r-(.43+front*(1.16+.63*sin(floor(q/6.283+.5)*7.31+seed+k)));
			sparks+=exp(-sq(sin(q*.5)*19.)-sq(d*8.));
		}
		col=gem*(.96+trail)+gold*(.27+rays+.7*sparks)+vec3(light);
		alpha=(1.-smoothstep(.12,1.,t))*clamp(.8*trail+.84*rays+light+sparks*2.4,0.,1.);
	}
	ALBEDO=OUTPUT_IS_SRGB ? col : pow(max(col,vec3(0)),vec3(2.2));
	ALPHA=alpha;
}
