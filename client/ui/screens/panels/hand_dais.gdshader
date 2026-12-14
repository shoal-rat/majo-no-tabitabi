shader_type spatial;
render_mode unshaded, cull_back;
varying vec2 tile;
void vertex(){tile=VERTEX.xz;}
float ink(float d,float w){
	float a=max(.0006,.55*fwidth(d));
	return 1.-smoothstep(w-a,w+a,abs(d));
}
vec2 fold(vec2 p,float a,float n){
	float sector=6.2831853/n;
	float f=mod(a+.5*sector,sector)-.5*sector;
	return vec2(cos(f),abs(sin(f)))*length(p);
}
float facet(vec2 v,vec2 span){
	return abs(v.x)/span.x+abs(v.y)/span.y-1.;
}
void fragment(){
	float r=length(tile), a=atan(tile.x,-tile.y+.00001);
	vec3 gold=vec3(1.,.817,.478), sky=vec3(.39,.92,1.);
	vec2 s=fold(tile,a,8.);
	vec2 u=fold(tile,a+.392699,8.);
	vec2 t=fold(tile,a,32.);
	float cloud=sin(7.*tile.x+2.*tile.y)+.65*cos(5.4*tile.y-3.1*tile.x)+.21*sin(14.*r);
	vec3 col=mix(vec3(.026,.06,.17),vec3(.16,.27,.54),.44+.11*cloud+.13*cos(a*8.));
	col+=vec3(.015,.172,.31)*max(0.,cos(2.*a-.3))*(.36+.64*smoothstep(.6,3.8,r));
	float v=facet(s-vec2(1.43,0),vec2(1.32,.305));
	float w=facet(u-vec2(1.17,0),vec2(.83,.22));
	float brass=ink(r-1.11,.009)+ink(r-1.22,.013)+ink(r-1.68,.006)*.62+ink(r-2.27,.009)+ink(r-2.99,.007);
	float silver=ink(r-.94,.01)+ink(r-1.055,.005)+ink(r-2.79,.009);
	col=mix(col,vec3(.24,.56,.82),.57*(1.-smoothstep(-.05,0.,min(v,w))));
	col+=vec3(.26,.26,.23)*max(0.,1.-abs(v+0.66)*1.5)*(1.-smoothstep(.0,.08,s.y));
	brass+=ink(v,.027)+ink(v+.16,.018)*.62+ink(w,.034);
	// Interlocking orbits and engraved rose petals on cobalt glass.
	float petal=length(s-vec2(1.77,1.14))-1.39;
	float wave=length(u-vec2(1.77,1.14))-1.39;
	brass+=.68*ink(petal,.009)+.49*ink(wave,.007);
	silver+=.8*ink(length(s-vec2(2.42,.0))-.29,.008);
	float jewel=facet(t-vec2(3.21,0.),vec2(.18,.086));
	brass+=ink(jewel,.105)+ink(r-3.02,.009)+ink(r-3.43,.013);
	col=mix(col,sky,.9*(1.-smoothstep(-.49,-.23,jewel)));
	float marks=abs(sin(a*64.))*r/64.;
	brass+=ink(marks,.011)*smoothstep(2.81,2.83,r)*(1.-smoothstep(2.91,2.96,r));
	float emb=cos(32.*a);
	col=mix(col,vec3(.052,.09,.181),.69*smoothstep(3.44,3.52,r));
	brass+=ink(r-3.62-.102*emb,.011)+ink(r-3.62+.102*emb,.006);
	float glow=exp(-abs(r-.95)*10.)+.6*exp(-abs(r-2.79)*18.)+.69*exp(-abs(r-3.84)*11.);
	col=mix(col,gold*(.78+.22*cos(a*3.+.54)),clamp(brass,0.,1.));
	col=mix(col,sky,clamp(silver,0.,1.));
	col+=glow*vec3(.07,.55,.72)*(.72+.28*cos(3.*a+TIME*.75));
	float shadow=exp(-dot(tile*vec2(2.4,1.85),tile*vec2(2.4,1.85)));
	col*=1.-.84*shadow;
	ALBEDO=OUTPUT_IS_SRGB?col:pow(max(col,vec3(0)),vec3(2.2));
}
