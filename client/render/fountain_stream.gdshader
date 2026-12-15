// Opaque shallow water. One draw for the bowl, four gravity-fed jets
// and their spray. Local distances avoid precision loss out in town.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform float landing = 1.02;
varying vec3 world_pos;
varying vec3 local;

void vertex() {
	float t = mv_wind.w;
	if (UV.x > 2.5) {
		// A droplet is only visible above the meniscus. Its phase belongs
		// to the complete bead, never to the individual vertices.
		float hop = fract(t * (1.89 + 1.3 * UV.y) + UV.y * 11.4);
		vec2 s = sign(VERTEX.xz);
		vec2 nozzle = abs(VERTEX.x) > abs(VERTEX.z) ? vec2(s.x * landing,0.0) : vec2(0.0,s.y * landing);
		VERTEX.xz = mix(nozzle, VERTEX.xz, 0.19 + hop * 0.81);
		VERTEX.y += (0.214 + 0.38 * UV.y) * hop * (1.0 - hop) - 0.022;
	} else if (UV.x > 1.5) {
		VERTEX.y += 0.011 * sin(t * 11.0 + UV.y * 6.7);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local = VERTEX;
}

void fragment() {
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.z)) discard;
	float t = mv_wind.w;
	vec3 white = vec3(0.78,0.97,1.0);
	float shine = 0.0;
	if (UV.x < 0.5) {
		vec2 p = local.xz;
		vec2 s = abs(p);
		vec2 delta = p - (s.x > s.y ? vec2(sign(p.x),0.0) : vec2(0.0,sign(p.y))) * landing;
		float r = length(delta);
		float phase = 57.0 * r - 9.3 * t + 0.31 * sin(13.0 * p.y + t);
		float small = sin(17.0 * p.x + 24.0 * p.y + t * 1.58) * sin(23.0 * p.x - 6.0 * p.y - t * 2.12);
		// Copper and rose stone fall off into a jade floor in the middle.
		float edge = max(max(s.x,s.y), dot(s,vec2(0.707107)));
		float depth = smoothstep(0.3,0.59,length(p)) * (1.0 - smoothstep(1.13,1.31,edge));
		float filter_wave = 1.0 - smoothstep(0.024,0.109,fwidth(r));
		float swell = (1.0 - smoothstep(0.02,0.62,r)) * filter_wave;
		vec2 gradient = 0.139 * swell * cos(phase) * delta / max(0.01,r);
		gradient += 0.047 * vec2(small,sin(14.0*p.y - 20.0*p.x + 1.16*t)) * filter_wave;
		NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(gradient.x,1.0,gradient.y));
		float sky = pow(1.0 - clamp(dot(NORMAL,VIEW),0.0,1.0),2.6);
		float caustic = 1.0 - smoothstep(0.018,0.18,abs(small - 0.26 * cos(18.0*p.x + t)));
		float rim = smoothstep(0.76,0.991,sin(phase)) * swell;
		rim += (1.0 - smoothstep(0.057,0.114,r)) * (0.7 + 0.18 * small);
		ALBEDO = mix(vec3(0.036,0.149,0.178),vec3(0.082,0.53,0.604),depth);
		ALBEDO += vec3(0.157,0.262,0.215) * caustic * filter_wave * depth;
		ALBEDO = mix(ALBEDO, vec3(0.41,0.818,0.979), sky);
		ALBEDO = mix(ALBEDO,white,clamp(rim,0.0,1.0));
		shine = 0.185 * sky + 0.214 * rim;
	} else {
		float drop = sin(67.0 * UV.y - t * 18.2);
		float flank = 1.0 - smoothstep(0.27,0.93,abs(dot(VIEW,NORMAL)));
		float chain = smoothstep(0.23,1.0,drop);
		ALBEDO = mix(vec3(0.185,0.555,0.694),white,0.64*flank + 0.28*chain);
		if (UV.x > 1.5) ALBEDO = mix(ALBEDO,white,0.62);
		shine = 0.126 + 0.25 * chain + 0.21 * flank;
	}
	EMISSION = ALBEDO * shine * (1.0 - 0.81 * mv_sky.x);
	ROUGHNESS = 0.18;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		float front = max(0.0,dot(NORMAL,LIGHT));
		DIFFUSE_LIGHT += (mv_ambient_at(n, front * ATTENUATION, 0.95, world_pos, INV_VIEW_MATRIX[3].xyz)
			+ LIGHT_COLOR * (0.39 + 0.61 * front) * ATTENUATION) / PI;
		float hot = smoothstep(0.955,0.996,dot(NORMAL,normalize(VIEW+LIGHT)));
		SPECULAR_LIGHT += LIGHT_COLOR * hot * ATTENUATION * 0.92 / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0,dot(NORMAL,LIGHT)) / PI;
	}
}
