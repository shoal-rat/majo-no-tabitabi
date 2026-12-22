// The City of Magic's house fronts above the shop floor, their gables, and the blank sides of the shop floor: one
// instanced quad per wall (systems/world/facades.gd). The bake had a single painted window grid for all of them; here
// every house has its own material, windows, shutters, bands, blind bays, mural and ivy, and each window is a real
// recess: reveal, pane and room are found along the view ray, hoods, sills and shutters throw their shadow along the
// sun. Nothing here is a picture of a wall, so it is as sharp from a balcony as from the street.
//
// plan, one row per house: a texel per face and storey (face * 11 + storey, 0 = shop floor):
//   r + 256 g  what each bay holds, two bits a bay (0 blind, 1 window, 2 / 3 left / right half of a wide one), bits 14-15
//              the band at the storey's floor (0 none, 1 string course, 2 carved, 3 painted frieze)
//   b          window (WIN) + 16 shutters (0 none, 1 open, 2 some closed) + 64 iron rail
//   a          blind bay's piece (niche, sundial, wall ties, medallion, walled-up window) + 16 its bay + 128 flower boxes
// 44, 45 gables: r 1 crow steps + 2 the bake's attic light, b window, a pattern; 46, 47 the oriel's two storeys;
// 48 + face mural: motif, x, height (dm), radius (2 cm); 52 + face climbing plant: cover, root x, height (dm), kind;
// 56 + storey the balcony at its floor on the street side: middle, width (dm).
// Instance: COLOR = wall pigment, height of the quad's foot over the street; CUSTOM = house, bays + 8 face +
// 64 material, first storey + 16 storeys of the house + 256 trim, shutter colour + 16 ornament seed.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/wall.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D plan : filter_nearest, repeat_disable;
uniform float hour = 12.0;
uniform bool rich = true;          // rooms, things on the sill, leaves one by one (off on the low tier)

const float FH = 3.15;
const int PLASTER = 0, TIMBER = 1, BRICK = 2, ASHLAR = 3, PAINTED = 4, SHINGLE = 5, GROUND = 6;
const int FRENCH = 4, LANCET = 5, OCULUS = 7, LEADED = 3, BARRED = 10;
// half width, sill, head (spring line of an arch), top: 0 flat, 1 round, 2 pointed, 3 segment, 4 circle, 5 twin arches
const vec4 WIN[12] = {
	vec4(0.43, 0.78, 2.50, 0.0), vec4(0.42, 0.74, 2.08, 1.0), vec4(0.52, 0.80, 2.05, 5.0), vec4(0.42, 1.02, 2.24, 0.0),
	vec4(0.47, 0.14, 2.52, 0.0), vec4(0.33, 0.72, 1.96, 2.0), vec4(0.46, 0.86, 2.28, 3.0), vec4(0.44, 1.62, 1.62, 4.0),
	vec4(0.33, 1.10, 1.98, 0.0), vec4(0.42, 0.14, 2.10, 1.0), vec4(0.36, 1.20, 2.30, 3.0), vec4(0.62, 0.10, 2.05, 1.0)};
const vec3 TRIM[8] = {vec3(0.72, 0.64, 0.50), vec3(0.55, 0.57, 0.62), vec3(0.66, 0.46, 0.36), vec3(0.82, 0.78, 0.68),
	vec3(0.50, 0.44, 0.36), vec3(0.42, 0.50, 0.50), vec3(0.74, 0.60, 0.36), vec3(0.60, 0.50, 0.58)};
const vec3 LEAF[8] = {vec3(0.045, 0.235, 0.215), vec3(0.055, 0.125, 0.335), vec3(0.365, 0.055, 0.050), vec3(0.560, 0.300, 0.045),
	vec3(0.165, 0.270, 0.095), vec3(0.235, 0.075, 0.205), vec3(0.155, 0.345, 0.480), vec3(0.265, 0.125, 0.060)};
const vec3 OAK = vec3(0.105, 0.052, 0.030);
const vec3 GOLD = vec3(0.80, 0.50, 0.12);

varying vec3 v_wp;
varying vec2 v_m;            // metres on the wall: right of its left edge, over its foot
varying flat vec4 v_id;      // house, bays, face, material
varying flat vec4 v_st;      // first storey, storeys of the house, trim, height of the foot over the street
varying flat vec4 v_dim;     // width, height, shutter colour, ornament seed
varying flat vec3 v_pig;
varying float v_amb;         // set per pixel for light(): share of the sky and of the sun that reaches the point
varying float v_sun;

float rnd(ivec4 k) {         // the same integers as facades.gd rnd()
	uint h = (uint(k.x) * 73856093u) ^ (uint(k.y) * 19349663u) ^ (uint(k.z) * 83492791u) ^ (uint(k.w) * 50331653u);
	h = (h ^ (h >> 13u)) * 1274126177u;
	return float((h ^ (h >> 16u)) & 0xffffu) / 65535.0;
}
float box(vec2 q, vec2 lo, vec2 hi, vec2 soft) {
	vec2 a = smoothstep(lo - soft, lo + soft, q) * (1.0 - smoothstep(hi - soft, hi + soft, q));
	return a.x * a.y;
}
float seg(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0));
}
float star(vec2 p, float n, float r, float k) {
	float s = TAU / n, a = abs(mod(atan(p.x, p.y) + 0.5 * s, s) - 0.5 * s);
	vec2 q = length(p) * vec2(sin(a), cos(a)), e = r * k * vec2(sin(0.5 * s), cos(0.5 * s)) - vec2(0.0, r);
	return dot(q - vec2(0.0, r), vec2(-e.y, e.x)) / length(e);
}
// Signed distance to a window opening (x from its middle, y over the storey's floor), and the way out of it.
vec3 opening(vec2 q, vec4 w) {
	float s = q.x < 0.0 ? -1.0 : 1.0, x = abs(q.x);
	if (w.w == 4.0) {
		vec2 d = q - vec2(0.0, w.z);
		float l = max(length(d), 1e-4);
		return vec3(l - w.x, d / l);
	}
	float side = x - w.x, foot = w.y - q.y;
	if (w.w == 1.0 || w.w == 2.0 || w.w == 5.0) {
		if (q.y > w.z) {
			float cx = 0.0, r = w.x, px = x;
			if (w.w == 2.0) { cx = -w.x * 0.9; r = w.x * 1.9; }
			else if (w.w == 5.0) { px = abs(x - w.x * 0.5); r = w.x * 0.5; }   // two lights side by side
			vec2 d = vec2(px - cx, q.y - w.z);
			float l = max(length(d), 1e-4);
			return vec3(l - r, d.x / l * s, d.y / l);
		}
	} else {
		float top = q.y - (w.z - (w.w == 3.0 ? 0.55 * x * x : 0.0));
		if (top > max(side, foot)) return vec3(top, 0.0, 1.0);
	}
	return side > foot ? vec3(side, s, 0.0) : vec3(foot, 0.0, -1.0);
}
float cover(vec3 s, vec2 fw) {
	float a = abs(s.y) * fw.x + abs(s.z) * fw.y + 0.003;
	return 1.0 - smoothstep(-0.7 * a, 0.7 * a, s.x);
}
// How much of its light a room burns at this hour: each family has its own evening.
float lamp_lit(float r, float r2) {
	float h = hour < 12.0 ? hour + 24.0 : hour;
	float dark = smoothstep(0.10, 0.62, mv_sky.x + 0.42 * mv_sky.y + 0.10 * mv_sky.z);
	float bed = r2 > 0.86 ? 31.0 : 21.2 + 5.2 * r2;
	return dark * step(0.16, r) * smoothstep(16.6 + 2.6 * r, 16.9 + 2.6 * r, h) * (1.0 - smoothstep(bed, bed + 0.25, h));
}

