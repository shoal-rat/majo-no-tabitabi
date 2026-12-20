shader_type canvas_item;
render_mode unshaded;

// The expensive sky is drawn once per viewport size. Starlight and meteors
// are composited on this plate by hand_starlight.
float hash(vec2 p) {
	vec3 b = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	b += dot(b,b.yzx+33.33);
	return fract((b.x+b.y)*b.z);
}
float noise2(vec2 v) {
	vec2 i=floor(v), f=fract(v);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
	           mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
float cloud(vec2 v) {
	float n=0., a=.52;
	for(int i=0;i<6;i++) {
		n+=a*noise2(v);
		v=mat2(vec2(1.63,1.23),vec2(-1.23,1.63))*v+3.267;
		a*=.493;
	}
	return n;
}
float sq(float x) {return x*x;}
vec2 turn(vec2 p,float a) {
	return vec2(p.x*cos(a)-p.y*sin(a),p.x*sin(a)+p.y*cos(a));
}
vec3 dust(vec2 p,float count,float size,float cut) {
	vec2 cell=floor(p*count);
	float id=hash(cell);
	vec2 d=fract(p*count)-.15-.7*vec2(hash(cell+17.),hash(cell+57.));
	float r=length(d)*size;
	float b=smoothstep(cut,1.,id);
	vec3 col=mix(vec3(.33,.67,1.),vec3(1.,.79,.58),hash(cell+99.));
	return col*b*(exp(-r*r*1.6)+.19*exp(-r*1.3));
}
vec3 spiral(vec2 p) {
	p=turn(p,.32);
	p.y*=2.6;
	float r=length(p);
	float a=atan(p.y,p.x+.00001)+3.6*log(.021+r);
	float arms=.5+.5*cos(2.*a+2.6*cloud(p*42.));
	float d=cloud(p*78.);
	float l=exp(-r*14.)*(.25+arms*arms)*(.2+1.9*d);
	return vec3(.54,.48,1.)*l+vec3(1.,.7,.42)*exp(-r*42.)+vec3(1.,.96,.79)*exp(-r*112.);
}
vec3 giant(vec3 background,vec2 p) {
	// Oblique ring plane. Hide the far side behind the globe and cast
	// the globe's shadow across the sunward edge of the inner rings.
	vec2 q=turn(p,.33);
	float r=length(q);
	float orbit=length(vec2(q.x,q.y*4.6));
	vec3 col=background;
	col+=vec3(.15,.38,.9)*exp(-abs(r-1.)*5.5);
	if(r<1.005) {
		vec3 n=vec3(q,sqrt(max(0.,1.-r*r)));
		float latitude=n.y-.212*n.z;
		float x=atan(n.x,n.z+.001);
		float w=cloud(vec2(x*2.,latitude*12.));
		float bands=sin(23.*latitude+3.*w)+.26*sin(110.*latitude+11.*w);
		vec3 stone=mix(vec3(.115,.19,.56),vec3(.76,.55,.72),.44+.5*bands*.7+.23*w);
		stone=mix(stone,vec3(1.,.77,.57),.47*smoothstep(.57,.93,w));
		float light=dot(n,normalize(vec3(.85,-.37,.12)));
		float edge=pow(1.-n.z,2.1);
		vec3 face=vec3(.024,.043,.15)+stone*(.115+.86*smoothstep(-.24,.79,light));
		face+=vec3(.36,.64,1.)*edge*(.4+max(light,0.));
		face*=1.-.39*smoothstep(.045,.12,.12-abs(latitude-.23*n.x-.16))*step(0.,n.x);
		col=mix(col,face,1.-smoothstep(.988,1.005,r));
	}
	if((q.y>0. || r>1.) && orbit<2.48 && orbit>1.19) {
		float ink=smoothstep(1.21,1.48,orbit)*(1.-smoothstep(2.07,2.41,orbit));
		ink*=.52+.33*noise2(vec2(orbit*63.,3.))+.18*cos(orbit*52.);
		ink*=.23+.77*smoothstep(.014,.038,abs(orbit-1.91));
		ink+=.40*exp(-sq((orbit-2.31)*95.))+.18*exp(-sq((orbit-1.33)*67.));
		vec3 metal=mix(vec3(.57,.68,1.),vec3(1.,.8,.59),smoothstep(-2.,1.,q.x));
		metal*=.33+.67*smoothstep(-1.57,-.62,q.x+.5*q.y);
		col=mix(col,metal,clamp(ink,0.,1.));
	}
	return col+vec3(.43,.64,1.)*exp(-abs(r-1.)*77.);
}
void fragment() {
	float ar=SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x;
	vec2 p=(UV-.5)*vec2(ar,1.);
	vec2 s=turn(p,.31);
	s.y+=.105+.074*sin(4.3*s.x);
	float warp=cloud(s*3.1+vec2(17.,8.));
	float a=cloud(s*vec2(5.,9.)+2.8*warp);
	float b=cloud(s*vec2(14.,21.)+vec2(a*2.,warp*3.));
	float t=s.y+.26*(warp-.5)+.055*(a-.5);
	float haze=exp(-sq(t*3.1));
	float lane=exp(-sq(t*10.));
	float detail=clamp(.19+.8*a+.62*b,0.,1.4);
	float cuts=smoothstep(.22,.62,.56*a+.44*b);
	vec3 col=mix(vec3(.012,.025,.095),vec3(.084,.075,.22),warp);
	col+=mix(vec3(.09,.18,.42),vec3(.34,.06,.36),a)*haze*detail;
	vec3 gas=mix(vec3(.09,.64,.91),vec3(.81,.25,.62),smoothstep(.18,.72,warp+.25*sin(6.*s.x)));
	col+=gas*haze*cuts*cuts*.56;
	col+=vec3(.31,.58,.86)*lane*(.075+1.29*pow(b,3.))*cuts;
	col+=vec3(.87,.64,.55)*exp(-sq((t+.03)*28.))*.45*pow(cuts,3.);
	col*=1.-.36*lane*(1.-smoothstep(.34,.56,a*.77+b*.23));
	col+=vec3(.21,.1,.4)*exp(-sq((p.y-.17+.093*sin(5.*p.x))*6.))*cloud(p*8.);
	float px=SCREEN_PIXEL_SIZE.y;
	col+=dust(p+1.,64.,.012/px,.76)*(.29+haze*.42);
	col+=dust(p+4.,119.,.007/px,.55)*(.14+lane*.48);
	col+=dust(p+7.,203.,.0045/px,.52)*(.036+lane*.44);
	col+=dust(p,31.,.023/px,.89)*.87;
	vec2 gal=(UV-vec2(.807,.225))*vec2(ar,1.);
	if(length(gal)<.52) col+=spiral(gal);
	float scale=clamp(ar/1.53,.61,1.);
	vec2 globe=(UV-vec2(.148,.246))*vec2(ar,1.)/(.112*scale);
	if(length(globe)<2.82) col=giant(col,globe);
	vec2 moon=(UV-vec2(.363,.239))*vec2(ar,1.);
	float m=length(moon);
	col+=vec3(.21,.45,.95)*exp(-m*54.);
	col=mix(col,vec3(.10,.12,.32)+vec3(.84,.72,.72)*smoothstep(.021,.027,length(moon+vec2(.009,-.005))),1.-smoothstep(.020,.022,m));
	// A second, much nearer atmosphere below the floating observatory.
	float rim=.666+.165*p.x*p.x+.038*p.x;
	float h=UV.y-rim;
	col+=vec3(.055,.34,.64)*exp(-abs(h)*19.);
	if(h>-.012) {
		vec2 sea=vec2(p.x*3.,sqrt(max(h,0.))*6.);
		float swirls=cloud(sea*vec2(4.,14.));
		float land=smoothstep(.25,.78,cloud(sea*4.+swirls));
		vec3 dusk=mix(vec3(.026,.092,.225),vec3(.115,.195,.38),land);
		dusk+=vec3(.18,.37,.54)*pow(swirls,2.5);
		dusk+=vec3(.93,.51,.28)*pow(noise2(sea*78.),6.)*land*land;
		dusk+=vec3(.2,.62,.86)*exp(-abs(h)*29.);
		col=mix(col,dusk,smoothstep(-.002,.003,h));
	}
	col+=vec3(.53,.82,1.)*exp(-abs(h)*255.);
	col*=1.-.36*exp(-sq((UV.y-.397)*8.));
	COLOR=vec4(col,1.);
}
