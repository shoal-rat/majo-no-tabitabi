// Opaque, walkable ice. Refracted seams live at two apparent depths
// without sampling a second scene or losing the top to alpha sorting.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/local.gdshaderinc"
MV_LOCAL vec2 life = vec2(1.0,1.0);
varying vec3 local_p;
varying vec3 mineral;
varying vec3 local_eye;

void vertex() {
	local_p = VERTEX;
	mineral = COLOR.rgb;
	local_eye = (inverse(MODELVIEW_MATRIX) * vec4(0.,0.,0.,1.)).xyz - VERTEX;
}

vec2 inclusions(vec2 p) {
	vec3 v = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	v += dot(v,v.yzx + 33.33);
	return fract((v.xx+v.yz)*v.zy);
}

// Follow the boundary between the two closest grains. A feathered
// shoulder on one side of the fault catches a second line of light.
vec2 fault(vec2 p) {
	vec2 id = floor(p);
	vec2 f = p-id;
	float a = 9.;
	float b = 9.;
	vec2 key = vec2(0.);
	for (int j=-1;j<=1;j++){
		for (int i=-1;i<=1;i++){
			vec2 cell = vec2(float(i),float(j));
			vec2 site = inclusions(id + cell);
			vec2 d = cell - f + .17 + site*.66;
			float k = dot(d,d);
			if (k < a) {
				b = a;
				a = k;
				key = site;
			} else {
				b = min(b,k);
			}
		}
	}
	return vec2(sqrt(b)-sqrt(a),key.x);
}

void fragment() {
	vec3 p = local_p;
	vec3 ray = normalize(local_eye);
	vec3 n = normalize(NORMAL);
	float view = abs(dot(n,normalize(VIEW)));
	float rim = pow(clamp(1.-view,0.,1.),3.);
	float r = length(p.xz);
	float h = clamp(p.y,0.,1.);
	float pixel = min(.034,length(fwidth(p)));
	float upper = mineral.b;
	float melt = clamp(1.-life.y,0.,1.);
	// The shallow frost fern stays still. A deeper fault slides under
	// it at grazing angles. Less parallax on the thin melting ledge.
	vec2 q = p.xz + .119*ray.xz * (1.-.47*h)*(1.-.72*melt);
	vec2 cell = (q + vec2(.021*sin(q.y*13.),.011*cos(q.x*24.)))*3.95;
	vec2 line = fault(cell + vec2(.37*h,.14*sin(h*12.)) * (1.-upper));
	float width = min(.069,pixel*2.7);
	float silver = 1.-smoothstep(.004,.012+width,line.x);
	float fern = 0.;
	if (upper>.5) {
		// Dendrites along six axes, tertiary barbs at the rim.
		float theta = abs(mod(atan(p.z,p.x+.00001)+.523599,1.047198)-.523599);
		vec2 s = vec2(cos(theta),sin(theta))*r;
		float u = s.x - s.y*.57735;
		float bar = abs(fract((u+.014)*8.4)-.5);
		float side = 1.-smoothstep(.009,.027+pixel*3.1,abs(s.y-s.x*.118));
		float twig = (1.-smoothstep(.014,.064+pixel*9.,bar))*(1.-smoothstep(.049,.225,s.y));
		float axis = 1.-smoothstep(.005,.013+pixel*1.6,s.y);
		float bud = 1.-smoothstep(.002,.009+pixel,abs(s.y+.59*abs(s.x-.818)-.044));
		fern = max(bud,max(axis,max(.29*side,.92*twig)))*smoothstep(.015,.13,r)*(1.-smoothstep(.85,.89,r));
		fern *= 1.-.86*melt;
	}
	float chip = 1.-smoothstep(.017,.13+width,line.x);
	float frost = (.5+.5*cos(q.x*21. - q.y*7.1 + sin(q.y*13. + h*2.2))) * line.y;
	float rimline = smoothstep(.62,.996,r);
	float top = min(1., upper + smoothstep(.91,1.,h)*.65);
	float film = .052 + .34*rimline + .15*top + .13*frost;
	vec3 core = mix(vec3(.014,.075,.212),vec3(.036,.361,.53),.53*mix(mineral.r,frost,upper)+.47*line.y);
	core += vec3(.23,.36,.33) * pow(clamp(frost,0.,1.),3.)*.55;
	core = mix(core,vec3(.021,.11,.327),fern*.34);
	vec3 sky = vec3(.43,.88,.98);
	float shaft = abs(fract(7.5*UV.x + .21*sin(5.*h) + mineral.r*3.1)-.5);
	float streak = 1. - smoothstep(.024,.068 + width,shaft);
	float prism = 0.5+.5*cos(17.*h+5.9*mineral.r+sin(UV.x*4.6+h*7.7));
	float side = 1.-upper;
	float parallel = side * (.55*prism + .34*streak) * (.44+h*.56);
	vec3 pigment = mix(core,sky,clamp(film*.62 + parallel*.45,0.,1.));
	float frost_edge = smoothstep(.78,.97,r+.055*frost) * top;
	float snow = (.31+.25*line.y)*frost_edge + .31*frost*rimline + .09*parallel;
	snow *= .61 + .39*smoothstep(.72,1.0,h);
	snow *= 1.-.57*melt;
	pigment *= mineral.g*(.54+.46*mix(mineral.r,.6,upper));
	pigment *= (.76+.24*top)*(.85+.15*line.y);
	pigment = mix(pigment,vec3(.74,.927,1.),clamp(snow,0.,.93));
	float refracted = (silver*.73 + chip*.28)*(.32+.68*rimline)*(.39+.61*top)*(.3+.70*frost);
	// Fractional reflection of a cold dome along the vertical facets.
	vec3 dir = (INV_VIEW_MATRIX * vec4(reflect(-VIEW,n),0.)).xyz;
	float glint_band = .5+.5*cos(dir.x*7.7+dir.z*3.14+dir.y*3.);
	glint_band *= .24+.76*smoothstep(-.53,.85,dir.y);
	pigment += vec3(.27,.40,.65)*glint_band*(.07+.15*prism + .11*rim);
	float glint = pow(clamp(1.0-abs(dot(normalize(VIEW),normalize(vec3(.63,.62,.47)))),0.,1.),9.);
	float bright = refracted + .24*rim + .08*glint + .19*parallel + .11*frost_edge + .48*fern;
	float fresh = 1.-smoothstep(.20,1.17,life.x);
	float wave = 1.-smoothstep(.005,.069,abs(r-fract(life.x*.97)));
	vec3 white = vec3(.88,1.,1.);
	vec3 glow = pigment*.23 + vec3(.3,.89,1.)*bright*.52;
	glow += vec3(.56,.92,1.)*fern*(.17+.37*wave*fresh);
	glow += fresh*(vec3(.04,.19,.28) + vec3(.48,.98,1.) * (refracted + wave*.39));
	ALBEDO = mv_surface_out(mix(pigment,white,clamp(bright*.73,0.,.87)));
	EMISSION = mv_surface_out(glow*(1.-.36*melt));
	FOG = mv_air(VERTEX,INV_VIEW_MATRIX,CAMERA_VISIBLE_LAYERS);
}
