// fx rune circles (systems/fx/circles.gd; web src/fx/circles.js CIRCLE): one MultiMesh of quads, each a layered magic
// circle facing its instance's Y axis (flat on the ground, or across the line of a cast). Four layers turn on their
// own, alternating directions (outer rune band, star polygon {8/3}, inner glyph ring + hexagram, star-sparkle core), draw
// themselves on round the ring like a pen (outer first; by age, or by a held circle's charge), and the circle blooms in
// with a little overshoot and leaves with a flare (a bright spike as it widens), a collapse or a fade. The web paints
// the layers into a 512 px canvas texture (white strokes + a 5 px blur at half alpha); here the same strokes are
// distance fields in that canvas's pixel units, so the lines stay sharp at any size and need no texture.
// Per slot, 4 RGBA32F texels of `data` (row = INSTANCE_ID): (birth, spin, draw s, seed) (colour linear, intensity)
// (release time | -1e6 held, out s, out style 0 flare 1 collapse 2 fade, -) (layer mask, fill, alive, tag 1 sigil);
// a held circle's charge (0..1, -1 timed) is the instance custom data's x.
// The instance basis: X and Z = the circle's plane axes x radius, Y = its normal.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, skip_vertex_transform;

uniform float now = 0.0;
uniform sampler2D data : filter_nearest, repeat_disable;
uniform vec4 glyph_o[20];   // outer band glyphs: kind, hook side, tick height, dot x (> 8: no dot)   (web glyph() hash)
uniform vec4 glyph_i[12];   // inner ring glyphs

varying flat vec4 v_col;    // rgb, intensity x envelope
varying flat vec4 v_core;   // rgb, flare spike
varying flat vec4 v_ang;    // layer angles
varying flat vec4 v_rev;    // layer reveal 0..1 (0 = off)
varying flat vec4 v_par;    // seed, age, fill
varying vec2 v_uv;

const float TAU_ = 6.2831853;
const float RR = 248.0;     // the web canvas's circle radius (N / 2 - 8 px of 512)

float back_out(float x) {
	float c = 1.70158;
	x -= 1.0;
	return 1.0 + (c + 1.0) * x * x * x + c * x * x;
}

void vertex() {
	int id = INSTANCE_ID;
	vec4 d0 = texelFetch(data, ivec2(0, id), 0);
	vec4 d1 = texelFetch(data, ivec2(1, id), 0);
	vec4 d2 = texelFetch(data, ivec2(2, id), 0);
	vec4 d3 = texelFetch(data, ivec2(3, id), 0);
	float age = now - d0.x;
	float rel = d2.x, out_dur = max(d2.y, 1e-3);
	float o = rel < -1e5 ? 0.0 : clamp((now - rel) / out_dur, 0.0, 1.0);
	float k = 0.0;
	float bright = 1.0, spike = 0.0;
	if (age >= 0.0 && o < 1.0 && d3.z > 0.5) {
		float draw_t = max(d0.z, 0.02);
		// bloom in: from 45 % with a small overshoot
		k = mix(0.45, 1.0, back_out(min(age / clamp(draw_t * 0.7, 0.08, 0.3), 1.0)));
		if (d2.z < 0.5) {            // flare: a bright spike, the circle widens and thins away
			spike = exp(-o * 9.0) * step(1e-4, o);
			k *= 1.0 + 0.45 * (1.0 - (1.0 - o) * (1.0 - o));
			bright = pow(1.0 - o, 1.4) * (1.0 + 1.2 * spike);
		} else if (d2.z < 1.5) {     // collapse into the centre
			k *= 1.0 - 0.8 * o * o;
			bright = 1.0 - o;
		} else {
			bright = pow(1.0 - o, 1.5);
		}
		// layer reveal (a pen drawing the circle): by charge when held, else by age; outer band first
		vec4 th = vec4(0.0, 0.22, 0.45, 0.72);
		float chg = INSTANCE_CUSTOM.x;   // a held circle's charge (per instance: no texture upload per frame), -1 timed
		vec4 rev = chg >= 0.0 ? clamp((vec4(chg) - th) / 0.26, 0.0, 1.0) : clamp((vec4(age) - th * draw_t * 0.9) / draw_t, 0.0, 1.0);
		float m = d3.x;
		vec4 bits = vec4(mod(m, 2.0), mod(floor(m / 2.0), 2.0), mod(floor(m / 4.0), 2.0), mod(floor(m / 8.0), 2.0));
		v_rev = rev * bits;
		float sp = d0.y, sd = d0.w * TAU_;
		v_ang = vec4(sp * 0.42 * age + sd, -sp * 0.7 * age - sd * 0.5, sp * 1.05 * age + sd * 1.7, -sp * 0.3 * age);
	} else {
		v_rev = vec4(0.0);
		v_ang = vec4(0.0);
	}
	v_col = vec4(d1.rgb, d1.a * bright);
	v_core = vec4(mix(d1.rgb, vec3(1.0), 0.6), spike);   // web coreOf: the colour lifted 60 % toward white
	v_par = vec4(d0.w, age, d3.y, 0.0);
	v_uv = VERTEX.xz;
	// a hair toward the eye (web: x .994): no z-fighting on the ground
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX.x * k, 0.0, VERTEX.z * k, 1.0)).xyz * 0.994;
}