// A painted house sign, d in radii of its disc; a = how much paint is there.
vec4 mural(vec2 d, int motif, float aa, vec3 deep) {
	float l = length(d);
	const vec3 CREAM = vec3(0.80, 0.70, 0.47);
	float disc = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, l), m = 9.0, g = 9.0;      // m cream figure, g golden parts
	if (motif == 1) {                                  // the moon and three stars
		m = max(length(d + vec2(0.06, 0.0)) - 0.60, 0.50 - length(d - vec2(0.17, 0.10)));
		g = min(star(d - vec2(0.36, 0.34), 5.0, 0.19, 0.42), min(star(d - vec2(0.50, -0.18), 5.0, 0.12, 0.42), star(d - vec2(0.12, -0.05), 5.0, 0.12, 0.42)));
	} else if (motif == 2) {                           // the witch's hat
		float t = (d.y + 0.30) / 1.02;
		m = min(length(vec2(d.x, (d.y + 0.36) * 3.6)) - 0.72, max(abs(d.x - 0.20 * t * t) - 0.40 * (1.0 - t) - 0.015, max(-t, t - 1.0) * 1.0));
		g = max(abs(d.y + 0.19) - 0.065, abs(d.x) - 0.37);
	} else if (motif == 3) {                           // the potion
		float glass = min(length(d + vec2(0.0, 0.18)) - 0.47, max(abs(d.x) - 0.15, abs(d.y - 0.38) - 0.22));
		m = min(abs(glass + 0.045) - 0.045, max(abs(d.x) - 0.22, abs(d.y - 0.62) - 0.05));
		g = min(max(length(d + vec2(0.0, 0.18)) - 0.34, d.y + 0.14 + 0.04 * sin(d.x * 14.0)), min(length(d - vec2(0.08, 0.02)) - 0.05, length(d - vec2(-0.09, 0.12)) - 0.035));
	} else if (motif == 4) {                           // two brooms, crossed
		vec2 e = vec2(abs(d.x), d.y);
		vec2 f = vec2(-e.x, e.y);
		m = min(seg(e, vec2(-0.38, -0.30), vec2(0.46, 0.62)), seg(f, vec2(-0.38, -0.30), vec2(0.46, 0.62))) - 0.035;
		vec2 u = normalize(vec2(-0.84, -0.92)), v = vec2(-u.y, u.x), k = vec2(-e.x, e.y) - vec2(-0.30, -0.22);
		float along = dot(k, u);
		g = max(abs(dot(k, v)) - 0.05 - 0.36 * along, max(-along, along - 0.42));
	} else if (motif == 5) {                           // the city's star
		m = star(d, 8.0, 0.74, 0.52);
		g = min(length(d) - 0.17, abs(length(d) - 0.60) - 0.022);
	} else {                                           // the cat before the moon
		g = length(d - vec2(0.10, 0.12)) - 0.52;
		float cat = min(length((d - vec2(-0.02, -0.34)) * vec2(1.25, 1.0)) - 0.34, length(d - vec2(-0.04, 0.14)) - 0.20);
		vec2 k = d - vec2(-0.04, 0.32);
		cat = min(cat, max(abs(abs(k.x) - 0.115) + 0.55 * k.y - 0.075, -k.y - 0.12));
		cat = min(cat, min(seg(d, vec2(0.20, -0.58), vec2(0.52, -0.46)), seg(d, vec2(0.52, -0.46), vec2(0.56, -0.16))) - 0.055);
		m = 9.0;
		vec3 cc = mix(mix(deep, GOLD * 1.05, 1.0 - smoothstep(-aa, aa, g)), vec3(0.030, 0.026, 0.040), 1.0 - smoothstep(-aa, aa, cat));
		float rim = (1.0 - smoothstep(0.045, 0.045 + aa, abs(l - 0.92)));
		return vec4(mix(cc, CREAM, rim), disc);
	}
	vec3 c = mix(deep, CREAM, 1.0 - smoothstep(-aa, aa, m));
	c = mix(c, GOLD, 1.0 - smoothstep(-aa, aa, g));
	c = mix(c, GOLD, 1.0 - smoothstep(0.045, 0.045 + aa, abs(l - 0.92)));
	c = mix(c, CREAM * 0.9, 1.0 - smoothstep(0.012, 0.012 + aa, abs(l - 0.82)));
	return vec4(c, disc);
}
// The scroll under it, written in runes.
vec4 scroll(vec2 d, float id, float aa) {
	vec2 k = vec2(d.x, d.y + 1.24 + 0.10 * d.x * d.x);
	float on = (1.0 - smoothstep(0.15, 0.15 + aa, abs(k.y))) * (1.0 - smoothstep(1.22, 1.22 + aa, abs(k.x)));
	float n = floor(k.x / 0.17), r = mv_hash1(n + id * 3.0);
	vec2 f = vec2(fract(k.x / 0.17) - 0.5, k.y / 0.17);
	float a = min(abs(f.x + 0.14), min(abs(f.x + 0.14 - (f.y - 0.2) * (r > 0.5 ? 0.9 : -0.7) * step(0.0, f.y)) + step(f.y, 0.0), abs(f.y + 0.2 - f.x * (r * 2.0 - 1.0)) + step(f.x, -0.14)));
	float ink = (1.0 - smoothstep(0.055, 0.055 + aa * 5.0, a)) * step(abs(f.y), 0.55) * step(0.14, r) * step(abs(k.x), 1.06);
	return vec4(mix(vec3(0.76, 0.66, 0.44), vec3(0.13, 0.07, 0.05), ink), on);
}

// Leaves on the wall: m = how deep inside the plant's mass (> 0), kind 0 ivy, 1 creeper turning red, 2 wisteria,
// 3 climbing rose. nz = brush and noise values here. Returns the leaf colour and its cover.
vec4 leaves(vec2 q, float m, int kind, float px, vec4 nz) {
	float near_k = rich ? 1.0 - smoothstep(0.022, 0.070, px) : 0.0;
	vec3 dark = vec3(0.014, 0.052, 0.030), body = vec3(0.045, 0.142, 0.038), high = vec3(0.170, 0.300, 0.070);
	if (kind == 1) { float t = smoothstep(0.40, 0.66, nz.g); body = mix(body, vec3(0.300, 0.062, 0.036), t); high = mix(high, vec3(0.560, 0.170, 0.055), t); }
	float clump = smoothstep(0.30, 0.72, 0.65 * nz.b + 0.35 * nz.a + 0.12 * m);        // the plant hangs in lit bunches
	vec3 far_c = mix(dark, mix(body, high, smoothstep(0.55, 0.95, clump + 0.35 * (nz.r - 0.5))), 0.25 + 0.75 * clump);
	float a = smoothstep(0.02, 0.18, m);
	vec3 c = mix(dark, body, 0.25 * clump);
	if (near_k > 0.0) {
		float cov = smoothstep(0.10, 0.26, m);
		for (int k = 0; k < 3; k++) {
			float t0 = float(k) * 1.1 + 0.4, size = 0.150 + 0.045 * float(k);
			vec2 g = mat2(vec2(cos(t0), sin(t0)), vec2(-sin(t0), cos(t0))) * q / size + float(k) * 7.3;
			vec2 id = floor(g);
			float r = mv_hash2(id + float(k) * 31.0), r2 = mv_hash2(id.yx + 9.0 + float(k) * 13.0);
			vec2 p = fract(g) - 0.5 - 0.34 * (vec2(r, r2) - 0.5);
			float t = -t0 + (r2 - 0.5) * 1.7;             // back upright, then its own tilt
			p = vec2(p.x * cos(t) - p.y * sin(t), p.x * sin(t) + p.y * cos(t)) * (0.95 + 0.7 * r);
			float lf = length(vec2(p.x * 1.10, p.y * 0.90 - 0.45 * abs(p.x) + 0.07)) - 0.36;      // a heart, tip down
			float on = smoothstep(0.03 + px * 3.0, -0.03, lf) * step(0.30 * r2 + 0.07 * float(k) - 0.02, m);
			float light_ = clump * 0.75 + 0.70 * p.y + 0.55 * (r - 0.5) + 0.14 * float(k) - 0.02;
			vec3 lc = mix(dark, body, smoothstep(0.0, 0.42, light_));
			lc = mix(lc, high, smoothstep(0.45, 0.95, light_)) * (1.0 - 0.20 * smoothstep(0.05, 0.0, abs(p.x)));
			c = mix(c, lc, on);
			cov = max(cov, on);
		}
		c = mix(far_c, c, near_k);
		a = mix(a, cov, near_k);
	} else {
		c = far_c;
	}
	if (kind == 2) {           // racemes hang from the plant's lower edge
		vec2 g = vec2(q.x / 0.21 + 0.35 * sin(floor(q.y / 0.61) * 2.4), 0.0);
		float lane = floor(g.x), r = mv_hash1(lane + floor(q.y / 0.61) * 5.0), len = 0.30 + 0.30 * r;
		vec2 f = vec2(fract(g.x) - 0.5 + 0.25 * (r - 0.5), fract(q.y / 0.61 + r) * 0.61 / len);
		float drop = smoothstep(0.03, -0.05, abs(f.x) - 0.36 * smoothstep(0.0, 0.70, f.y) * smoothstep(1.0, 0.80, f.y));
		drop *= step(0.46, mv_hash1(lane * 3.1 + floor(q.y / 0.61 + r))) * smoothstep(0.02, 0.12, m) * smoothstep(1.0, 0.45, m);
		float dots = 0.75 + 0.5 * mv_hash2(floor(q / 0.035));
		vec3 bloom = mix(vec3(0.24, 0.12, 0.46), vec3(0.62, 0.47, 0.82), clamp(f.y * 0.7 + 0.3 * nz.a, 0.0, 1.0)) * mix(1.0, dots, near_k);
		c = mix(c, bloom, drop);
		a = max(a, drop);
	} else if (kind == 3) {
		vec2 g = q / 0.23;
		float r = mv_hash2(floor(g) + 7.0);
		vec2 f = fract(g) - 0.5 - 0.40 * (vec2(r, fract(r * 7.0)) - 0.5);
		float b = smoothstep(0.27, 0.21, length(f)) * step(0.62, r + 0.25 * (clump - 0.5)) * smoothstep(0.05, 0.20, m);
		vec3 petal = mix(vec3(0.62, 0.075, 0.13), vec3(0.92, 0.55, 0.53), smoothstep(0.24, 0.02, length(f + vec2(0.05, -0.06))));
		c = mix(c, petal, b);
	}
	return vec4(c, a);
}

