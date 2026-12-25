shader_type spatial;
// Old stone that stands in the open (systems/regions/wayside.gd): painted in patches of three tones, a few cracks that
// end, lichen in rounds, rain marks down its sides, moss where water stays and grass keeps it damp.
// COLOR.rgb the stone's own tone, COLOR.a 1 rough … 0 worn smooth by hands or wind; UV.y metres above the ground.
// lamps: stones whose moss can hold a light (places/hollow_cedars.gd): UV.x = which one, lamps[…] how brightly it is lit.
render_mode depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform float moss = 0.75;
uniform float lichen = 0.42;
uniform float lamps[32];
uniform float lit_moss = 0.0;         // 1: this stone's UV.x is a number in lamps
varying vec3 world_pos;
varying vec3 own;                    // its pattern keeps still when the stone moves
varying vec3 world_n;

float h3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1.0, 0.0, 0.0)), f.x), mix(h3(i + vec3(0.0, 1.0, 0.0)), h3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(h3(i + vec3(0.0, 0.0, 1.0)), h3(i + vec3(1.0, 0.0, 1.0)), f.x), mix(h3(i + vec3(0.0, 1.0, 1.0)), h3(i + vec3(1.0)), f.x), f.y), f.z);
}
// lobed crusts of lichen: x how much, y towards the middle of one, z which one
vec3 rounds(vec3 p, float size, float many) {
	p = p / size - 0.5;
	vec3 i = floor(p), f = fract(p);
	vec3 best = vec3(0.0);
	float lobes = 0.30 * (n3(p * 3.1 + 8.0) - 0.5) + 0.17 * (n3(p * 9.0) - 0.5);
	for (int k = 0; k < 8; k++) {
		vec3 o = vec3(float(k & 1), float((k >> 1) & 1), float(k >> 2));
		float r = h3(i + o + 3.7);
		if (r > many) continue;
		vec3 c = o + (vec3(h3(i + o), h3(i + o + 11.3), h3(i + o + 27.1)) - 0.5) * 0.5;
		float d = length(f - c) + lobes;
		float big = 0.17 + 0.25 * r / many;
		float a = 1.0 - smoothstep(big * 0.62, big, d);
		if (a > best.x) best = vec3(a, 1.0 - d / big, r / many);
	}
	return best;
}