// ---- strokes: crisp line + the canvas's blurred copy (5 px, half alpha), in canvas px; acc = (crisp, glow) maxima ----
void st(float dc, float lw, float aa, inout vec2 acc) {
	float w = max(lw, aa);
	acc.x = max(acc.x, clamp((w * 0.5 - dc) / aa + 0.5, 0.0, 1.0) * (lw / w));
	acc.y = max(acc.y, min(0.5, lw * 0.05) * exp(-dc * dc / 50.0));
}

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a, ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0));
}

// quadratic curve a -> b with control c, as 4 straight pieces
float quad(vec2 p, vec2 a, vec2 c, vec2 b) {
	vec2 q1 = mix(mix(a, c, 0.25), mix(c, b, 0.25), 0.25);
	vec2 q2 = mix(mix(a, c, 0.5), mix(c, b, 0.5), 0.5);
	vec2 q3 = mix(mix(a, c, 0.75), mix(c, b, 0.75), 0.75);
	return min(min(seg(p, a, q1), seg(p, q1, q2)), min(seg(p, q2, q3), seg(p, q3, b)));
}

vec2 rot(vec2 p, float a) {
	float c = cos(a), s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// an invented glyph (web circles.js glyph(): no real script) in a w x h cell centred at 0, canvas y down
void glyph(vec2 l, float w, float h, vec4 g, float lw, float aa, inout vec2 acc) {
	float d;
	if (g.x < 0.25) {          // stem with a hook and a cross tick
		d = min(seg(l, vec2(0.0, -h * 0.5), vec2(0.0, h * 0.3)), quad(l, vec2(0.0, h * 0.3), vec2(0.0, h * 0.5), vec2(w * 0.4 * g.y, h * 0.45)));
		float ty = -h * (0.1 + 0.2 * g.z);
		d = min(d, seg(l, vec2(-w * 0.35, ty), vec2(w * 0.35, ty + h * 0.12)));
	} else if (g.x < 0.5) {    // zig with a tail
		d = min(min(seg(l, vec2(-w * 0.4, -h * 0.45), vec2(w * 0.35, -h * 0.15)), seg(l, vec2(w * 0.35, -h * 0.15), vec2(-w * 0.3, h * 0.15))),
			seg(l, vec2(-w * 0.3, h * 0.15), vec2(w * 0.4, h * 0.45)));
	} else if (g.x < 0.75) {   // open bowl over a bar
		d = min(quad(l, vec2(-w * 0.4, -h * 0.4), vec2(0.0, h * 0.35), vec2(w * 0.4, -h * 0.4)), seg(l, vec2(-w * 0.3, h * 0.42), vec2(w * 0.3, h * 0.42)));
	} else {                   // two leaning strokes
		d = min(seg(l, vec2(-w * 0.3, h * 0.45), vec2(-w * 0.05, -h * 0.45)), seg(l, vec2(w * 0.05, h * 0.45), vec2(w * 0.32, -h * 0.2)));
	}
	st(d, lw, aa, acc);
	if (g.w < 8.0) {           // and a dot over it
		float dr = max(1.2, w * 0.08);
		st(length(l - vec2(w * (g.w - 0.5) * 0.6, -h * 0.62)), dr * 2.0, aa, acc);
	}
}

// R: outer rune band (rings, 96 ticks, 20 glyphs with dots between)
vec2 layer_outer(vec2 p, float rp, float ang, float aa) {
	vec2 acc = vec2(0.0);
	if (rp < RR * 0.74 - 16.0 || rp > RR + 16.0) return acc;
	st(abs(rp - RR * 0.985), 5.0, aa, acc);
	st(abs(rp - RR * 0.94), 2.0, aa, acc);
	st(abs(rp - RR * 0.8), 2.6, aa, acc);
	st(abs(rp - RR * 0.765), 1.4, aa, acc);
	float ti = floor(ang / (TAU_ / 96.0) + 0.5);
	vec2 q = rot(p, -ti * TAU_ / 96.0);
	float r0 = RR * (mod(ti, 4.0) < 0.5 ? 0.985 : 0.965);
	st(length(vec2(max(0.0, max(RR * 0.94 - q.x, q.x - r0)), q.y)), 1.6, aa, acc);
	float gi = mod(floor((ang + PI * 0.5) / (TAU_ / 20.0) + 0.5), 20.0);
	vec2 l = rot(p, -gi * TAU_ / 20.0) + vec2(0.0, RR * 0.87);
	glyph(l, RR * 0.075, RR * 0.095, glyph_o[int(gi)], 2.6, aa, acc);
	float di = floor(ang / (TAU_ / 20.0) - 0.5 + 0.5) + 0.5;
	st(length(p - vec2(cos(di * TAU_ / 20.0), sin(di * TAU_ / 20.0)) * RR * 0.87), 4.4, aa, acc);
	return acc;
}

// G: star polygon {8/3} with knots at its points and short arcs between them
vec2 layer_star(vec2 p, float rp, float ang, float aa) {
	vec2 acc = vec2(0.0);
	if (rp > RR * 0.75 + 16.0 || rp < RR * 0.24) return acc;
	float rs = RR * 0.7;
	st(abs(rp - rs), 2.4, aa, acc);
	// the chord from point k to point k + 3; near p only the chords of its own sector and the next matter
	float d = 1e9;
	float ks = floor((ang + PI * 0.5) / (TAU_ / 8.0));
	for (int n = -2; n <= 2; n++) {
		float a0 = (ks + float(n)) * TAU_ / 8.0 - PI * 0.5;
		d = min(d, seg(p, vec2(cos(a0), sin(a0)) * rs, vec2(cos(a0 + 3.0 * TAU_ / 8.0), sin(a0 + 3.0 * TAU_ / 8.0)) * rs));
		d = min(d, seg(p, vec2(cos(a0), sin(a0)) * rs, vec2(cos(a0 - 3.0 * TAU_ / 8.0), sin(a0 - 3.0 * TAU_ / 8.0)) * rs));
	}
	st(d, 2.6, aa, acc);
	float kn = floor((ang + PI * 0.5) / (TAU_ / 8.0) + 0.5);
	float ak = kn * TAU_ / 8.0 - PI * 0.5;
	float dk = length(p - vec2(cos(ak), sin(ak)) * rs);
	st(abs(dk - RR * 0.04), 2.0, aa, acc);
	st(dk, RR * 0.028, aa, acc);
	float kb = floor((ang + PI * 0.5 - TAU_ / 16.0) / (TAU_ / 8.0) + 0.5);
	float b = kb * TAU_ / 8.0 - PI * 0.5 + TAU_ / 16.0;
	float da = atan(sin(ang - b), cos(ang - b));
	if (abs(da) <= 0.16)
		st(abs(rp - RR * 0.6), 1.8, aa, acc);
	else {
		float e = b + sign(da) * 0.16;
		st(length(p - vec2(cos(e), sin(e)) * RR * 0.6), 1.8, aa, acc);
	}
	return acc;
}

// B: inner glyph ring and hexagram
vec2 layer_inner(vec2 p, float rp, float ang, float aa) {
	vec2 acc = vec2(0.0);
	if (rp > RR * 0.46 + 16.0) return acc;
	st(abs(rp - RR * 0.46), 3.0, aa, acc);
	st(abs(rp - RR * 0.43), 1.3, aa, acc);
	st(abs(rp - RR * 0.31), 2.2, aa, acc);
	float gi = mod(floor((ang + PI * 0.5) / (TAU_ / 12.0) + 0.5), 12.0);
	vec2 l = rot(p, -gi * TAU_ / 12.0) + vec2(0.0, RR * 0.372);
	glyph(l, RR * 0.05, RR * 0.06, glyph_i[int(gi)], 2.0, aa, acc);
	float d = 1e9;
	for (int t = 0; t < 2; t++) {
		for (int i = 0; i < 3; i++) {
			float a0 = float(i) / 3.0 * TAU_ + float(t) * PI - PI * 0.5;
			d = min(d, seg(p, vec2(cos(a0), sin(a0)) * RR * 0.31, vec2(cos(a0 + TAU_ / 3.0), sin(a0 + TAU_ / 3.0)) * RR * 0.31));
		}
	}
	st(d, 2.2, aa, acc);
	return acc;
}

// A: the core — a filled four-point star sparkle in a ring, fine spokes, two arcs
vec2 layer_core(vec2 p, float rp, float ang, float aa) {
	vec2 acc = vec2(0.0);
	if (rp > RR * 0.25 + 16.0) return acc;
	st(abs(rp - RR * 0.165), 4.0, aa, acc);
	// the star: points at R .15 (every quarter turn from straight up), notches at R .045 between them
	float sec = floor((ang + PI * 0.5) / (TAU_ / 8.0));
	float d = 1e9;
	bool inside = false;
	for (int n = -1; n <= 1; n++) {
		float i = sec + float(n);
		float a0 = i * TAU_ / 8.0 - PI * 0.5, a1 = a0 + TAU_ / 8.0;
		bool even = mod(i, 2.0) < 0.5;
		vec2 v0 = vec2(cos(a0), sin(a0)) * RR * (even ? 0.15 : 0.045);
		vec2 v1 = vec2(cos(a1), sin(a1)) * RR * (even ? 0.045 : 0.15);
		d = min(d, seg(p, v0, v1));
		if (n == 0) {
			vec2 e = v1 - v0;
			inside = (e.x * (p.y - v0.y) - e.y * (p.x - v0.x)) * (e.x * (-v0.y) - e.y * (-v0.x)) >= 0.0;
		}
	}
	acc.x = max(acc.x, inside ? 1.0 : clamp(0.5 - d / aa, 0.0, 1.0));
	acc.y = max(acc.y, 0.5 * exp(-(inside ? 0.0 : d * d) / 50.0));
	float si = floor(ang / (TAU_ / 24.0) + 0.5);
	vec2 q = rot(p, -si * TAU_ / 24.0);
	float r1 = RR * (mod(si, 2.0) > 0.5 ? 0.2 : 0.225);
	st(length(vec2(max(0.0, max(RR * 0.18 - q.x, q.x - r1)), q.y)), 1.8, aa, acc);
	for (int h = 0; h < 2; h++) {
		float a0 = float(h) * PI + 0.3, a1 = float(h) * PI + TAU_ * 0.42;
		float da = mod(ang - a0, TAU_);
		if (da <= a1 - a0)
			st(abs(rp - RR * 0.25), 2.4, aa, acc);
		else
			st(min(length(p - vec2(cos(a0), sin(a0)) * RR * 0.25), length(p - vec2(cos(a1), sin(a1)) * RR * 0.25)), 2.4, aa, acc);
	}
	return acc;
}

// one layer: rotated, drawn on round the ring with a hot pen tip at the drawing front (ang0: the angle of uv)
vec2 layer(vec2 uv, float ang0, float a, float rev, int ch, float aa) {
	if (rev <= 0.0) return vec2(0.0);
	vec2 p = rot(uv, a) * 256.0;
	float rp = length(p);
	float pa = atan(p.y, p.x);
	vec2 acc = ch == 0 ? layer_outer(p, rp, pa, aa) : ch == 1 ? layer_star(p, rp, pa, aa) : ch == 2 ? layer_inner(p, rp, pa, aa) : layer_core(p, rp, pa, aa);
	float v = acc.x + (1.0 - acc.x) * acc.y;
	float f = fract((ang0 + a) / TAU_ + 0.25);
	float r2 = rev * 1.06;
	float vis = smoothstep(f, f + 0.06, r2);
	float tip = rev < 1.0 ? exp(-pow((f - r2 + 0.03) / 0.025, 2.0)) : 0.0;
	return vec2(v * vis, v * tip);
}

void fragment() {
	float r = length(v_uv);
	if (r > 1.0 || v_col.a <= 0.0) discard;
	// canvas px per screen pixel
	float aa = max(max(fwidth(v_uv.x), fwidth(v_uv.y)) * 256.0, 0.35);
	float ang0 = atan(v_uv.y, v_uv.x);
	vec2 l0 = layer(v_uv, ang0, v_ang.x, v_rev.x, 0, aa);
	vec2 l1 = layer(v_uv, ang0, v_ang.y, v_rev.y, 1, aa);
	vec2 l2 = layer(v_uv, ang0, v_ang.z, v_rev.z, 2, aa);
	vec2 l3 = layer(v_uv, ang0, v_ang.w, v_rev.w, 3, aa);
	float v = l0.x + l1.x * 0.9 + l2.x * 0.95 + l3.x * 1.05;
	float tip = l0.y + l1.y + l2.y + l3.y;
	float crisp = smoothstep(0.62, 0.95, v);
	// shimmer running round the ring
	float sweep = 0.85 + 0.25 * sin(ang0 * 3.0 - now * 3.1 + v_par.x * 20.0);
	vec3 tone = v_col.rgb * v * sweep * 1.1 + v_core.rgb * (crisp * 0.42 + tip * 0.9);
	tone += v_col.rgb * exp(-r * r * 2.6) * 0.07 * v_par.z;                  // light pooled inside the circle
	tone += v_core.rgb * v_core.a * (v * 0.9 + exp(-r * r * 5.0) * 0.35);    // the flare's white spike
	ALBEDO = tone * v_col.a;
}