// The room behind the glass: g = point on the glass (x from the window's middle, y over the floor), d = the view ray
// into it (z < 0). lit = its lamp.
vec3 room(vec2 g, vec3 d, float wide, vec4 r, float lit, vec3 sky) {
	vec3 lo = vec3(-wide, 0.04, -2.7), hi = vec3(wide, 2.92, 0.0);
	vec3 o = vec3(g, 0.0), t = (mix(lo, hi, step(0.0, d)) - o) / (d + vec3(1e-4) * sign(d));
	float k = min(t.x, min(t.y, t.z));
	vec3 h = o + d * k;
	vec3 paper = mix(mix(vec3(0.50, 0.30, 0.18), vec3(0.24, 0.34, 0.30), step(0.35, r.x)), vec3(0.46, 0.20, 0.17), step(0.7, r.x));
	vec3 c = paper;
	if (k == t.y) {
		c = d.y > 0.0 ? vec3(0.52, 0.42, 0.30) * (0.72 + 0.28 * step(0.18, abs(fract(h.x * 1.6) - 0.5))) : vec3(0.26, 0.13, 0.07);
	} else if (k == t.z) {
		// a shelf of books or a framed picture on the far wall
		vec2 b = vec2(h.x * 11.0, h.y * 2.6);
		float shelf = step(0.42, r.y) * step(abs(h.x - (r.z - 0.5) * wide), 0.62) * step(0.5, h.y) * step(h.y, 2.3);
		float book = mv_hash2(floor(b) + r.x * 40.0);
		vec3 spine = mix(vec3(0.42, 0.10, 0.07), mix(vec3(0.08, 0.20, 0.26), vec3(0.55, 0.40, 0.14), step(0.66, book)), step(0.33, book));
		c = mix(c, spine * step(0.12, fract(b.y)) * (0.5 + 0.5 * step(fract(b.y), 0.62 + 0.3 * book)), shelf);
		float art = (1.0 - shelf) * step(abs(h.x + 0.4 * wide), 0.3) * step(abs(h.y - 1.75), 0.24);
		c = mix(c, mix(vec3(0.62, 0.44, 0.16), vec3(0.16, 0.30, 0.38), step(abs(h.x + 0.4 * wide), 0.24) * step(abs(h.y - 1.75), 0.18)), art);
	} else {
		c *= 0.86;
	}
	vec3 lamp = vec3((r.w - 0.5) * 1.3 * wide, 1.95, -1.25), to = lamp - h;
	vec3 glow = mix(vec3(1.0, 0.50, 0.16), vec3(1.0, 0.68, 0.34), r.y);
	glow = mix(glow, vec3(0.42, 0.62, 1.0), step(0.965, r.z));      // a mage at work
	glow = mix(glow, vec3(1.0, 0.36, 0.30), step(r.z, 0.05));
	vec3 e = c * glow * (2.7 / (0.55 + dot(to, to)));
	float ray = max(dot(lamp - o, normalize(d)), 0.0), off = length(o + normalize(d) * ray - lamp);
	e += glow * (1.7 * smoothstep(0.16, 0.06, off) + 0.30 * exp(-off * off * 5.0)) * step(ray, k * length(d) + 0.2);
	return mix(c * sky * (0.10 + 0.24 * exp(h.z * 1.1)), e, lit);
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	v_m = UV * size;
	vec4 k = floor(INSTANCE_CUSTOM + 0.5);
	v_id = vec4(k.x, mod(k.y, 8.0), mod(floor(k.y / 8.0), 8.0), floor(k.y / 64.0));
	v_st = vec4(mod(k.z, 16.0), mod(floor(k.z / 16.0), 16.0), floor(k.z / 256.0), COLOR.a);
	v_dim = vec4(size, mod(k.w, 16.0), floor(k.w / 16.0));
	v_pig = COLOR.rgb;
}

