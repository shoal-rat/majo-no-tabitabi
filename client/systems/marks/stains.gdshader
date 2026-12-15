// The same world lattice and diagonal as near terrain. No tiling in
// polar space, which gave a scorch three identical pinwheel lobes.
// Both erosion and the initial heat follow game time.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://render/colour_space.gdshaderinc"
global uniform vec3 mv_hemi_sky;
global uniform vec3 mv_sun_col;
uniform sampler2D bed : filter_nearest, repeat_disable;
uniform float now = 0.0;
varying vec2 root;
varying vec2 grain;
varying flat vec4 phase; // relative age, erode, growth, kind

// Scorch, frost, wet and impact cracks.
const vec2 RANGE[4] = {vec2(.12,.95),vec2(.18,.95),vec2(.18,.95),vec2(.55,.98)};
const float START[4] = { .6, .25, .4, .5 };

float hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	v += dot(v,v.yzx + 33.33);
	return fract((v.x+v.y)*v.z);
}

float fleck(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p-i;
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}

// Keep only the separations between nearest neighbours.
float crack(vec2 p) {
	vec2 base = floor(p);
	vec2 f = p - base;
	float a = 9.;
	float b = 9.;
	for (int j=-1;j<=1;j++){
		for (int i=-1;i<=1;i++){
			vec2 off = vec2(float(i),float(j));
			vec2 q = base+off;
			vec2 d = off+.12+.76*vec2(hash(q),hash(q+17.))-f;
			float k = dot(d,d);
			b = min(b,max(a,k));
			a = min(a,k);
		}
	}
	return sqrt(b)-sqrt(a);
}

void vertex() {
	vec4 cu = INSTANCE_CUSTOM;
	float age = now-cu.z;
	root = vec2(2.);
	grain = vec2(0.);
	phase = vec4(1.,1.,1.,0.);
	if (age>=0. && age<cu.w && cu.x>.0) {
		ivec2 dims = textureSize(bed,0);
		float t = clamp(age/cu.w,0.,1.);
		int k = clamp(int(cu.y+.5),0,3);
		float g = 1.-(1.-t)*(1.-t)*(1.-t);
		float h = ceil(cu.x*.5+.5);
		vec2 sample_offset = clamp(VERTEX.xz,vec2(-h),vec2(h));
		ivec2 uv = ivec2(sample_offset) + ivec2(dims.x/2);
		uv.y += INSTANCE_ID*dims.x;
		float y = texelFetch(bed,uv,0).r;
		vec2 pivot = MODEL_MATRIX[3].xz;
		vec2 delta = floor(pivot*.5+.5)*2.-pivot + sample_offset*2.;
		VERTEX = vec3(delta.x,y+.018,delta.y);
		root = delta / cu.x;
		vec2 rot = COLOR.gb*2.-1.;
		vec2 local = mat2(rot,vec2(-rot.y,rot.x)) * root;
		// The phase offsets both noise fields. Growth reveals existing
		// grain instead of stretching it across the surface.
		grain = local*clamp(cu.x*.91,1.42,5.) + COLOR.r*28.7;
		phase = vec4(t,mix(RANGE[k].x,RANGE[k].y,t),mix(START[k],1.,g),float(k));
	} else {
		VERTEX = vec3(0.);
	}
}

void fragment() {
	float r = length(root)/phase.z;
	if (r>=1.15 || phase.x>=1.) discard;
	int k = int(phase.w+.5);
	float broad = fleck(grain*2.7);
	float band = fleck(grain*6.4 + broad*1.41);
	float dust = fleck(grain*16.8 + band*2.4);
	float n = .56*broad + .29*band + .15*dust;
	float rag = r + .21*(band-.5) + .18*(n-.5);
	float end = smoothstep(.7,1.,phase.x);
	float m = 1.-smoothstep(.48-.29*end,1.015-.23*end,rag);
	float coverage = smoothstep(phase.y-.07,phase.y+.14,n + .23 - .24*rag);
	float alpha = coverage*m;
	vec3 col;
	if (k==0) {
		// Loam showing through fine clinker. Only fresh fissures glow.
		float glass = smoothstep(.53,.86,n+.16*dust);
		float joint = 1.-smoothstep(.006,.026,abs(band-.52));
		float edge = smoothstep(.52,.89,rag) * smoothstep(.34,.75,n);
		vec3 rock = mix(vec3(.028,.016,.025),vec3(.156,.097,.063),.72*glass+.28*dust);
		vec3 ash = mix(rock,vec3(.239,.204,.186),.53*smoothstep(.64,.86,band)*dust);
		vec3 ambient = max(mv_hemi_sky*.55 + mv_sun_col*.32, vec3(.16,.18,.26));
		float fire = (joint*n + .55*edge) * (1.-smoothstep(.01,.27,phase.x));
		col = ash * ambient + vec3(1.33,.212,.013)*fire;
		alpha *= .52+.25*band;
	} else if (k==1) {
		float stem = abs(dot(root,vec2(.88,-.47)));
		float vein = fleck(grain*vec2(18.,3.) + n*.91);
		float fringe = smoothstep(.35,.76,vein-.07*stem);
		col = mix(vec3(.29,.64,.91),vec3(.95,1.,1.),fringe*.89+.11*dust);
		alpha *= .26+.46*fringe;
	} else if (k==2) {
		float glint = smoothstep(.63,.86,n) * smoothstep(.39,.92,rag);
		col = mix(vec3(.021,.061,.125),vec3(.39,.74,.9),glint);
		alpha *= .54;
	} else {
		float vein = crack(grain*3.48 + .15*band);
		float v = 1.-smoothstep(.006,.07,vein);
		vec3 sun = max(mv_hemi_sky*.55 + mv_sun_col*.32, vec3(.16,.18,.26));
		col = mix(vec3(.028,.013,.008),vec3(.18,.089,.036),smoothstep(.011,.09,vein)) * sun;
		alpha = m * v * (1.-smoothstep(1.-.41*phase.y,1.,phase.x+.32*rag))*.92;
	}
	alpha *= (1.-end)*smoothstep(.12,.58,-VERTEX.z);
	if (alpha < .004) discard;
	ALBEDO = mv_surface_out(col)*alpha;
	ALPHA = alpha;
}
