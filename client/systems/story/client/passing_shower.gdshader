// The same volume holds sunlight, a heavier rain shelf and a thin
// crust of ice. Single closed skin, including the underside seen on foot.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://render/look.gdshaderinc"
uniform float elapsed = 0.0;
uniform float ice = 0.0;
uniform float water = 0.0;
uniform float breath = 0.0;
varying vec3 n;
varying vec3 v;
varying vec3 luv;

void vertex() {
	vec3 p = VERTEX;
	float a = sin(dot(p, vec3(2.1,3.8,2.4)) + elapsed * 1.16);
	float b = cos(dot(p, vec3(4.5,-1.7,-5.7)) - elapsed * 1.32);
	p += NORMAL * (0.047*a + 0.025*b) * (1.0 - 0.68*ice);
	p.xz *= 1.0 + 0.044*breath + 0.016*sin(elapsed*3.1 + p.y);
	p.y += 0.045*sin(elapsed*2.35) + 0.055*breath*a;
	luv = p;
	n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(p,1.0)).xyz;
	VERTEX = p;
}

// Randomise the orientation and length of a small number of six-fold
// crystals. Fold each sector onto the direction of its nearest arm.
float dendrite(vec2 uv) {
	vec2 id = floor(uv);
	vec2 p = fract(uv)-0.5;
	float pick = fract(dot(fract(id*vec2(0.1359,0.4627)),vec2(13.13,8.17)));
	float angle = 6.28*pick;
	p += 0.11*vec2(sin(angle),cos(3.0*angle));
	float r = 0.15+0.167*pick;
	float a = abs(mod(atan(p.y,p.x+0.00001)+angle,1.047198)-0.523599);
	vec2 q = vec2(cos(a),sin(a))*length(p)/r;
	float fork = min(abs(q.x-0.44-q.y*0.74),abs(q.x-0.73-q.y*0.63));
	float twigs = min(q.y, max(fork,q.y-0.21));
	float width = clamp(fwidth(q.x)*0.43,0.025,0.14);
	return (1.0-smoothstep(0.007,0.027+width,twigs))*(1.0-smoothstep(0.82,1.0,q.x))
		* (0.50+0.50*pick);
}

void fragment() {
	vec3 m = normalize(n);
	vec3 eye = normalize(v);
	float sun = dot(m,mv_sun_dir);
	float edge = 1.0 - clamp(abs(dot(m,eye)),0.0,1.0);
	float sky = smoothstep(-0.74,0.98,luv.y);
	float rumple = sin(4.25*luv.x + 1.7*luv.y + elapsed*0.52)
		* cos(6.7*luv.z - 1.4*luv.x + 3.8*luv.y - elapsed*0.58);
	float k = 0.31*sun + 0.26*m.y + 0.55*sky + 0.07*rumple;
	float wash = smoothstep(-0.37,0.68,k);
	vec3 base = mix(vec3(0.13,0.184,0.34), vec3(0.49,0.65,0.81), wash);
	base = mix(base,vec3(0.95,0.981,1.0),smoothstep(0.39,0.68,k));
	base = mix(base,vec3(0.12,0.25,0.52),water*0.45*(1.0-sky));
	float rim = smoothstep(0.35,0.98,edge) * (0.32 + 0.44*sky + 0.35*max(sun,0.0));
	vec3 pearl = mix(vec3(0.68,0.85,1.0),vec3(1.0,0.94,0.79),smoothstep(0.38,0.79,sky));
	base = mix(base,pearl,clamp(rim,0.0,1.0)) + 0.07*breath;
	if (ice > 0.001) {
		vec3 d = luv + luv.yzx*0.42;
		float facet = dendrite(vec2(d.x+0.22*d.y,d.z-0.67*d.y)*1.57);
		float ray = 0.47+0.19*sin(4.6*elapsed + 3.4*d.z + 4.6*d.x);
		float frost = smoothstep(0.12,0.98,ice-0.08*rumple+0.18*luv.y);
		vec3 cold = mix(vec3(0.085,0.37,0.73),vec3(0.72,1.0,1.0),wash);
		base = mix(base,cold+facet*ray+0.18*rim,frost);
	}
	base *= 1.0 - 0.61*mv_sky.x - 0.29*mv_sky.w;
	ALBEDO = OUTPUT_IS_SRGB ? pow(base,vec3(1.0/2.2)) : base;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
}
