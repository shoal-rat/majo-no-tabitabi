// The air sheets of a gust and the crystal cluster of an ice hit (web src/fx/air-frost.js, drawn on the web's instanced
// fx grid): one MultiMesh per kind, a (u, v) grid mesh bent in the vertex shader. Instance basis: Y = the cast
// direction (ribbon) or the growth axis (prism), turned round Y by the start angle; origin = where it stands.
//   kind 7 ribbon: CUSTOM = r0 (width), r1 (reach out from the axis), birth s, life s; COLOR = length m, span rad,
//          body alpha, colour (0 the deep inner sheet, 1 the pale outer ones)
//   kind 8 prism:  CUSTOM = r0 (radius), h (height), birth s, life s; COLOR.r = seed
// Life (web shapes.js): the size grows over 1 - (1 - t)³ (ribbon .41 → 1, prism .53 → 1), the erosion threshold runs
// over t (ribbon -.15 → .87, prism -1.3 → .95) and eats the painted noise away (streaks / cells, made here, not a
// texture). Output as the web's fxOut: premultiplied, a small additive share.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float now = 0.0;
uniform int kind = 8;

varying vec4 v_q;      // u, v, life t, seed
varying float v_e;     // erosion threshold
varying vec2 v_tex;    // the noise's coordinates (web vTex)
varying vec4 v_i;      // body, colour index, alive, -

const vec3 PRISM_A = vec3(0.0130, 0.1384, 0.3916);   // web 0x1e68a8 (linear)
const vec3 PRISM_B = vec3(0.4910, 0.9047, 1.0);      // 0xbaf4ff
const vec3 RIB_A0 = vec3(0.0865, 0.5209, 0.3813);    // 0x53bfa6
const vec3 RIB_A1 = vec3(0.2582, 0.7084, 0.5271);    // 0x8bdbc0
const vec3 RIB_B = vec3(0.8714, 1.0, 0.8469);        // 0xf0ffed

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// value noise periodic in (px, py) lattice cells (web makeNoiseTexture vnoise)
float vnp(vec2 p, vec2 per) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 i0 = mod(i, per), i1 = mod(i + 1.0, per);
	return mix(mix(h21(i0), h21(vec2(i1.x, i0.y)), f.x), mix(h21(vec2(i0.x, i1.y)), h21(i1), f.x), f.y);
}

// web texture G: streaks, fbm(u, v, 18, 2) sharpened
float streaks(vec2 uv) {
	vec2 p = fract(uv) * vec2(18.0, 2.0);
	vec2 per = vec2(18.0, 2.0);
	float s = 0.0, a = 0.5, nrm = 0.0;
	for (int o = 0; o < 3; o++) {
		s += a * vnp(p, per);
		nrm += a;
		a *= 0.5;
		p *= 2.0;
		per *= 2.0;
	}
	return smoothstep(0.3, 0.8, s / nrm);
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
			float d = length(p - pt);   // in cells, as the web (f · C)
			if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
		}
	}
	return smoothstep(0.0, 0.28, f2 - f1) * (0.75 + 0.25 * vnp(fract(uv) * 8.0, vec2(8.0)));
}