// cushions of moss: 1 on top of one, 0 in the gap between two
float cushions(vec3 p) {
	vec3 i = floor(p - 0.5), f = p - 0.5 - i;
	float best = 1.0;
	for (int k = 0; k < 8; k++) {
		vec3 o = vec3(float(k & 1), float((k >> 1) & 1), float(k >> 2));
		vec3 c = o + (vec3(h3(i + o), h3(i + o + 11.3), h3(i + o + 27.1)) - 0.5) * 0.8;
		best = min(best, length(f - c));
	}
	return clamp(1.0 - best * 1.25, 0.0, 1.0);
}
const mat3 TURN = mat3(vec3(0.36, 0.48, -0.80), vec3(-0.80, 0.60, 0.0), vec3(0.48, 0.64, 0.60));      // so that no pattern lies along the axes

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	own = VERTEX;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 p = own, n = normalize(world_n);
	float dist = length(VERTEX), close = 1.0 - smoothstep(6.0, 20.0, dist), rough = COLOR.a;
	vec3 pt = TURN * p;
	float a = n3(pt * 1.55 + 4.0), b = n3(pt * 4.3 + 17.0), c = n3(TURN * pt * 12.0 + 41.0);
	float t = a * 0.52 + b * 0.33 + c * 0.15 * close + 0.075 * (1.0 - close);
	float wt = fwidth(t), fine = clamp(0.035 / (wt + 1e-5) - 0.35, 0.0, 1.0);     // an edge narrower than a few pixels casts no relief
	float dark = smoothstep(0.38 - wt, 0.45 + wt, t), light_ = smoothstep(0.545 - wt, 0.60 + wt, t);
	// three tones, the light one warm, the dark one cool
	vec3 col = COLOR.rgb * mix(vec3(0.74, 0.75, 0.80), vec3(1.0), dark);
	col = mix(col, COLOR.rgb * vec3(1.24, 1.19, 1.08), light_);
	col = mix(COLOR.rgb * (0.95 + 0.12 * a), col, 0.35 + 0.65 * rough);
	// rain has run down here
	float run = n3(vec3(p.x * 6.5, p.y * 0.55, p.z * 6.5));
	col *= 1.0 - 0.20 * smoothstep(0.56, 0.74, run) * (1.0 - smoothstep(0.3, 0.8, n.y)) * rough;
	// cracks
	float v = n3(p * vec3(1.7, 1.05, 1.7) + 9.0) + 0.10 * (b - 0.5), wv = fwidth(v) + 1e-5;
	float crack = (1.0 - smoothstep(0.35, 1.0, abs(v - 0.5) / max(wv * 1.3, 0.0085))) * min(1.0, 0.0085 / wv) * smoothstep(0.50, 0.62, n3(p * 1.15 + 33.0)) * rough;
	col = mix(col, COLOR.rgb * vec3(0.24, 0.23, 0.32), crack * 0.85);
	// lichen
	float bare = 1.0 - smoothstep(0.35, 0.75, 1.0 - rough);
	// (in companies: here a side of the stone full of them, there none; never lighter than the stone's own light side by much)
	vec3 l1 = rounds(p, 0.30, lichen * 0.62), l2 = rounds(p + 5.0, 0.11, lichen * 0.62);
	vec3 pale = COLOR.rgb * mix(vec3(1.26, 1.42, 1.22), vec3(1.46, 1.46, 1.24), l1.z), warm = mix(COLOR.rgb, mix(vec3(0.66, 0.38, 0.09), vec3(0.72, 0.54, 0.17), l2.z), 0.62);
	col = mix(col, pale * (1.0 - 0.24 * smoothstep(0.25, 0.9, l1.y)), l1.x * 0.72 * bare * smoothstep(0.40, 0.60, n3(p * 0.8 + 21.0)));
	col = mix(col, warm * (0.88 + 0.2 * l2.y), l2.x * 0.70 * bare * smoothstep(0.48, 0.66, n3(p * 0.9 + 60.0)));
	// moss
	float low = 1.0 - smoothstep(0.02, 0.42, UV.y);
	float m = smoothstep(0.52, 0.70, n.y * 0.62 + low * 0.52 + (b - 0.5) * 0.75 + (c - 0.5) * 0.30) * moss * bare;
	float tuft = close * m > 0.01 ? mix(0.55, cushions(pt * 9.0) * 0.75 + cushions(pt * 23.0) * 0.35, close) : 0.55;
	vec3 green = mix(vec3(0.060, 0.135, 0.030), vec3(0.210, 0.355, 0.070), clamp(0.25 + 0.55 * tuft * close + 0.3 * b, 0.0, 1.0));
	col = mix(col, green, clamp(m * (0.80 + 0.45 * tuft), 0.0, 1.0));
	col *= mix(0.66, 1.0, smoothstep(0.0, 0.26, UV.y));
	ALBEDO = col;
	// the patches are chipped planes: the light turns a little at their edges
	float h = (0.030 * dark + 0.030 * light_) * fine + 0.012 * c * close * fine - 0.020 * crack * fine;
	h = mix(h * rough, (0.045 * tuft * close + 0.03) * fine, m);
	vec3 px = dFdx(VERTEX), py = dFdy(VERTEX), r1 = cross(py, NORMAL), r2 = cross(NORMAL, px);
	float det = dot(px, r1);
	NORMAL = normalize(abs(det) * NORMAL - sign(det) * (dFdx(h) * r1 + dFdy(h) * r2) * (0.25 + 0.75 * close));
	if (lit_moss > 0.5) {
		float on = lamps[clamp(int(UV.x + 0.5), 0, 31)], night = clamp(mv_sky.x + 0.5 * mv_sky.y, 0.0, 1.0);
		vec3 q = p * 7.0, i = floor(q);
		vec3 o = vec3(h3(i), h3(i + 5.1), h3(i + 9.7)) * 0.6 + 0.2;
		float star = (1.0 - smoothstep(0.06, 0.32, length(q - i - o))) * step(0.42, h3(i + 2.3)) * (0.62 + 0.38 * sin(mv_wind.w * 2.1 + 40.0 * o.x));
		float breath = 0.85 + 0.15 * sin(mv_wind.w * 1.2 + UV.x * 1.7);
		EMISSION = (vec3(0.34, 0.80, 0.14) * m * (0.25 + 0.75 * tuft) * 0.42 + vec3(0.80, 1.0, 0.42) * star * (0.25 + 0.75 * m) * 1.5) * on * breath * mix(0.30, 1.0, night);
	}
	ROUGHNESS = 0.95;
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
		float front = dot(NORMAL, LIGHT);
		float key = smoothstep(-0.05, 0.14, front);
		float band = 0.05 + 0.45 * key + 0.50 * smoothstep(0.34, 0.86, front);
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		DIFFUSE_LIGHT += (mv_ambient_at(n, key * ATTENUATION, 0.95, world_pos, INV_VIEW_MATRIX[3].xyz) + LIGHT_COLOR * band * ATTENUATION) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0, dot(NORMAL, LIGHT)) / PI;
	}
}
