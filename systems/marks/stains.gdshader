// The fx kit's ground marks (web src/fx/kit.js `mark`, drawn as fx/shapes.js discs): a flat disc on the ground plane
// under it, one MultiMesh (systems/marks/stains.gd). Instance basis: Y = the plane's normal, turned by a random start
// angle; origin = the plane at the centre + 0.03 m. CUSTOM = radius m, kind, birth s, life s; COLOR.r = seed,
// COLOR.g = the noise's tiles round the disc. Mesh: a (u, v) grid, u round the disc, v out from the centre.
// Life (web shapes.js): the size grows over 1 - (1 - t)³, the erosion threshold runs over t and eats the noise away
// from the rim inward; the eroded edges take colour B (the rim), the body A, the deep inside A x core. Smoke kinds
// (scorch, crack) are lit by the web's fx ambient (hemisphere x .55 + sun x .32); output premultiplied, no additive.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

global uniform vec3 mv_hemi_sky;
global uniform vec3 mv_sun_col;
uniform float now = 0.0;

varying vec4 v_q;      // u, v, alive, kind
varying float v_e;     // erosion threshold
varying vec2 v_tex;    // the noise's coordinates (web vTex)

// kind: 0 scorch, 1 frost, 2 wet, 3 crack (web kit.mark)
const vec3 COL_A[4] = { vec3(0.0080, 0.0060, 0.0052), vec3(0.3916, 0.6867, 0.9047), vec3(0.0123, 0.0437, 0.0844),
	vec3(0.0070, 0.0048, 0.0037) };   // 0x161210 · 0xa8d8f4 · 0x1d3b52 · 0x140f0c
const vec3 COL_B[4] = { vec3(0.0423, 0.0262, 0.0176), vec3(1.0), vec3(0.3467, 0.7454, 1.0),
	vec3(0.0232, 0.0144, 0.0097) };   // 0x3a2d24 · 0xffffff · 0x9fe0ff · 0x2a2019
const vec2 GROW[4] = { vec2(0.6, 1.0), vec2(0.25, 1.0), vec2(0.4, 1.0), vec2(0.5, 1.0) };
const vec2 ERODE[4] = { vec2(0.12, 0.95), vec2(0.18, 0.95), vec2(0.18, 0.95), vec2(0.55, 0.98) };
const float TILE_V[4] = { 1.0, 0.7, 1.0, 1.0 };
const vec4 LOOK[4] = { vec4(0.85, 0.05, 0.6, 1.0), vec4(0.45, 0.05, 1.0, 1.1), vec4(0.45, 0.04, 1.0, 0.9),
	vec4(1.0, 0.03, 1.0, 1.0) };      // body alpha, soft, core, intensity

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// value noise periodic in (px, py) lattice cells (web makeNoiseTexture vnoise)
float vnp(vec2 p, vec2 per, float s) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 i0 = mod(i, per), i1 = mod(i + 1.0, per);
	return mix(mix(h21(i0 + s), h21(vec2(i1.x, i0.y) + s), f.x), mix(h21(vec2(i0.x, i1.y) + s), h21(i1 + s), f.x), f.y);
}

float fbm(vec2 uv, vec2 per, float s, int oct) {
	vec2 p = uv * per;
	float sum = 0.0, a = 0.5, nrm = 0.0;
	for (int o = 0; o < oct; o++) {
		sum += a * vnp(p, per, s + float(o) * 17.0);
		nrm += a;
		a *= 0.5;
		p *= 2.0;
		per *= 2.0;
	}
	return sum / nrm;
}

// web texture R: billows (puffy, contrasty): fbm(u, v, 4, 4) sharpened, a finer fbm shifting it
float billow(vec2 uv) {
	vec2 q = fract(uv);
	return smoothstep(0.28, 0.78, fbm(q, vec2(4.0), 1.0, 4) + 0.18 * (fbm(q, vec2(8.0), 5.0, 2) - 0.5));
}

// web texture G: streaks running along v, fbm(u, v, 18, 2) sharpened
float streaks(vec2 uv) {
	return smoothstep(0.3, 0.8, fbm(fract(uv), vec2(18.0, 2.0), 9.0, 3));
}

// web texture B: cells, periodic 7 x 7 Worley: bright bodies, dark seams
float cells(vec2 uv) {
	vec2 p = fract(uv) * 7.0;
	vec2 c = floor(p);
	float f1 = 9.0, f2 = 9.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 q = c + vec2(float(i), float(j));
			vec2 w = mod(q, 7.0);
			vec2 pt = q + 0.15 + 0.7 * vec2(h21(w + 91.0), h21(w + 92.0));
			float d = length(p - pt);
			if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
		}
	}
	return smoothstep(0.0, 0.28, f2 - f1) * (0.75 + 0.25 * vnp(fract(uv) * 8.0, vec2(8.0), 13.0));
}

void vertex() {
	vec4 cu = INSTANCE_CUSTOM;
	float age = now - cu.z;
	float dur = cu.w;
	int k = clamp(int(cu.y + 0.5), 0, 3);
	float u = UV.x, v = UV.y;
	v_q = vec4(u, v, 0.0, float(k));
	v_e = 2.0;
	v_tex = vec2(0.0);
	if (age >= 0.0 && age < dur && dur > 0.0) {
		float t = age / dur;
		float g = 1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t);
		float s = mix(GROW[k].x, GROW[k].y, g);
		float a = u * TAU;
		VERTEX = vec3(cos(a), 0.0, sin(a)) * (cu.x * v * s) + vec3(0.0, 0.04, 0.0);
		v_e = mix(ERODE[k].x, ERODE[k].y, t);
		v_tex = vec2(u * COLOR.g, v * TILE_V[k]) + COLOR.r * 7.13;
		v_q.z = 1.0;
	} else {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (v_q.z < 0.5) discard;
	int k = int(v_q.w + 0.5);
	float v = v_q.y, e = v_e;
	vec4 lk = LOOK[k];
	float n;
	if (k == 3) {
		n = (1.0 - cells(v_tex)) * (1.0 - 0.45 * v);   // seams: the cells' dark seams as cracks
	} else if (k == 1) {
		n = streaks(v_tex) * 0.68 + streaks(v_tex * vec2(2.03, 1.97) + vec2(0.37, 0.61)) * 0.32;
	} else {
		n = billow(v_tex) * 0.68 + billow(v_tex * vec2(2.03, 1.97) + vec2(0.37, 0.61)) * 0.32;
	}
	float m = smoothstep(0.0, 0.2, 1.0 - v);   // the rim erodes first
	float soft = max(lk.y, 0.005);
	float val = n * m - (1.0 - m) * 0.5;
	float alpha = smoothstep(e, e + soft, val);
	float d = val - e;
	float rim = 1.0 - smoothstep(0.07, 0.07 + soft, d);
	float core = smoothstep(0.3, 0.3 + soft, d);
	vec3 col = mix(COL_A[k], COL_B[k], rim);
	col = mix(col, COL_A[k] * lk.z, core * (1.0 - rim));
	alpha *= mix(lk.x, 1.0, rim);
	if (k == 0 || k == 3)
		col *= max(mv_hemi_sky * 0.55 + mv_sun_col * 0.32, vec3(0.1, 0.11, 0.16));
	alpha = clamp(alpha, 0.0, 1.0);
	if (alpha < 0.004) discard;
	ALBEDO = col * lk.w * alpha;
	ALPHA = alpha;
}
