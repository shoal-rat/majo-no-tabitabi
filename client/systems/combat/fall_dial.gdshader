// The outer boundary stays put. A separate travelling ring closes
// the last gap in simulation time. The edge is legible on snow and moss.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://render/local.gdshaderinc"
#include "res://render/colour_space.gdshaderinc"
MV_LOCAL vec4 pigment;
MV_LOCAL vec4 cardinal;
MV_LOCAL vec4 diagonal;
MV_LOCAL float life = 0.0;

void vertex() {
	vec2 p = VERTEX.xz;
	float r = length(p);
	if (r > .0001) {
		// Piecewise linear interpolation over eight triangular sectors.
		// Barycentric weights keep every linear slope exactly linear.
		vec2 side = abs(p);
		float hx = p.x >= 0.0 ? cardinal.x : cardinal.z;
		float hz = p.y >= 0.0 ? cardinal.y : cardinal.w;
		float bisect = p.x >= 0.0 ? (p.y >= 0.0 ? diagonal.x : diagonal.w) : (p.y >= 0.0 ? diagonal.y : diagonal.z);
		float inner = min(side.x,side.y);
		float grade = dot(side - inner, vec2(hx,hz)) + 1.414214*inner*bisect;
		float vane = step(1.5, UV.y);
		float size = max(length(MODEL_MATRIX[0].xyz),.02);
		float h = clamp(size,1.58,2.52) * (1.0 + .50*smoothstep(.72,.99,life)) / size;
		VERTEX.y = grade + VERTEX.y * mix(1.0,h,vane);
	}
}

float line(float d, float halfwidth, float aa) {
	return 1.0 - smoothstep(max(.0,halfwidth - .5*aa),halfwidth + aa,abs(d));
}

void fragment() {
	vec2 p = (UV-.5)*2.;
	float age = clamp(life,0.,1.);
	float accent = smoothstep(.72,.99,age);
	vec3 dye = pigment.rgb;
	vec3 light = mix(vec3(1.45,1.03,.50),vec3(.68,1.27,1.60),smoothstep(.06,.38,dye.b-dye.r));
	vec3 edge = dye*.34 + vec3(.039,.011,.036);
	vec3 color;
	float opacity;
	float r = length(p);
	float aa = clamp(fwidth(r)*.70,.002,.048);
	if (UV.y >= 1.5) {
		float gold = 1.-smoothstep(.0,.56,abs(UV.x));
		color = mix(edge,light,.12 + gold*.76 + .12*accent);
		opacity = .82 + accent*.15;
	} else {
		float theta = atan(p.y,abs(p.x)<.00001?.00001:p.x);
		float f = .12+.85*age;
		float front = line(r-f,.011+.010*accent,aa);
		float rim = line(r-.980,.019,aa);
		float lip = line(r-.929,.007,aa);
		float annulus = 1.-smoothstep(.85,.96,abs(r-.94)*12.);
		float sector = abs(fract(theta*1.9098593+.5)-.5);
		float barb = line(sector*.45+.70*abs(r-.85)-.066,.009,aa) * smoothstep(.72,.81,r);
		float shaft = line(sector,.026,aa)*line(r-.875,.077,aa);
		float spark = max(barb,shaft);
		float hand = smoothstep(.45,.99,cos(6.*theta-3.1*age))*lip;
		float amber = max(max(spark,hand), .32*rim + front*(.58+.32*accent));
		float dark = max(annulus*.74,line(r-f,.029,aa)*.73);
		float field = (1.-smoothstep(f-aa,f+aa,r))*.15 + .054;
		opacity = clamp(field + dark + amber + rim + lip*.5,0.,.97);
		color = mix(mix(dye*.87,edge,dark),light,clamp(amber,0.,1.));
	}
	ALBEDO = mv_surface_out(color);
	ALPHA = opacity * (.58+.42*smoothstep(0.,.10,age)) * pigment.a * smoothstep(.32,.94,-VERTEX.z);
}