void fragment() {
	int house = int(v_id.x + 0.5), bays = int(v_id.y + 0.5), face = int(v_id.z + 0.5), mat = int(v_id.w + 0.5);
	bool gable = face == 4 || face == 5, ground = mat == GROUND, oriel = face == 6;
	vec2 p = v_m;
	int up = gable || ground ? 0 : clamp(int(p.y / FH), 0, 7);
	int storey = int(v_st.x + 0.5) + up;
	int column = gable ? 40 + face : oriel ? 46 + min(up, 1) : face * 11 + storey + (ground ? 0 : 1);
	ivec4 pl = ivec4(texelFetch(plan, ivec2(column, house), 0) * 255.0 + 0.5);
	bool steps = gable && (pl.r & 1) == 1;
	float half_w = v_dim.x * 0.5, rise = v_dim.y - (steps ? 1.15 : 0.0), mid_x = p.x - half_w;
	if (gable) {
		float top = rise * (1.0 - abs(mid_x) / half_w);
		if (steps) {               // the bake's crow steps: n to a side, each 0.58 m over its share of the rise
			float n = max(3.0, floor(half_w / 0.72 + 0.5));
			top = abs(mid_x) < 0.32 ? rise + 1.15 : (min(floor((half_w - abs(mid_x)) / half_w * n), n - 1.0) + 1.0) / n * rise + 0.58;
		}
		if (p.y > top) discard;
	}
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.z)) discard;
	vec3 N = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 T = normalize(vec3(N.z, 0.0, -N.x));
	vec3 Vw = normalize(INV_VIEW_MATRIX[3].xyz - v_wp);
	vec3 V = vec3(dot(Vw, T), Vw.y, max(dot(Vw, N), 0.16));          // to the eye, in the wall's own frame
	vec3 S = vec3(dot(mv_sun_dir, T), mv_sun_dir.y, dot(mv_sun_dir, N));
	vec2 cast = S.z > 0.02 ? clamp(S.xy / S.z, vec2(-3.5), vec2(3.5)) : vec2(0.0);    // a shadow's reach per metre of relief
	vec2 fw = fwidth(p);
	float px = max(fw.x, fw.y);
	float fine = 1.0 - smoothstep(0.012, 0.045, px), mid = 1.0 - smoothstep(0.05, 0.16, px);
	float fh = gable ? v_dim.y : ground ? 3.9 : FH;
	float y = ground ? p.y + v_st.w : p.y - float(up) * FH;
	float pitch = v_dim.x / float(bays);
	int bay = clamp(int(p.x / pitch), 0, bays - 1);
	float x = p.x - (float(bay) + 0.5) * pitch;
	int row = pl.r + pl.g * 256;
	int kind = gable ? 0 : (row >> (2 * bay)) & 3, band = gable ? 0 : row >> 14;
	int win = pl.b & 15, leaf_mode = (pl.b >> 4) & 3, rail = (pl.b >> 6) & 1;
	int decor = gable ? 0 : pl.a & 15, decor_bay = (pl.a >> 4) & 7, boxes = gable ? 0 : pl.a >> 7;
	float wide = 0.0;
	if (kind > 1) {
		wide = pitch * 0.5;
		x += kind == 2 ? -wide : wide;
	}
	vec4 w = WIN[win];
	bool framed = false;                    // a window whose stone frame the bake already modelled
	if (gable) {                            // an attic light in the middle, small ones beside it, an eye near the top
		float ww = min(0.82, v_dim.x * 0.15), yc = rise * 0.34;
		float side_x = v_dim.x * 0.27;
		x = mid_x;
		kind = 1;
		framed = (pl.r & 2) == 2;
		if (p.y > rise * 0.52) {
			w = vec4(clamp(rise * 0.045, 0.18, 0.34), 0.0, rise * 0.66, 4.0);
			framed = false;
			if (rise < 3.4) kind = 0;
			bay = 1;
		} else if (abs(mid_x) > side_x * 0.55) {
			x = abs(mid_x) - side_x;
			w = vec4(ww * 0.38, yc - ww * 0.58, yc + ww * 0.30, framed ? 0.0 : WIN[win].w);
			framed = false;
			if (rise < 4.2) kind = 0;
			bay = mid_x < 0.0 ? 0 : 2;
		} else {
			w = vec4(ww * 0.5, yc - ww * 0.65, yc + ww * 0.65, framed ? 0.0 : WIN[win].w);
			if (!framed) w.xz += vec2(0.06, 0.25);
			bay = 4;
		}
	}
	int col_id = kind == 3 ? bay - 1 : bay;
	ivec4 seed = ivec4(house, face + 1, storey + 1, col_id + 1);
	vec4 r = vec4(rnd(seed), rnd(seed + ivec4(0, 11, 0, 0)), rnd(seed + ivec4(0, 0, 23, 0)), rnd(seed + ivec4(0, 0, 0, 31)));
	float above = v_st.w + p.y;
	float below = gable ? (rise * (1.0 - abs(mid_x) / half_w) - p.y) * 0.62 : min(v_st.y * FH + 3.9 - above, (v_dim.y - p.y) * 1.5);
	if (steps || ground || oriel) below += 1.2;
	vec3 trim = TRIM[int(v_st.z + 0.5)] * (0.94 + 0.12 * v_dim.w / 16.0);
	vec3 leaf_col = LEAF[int(v_dim.z + 0.5)];
	float motif_seed = floor(v_dim.w + 0.5);
	vec2 q = vec2(p.x + motif_seed * 1.7 + float(face) * 4.3, above);     // the brush never repeats from wall to wall

	// ---- the wall itself
	float bare = 0.0;
	vec3 c = v_pig;
	v_sun = 1.0;
	vec4 br = texture(wall_tex, q / 5.3 + 0.41);
	if (mat == BRICK) {
		c = mv_brick(q, v_pig, px) * (1.0 + 0.34 * (br.r - 0.5)) * mix(0.80, 1.06, smoothstep(0.0, 20.0, above));
		c = mix(c, c * vec3(0.80, 0.86, 1.02), smoothstep(0.42, 0.7, br.g));
		c *= 1.0 - 0.22 * br.b;
	} else if (mat == ASHLAR || ground) {
		c = mv_ashlar(v_pig, q, above, br, px);
	} else if (mat == SHINGLE) {
		vec2 g = vec2(q.x / 0.24, q.y / 0.17);
		g.x += 0.5 * mod(floor(g.y), 2.0);
		vec2 f = fract(g);
		float tongue = smoothstep(-0.02, 0.10, length(vec2(f.x - 0.5, max(0.45 - f.y, 0.0)) * vec2(1.0, 1.1)) - 0.44);
		float id = mv_hash2(floor(g) + 5.0);
		c = v_pig * (1.0 + mid * (0.34 * (id - 0.5) - 0.34 * tongue - 0.24 * smoothstep(0.72, 1.0, f.y)) + 0.30 * (br.r - 0.5));
		c = mix(c, c * vec3(1.14, 1.02, 0.80), smoothstep(0.45, 0.75, br.g));
	} else {
		float wear = (0.55 + 0.75 * rnd(ivec4(house, 5, 1, 2))) * (mat == TIMBER || oriel ? 0.4 : 1.0);
		wear *= 1.0 + 1.6 * exp(-min(p.x, v_dim.x - p.x) / 0.30);        // corners take the knocks
		c = mv_plaster(v_pig, q, above, below, 21.0, wear, px, bare);
	}
	vec2 occ = mv_wall_light(above + 0.6, below);
	if (face == 0 && !ground) {                    // a balcony over this storey keeps the sky off the wall
		vec2 bal = texelFetch(plan, ivec2(57 + storey, house), 0).rg * 255.0;
		float under = fh - y, aside = abs(p.x - v_dim.x * bal.x / 255.0) - bal.y * 0.05;
		occ.x *= 1.0 - step(1.0, bal.y) * 0.56 * exp(-under / 0.95) * (1.0 - smoothstep(-0.25, 0.75, aside));
		occ.x *= 1.0 - 0.30 * step(1.0, bal.y) * exp(-under / 0.16) * (1.0 - smoothstep(-0.05, 0.10, aside));
	}
	float in_bay = p.x - (clamp(floor(p.x / pitch), 0.0, float(bays) - 1.0) + 0.5) * pitch;

	// ---- a painted front: diamond-cut stones that are only paint, or an order of pilasters and panels
	if (mat == PAINTED && !oriel) {
		vec3 ink = mix(v_pig, leaf_col, 0.62) * 0.60, pale = mix(v_pig, vec3(0.86, 0.80, 0.64), 0.55);
		float k = 0.0;
		vec3 paint = v_pig;
		if (mod(motif_seed, 2.0) < 1.0) {
			if (storey < 2 || storey == int(v_st.y) - 1) {
				vec2 f = fract(vec2(q.x / 0.62 + 0.5 * mod(floor(q.y / 0.45), 2.0), q.y / 0.45)) - 0.5;
				float facet = abs(f.x) > abs(f.y) ? (f.x > 0.0 ? 0.42 : 0.86) : (f.y > 0.0 ? 1.0 : 0.10);
				float line = smoothstep(0.455, 0.475, max(abs(f.x), abs(f.y)));
				paint = mix(ink, pale, mix(0.62, facet, mid)) * (1.0 - 0.35 * line * mid);
				k = 0.80;
			}
		} else {
			float post = pitch * 0.5 - abs(in_bay);
			float pil = 1.0 - smoothstep(0.115 - fw.x, 0.115 + fw.x, post);
			float cap = pil * max(smoothstep(FH - 0.42, FH - 0.40, y), 1.0 - smoothstep(0.36, 0.38, y));
			paint = mix(paint, pale * (1.0 + 0.5 * in_bay / pitch * sign(in_bay)), pil);
			paint = mix(paint, ink * 1.35, max(cap, pil * smoothstep(0.075, 0.09, post) * mid));
			vec2 g = vec2(in_bay, y - 0.56);
			float panel = box(g, vec2(-0.44, -0.17), vec2(0.44, 0.15), fw * 0.6);
			float gem = 1.0 - smoothstep(-0.01, 0.01 + px, abs(g.x) / 0.34 + abs(g.y + 0.01) / 0.13 - 1.0);
			paint = mix(paint, mix(ink * 1.25, pale, gem), panel);
			k = max(pil, panel) * 0.86;
		}
		c = mix(c, c * paint / max(v_pig, vec3(0.02)), k * (0.70 + 0.30 * smoothstep(0.30, 0.55, br.r)));
	}

	// ---- a mural on a blank wall, faded and flaking
	ivec4 hd = face < 4 ? ivec4(texelFetch(plan, ivec2(48 + face, house), 0) * 255.0 + 0.5) : ivec4(0);
	if (hd.r > 0) {
		float R = float(hd.a) * 0.02;
		vec2 d = vec2(p.x - v_dim.x * float(hd.g) / 255.0, above - float(hd.b) * 0.1) / R;
		if (abs(d.x) < 1.3 && abs(d.y) < 1.5) {
			vec4 m = mural(d, hd.r, px / R + 0.006, mix(leaf_col, vec3(0.045, 0.060, 0.150), 0.45));
			vec4 sc = scroll(d, float(house), px / R + 0.006);
			m = vec4(mix(m.rgb, sc.rgb, sc.a), max(m.a, sc.a));
			float left = m.a * (0.90 - 0.30 * smoothstep(0.50, 0.80, br.g)) * (1.0 - 0.85 * smoothstep(0.80, 0.86, texture(wall_tex, q / 3.7).a));
			c = mix(c, m.rgb * (0.78 + 0.44 * br.r) * mix(vec3(1.0), c / max(mv_lum(c), 0.05), 0.35), left * (mat == BRICK ? 0.78 : 0.9));
			bare *= 1.0 - m.a;
			kind = kind == 1 && length(d) < 1.25 ? 0 : kind;
			decor = 0;
		}
	}

	// ---- timber: posts on the bays, rails, braces in the blind panels
	float beam = 0.0;
	vec2 beam_q = vec2(0.0);
	if (mat == TIMBER) {
		float post = pitch * 0.5 - abs(in_bay);
		float rails = min(min(abs(y), abs(y - 0.42)), abs(y - fh));
		if (gable) { rails = min(abs(p.y - 0.06), abs(p.y - rise * 0.52)); post = min(abs(abs(mid_x) - v_dim.x * 0.14), abs(abs(mid_x) - v_dim.x * 0.38)); }
		float d = min(post - 0.080, rails - 0.080);
		beam_q = post - 0.080 < rails - 0.080 ? vec2(q.x * 9.0, q.y * 1.1) : vec2(q.y * 9.0, q.x * 1.1);
		if (!gable && (kind == 0 || y < 0.42)) {
			vec2 size = y < 0.42 ? vec2(pitch, 0.42) : vec2(pitch, fh - 0.42);
			vec2 b = vec2(in_bay, y < 0.42 ? y - 0.21 : y - 0.5 * (fh + 0.42)) / size;
			float way = mod(motif_seed + float(storey), 3.0);
			float dia = way < 1.0 ? abs(abs(b.x) - (0.5 - b.y) * 0.5) : way < 2.0 ? min(abs(b.x - b.y), abs(b.x + b.y)) : abs(b.y - b.x * (in_bay * 0.0 + (bay * 2 < bays ? 1.0 : -1.0)));
			dia = dia / length(1.0 / size) - 0.065;
			if (dia < d) beam_q = vec2((q.x + q.y) * 7.0, (q.x - q.y) * 0.8);
			d = min(d, dia);
		}
		beam = 1.0 - smoothstep(-0.5 * px, 0.7 * px + 0.004, d);
		occ *= 1.0 - 0.20 * (1.0 - beam) * (1.0 - smoothstep(0.0, 0.13, d));      // panels lie back between the beams
	}

	// ---- bands: string courses, a carved cornice, a painted frieze
	if (band > 0 && !ground) {
		float tall = band == 1 ? 0.20 : 0.34;
		float on = 1.0 - smoothstep(tall - fw.y, tall, y);
		if (band == 3) {
			vec2 g = vec2(q.x / 0.42, (y - 0.17) / 0.34), f = vec2(fract(g.x) - 0.5, g.y);
			float st = 1.0 - smoothstep(0.0, 0.03 + fw.x * 2.0, star(f * vec2(1.0, 0.82), mod(motif_seed, 3.0) < 1.0 ? 4.0 : 8.0, 0.36, 0.42));
			float line = smoothstep(0.40, 0.43, abs(g.y));
			vec3 paint = mix(leaf_col * 1.5, mix(trim, vec3(0.84, 0.74, 0.50), 0.5) * 1.1, max(line, st));
			c = mix(c, paint * (0.82 + 0.36 * br.r), on * 0.88);
		} else {
			float t = y / tall;
			float tooth = band == 2 ? step(0.5, fract(q.x / 0.30)) * step(t, 0.5) : 0.0;
			vec3 m = trim * (0.80 + 0.42 * smoothstep(0.55, 1.0, t) - 0.30 * smoothstep(0.35, 0.0, t) - 0.26 * tooth * mid) * (0.86 + 0.28 * br.r);
			c = mix(c, m, on);
		}
		bare *= 1.0 - on;
		beam *= 1.0 - on;
	}
	if (band > 0 && band < 3 && !ground) {      // the course above shades the wall under it
		float deep = band == 1 ? 0.12 : 0.20, under = fh - y;
		v_sun *= 1.0 - 0.85 * (1.0 - smoothstep(deep * cast.y - 0.03, deep * cast.y + 0.02, under)) * step(0.0, S.y);
		occ.x *= 1.0 - 0.30 * exp(-under / 0.16);
	}

	// ---- corner stones on plaster and brick
	if ((mat == BRICK || (mat == PLASTER && mod(motif_seed, 3.0) < 1.0)) && !gable) {
		float corner = min(p.x, v_dim.x - p.x), course = floor(q.y / 0.42);
		float len = mod(course, 2.0) < 1.0 ? 0.30 : 0.52;
		float on = 1.0 - smoothstep(len - 0.6 * fw.x, len + 0.6 * fw.x + 0.004, corner);
		float jy = abs(fract(q.y / 0.42) - 0.5) * 0.42;
		c = mix(c, trim * (0.90 + 0.22 * mv_hash1(course + v_id.x) + 0.24 * (br.r - 0.5)) * (1.0 - 0.42 * mid * smoothstep(0.195, 0.207, jy)), on);
		bare *= 1.0 - on;
		occ.x *= 1.0 - 0.16 * (1.0 - on) * (1.0 - smoothstep(0.0, 0.10, corner - len));
	}

	vec3 emis = vec3(0.0), refl = vec3(0.0);
	float open_d = 9.0;                         // metres to the nearest window, for the climbing plants
	// ---- a blind bay's piece
	if (kind == 0 && decor > 0 && bay == decor_bay) {
		vec2 d = vec2(x, y - 1.7);
		if (decor == 1 || decor == 5) {           // a niche with its figure, or a window long walled up
			vec4 nw = decor == 1 ? vec4(0.30, 0.95, 2.0, 1.0) : vec4(0.42, 0.80, 2.2, 3.0);
			vec3 s = opening(vec2(x, y), nw);
			float in_ = cover(s, fw), ring = cover(vec3(s.x - 0.12, s.yz), fw) * (1.0 - in_);
			c = mix(c, trim * (0.95 + 0.25 * s.z) * (0.86 + 0.28 * br.r), ring);
			if (decor == 5) {
				c = mix(c, mv_brick(q, mix(v_pig, vec3(0.42, 0.22, 0.15), 0.72), px) * 0.80, in_);
			} else {
				vec2 g = vec2(x, y) - V.xy / V.z * 0.24, f = vec2(x, y) - V.xy / V.z * 0.12;
				vec3 inner = trim * mix(0.40, 0.74, smoothstep(0.3, -0.3, g.x * sign(cast.x + 0.01)));
				float robe = smoothstep(0.02, -0.01, abs(f.x) - 0.055 - 0.10 * smoothstep(1.95, 1.0, f.y)) * step(f.y, 1.84) * step(0.98, f.y);
				float head = smoothstep(0.075, 0.06, length(f - vec2(0.0, 1.90)));
				float hat = smoothstep(0.02, 0.0, min(abs(f.x) - 0.30 * (2.20 - f.y), max(abs(f.x) - 0.15, abs(f.y - 1.95) - 0.02))) * step(1.92, f.y) * step(f.y, 2.18);
				inner = mix(inner, trim * (1.08 + 0.9 * f.x * sign(cast.x + 0.01)), max(robe, max(head, hat)));
				c = mix(c, inner, in_);
				occ.x *= 1.0 - 0.35 * in_;
			}
			bare *= 1.0 - max(in_, ring);
		} else if (decor == 2) {                  // a painted sundial, its pin's shadow where the sun puts it
			float l = length(d), a = atan(d.x, -d.y);
			float disc = 1.0 - smoothstep(0.60, 0.60 + px, l), rim = smoothstep(0.53, 0.53 + px, l) * disc;
			float hours = step(0.40, l) * step(l, 0.52) * step(abs(fract(a * 12.0 / PI) - 0.5), 0.09 + px) * step(abs(a), 1.9);
			vec3 m = mix(vec3(0.86, 0.80, 0.62), leaf_col * 1.4, max(rim, hours));
			m = mix(m, GOLD, 1.0 - smoothstep(0.0, 0.01 + px, star(d + vec2(0.0, -0.16), 8.0, 0.16, 0.5)));
			vec2 way = normalize(-cast + vec2(1e-3, -1e-3));
			float shade = smoothstep(0.022 + px, 0.008, abs(d.x * way.y - d.y * way.x)) * step(0.0, dot(d, way)) * step(l, 0.46) * step(0.02, S.z);
			m *= 1.0 - 0.60 * shade * step(0.02, S.y);
			c = mix(c, m * (0.8 + 0.4 * br.r), disc * 0.94);
		} else if (decor == 3) {                  // iron wall ties
			vec2 a = vec2(abs(x) - 0.45, y - 0.9);
			float iron = smoothstep(0.03 + 0.5 * px, 0.02, abs(abs(a.x) - abs(a.y) * 0.62)) * step(length(a), 0.36);
			c = mix(c, vec3(0.045, 0.045, 0.055), iron * 0.92);
		} else {                                  // a medallion: the moon or the city's star in relief
			float l = length(d), disc = 1.0 - smoothstep(0.50, 0.50 + px, l), rim = smoothstep(0.41, 0.41 + px, l) * disc;
			float moon = (1.0 - smoothstep(0.27, 0.27 + px, l)) * smoothstep(0.23, 0.23 + px, length(d - vec2(0.13, 0.05)));
			float st = 1.0 - smoothstep(0.0, 0.01 + px, star(d, 8.0, 0.35, 0.45));
			vec3 m = mix(leaf_col * 1.35, GOLD, max(rim, mod(motif_seed, 2.0) < 1.0 ? moon : st));
			c = mix(c, m * (0.8 + 0.4 * br.r) * (1.0 + 0.35 * d.y), disc);
			bare *= 1.0 - disc;
		}
	}

	// ---- windows
	if (kind > 0) {
		w.x += wide;
		if (w.w == 5.0 && kind > 1) w.w = 3.0;
		if (oriel) w = vec4(v_dim.x * 0.5 - 0.17, 0.66, 2.62, 0.0);
		vec2 at = vec2(x, y);
		vec3 s = opening(at, w);
		open_d = s.x;
		float in_ = cover(s, fw);
		bool wooden = (mat == TIMBER || win == LEADED) && !gable;
		float ring_w = framed ? 0.0 : wooden ? 0.10 : w.w == 4.0 ? 0.13 : 0.145;
		vec3 frame_col = mix(vec3(0.78, 0.74, 0.65), leaf_col * 1.1, step(0.5, rnd(ivec4(house, 9, 2, 1))));
		float head = w.w == 4.0 || w.w == 1.0 ? w.z + w.x : w.w == 5.0 ? w.z + w.x * 0.5 : w.w == 2.0 ? w.z + w.x * 1.6 : w.z;
		// what stands off the wall: hood, sill, open shutters; each throws its own shadow along the sun
		float hood_on = wooden || framed || w.w == 4.0 || w.w == 1.0 || w.w == 2.0 || ground || oriel ? 0.0 : 1.0;
		float gablet = hood_on * (win == FRENCH && storey == 0 && !gable ? 1.0 : 0.0);         // the main floor's pediments
		vec2 hood_lo = vec2(-w.x - 0.25, head + 0.17), hood_hi = vec2(w.x + 0.25, head + 0.29);
		vec2 sill_lo = vec2(-w.x - 0.21, w.y - 0.13), sill_hi = vec2(w.x + 0.21, w.y - 0.01);
		float sill_on = w.w == 4.0 || framed || w.y < 0.3 ? 0.0 : 1.0;
		float leaf_w = min(0.40, pitch * 0.5 + wide - w.x - 0.05);
		bool shut_on = leaf_mode > 0 && leaf_w > 0.2 && w.w != 4.0 && w.w != 5.0 && !gable && !oriel;
		vec2 leaf_lo = vec2(w.x + 0.03, w.y - 0.02), leaf_hi = vec2(w.x + 0.03 + leaf_w, min(head, w.z + 0.25) + 0.02);
		vec2 soft = fw * 0.6 + 0.004;
		float shade = 0.0;
		if (S.z > 0.02 && mid > 0.0) {
			vec2 blur = vec2(0.018) + fw;
			shade = max(hood_on * box(at + cast * 0.17, hood_lo, hood_hi, blur), sill_on * box(at + cast * 0.19, sill_lo, sill_hi, blur));
			if (shut_on) { vec2 b = at + cast * 0.055; shade = max(shade, box(vec2(abs(b.x), b.y), leaf_lo, leaf_hi, blur)); }
			if (boxes == 1) shade = max(shade, box(at + cast * 0.24, vec2(-w.x - 0.1, w.y - 0.40), vec2(w.x + 0.1, w.y + 0.04), blur * 2.0));
		}
		// drips from both ends of the sill
		float drip = exp(-abs(abs(x) - w.x - 0.16) / 0.035) * smoothstep(1.0, 0.0, (w.y - 0.13 - y) / 0.95) * step(y, w.y - 0.13) * step(w.y - 1.2, y);
		c *= 1.0 - 0.32 * drip * sill_on * (0.5 + br.b);
		// moulded surround, in blocks of stone or boards, a keystone over an arch
		float ring = framed ? 0.0 : cover(vec3(s.x - ring_w, s.yz), fw) * (1.0 - in_);
		vec3 ring_c = wooden ? OAK * (0.9 + 0.5 * br.r) : trim * (0.92 + 0.22 * (mv_hash2(vec2(floor(q.y / 0.37), v_id.x)) - 0.5)) * (0.86 + 0.28 * br.r);
		if (w.w == 3.0 && mat != BRICK && !wooden) ring_c = mix(ring_c, mv_brick(vec2(q.y, x), vec3(0.50, 0.20, 0.13), px), step(w.z - 0.1, y) * 0.9);
		ring_c *= 1.0 + 0.34 * dot(s.yz, normalize(vec2(S.x, max(S.y, 0.2)))) * smoothstep(ring_w * 0.45, ring_w, s.x) - 0.30 * smoothstep(0.035, 0.0, s.x);
		c = mix(c, ring_c, ring);
		if (!wooden && !framed && (w.w == 1.0 || w.w == 3.0)) {
			float key = box(vec2(x / (1.0 + 0.8 * (y - head)), y), vec2(-0.085, head - 0.02), vec2(0.085, head + ring_w + 0.07), soft);
			c = mix(c, trim * (1.02 + 0.5 * x * sign(S.x)), key);
			ring = max(ring, key);
			in_ *= 1.0 - key;
		}
		beam *= 1.0 - max(ring, in_);
		bare *= 1.0 - max(ring, in_);
		v_sun = mix(v_sun, 1.0, ring);

		// the recess: follow the eye to the pane, or meet the reveal on the way
		if (in_ > 0.001) {
			float depth = ground ? 0.30 : framed ? 0.04 : oriel ? 0.10 : 0.19;
			vec2 g = at - V.xy / V.z * depth;
			vec3 sg = opening(g, w);
			float glass_k = cover(sg, fw * 1.2);
			float sun_in = S.z > 0.02 ? cover(vec3(opening(g + cast * depth, w).x, sg.yz), fw + 0.012) : 0.0;    // where the sun's ray crossed the wall
			sun_in *= 1.0 - hood_on * box(g + cast * (depth + 0.17), hood_lo, hood_hi, vec2(0.02) + fw);
			// reveal: soffit dark, sill light, the far cheek catches the sun
			vec3 jamb = (wooden ? OAK * 1.5 : trim * 0.92) * (sg.z > 0.5 ? 0.45 : sg.z < -0.5 ? 1.05 : 0.70 + 0.26 * sign(-sg.y) * sign(S.x));
			float deep_k = clamp(sg.x / max(length(V.xy / V.z) * depth, 0.02), 0.0, 1.0);
			vec3 cc = jamb * mix(0.62, 1.0, deep_k);
			float occ_in = mix(0.45, 0.72, deep_k), sun_k = sun_in * (sg.z < -0.5 ? 1.0 : 0.6);
			if (ground && win == 11) {             // the store's plank door under its arch
				float plank = abs(fract(g.x / 0.21) - 0.5);
				vec3 m = leaf_col * (0.72 + 0.35 * mv_hash1(floor(g.x / 0.21) + v_id.x)) * (0.8 + 0.4 * br.r) * (1.0 - 0.5 * smoothstep(0.46, 0.49, plank));
				m = mix(m, vec3(0.05, 0.05, 0.06), smoothstep(0.045 + px, 0.03, min(abs(g.y - 0.75), abs(g.y - 1.75))));
				cc = mix(cc, m, glass_k);
				occ_in = mix(occ_in, 0.72, glass_k);
			} else if (glass_k > 0.0) {
				float lit = ground ? 0.0 : lamp_lit(r.x, r.y);
				vec3 sky = mv_hemi_sky * (1.0 - 0.75 * mv_sky.x);
				vec3 back = rich ? room(g, -V, max(w.x + 0.55, 1.15), r.yzwx, lit, sky) : mix(vec3(0.05) * sky, vec3(0.85, 0.46, 0.17), lit);
				// curtains hang a hand behind the glass
				float drawn = r.w < 0.22 ? 1.0 : 0.30 + 0.34 * fract(r.w * 7.0);
				vec2 cq = g - V.xy / V.z * 0.05;
				float cloth = smoothstep(1.0 - drawn - 0.02, 1.0 - drawn + 0.02 + fw.x, abs(cq.x) / w.x + 0.07 * sin(cq.y * 2.6 + r.x * 6.0) * step(drawn, 0.9));
				cloth *= step(0.24, r.z) * (win == LANCET || ground ? 0.0 : 1.0);
				float fold = 0.5 + 0.5 * sin(cq.x * (44.0 + 20.0 * r.y) + 1.3 * sin(cq.y * 1.7));
				vec3 lace = mix(mix(vec3(0.72, 0.66, 0.54), vec3(0.62, 0.30, 0.26), step(0.45, r.y)), vec3(0.34, 0.46, 0.52), step(0.75, r.y));
				vec3 cl = lace * (0.62 + 0.38 * mix(0.5, fold, fine));
				back = mix(back, mix(cl * sky * 0.52, cl * vec3(1.30, 0.66, 0.26) * (0.75 + 0.5 * exp(-2.0 * abs(cq.y - 1.7))), lit), cloth);
				// something on the sill inside: a plant, bottles, a cat
				if (rich && mid > 0.0 && w.y > 0.3 && w.y < 1.4) {
					vec2 k = vec2(g.x - (r.x - 0.5) * w.x, g.y - w.y);
					float thing = 0.0;
					vec3 tc = vec3(0.10, 0.22, 0.07);
					if (r.z < 0.30) {
						thing = step(abs(k.x), 0.075 - 0.02 * k.y / 0.14) * step(k.y, 0.14);
						tc = mix(tc, vec3(0.42, 0.16, 0.08), thing);
						thing = max(thing, smoothstep(0.17, 0.13, length(vec2(k.x * 0.9, k.y - 0.28)) + 0.05 * sin(k.x * 60.0) * sin(k.y * 53.0)));
					} else if (r.z < 0.52) {
						float b = floor(k.x / 0.10), bh = 0.16 + 0.14 * mv_hash1(b + r.x * 9.0), n = abs(fract(k.x / 0.10) - 0.5);
						thing = step(abs(b), 2.0) * step(k.y, bh) * step(n, k.y > bh * 0.68 ? 0.14 : 0.36);
						tc = mix(vec3(0.05, 0.26, 0.24), mix(vec3(0.42, 0.12, 0.10), vec3(0.46, 0.30, 0.06), step(0.6, mv_hash1(b * 3.0))), step(0.35, mv_hash1(b * 3.0)));
					} else if (r.z < 0.60) {
						float body = length(k - vec2(0.0, 0.12)) - 0.12, hd2 = length(k - vec2(0.05, 0.27)) - 0.07;
						float ear = max(abs(abs(k.x - 0.05) - 0.045) - 0.36 * (0.37 - k.y), max(k.y - 0.37, 0.30 - k.y));
						thing = smoothstep(0.01, 0.0, min(min(body, hd2), ear));
						tc = vec3(0.022, 0.018, 0.02);
					}
					back = mix(back, tc * mix(sky * 0.30, vec3(0.9, 0.5, 0.25), lit * 0.55), thing * mid * step(0.0, k.y));
				}
				// casement: frame, bars or lead
				vec2 gb = vec2(g.x, g.y - w.y);
				float bar_w = 0.022 + 0.35 * px, bars = smoothstep(-0.065 - fw.x, -0.055, sg.x);
				if (win == LEADED || win == LANCET || ground) {
					vec2 l = vec2(gb.x + gb.y * 0.62, gb.x - gb.y * 0.62) / 0.19, e = abs(fract(l) - 0.5);
					bars = max(bars, smoothstep(0.42, 0.46, max(e.x, e.y)) * fine * 0.85);
					if (ground) bars = max(bars, smoothstep(0.05 + fw.x, 0.03, abs(fract(gb.x / 0.16) - 0.5) * 0.16));
					if (kind > 1 || oriel || win == LEADED) bars = max(bars, smoothstep(0.035 + fw.x, 0.025, abs(abs(gb.x) - (kind > 1 || oriel ? w.x * 0.34 : 0.0))));
				} else {
					float panes = kind > 1 ? 4.0 : 2.0, rows = max(floor((min(head, 3.0) - w.y) / 0.52 + 0.5), 1.0);
					float gx = abs(fract((gb.x / w.x * 0.5 + 0.5) * panes + 0.5) - 0.5) * 2.0 * w.x / panes;
					float gy = abs(fract(gb.y / (head - w.y) * rows + 0.5) - 0.5) * (head - w.y) / rows;
					bars = max(bars, max(smoothstep(bar_w + fw.x, bar_w, gx), smoothstep(bar_w + fw.y, bar_w * 0.8, gy) * mix(0.35, 1.0, mid)));
				}
				if (w.w == 5.0) bars = max(bars, smoothstep(0.07 + fw.x, 0.06, abs(g.x)));
				vec3 stained = vec3(1.0);
				if (win == LANCET || (w.w == 4.0 && gable)) {
					vec2 l = floor(vec2(gb.x + gb.y * 0.62, gb.x - gb.y * 0.62) / 0.19 + 0.5);
					float k = mv_hash2(l + v_id.x);
					stained = k < 0.3 ? vec3(0.10, 0.34, 0.95) : k < 0.5 ? vec3(0.95, 0.16, 0.12) : k < 0.72 ? vec3(1.0, 0.66, 0.12) : k < 0.86 ? vec3(0.10, 0.70, 0.42) : vec3(0.62, 0.22, 0.80);
					back = mix(back * stained * 1.6, stained * mix(sky * 0.20, vec3(0.62, 0.42, 0.24), lit), 0.75);
				}
				// the pane mirrors sky and the houses across, broken by its uneven glass
				vec3 R_ = reflect(-Vw, N);
				float wob = 0.10 * (mv_hash2(floor(gb / vec2(0.44, 0.5)) + r.xy * 50.0) - 0.5) + 0.05 * (br.r - 0.5);
				float over = smoothstep(-0.02, 0.62, R_.y + wob + 0.10 * sin(g.x * 5.0 + g.y * 3.0));
				float fres = 0.10 + 0.90 * pow(1.0 - clamp(dot(Vw, N), 0.0, 1.0), 4.0);
				vec3 mirror = mix(mv_hemi_gnd * vec3(0.20, 0.22, 0.28), mix(mv_hor, mv_zen, over) * 0.85, over);
				refl = mix(mirror, mirror * stained, 0.5) * mix(0.34, 1.0, fres) * (1.0 - 0.80 * mv_sky.x) * (ground ? 0.4 : 1.0);
				refl += mv_sun_col * 0.35 * pow(max(dot(normalize(R_ + vec3(wob * 0.3)), mv_sun_dir), 0.0), 260.0);
				float lead = clamp(bars, 0.0, 1.0);
				cc = mix(cc, mix(vec3(0.0), win == LEADED || win == LANCET || ground ? vec3(0.06, 0.055, 0.05) : frame_col, lead), glass_k);
				occ_in = mix(occ_in, 0.72, glass_k);
				sun_k = mix(sun_k, sun_in, glass_k);
				emis = back * (1.0 - 0.6 * fres) * (1.0 - lead) * glass_k * in_;
				refl *= (1.0 - lead) * glass_k * in_;
			}
			c = mix(c, cc, in_);
			occ = mix(occ, occ * occ_in, in_);
			v_sun = mix(v_sun, sun_k, in_);
		}
		// shutters: boards in a frame, folded back on the wall
		if (shut_on) {
			vec2 a = vec2(abs(x), y);
			float on = box(a, leaf_lo, leaf_hi, soft);
			bool closed = leaf_mode == 2 && r.z > 0.72;
			if (closed) on = box(a, vec2(-0.01, leaf_lo.y), vec2(w.x + 0.02, leaf_hi.y), soft);
			vec2 u = closed ? vec2(a.x / w.x, (y - leaf_lo.y) / (leaf_hi.y - leaf_lo.y)) : (a - leaf_lo) / (leaf_hi - leaf_lo);
			float edge = max(abs(u.x - 0.5) * 2.0 - 0.72, max(abs(u.y - 0.5) * 2.0 - 0.92, 0.10 - abs(u.y - 0.52) * 2.0));
			float slat = fract(u.y * (leaf_hi.y - leaf_lo.y) / 0.085);
			vec3 m = leaf_col * (0.86 + 0.42 * (br.r - 0.5) + 0.22 * u.y);
			m *= edge > 0.0 ? 1.12 : mix(1.0, 0.62 + 0.62 * slat, fine);
			m = mix(m, vec3(mv_lum(m)) * vec3(1.6, 1.5, 1.3), 0.30 * smoothstep(0.60, 0.85, br.g));       // sun-bleached paint
			c = mix(c, m, on);
			emis *= 1.0 - on;
			refl *= 1.0 - on;
			occ = mix(occ, mv_wall_light(above + 0.6, below), on);
			v_sun = mix(v_sun, 1.0, on);
			shade *= 1.0 - on;
			beam *= 1.0 - on;
			occ.x *= 1.0 - 0.18 * (1.0 - on) * (1.0 - in_) * box(a, leaf_lo - 0.05, leaf_hi + 0.05, vec2(0.05));
		}
		// sill, hood, pediment
		float slab = max(sill_on * box(at, sill_lo, sill_hi, soft), hood_on * box(at, hood_lo, hood_hi, soft));
		float lift = smoothstep(0.35, 1.0, fract((y - (y > w.z ? hood_lo.y : sill_lo.y)) / 0.12));
		vec3 slab_c = (wooden ? OAK * 1.35 : trim) * (0.78 + 0.46 * lift) * (0.88 + 0.24 * br.r);
		if (gablet > 0.0) {
			float t = (y - hood_hi.y) / 0.26, edge = (w.x + 0.25) * (1.0 - t) - abs(x);
			float on = step(0.0, t) * smoothstep(-fw.x, fw.x, edge);
			slab_c = mix(slab_c, trim * mix(0.66, 1.16, smoothstep(0.17, 0.12, edge)), on);
			slab = max(slab, on);
		}
		c = mix(c, slab_c, slab);
		emis *= 1.0 - slab;
		refl *= 1.0 - slab;
		v_sun = mix(v_sun * (1.0 - 0.88 * shade * (1.0 - in_)), 1.0, slab);
		occ.x *= 1.0 - (1.0 - slab) * (1.0 - in_) * (0.42 * sill_on * box(at, vec2(-w.x - 0.24, w.y - 0.42), vec2(w.x + 0.24, w.y - 0.10), vec2(0.04, 0.14))
			+ 0.30 * hood_on * box(at, vec2(-w.x - 0.28, head - 0.05), vec2(w.x + 0.28, head + 0.18), vec2(0.04, 0.10)));
		if (rail == 1) {                         // the iron rail of a French window, a ring in its middle
			vec2 k = vec2(x, y - 0.60);
			float bar = smoothstep(0.013 + fw.x, 0.009, abs(fract(k.x / 0.12) - 0.5) * 0.12) * mix(0.5, 1.0, fine);
			float hoop = smoothstep(0.016 + px, 0.010, abs(length(k) - 0.21));
			bar *= smoothstep(0.20, 0.22, length(k));
			float rung = max(smoothstep(0.024 + fw.y, 0.018, abs(k.y - 0.42)), smoothstep(0.018 + fw.y, 0.012, abs(k.y + 0.40)));
			float on = max(max(bar, hoop), rung) * box(k, vec2(-w.x - 0.05, -0.42), vec2(w.x + 0.05, 0.45), soft);
			c = mix(c, vec3(0.040, 0.044, 0.060), on);
			emis *= 1.0 - on;
			refl *= 1.0 - on;
			v_sun = mix(v_sun, 1.0, on);
		}
		// flower boxes, seen from afar (the modelled ones stand before them near by)
		if (boxes == 1) {
			float foot = rail == 1 ? 0.62 : 0.0;
			vec2 k = vec2(x, y - w.y - foot);
			float crate = box(k, vec2(-w.x - 0.06, -0.36), vec2(w.x + 0.06, -0.12), soft);
			vec4 lf = texture(look_noise, q * vec2(0.42, 0.50));
			float top = 0.10 + 0.34 * (lf.b - 0.40) + 0.10 * sin(x * 5.0 + r.x * 9.0);
			float green = smoothstep(0.02 + fw.y, -0.02, k.y - top) * smoothstep(-0.30, -0.16, k.y + 0.25 * lf.g) * smoothstep(w.x + 0.14, w.x + 0.02, abs(x));
			vec2 fc = q / 0.085;
			float bloom = step(0.52, mv_hash2(floor(fc))) * smoothstep(0.42, 0.30, length(fract(fc) - 0.5)) * smoothstep(-0.12, 0.06, k.y);
			vec3 petal = mix(mix(vec3(0.80, 0.075, 0.075), vec3(0.86, 0.32, 0.46), step(0.35, r.y)), mix(vec3(0.90, 0.62, 0.10), vec3(0.42, 0.22, 0.72), step(0.85, r.y)), step(0.62, r.y));
			vec3 plant = mix(vec3(0.055, 0.17, 0.030), vec3(0.23, 0.43, 0.070), smoothstep(0.35, 0.72, lf.a * 0.5 + lf.b * 0.5) * smoothstep(-0.2, 0.15, k.y));
			plant = mix(plant, petal, bloom * mix(0.55, 1.0, fine));
			float on = max(crate, green);
			c = mix(c, green > 0.5 ? plant : OAK * 2.0 * (0.8 + 0.4 * br.r), on);
			emis *= 1.0 - on;
			refl *= 1.0 - on;
			v_sun = mix(v_sun, 1.0, on);
			occ = mix(occ, vec2(0.9, 1.0), on);
		}
	}
	if (beam > 0.0) {
		float grain = texture(look_noise, beam_q * 0.11).b;
		vec3 oak = OAK * mix(0.72, 1.55, smoothstep(0.30, 0.75, grain)) * (0.85 + 0.30 * br.r);
		oak = mix(oak, vec3(0.20, 0.155, 0.125), 0.40 * smoothstep(0.5, 0.75, br.g));       // weathered silver
		c = mix(c, oak, beam);
	}
	// ---- a climbing plant from the street up, round the windows
	ivec4 iv = face < 4 ? ivec4(texelFetch(plan, ivec2(52 + face, house), 0) * 255.0 + 0.5) : ivec4(0);
	if (iv.r > 0) {
		vec4 nz = texture(look_noise, q / 6.1 + 0.17), n2 = texture(look_noise, q / 2.3 + 0.61);
		float high = float(iv.b) * 0.1, dx = abs(p.x - v_dim.x * float(iv.g) / 255.0), t = above / high;
		float m = 1.0 - dx / mix(1.1 + 1.9 * float(iv.r) / 255.0, 2.6 + 2.4 * float(iv.r) / 255.0, smoothstep(0.0, 0.7, t)) - 1.05 * t * t;
		m += 1.15 * (nz.g - 0.5) + 0.75 * (nz.b - 0.5) + 0.35 * (n2.b - 0.5);
		m -= 1.3 * (1.0 - smoothstep(0.04, 0.46, open_d));
		if (m > -0.12) {
			vec4 lf = leaves(q, m, iv.a, px, vec4(nz.r, nz.b, n2.g, n2.a));
			float near_shade = smoothstep(-0.12, 0.10, m + 0.25 * dot(cast, vec2(0.0, 0.2))) * (1.0 - lf.a);
			c = mix(c * (1.0 - 0.30 * near_shade), lf.rgb, lf.a);
			emis *= 1.0 - lf.a;
			refl *= 1.0 - lf.a;
			v_sun = mix(v_sun * (1.0 - 0.45 * near_shade), 1.0, lf.a);
			occ = mix(occ, max(occ, vec2(0.62 + 0.38 * smoothstep(0.0, 0.7, m))), lf.a);
		}
	}
	v_amb = occ.x;
	v_sun *= occ.y;
	ALBEDO = c;
	EMISSION = emis + refl;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	AO_LIGHT_AFFECT = mv_ao_affect(ALBEDO, length(VERTEX));
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = smoothstep(-0.03, 0.09, ndl) * ATTENUATION * mv_cloud_shadow(look_noise, v_wp) * v_sun;
		float inc = clamp(ndl, 0.0, 1.0);
		float planes = 0.27 + 0.32 * smoothstep(0.16, 0.35, inc) + 0.41 * smoothstep(0.57, 0.79, inc);
		DIFFUSE_LIGHT += LIGHT_COLOR * lit * mix(0.17 + 0.83 * inc, planes, 0.35) / PI;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		DIFFUSE_LIGHT += mv_ambient_at(nw, lit, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * v_amb / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