void vertex() {
	vec4 cu = INSTANCE_CUSTOM;
	float age = now - cu.z;
	float dur = cu.w;
	float u = UV.x, v = UV.y;
	v_q = vec4(u, v, 0.0, COLOR.r);
	v_i = vec4(COLOR.b, COLOR.a, 0.0, 0.0);
	v_e = 2.0;
	v_tex = vec2(0.0);
	if (age >= 0.0 && age < dur && dur > 0.0) {
		float t = age / dur;
		float g = 1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t);
		vec3 X = vec3(1.0, 0.0, 0.0), Y = vec3(0.0, 1.0, 0.0), Z = vec3(0.0, 0.0, 1.0);
		if (kind == 8) {
			// a pointed foot, straight barrel, eight planar faces and a broken tip
			float s = mix(0.53, 1.0, g);
			float seg = u * 8.0;
			float a0 = floor(seg) * 0.78539816, a1 = a0 + 0.78539816;
			vec3 lo = X * cos(a0) + Z * sin(a0), hi = X * cos(a1) + Z * sin(a1);
			vec3 facet = mix(lo, hi, fract(seg));
			float barrel = min(min(v / 0.19, 1.0), (1.0 - v) / 0.34);
			float rise = min(1.0, t * 5.0);
			VERTEX = facet * (cu.x * s * barrel) + Y * (v * cu.y * s * rise) + X * (cu.x * 0.38 * v * v);
			v_e = mix(-1.3, 0.95, t);
			v_tex = vec2(u * 1.2, v) + COLOR.r * 7.13;
			v_i.x = 0.9;
		} else {
			// a tapering air sheet twisting down the gust, its centre left open
			float s = mix(0.41, 1.0, g);
			float angle = u * COLOR.g + 4.6 * age;
			vec3 radial = X * cos(angle) + Z * sin(angle), tangent = -X * sin(angle) + Z * cos(angle);
			float tip = pow(max(0.0, sin(PI * u)), 0.65);
			float r = cu.y * (0.23 + 0.77 * u) * s;
			float width = cu.x * tip * (2.0 * v - 1.0);
			VERTEX = Y * (COLOR.r * (0.59 * t + 0.57 * u) * s) + radial * (r + 0.2 * cu.x * tip * sin(v * PI))
				+ (Y * 0.78 + tangent * 0.30 + radial * 0.36) * width;
			v_e = mix(-0.15, 0.87, t);
			v_tex = vec2(u * 1.4 - 1.2 * age, v * 1.1) + COLOR.r * 0.71;
		}
		v_q.z = t;
		v_i.z = 1.0;
	} else {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (v_i.z < 0.5) discard;
	float u = v_q.x, v = v_q.y, e = v_e;
	vec3 col;
	float alpha, add, I;
	if (kind == 8) {
		float c1 = cells(v_tex), c2 = cells(v_tex * vec2(2.03, 1.97) + vec2(0.37, 0.61));
		float n = c1 * 0.68 + c2 * 0.32;
		float fa = floor(min(0.99999, u) * 8.0);
		float face = 0.04 + 0.31 * (0.5 + 0.5 * cos(fa * 0.785398 + 1.45)) + 0.09 * step(0.65, v);
		float fu = fract(u * 8.0);
		float edge = 1.0 - smoothstep(0.015, 0.085, min(fu, 1.0 - fu));
		float seam = 1.0 - smoothstep(0.0, 0.025, min(abs(v - 0.20), abs(v - 0.66)));
		float fracture = pow(max(0.0, 1.0 - c1), 5.0) * 0.40;
		col = mix(PRISM_A, PRISM_B, clamp(face + 0.35 * edge + 0.18 * seam + fracture, 0.0, 1.0));
		alpha = smoothstep(e, e + 0.10, 0.27 + 0.56 * n + 0.22 * (1.0 - v)) * (v_i.x + 0.12 * edge);
		add = 0.06;
		I = 1.10;
	} else {
		float n = streaks(v_tex) * 0.68 + streaks(v_tex * vec2(2.03, 1.97) + vec2(0.37, 0.61)) * 0.32;
		float w = abs(2.0 * v - 1.0);
		float rim = smoothstep(0.68, 0.94, w);
		float thread = smoothstep(0.89, 0.99, w) * 0.83;
		float ribbon = smoothstep(e, e + 0.12, 0.26 + 0.59 * n + 0.24 * sin(u * PI));
		alpha = ribbon * (v_i.x + 0.23 * rim);
		col = mix(v_i.y < 0.5 ? RIB_A0 : RIB_A1, RIB_B, rim * 0.62 + thread * 0.38);
		add = 0.18;
		I = 1.13;
	}
	alpha = clamp(alpha, 0.0, 1.0);
	if (alpha < 0.004) discard;
	ALBEDO = col * I * alpha;
	ALPHA = alpha * (1.0 - add);
}
