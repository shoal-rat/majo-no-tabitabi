// The water: the open sea, its shores, the rivers, the lakes and the pools (docs/systems/water.md).
//
// Order of a pixel: how deep it is here and what lies behind it -> the waves' slope -> the body (bed seen through the
// water, the water's own colour by depth) -> foam -> reflection by angle (sky, mirror, rider) -> sun and Moon.
// The waves come from one baked sea (systems/water/sea_tiles.png, tools/water/sea_tiles.py) laid at crossing angles and
// sizes that never line up, so no tile shows from the air. Depth is the ground's own height under the pixel (data_tex),
// not the length of the eye's ray, so a shallow is turquoise from every angle; things standing in the water count through
// the depth buffer. All units are metres and seconds.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_lambert, specular_disabled;
#include "res://render/depth.gdshaderinc"

// Leave GL's reserved depth/screen units free. Water uses the sky fill, never
// the ground, roof, street lamp or cloud-shadow maps.
#define MV_NO_CLOUD_SUN
#define MV_NO_LAND_MAPS
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/wake.gdshaderinc"
#include "res://render/shore.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;   // no mip filter: no blurred mip chain to build
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
// layer 0: rg slopes, b height, a caustics; layer 1: r foam lace, g froth, b patches, a threads
uniform sampler2DArray wave_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool refraction = true;
uniform int contact_taps = 8;       // depth taps of the foam rings round what stands in the water (0 = none)
uniform int walk = 15;              // steps of the reflected ray through the screen's picture (w_walk; 0 = none)
uniform float scene_gain = 1.0;
uniform float calm = 0.0;           // 1 = sheltered pool
// the flooded trial basin, sheltered as the calm rounds are (x, z, rx or 0 when dry, rz)
uniform vec4 calm_trial = vec4(0.0);
// a sheltered clear bay (the Pillar Bay, systems/world/landforms.gd): x, z, rx, rz (rz 0 = none)
uniform vec4 clear_bay = vec4(0.0);
// systems/water flow_image: rg the rivers' velocity 0.5 + v / 6 (m/s), b river weight, a sqrt(metres off the coast / 250);
// over the world square flow_rect (x0, z0, 1 / size)
uniform sampler2D flow_tex : filter_linear, repeat_disable;
uniform vec3 flow_rect = vec3(0.0);
// planar mirror (systems/water/mirror.gd): the world above the plane drawn from the reflected camera, linear HDR; alpha
// = where something stands (no sky in it)
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
uniform sampler2D mirror_tex : filter_linear, repeat_disable;
#endif
uniform mat4 mirror_vp;             // world -> the mirror camera's clip space, as last drawn
uniform float mirror_y = 0.0;       // the plane it was drawn across
uniform float mirror_k = 0.0;       // scenery
uniform sampler2D rider_tex : filter_linear, repeat_disable;
uniform mat4 rider_ray;             // reflected direction -> tight portrait of the live rig
uniform float rider_k = 0.0;
// the sky along the reflected rays (systems/water/sky_probe.gd): the sky alone, looking along the camera's heading
uniform sampler2D sky_tex : filter_linear, repeat_disable;
uniform mat4 sky_vp;                // world direction -> the probe's clip space
uniform float sky_k = 0.0;          // 0 = no probe yet
// the broom's pressure waves (systems/water/pressure.gd): R height (m), B breaking froth, over the world square
// press_rect (x0, z0, 1 / (n * cell), half a texel; z = 0 off)
uniform sampler2D press_tex : filter_linear, repeat_disable;
uniform vec4 press_rect = vec4(0.0);
uniform float press_cell = 0.64;
uniform float w_time = 0.0;         // the surface's clock (systems/water _wtime)
// the sea's lift: the swell (masked by the bed's depth) and the pressure waves' height; 0 = flat (pools, dug ponds).
// data_tex: r = the ground's height (m), b = metres to the nearest river, over [-data_half, data_half]²
uniform float lift = 0.0;
uniform sampler2D data_tex : filter_linear, repeat_disable;
uniform float data_half = 0.0;
// expanding rings (systems/water ripple / wake): x, z, birth on the rings' clock, strength
uniform vec4 ripples[12];
uniform vec4 wake_rings[24];
uniform float ring_time = -99.0;    // the rings' clock (systems/water _rclock); -99 = none alive (the loops skip)
uniform bool ring_wakes = true;     // the wake rings on med and up
uniform int debug_view = 0;         // 1 reflection, 2 foam cover, 3 (fresnel, open, clearness), 4 normal, 5 body, 6 pressure, 7 depth

varying vec3 v_wp;
varying float v_foam;               // foam cover of the pixel, for light()
varying float v_leak;       // sun that reaches the water's body in shadow: much from the open sea around, little between banks
const float MIRROR_MARK = 8.0;      // the mirror's clip fog colour: magenta x 8 (systems/water/mirror.gd MARK)

// the water's own colour by its depth (linear): aqua over sand, turquoise, teal, blue, the deep
const vec3 C_AQUA = vec3(0.2300, 0.7900, 0.6700);
const vec3 C_TURQ = vec3(0.0220, 0.5600, 0.5500);
const vec3 C_TEAL = vec3(0.0060, 0.3200, 0.5400);
const vec3 C_BLUE = vec3(0.0035, 0.1650, 0.4900);
const vec3 C_DEEP = vec3(0.0024, 0.0860, 0.3500);
// fresh water: greener, darker with depth
const vec3 C_POOL = vec3(0.0600, 0.4300, 0.3300);
const vec3 C_LAKE = vec3(0.0080, 0.1500, 0.2000);
// what a metre of water leaves of the light: red goes first
const vec3 SOAK = vec3(0.400, 0.085, 0.070);

// Reflections and the refracted bed come from views with the same
// exposure as the main camera. Recover their light before shading again.
vec3 w_view_light(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return mv_linear_input(c) * scene_gain;
#else
	return c;
#endif
}

float w_basin(vec2 p) {
	if (calm_trial.z < 1.0) return 0.0;
	return 1.0 - smoothstep(1.12, 1.38, length((p - calm_trial.xy) / calm_trial.zw));
}

float w_calm_at(vec2 p) { return max(w_basin(p), mv_calm(p)); }

// ---- the swell: five trains, the same on the mesh, in the shading and on the CPU (systems/water swell_at)
const vec2 SW_K1 = vec2(0.1320, 0.0990), SW_K2 = vec2(-0.0786, 0.24995), SW_K3 = vec2(0.39973, -0.1257);
const vec2 SW_K4 = vec2(0.512, 0.137), SW_K5 = vec2(0.297, -0.589);

float w_swell_h(vec2 p, float t) {
	float h = 0.18 * sin(dot(SW_K1, p) - 1.27 * t) + 0.10 * sin(dot(SW_K2, p) - 1.60 * t) + 0.05 * sin(dot(SW_K3, p) - 2.03 * t);
	vec2 s = sin(vec2(dot(SW_K4, p), dot(SW_K5, p)) - t * vec2(2.28, 2.544));
	return h + dot(vec2(0.056, 0.029) * (0.72 + 0.32 * mv_wind.z), s + 0.32 * (s * s - 0.5));
}

// its slope, each train fading where a pixel can no longer hold it; k = how strongly each stretch of sea runs
vec2 w_swell_g(vec2 p, float t, float px) {
	vec3 c = cos(vec3(dot(SW_K1, p), dot(SW_K2, p), dot(SW_K3, p)) - t * vec3(1.27, 1.60, 2.03)) * vec3(0.18, 0.10, 0.05);
	c *= 1.0 - smoothstep(vec3(5.0, 3.2, 2.0), vec3(16.0, 10.0, 6.0), vec3(px));
	vec2 ph = vec2(dot(SW_K4, p), dot(SW_K5, p)) - t * vec2(2.28, 2.544);
	vec2 b = vec2(0.056, 0.029) * (0.72 + 0.32 * mv_wind.z) * cos(ph) * (1.0 + 0.64 * sin(ph)) * (1.0 - smoothstep(1.6, 5.0, px));
	return SW_K1 * c.x + SW_K2 * c.y + SW_K3 * c.z + SW_K4 * b.x + SW_K5 * b.y;
}

// ---- the wind sea: one copy of the baked waves, `m` metres a tile, turned by dir, travelling at v m/s.
// xy its slope (standard deviations), z its height (-0.5..0.5)
vec3 w_wave(vec2 p, vec2 dir, float m, float v, vec2 seed) {
	vec2 side = vec2(-dir.y, dir.x);
	vec4 s = texture(wave_tex, vec3(vec2(dot(p, dir) - v * w_time, dot(p, side)) / m + seed, 0.0));
	vec2 k = (s.rg - 0.5) * 6.0;
	return vec3(dir * k.x + side * k.y, s.b - 0.5);
}

float w_hash(vec2 c) {
	vec3 q = fract(vec3(c.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec2 w_hash2(vec2 c) {
	vec3 q = fract(vec3(c.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// The sun on the facets too small to draw: soft dashes that flare and go, gathered where the waves stand up (heap), and
// now and then a star. k = the share of facets that mirror the light into this pixel, x their dashes, y the stars.
vec2 w_glints(vec2 fc, float k, float heap, float t) {
	fc *= 1080.0 / max(mv_look.z, 400.0);
	float y = fc.y / 2.6, row = floor(y);
	float x = fc.x / 7.0 + w_hash(vec2(row, 3.0)) * 9.0, col = floor(x);
	vec2 h = w_hash2(vec2(col, row));
	float beat = t * (1.6 + 2.2 * h.x) + h.y * 19.0, b = floor(beat);
	float r = w_hash(vec2(col, row) + b * 7.7);
	vec2 d = vec2(x - col - 0.5, y - row - 0.5) * vec2(2.0 + 5.0 * h.y, 2.2);
	float dash = step(1.0 - 0.9 * pow(k, 2.2) * heap, r) * sin(3.14159 * (beat - b)) * smoothstep(1.0, 0.1, dot(d, d)) * (0.15 + 3.0 * pow(h.x, 4.0));
	float star = 0.0;
	vec2 q = fc / 46.0, c = floor(q);
	h = w_hash2(c + 51.0);
	beat = t * (0.9 + 0.8 * h.x) + h.y * 23.0;
	b = floor(beat);
	if (w_hash(c + b * 3.31) > 1.0 - 0.50 * k * k * heap) {
		d = abs(q - c - 0.3 - 0.4 * w_hash2(c + b * 5.17)) * 46.0 / (0.7 + 0.9 * h.x);
		star = (exp(-dot(d, d) * 0.22) * 1.6 + exp(-d.x * 0.30 - d.y * 1.7) + 0.7 * exp(-d.y * 0.42 - d.x * 1.7)) * pow(sin(3.14159 * (beat - b)), 2.0);
	}
	return vec2(dash, star);
}

// an expanding ring: returns the crest's strength, adds its radial slope to g
float w_ring(vec2 p, vec4 r, float speed, float life, float w0, inout vec2 g) {
	float age = ring_time - r.z;
	if (r.w <= 0.0 || age < 0.0 || age > life) return 0.0;
	float rad = 0.2 + age * speed;
	vec2 dv = p - r.xy;
	float d = length(dv);
	float x = (d - rad) / (w0 + age * 0.09);
	if (abs(x) > 3.5) return 0.0;
	float k = r.w * pow(max(1.0 - age / life, 0.0), 1.4);
	float e = exp(-x * x);
	g += (dv / max(d, 1e-3)) * (-2.0 * x * e) * k * 0.22;
	return e * k;
}

// rain: three staggered fields of drops; each falls at a new place every time, throws a ring or two and is gone, large
// and small, and the squall comes in patches. Farther off the fields are drawn wider, so rings stay to be seen until the
// sea is only dull. px = metres a pixel covers, eye = the level way the eye looks: a ring shines on its far side
float w_rain(vec2 p, float t, float px, vec2 eye, inout vec2 g) {
	float k = exp2(clamp(floor(log2(max(px / 0.010, 1.0))), 0.0, 3.0)), s = 0.0;
	float squall = 0.35 + 1.3 * textureLod(look_noise, p / 23.0 - mv_wind.xy * t * 0.16, 1.0).r;
	for (int l = 0; l < 3; l++) {
		vec2 q = p / (0.64 * k) + float(l) * vec2(0.37, 0.71), c = floor(q) + float(l) * 17.0 + k * 5.0;
		vec2 h = w_hash2(c);
		float beat = t * (1.35 - 0.12 * k) + (h.x + h.y) * 7.0, ph = fract(beat);
		vec2 o = w_hash2(c + vec2(3.0, 5.0) * mod(floor(beat), 97.0)), dv = fract(q) - 0.34 - 0.32 * o;
		float d = length(dv), hard = fract((o.x + o.y) * 5.3), wide = 0.10 + 0.21 * hard * hard, w = max(0.016, px * 1.1 / (0.64 * k));
		float x = (d - ph * wide) / w, x2 = (d - ph * wide * 0.55) / w;
		float e = (exp(-x * x) + 0.5 * exp(-x2 * x2)) * (1.0 - ph) * (0.35 + 0.65 * hard), lit = dot(dv, eye) / max(d, 1e-3);
		g += (dv / max(d, 1e-3)) * (-x * exp(-x * x)) * (1.0 - ph) * 0.09;
		s += e * (0.45 + 0.75 * lit) + exp(-d * d * 1400.0) * smoothstep(0.10, 0.0, ph) * 1.4 * hard;      // and the drop's own stroke
	}
	return s * squall;
}

// The clear dome's colour at a height (sine).
vec3 w_dome(float y) { return mix(mv_hor, mv_zen, pow(clamp(y, 0.0, 1.0), 0.6)); }

// The sky's light along a direction: the probe (clouds, the sun's glow), the dome's gradient at its edges.
vec3 w_sky(vec3 r) {
	vec3 c = w_dome(r.y);
	if (sky_k > 0.0) {
		vec4 pc = sky_vp * vec4(r, 0.0);
		if (pc.w > 1e-4) {
			vec2 pu = pc.xy / pc.w * vec2(0.5, -0.5) + 0.5;
			vec2 pe = min(pu, 1.0 - pu);
			c = mix(c, w_view_light(textureLod(sky_tex, clamp(pu, 0.002, 0.998), 0.0).rgb), sky_k * smoothstep(0.0, 0.05, min(pe.x, pe.y)));
		}
	}
	return c;
}

vec3 w_body(float d) {
	vec3 c = mix(C_AQUA, C_TURQ, smoothstep(0.1, 2.6, d));
	c = mix(c, C_TEAL, smoothstep(2.4, 9.0, d));
	c = mix(c, C_BLUE, smoothstep(7.0, 21.0, d));
	return mix(c, C_DEEP, smoothstep(18.0, 44.0, d));
}

// ---- running water: ripples drawn out along the current and the threads of foam it carries. The river is laid in
// patches of 5 m that each keep one heading and slide with it, blended over their seams, so nothing shears or pulses.
// xy slope (standard deviations), z threads 0..1; dx, dy = the pixel's step on the surface
vec3 w_river(vec2 p, vec2 dx, vec2 dy, float t) {
	const vec2 A = vec2(8.4, 22.0), B = vec2(5.2, 6.4);
	vec2 q = p / 5.0 - 0.5, c = floor(q), f = q - c;
	vec2 wander = (textureLod(look_noise, p / 11.0, 0.0).rg - 0.5) * 1.5;      // the threads bend round what lies on the bed
	f = f * f * (3.0 - 2.0 * f);
	vec3 sum = vec3(0.0);
	float all = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 o = vec2(float(i & 1), float(i >> 1));
		vec2 m = mix(1.0 - f, f, o);
		float k = m.x * m.y - 0.05;
		if (k <= 0.0) continue;        // most points lie well inside one or two patches
		vec2 v = (textureLod(flow_tex, ((c + o + 0.5) * 5.0 - flow_rect.xy) * flow_rect.z, 0.0).rg - 0.50196) * 6.0;
		float sp = length(v);
		vec2 d = sp > 0.02 ? v / sp : vec2(0.8, 0.6), n = vec2(-d.y, d.x);
		vec2 seed = w_hash2(c + o + 7.0), r = vec2(dot(p, n), dot(p, d) - sp * t);
		vec2 gx = vec2(dot(dx, n), dot(dx, d)), gy = vec2(dot(dy, n), dot(dy, d));
		vec4 a = textureGrad(wave_tex, vec3(r / A + seed, 0.0), gx / A, gy / A);
		float b = textureGrad(wave_tex, vec3((r + wander) / B - seed, 1.0), gx / B, gy / B).a;
		sum += k * vec3(n * (a.r - 0.5) * 6.0 + d * (a.g - 0.5) * 2.4, b);
		all += k;
	}
	return sum / all;
}

// How far (m) the scene stands before the water plane at a clip point: > 0 where something covers the plane there.
// ip = the inverse projection's (z of w, w of z, w of w)
float w_before(vec4 c, vec3 ip) {
	vec2 u = c.xy / c.w * 0.5 + 0.5;
	if (any(notEqual(clamp(u, 0.0, 1.0), u))) return -1.0;      // off the screen: nothing known
	return c.w + ip.x / (ip.y * mv_clip_depth(textureLod(depth_tex, u, 0.0).r) + ip.z);
}

// How much of a small ring on the water round this point is taken by something that breaks the surface: rocks, piers,
// hulls, the foot of a cliff. A thing that flies over the water stands too far before the plane and does not count.
float w_contact(vec4 c0, vec4 cx, vec4 cz, vec3 ip, float r, float turn) {
	float n = 0.0;
	vec2 d = vec2(cos(turn), sin(turn)) * r;
	for (int i = 0; i < contact_taps; i++) {
		float out_k = 0.35 + 0.9 * (float(i) + 0.5) / float(contact_taps);     // near and far taps by turns: the ring fades outward
		float b = w_before(c0 + (cx * d.x + cz * d.y) * out_k, ip);
		n += smoothstep(0.0, 0.05 + r * 0.2, b) * (1.0 - smoothstep(0.4 + r, 0.7 + 1.5 * r, b));
		d = mat2(vec2(-0.737369, 0.675490), vec2(-0.675490, -0.737369)) * d;   // the golden angle: any count spreads evenly
	}
	return n / float(contact_taps);
}

// What stands round water the mirror does not serve (pools above the sea, the GL renderers): the reflected ray walked
// through what the screen already holds. rgb its light, a how surely it was met.
vec4 w_walk(vec3 o, vec3 d, mat4 pm, vec3 ip, float blur) {
	float s0 = 0.0, s = walk < 15 ? 0.7 : 0.3, wider = walk < 15 ? 1.75 : 1.5;       // few steps are wide ones: they too reach a bank 100 m off
	for (int i = 0; i < walk; i++) {
		vec4 c = pm * vec4(o + d * s, 1.0);
		if (c.w < 0.02) return vec4(0.0);
		float b = w_before(c, ip);
		if (b > 0.0 && b < (s - s0) * 1.6 + 0.4) {
			for (int k = 0; k < 4; k++) {
				float m = (s0 + s) * 0.5;
				vec4 h = pm * vec4(o + d * m, 1.0);
				if (w_before(h, ip) > 0.0) { s = m; c = h; }
				else s0 = m;
			}
			vec2 u = c.xy / c.w * 0.5 + 0.5, e = min(u, 1.0 - u);
			vec3 l = textureLod(screen_tex, u, 0.0).rgb * 0.5 + textureLod(screen_tex, u + vec2(0.0, blur), 0.0).rgb * 0.3
				+ textureLod(screen_tex, u + vec2(0.0, blur * 2.2), 0.0).rgb * 0.2;
			return vec4(w_view_light(l), smoothstep(0.0, 0.07, min(e.x, e.y)));
		}
		s0 = s;
		s *= wider;
	}
	return vec4(0.0);
}

// foam from its cover: closed at 1, thinning into lace and threads; far = the lace is too fine to draw, its share stays
float w_lace(float cover, float lace, float far) {
	float w = max(mix(0.16, 0.42, far), 0.8 * fwidth(lace + cover));       // an edge is never sharper than a pixel
	float f = smoothstep(1.0 - cover - w, 1.0 - cover + w, lace) * smoothstep(0.03, 0.22, cover);
	return f * mix(sqrt(f), 1.0, far);      // white over dark looks wider than it is: half a pixel of it counts for a third
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (lift > 0.0) {
		// the swell on deep open water near the camera, and the pressure waves' height
		float dep = data_half > 0.0 ? max(0.0, -textureLod(data_tex, (v_wp.xz + data_half) / (2.0 * data_half), 0.0).r) : 10.0;
		vec3 cpos = INV_VIEW_MATRIX[3].xyz;
		float wsea = smoothstep(4.0, 10.0, dep) * (1.0 - w_calm_at(v_wp.xz)) * (1.0 - smoothstep(140.0, 380.0, distance(v_wp.xz, cpos.xz)));
		float h = wsea > 0.0 ? w_swell_h(v_wp.xz, w_time) * wsea : 0.0;
		if (press_rect.z > 0.0) {
			vec2 uvP = (v_wp.xz - press_rect.xy) * press_rect.z + press_rect.w;
			if (all(greaterThanEqual(uvP, vec2(press_rect.w))) && all(lessThanEqual(uvP, vec2(1.0 - press_rect.w))))
				h += textureLod(press_tex, uvP, 0.0).r * smoothstep(0.04, 0.8, dep);   // the field's wet mask: the bed's depth
		}
		VERTEX.y += h;
		v_wp.y += h;
	}
}

void fragment() {
	float t = w_time;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 view = v_wp - cam;
	float dist = length(view);
	view /= dist;
	float down = clamp(-view.y, 0.0, 1.0);
	vec2 p = v_wp.xz;
	float px = dist * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);   // m a pixel covers across the view
	float pl = px / max(down, 0.03);                                           // ... and along it on the surface

	// ---- depth: the ground under this point, and what the eye meets behind it
	float zb = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 vb = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mv_clip_depth(zb), 1.0);
	vec3 hit = (INV_VIEW_MATRIX * vec4(vb.xyz / vb.w, 1.0)).xyz;
	float thick = max(distance(hit, cam) - dist, 0.0);
	float below = max(v_wp.y - hit.y, 0.0);
	float basin = w_basin(p);
	float cm = max(calm, w_calm_at(p));
	float depth = below;
	float bank = 200.0;       // m to the nearest river
	bool mapped = data_half > 0.0 && basin < 0.001;
	vec2 du = (p + data_half) / (2.0 * max(data_half, 1.0));
	if (mapped) {
		vec4 land = textureLod(data_tex, du, 0.0);
		bank = land.b;
		depth = max(v_wp.y - land.r, 0.0);
	}
	float path = min(depth / sqrt(1.0 - (1.0 - down * down) / 1.777), thick);   // through the water, along the bent ray
	vec4 fl = flow_rect.z > 0.0 ? texture(flow_tex, (p - flow_rect.xy) * flow_rect.z) : vec4(0.5, 0.5, 0.0, 0.0);
	float off = mapped ? fl.a * fl.a * 250.0 + length(max(abs(p) - data_half, 0.0)) : 0.0;   // m off the coast
	float river = fl.b * (1.0 - calm);
	float fresh = max(river, cm);                    // fresh water: greener, sheltered
	float open_sea = (1.0 - fresh) * smoothstep(3.0, 9.0, depth);
	float bay = clear_bay.w > 0.0 ? 1.0 - smoothstep(0.82, 1.12, length((p - clear_bay.xy) / clear_bay.zw)) : 0.0;
	float shoal = smoothstep(0.15, 3.0, depth);      // waves lie down over the shallows
	float night = mv_sky.x, grey = mv_sky.z, rain = mv_weather.x, low = mv_sky.y * (1.0 - grey);      // low: a low sun in a clear sky

	// ---- the waves' slope
	vec4 mac = textureLod(look_noise, p / 610.0 + vec2(t * 0.0011, t * 0.0007), 0.0);
	float gust = smoothstep(0.28, 0.72, mac.r * 0.62 + mac.g * 0.38);     // breezes crossing the water
	float run = mix(1.0, 0.07, cm) * mix(1.0, 0.22, river) * mix(0.4, 1.0, shoal) * mix(1.0, 0.62, bay)
		* (0.72 + 0.34 * mv_wind.z) * (mix(0.35, 0.12, cm) + gust);      // between two breezes a lake is a mirror
	float near_k = 1.0 - smoothstep(30.0, 110.0, dist), far_k = smoothstep(45.0, 220.0, dist);
	vec2 bent = p + (mac.rg - 0.5) * 46.0;      // no crest runs dead straight
	vec3 wa = vec3(0.0), wb = vec3(0.0);
	float held = 1.0 - smoothstep(3.0, 5.0, pl);        // farther out a pixel is longer than these waves: only the long ones are left
	if (held > 0.0) {
		wa = w_wave(bent, vec2(0.819, 0.574), 59.0, 2.1, vec2(0.0)) * held;
		wb = w_wave(bent, vec2(0.996, 0.087), 43.0, 1.7, vec2(0.37, 0.61)) * held;
	}
	vec2 g = wa.xy * 0.076 + wb.xy * 0.065;
	float crest = wa.z * 0.6 + wb.z * 0.5;
	if (near_k > 0.0) {
		vec3 wc = w_wave(p, vec2(0.500, 0.866), 14.3, 0.95, vec2(0.13, 0.71));
		g += wc.xy * 0.062 * near_k;
		crest += wc.z * 0.22 * near_k;
		float close = 1.0 - smoothstep(14.0, 55.0, dist);
		if (close > 0.0) g += w_wave(p, vec2(0.956, -0.292), 4.7, 0.50, vec2(0.53, 0.29)).xy * 0.040 * close;
	}
	if (far_k > 0.0) {
		vec3 we = w_wave(p, vec2(0.940, 0.342), 251.0, 4.4, vec2(0.21, 0.43));
		vec3 wf = w_wave(p, vec2(0.719, 0.695), 173.0, 3.7, vec2(0.83, 0.17));
		g += (we.xy * 0.040 + wf.xy * 0.032) * far_k;
		crest = mix(crest, we.z * 0.6 + wf.z * 0.5, far_k * 0.6);
	}
	g *= run;
	g += w_swell_g(p, t, pl) * open_sea * 1.15 * (0.55 + 0.75 * gust);
	float thread = 0.0;
	if (river > 0.02 && dist < 260.0) {
		vec3 rv = w_river(p, dFdx(p), dFdy(p), t);
		float rk = river * (1.0 - smoothstep(120.0, 260.0, dist));
		g += rv.xy * 0.034 * rk;
		thread = rv.z * rk * smoothstep(-1.1, 0.9, rv.x + 0.6 * rv.y);     // broken up by the ripples it rides on
	}
	// the slope a pixel can no longer hold: it widens the glitter and dulls the mirror
	float rough = mix(0.035, 0.17, smoothstep(12.0, 700.0, dist)) * mix(1.0, 0.30, fresh) * (0.7 + 0.5 * gust) + 0.05 * rain;

	// rain, ripples and wake rings, the broom's pressure waves
	float drops = 0.0;
	if (rain > 0.01 && dist < 85.0) drops = w_rain(p, t, px, view.xz / max(length(view.xz), 1e-3), g) * rain * (1.0 - smoothstep(38.0, 85.0, dist));
	float rings = 0.0;
	if (ring_time > -90.0 && dist < 160.0) {
		for (int i = 0; i < 12; i++) rings += w_ring(p, ripples[i], 2.4, 2.6, 0.12, g);
		if (ring_wakes) for (int i = 0; i < 24; i++) rings += 0.8 * w_ring(p, wake_rings[i], 1.5, 2.6, 0.09, g);
	}
	vec4 pr = vec4(0.0);   // height, dh/dx, dh/dz, froth
	if (press_rect.z > 0.0) {
		vec2 uvP = (p - press_rect.xy) * press_rect.z + press_rect.w;
		if (all(greaterThanEqual(uvP, vec2(press_rect.w))) && all(lessThanEqual(uvP, vec2(1.0 - press_rect.w)))) {
			vec2 tx = vec2(press_rect.w * 2.0, 0.0);
			vec4 c0 = textureLod(press_tex, uvP, 0.0);
			float sx = textureLod(press_tex, uvP + tx, 0.0).r - textureLod(press_tex, uvP - tx, 0.0).r;
			float sz = textureLod(press_tex, uvP + tx.yx, 0.0).r - textureLod(press_tex, uvP - tx.yx, 0.0).r;
			pr = vec4(c0.r, vec2(sx, sz) / (2.0 * press_cell), c0.b) * smoothstep(0.04, 0.8, depth);
		}
	}
	g += pr.yz * mix(2.6, 1.3, smoothstep(0.02, 0.20, abs(pr.x)));    // a light pass still shows its V in the mirror
	crest += clamp(pr.x * 3.2, -0.35, 0.60);       // light comes through the shoulders she raises
	// the air a low broom drags along: a soft print of fine ripples that breaks the mirror and is gone in seconds
	vec4 air = mv_wake_read(p, true);
	if (air.z > 0.004) {
		vec4 r1 = texture(wave_tex, vec3(p / 3.8 + vec2(t * 0.115, -t * 0.085), 0.0));
		vec4 r2 = texture(wave_tex, vec3(vec2(p.y, -p.x) / 2.6 + vec2(-t * 0.145, t * 0.105), 0.0));
		g += ((r1.rg - 0.5) + vec2(0.5 - r2.g, r2.r - 0.5)) * 0.42 * air.z * (1.0 - smoothstep(20.0, 90.0, dist)) + air.xy * 0.03;
		rough += 0.10 * air.z;
		crest += (0.10 + (r1.b + r2.b - 1.0) * 0.9) * air.z;
	}

	// ---- foam cover: the surf, rings round what stands in the water, the threads behind stones, the broom's wake
	float cover = 0.0, front = 1.0, edge_k = 0.0, shade = 0.0;       // shade: under the lip of a breaking wave
	vec2 carry = vec2(0.0);
	float power = (1.0 - fresh) * smoothstep(16.0, 42.0, bank) * mix(1.0, 0.35, bay);   // the open coast's surf
	if (mapped && power > 0.02 && depth < 9.0 && off < 30.0) {
		vec4 beach = mv_beach_bed(data_tex, du, 1.5 / data_half);
		// close in the waves follow the waterline, farther out the coast's broad curve: over holes in the bed no line loops
		float s = depth / beach.z;
		s = mix(s, max(v_wp.y - beach.w, 0.0) / beach.z, smoothstep(0.5, 2.5, s));
		s = mix(s, off, smoothstep(4.0, 10.0, off) * smoothstep(1.5, 5.0, s));
		vec3 lip;
		vec4 surf = mv_surf(look_noise, p, s, beach.z, t, power, clamp(fwidth(s) * 0.7, px, 0.6), lip);
		cover = surf.x;
		front = lip.x;
		shade = lip.z * 0.30;
		crest += surf.z * 0.25;
		g += beach.xy * lip.y * 0.10;
		// the foam's net rides with its wave; at the waterline it is the net the sand draws, so none shows a seam
		carry = beach.xy * clamp(surf.w, -3.0, 5.0);
		edge_k = 1.0 - smoothstep(0.1, 1.4, depth / beach.z);
	}
	if (contact_taps > 0 && dist < 300.0 && off < 110.0) {        // nothing stands in the water farther out
		mat4 pv = PROJECTION_MATRIX * VIEW_MATRIX;
		vec4 c0 = pv * vec4(v_wp, 1.0);
		vec3 ip = vec3(INV_PROJECTION_MATRIX[3][2], INV_PROJECTION_MATRIX[2][3], INV_PROJECTION_MATRIX[3][3]);
		vec4 n = textureLod(look_noise, p / 7.0 + vec2(t * 0.013, -t * 0.009), log2(max(px * 73.0, 1.0)));
		float r = clamp(dist * 0.011, mix(0.55, 0.16, fresh), 5.0) * (0.45 + 1.1 * n.r) * (0.86 + 0.14 * sin(t * 0.9 + n.b * 9.0));
		float touch = w_contact(c0, pv[0], pv[2], ip, r, textureLod(look_noise, p / 31.0, 3.0).g * 9.0) * (1.0 - smoothstep(210.0, 300.0, dist)) * (1.0 - smoothstep(80.0, 110.0, off));
		// still water makes no foam, and a river only round what stands out in its current, not along its bank
		float off_bank = river > 0.02 && mapped ? depth / mv_beach(data_tex, du, 1.5 / data_half).z : 9.0;
		float ring = smoothstep(0.05, 0.62, touch) * mix(0.95, 0.55, fresh) * (1.0 - 0.9 * cm) * smoothstep(r * 0.9, r * 2.2 + 0.1, off_bank);
		if (ring > cover * front) { cover = ring; front = 1.0; }
		if (river > 0.3 && dist < 70.0) {
			vec2 v = (fl.rg - 0.50196) * 6.0;
			float sp = length(v), hold = 0.0;
			vec2 side = vec2(-v.y, v.x) * (n.a - 0.5) * 0.5 / max(sp, 0.1);
			vec2 up = -v / max(sp, 0.1) + side;
			for (int i = 1; i <= 5; i++) {
				float m = float(i) * (0.62 + 0.3 * n.r), b = w_before(c0 + (pv[0] * up.x + pv[2] * up.y) * m, ip);
				hold = max(hold, smoothstep(0.01, 0.06, b) * (1.0 - smoothstep(0.5, 1.1, b)) * (1.0 - float(i) / 6.5));
			}
			cover = max(cover, hold * (0.35 + 0.75 * thread) * smoothstep(0.3, 0.9, sp) * (1.0 - smoothstep(45.0, 70.0, dist)) * smoothstep(0.8, 2.2, off_bank));
		}
	}
	// fresh water laps at its bank: a thin light line, broken, that swells and sinks
	float lap = 0.0;
	if (fresh > 0.05 && depth < 0.5 && dist < 90.0) {
		float slope = mapped ? mv_beach(data_tex, du, 1.5 / data_half).z : 0.7;
		vec4 n = textureLod(look_noise, p / 5.3 + vec2(t * 0.017, -t * 0.012), 0.0);
		float wide = (0.04 + 0.20 * n.r * n.r) * (0.75 + 0.25 * sin(t * 1.3 + n.b * 12.0)) + px * 1.2;
		lap = (1.0 - smoothstep(wide * 0.3, wide, depth / slope)) * smoothstep(0.30, 0.62, n.g) * 0.42 * fresh
			* (1.0 - smoothstep(0.9, 1.7, slope)) * (1.0 - smoothstep(30.0, 90.0, dist));      // a wall has none
	}
	float strand = smoothstep(0.58, 0.95, thread) * smoothstep(0.42, 0.66, mac.g + 0.4 * gust - 0.15) * 0.36 * smoothstep(0.3, 0.9, depth);
	// where a fresh wind gusts the highest crests break: a bright lip along the top, thinning out down the wave's back
	float cap = 0.0, blow = smoothstep(1.2, 1.9, mv_wind.z) * open_sea * smoothstep(30.0, 110.0, off) * (1.0 - smoothstep(0.6, 1.4, px));
	if (blow > 0.01) {
		float lie = dot(wa.xy, vec2(0.819, 0.574)) + 0.35 * wb.x;
		float lip = smoothstep(-1.15, -0.55, lie) * (1.0 - smoothstep(-0.35, 1.3, lie));
		cap = lip * smoothstep(0.13, 0.30, wa.z + 0.30 * wb.z) * smoothstep(1.06 - 0.45 * blow, 1.24 - 0.30 * blow, gust * 0.8 + mac.a * 0.5);
	}
	cover = max(cover, rings * 0.5 * (1.0 - smoothstep(26.0, 66.0, dist)));      // from the air a ring is only a bend in the light
	float foam = 0.0, airy = 0.0, lump = 0.6, chill = 0.0;       // lump: how high the foam is heaped here
	if (cover > 0.02) {
		vec2 sway = 0.22 * sin(vec2(t * 0.51 + p.y * 0.21, t * 0.43 + p.x * 0.19)) + g * 0.8;
		vec2 l = mv_lace(wave_tex, p - carry + sway * (1.0 - edge_k), cover, dFdx(p), dFdy(p), sqrt(px * pl));
		foam = l.x * front;
		lump = l.y * mix(1.0, 0.7, fresh);
	}
	// what the broom tears up: white only along the crest that breaks this instant, lace behind it, threads for ten
	// seconds more, and under them the water stays pale with the air beaten into it
	float trail = mv_wake_foam(p);
	if (max(trail, pr.w) > 0.02) {
		vec2 q = p + vec2(0.07, 0.04) * t + g * 1.2;
		float blot = texture(wave_tex, vec3(q / 8.3 + 0.17, 1.0)).b - 0.5;
		airy = clamp(max(0.80 * trail * trail, smoothstep(0.01, 0.36, pr.w)) + 0.5 * blot * trail, 0.0, 1.0) * (1.0 - smoothstep(90.0, 220.0, dist) * 0.5);
		float torn = max(0.42 * trail + 0.16 * smoothstep(0.92, 1.0, trail), 0.50 * smoothstep(0.03, 0.55, pr.w) + 0.36 * smoothstep(0.58, 0.86, pr.w)) * (0.90 + 0.6 * blot);
		float l = mix(texture(wave_tex, vec3(q / 2.3, 1.0)).r, texture(wave_tex, vec3(vec2(-q.y, q.x) / 1.27 + 0.4, 1.0)).g, 0.42);
		float w = w_lace(torn, l, smoothstep(0.04, 0.35, sqrt(px * pl) * 1.6));
		// white along the bubbles' walls, the water's own aqua in the hollows between them
		if (w > foam) { foam = w; lump = 0.02 + (l - 0.50) * 1.6 + 0.9 * blot + 0.22 * smoothstep(0.60, 0.90, pr.w); }
	}
	foam = max(foam, max(strand, lap));
	if (cap > 0.02) {
		float bub = texture(wave_tex, vec3((p + g * 2.0) / 4.3 + 0.5, 1.0)).r;
		airy = max(airy, cap * 0.7);
		cap = smoothstep(0.12, 1.05, cap * (0.25 + 0.95 * bub)) * 0.8;
		if (cap > foam) { foam = cap; lump = 0.45 + 0.5 * cap; chill = 1.0; }
	}
	// close by, the tilt toward the eye settles into a few tones with soft edges between them: waves as brush strokes
	vec2 fwd = view.xz / max(length(view.xz), 1e-3);
	if (fresh < 0.99) g += fwd * 0.0129 * sin(dot(g, fwd) * 69.8) * (1.0 - fresh) * (1.0 - smoothstep(0.03, 0.16, pl));
	vec3 nw = normalize(vec3(-g.x, 1.0, -g.y));

	// ---- body: the water's own light by its depth. The bed falls off within 30 m of the beach, so the colour also
	// goes by how far out it is: a pale shelf along the coast, sand banks reaching further here than there
	float shelf = depth;
	vec4 floor_n = textureLod(look_noise, p / 230.0 + 0.13, log2(max(pl * 0.6, 1.0)));
	if (mapped) {
		float out_m = off * (0.62 + 0.76 * floor_n.b);
		shelf = depth * mix(0.15, 1.0, smoothstep(12.0, 240.0, out_m)) + 28.0 * smoothstep(160.0, 680.0, out_m);
	}
	shelf = mix(shelf, depth * 1.2, bay);
	vec3 body = w_body(shelf + (floor_n.b - 0.5) * min(shelf, 8.0) * 0.5);
	// weed and rock on the shelf between tongues of sand, dark and pale through the turquoise
	float weed = floor_n.r * 0.55 + floor_n.g * 0.45 - 0.5;
	float seen_floor = smoothstep(1.2, 3.5, depth) * (1.0 - smoothstep(5.0, 15.0, shelf)) * (1.0 - fresh);
	body = mix(body, vec3(0.010, 0.200, 0.260), smoothstep(0.02, 0.14, weed) * 0.55 * seen_floor);
	body = mix(body, C_AQUA * 0.92, smoothstep(0.04, 0.16, -weed) * 0.40 * seen_floor);
	body = mix(body, mix(C_POOL, C_LAKE, smoothstep(0.6, 6.0, depth)), fresh);
	// light comes through the upper part of a wave's face where it leans toward the eye
	float lean = clamp(-dot(g, fwd) * 7.0, -1.0, 1.0) * mix(1.0, 0.3, smoothstep(0.15, 0.75, down));
	float top = smoothstep(-0.10, 0.34, crest) * (0.35 + 0.65 * lean) * (1.0 - 0.7 * down) * (1.0 - 0.6 * far_k);
	body = mix(body, C_TURQ * 0.55 + body * 0.75, clamp(top, 0.0, 1.0) * 0.6 * (1.0 - fresh));
	body *= 1.0 + 0.12 * lean * (1.0 - fresh);
	body = mix(body, vec3(0.115, 0.700, 0.660), airy * 0.85 * (1.0 - 0.6 * grey));
	body = mix(body, vec3(dot(body, vec3(0.30, 0.45, 0.25))) * vec3(0.190, 0.222, 0.250), 0.90 * grey);   // steel under a closed sky
	body *= mix(vec3(1.0), vec3(0.40, 0.43, 0.72), low) * mix(vec3(1.0), vec3(0.50, 0.58, 0.76), night) * (1.0 - shade);      // a low sun leaves the water to the sky

	// ---- reflection by angle: down, the bed; flat, the sky and the banks. A rough sea never closes to a mirror
	// (under a closed sky, which lights every face alike, the faces differ less)
	vec3 nf = normalize(mix(nw, vec3(0.0, 1.0, 0.0), 0.45 * grey * (1.0 - fresh)));
	float F = 0.02 + 0.98 * pow(1.0 - clamp(dot(-view, nf), 0.0, 1.0), 5.0 * exp(-2.69 * rough)) / (1.0 + 22.7 * pow(rough, 1.5));
	// far off a pixel of a river holds many ripples: they blur its sky, they do not cut it to grain
	vec3 R = reflect(view, normalize(vec3(-g.x, 1.0, -g.y) * vec3(1.0, 1.0 + 2.8 * fresh * smoothstep(5.0, 45.0, dist), 1.0)));
	R.y = sqrt(R.y * R.y + 0.0064) + rough * 0.55;
	R = normalize(R);
	vec3 refl = vec3(0.0);
	if (fresh < 0.99) {
		// open water: every face takes the dome's own colour at its angle, while the clouds come along a calmer ray, spread
		// up and down. With the true ray each small wave cut its scrap out of a cloud's edge and the sea turned to grain
		vec3 S = reflect(view, normalize(vec3(-g.x * 0.28, 1.0, -g.y * 0.28)));
		S.y = sqrt(S.y * S.y + 0.0064) + rough * 0.55 + 0.03;
		vec3 wide = w_sky(normalize(S)) * 0.4 + w_sky(normalize(S + vec3(0.0, 0.11, 0.0))) * 0.34 + w_sky(normalize(S + vec3(0.0, 0.26, 0.0))) * 0.26;
		// (no wave holds one cloud whole: a third of its light is the open sky's beside it, or white posts stand on the sea)
		wide = mix(wide, w_dome(normalize(S).y + 0.09), 0.32);
		// how much deeper the dome stands where this face looks: half its colour, all its shade; under a closed sky the shade alone
		vec3 deep = w_dome(R.y) / max(w_dome(normalize(S).y + 0.09), vec3(0.02));
		float shade = dot(deep, vec3(0.30, 0.50, 0.20));
		deep = mix(mix(vec3(shade), deep, 0.55), vec3(mix(1.0, shade, 0.45)), grey);
		refl = wide * min(deep, vec3(1.6)) * mix(mix(vec3(0.62, 0.90, 1.04), vec3(0.86, 0.93, 0.98), grey), vec3(1.00, 0.90, 0.92), low);
	}
	// still water mirrors the sky from the probe alone: patches of the screen's own sky left outlines at dusk
	if (fresh > 0.01) refl = mix(refl, w_sky(R), fresh < 0.99 ? fresh : 1.0);
	// what stands round the water: rgb its light, a how much of the ray it takes. At a flat angle only the faces tilted
	// toward the eye show, so the ray always turns up: banks draw out into upright strokes, and no strip of sky opens
	// along a far waterline. Sideways it hardly moves, or trunks and masts turn into zigzags
	vec4 seen = vec4(0.0);
	vec2 tilt = g - vec2(-fwd.y, fwd.x) * dot(g, vec2(-fwd.y, fwd.x)) * mix(0.72, 0.88, fresh);
	tilt *= 1.0 - 0.45 * fresh * smoothstep(8.0, 60.0, dist);        // far off a pixel holds many ripples: they blur, they do not cut
	bool mirrored = false;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	vec4 at = mirror_vp * vec4(p.x, mirror_y + pr.x, p.y, 1.0);
	mirrored = mirror_k > 0.001 && at.w > 0.001;
	if (mirrored) {
		// the plane's own point in the mirror's picture, moved as the tilted wave turns the ray
		vec4 r0 = mirror_vp * vec4(view.x, -view.y, view.z, 0.0);
		vec4 r1 = mirror_vp * vec4(reflect(view, normalize(vec3(-tilt.x, 1.0, -tilt.y))), 0.0);
		vec2 turn = (r1.xy / max(r1.w, 1e-3) - r0.xy / max(r0.w, 1e-3)) * vec2(0.5, -0.5) * mix(0.30, 0.55, smoothstep(4.0, 40.0, dist));
		vec2 base = at.xy / at.w * vec2(0.5, -0.5) + 0.5, edge = min(base, 1.0 - base);
		vec2 ru = base + vec2(clamp(turn.x, -0.05, 0.05), min(mix(abs(turn.y), turn.y, 0.3), 0.22));
		ru = 1.0 - abs(1.0 - abs(ru));      // a ray bent out of the picture is turned back into it
		float blur = mix(0.0013, 0.0075, smoothstep(5.0, 110.0, dist)) + rough * 0.09, side = 0.0009 + blur * 0.12;
		vec4 m4 = textureLod(mirror_tex, clamp(ru, 0.001, 0.999), 0.0) * 0.28;
		m4 += textureLod(mirror_tex, clamp(ru + vec2(side, blur), 0.001, 0.999), 0.0) * 0.27;
		m4 += textureLod(mirror_tex, clamp(ru + vec2(-side, blur * 1.9), 0.001, 0.999), 0.0) * 0.22;
		m4 += textureLod(mirror_tex, clamp(ru + vec2(side * 0.6, blur * 3.3), 0.001, 0.999), 0.0) * 0.14;
		m4 += textureLod(mirror_tex, clamp(ru + vec2(-side * 0.6, blur * 5.0), 0.001, 0.999), 0.0) * 0.09;
		// alpha: where land, trees or people stand (the mirror clears to 0 and draws no sky)
		float there = mirror_k * smoothstep(-0.002, 0.012, min(edge.x, edge.y)) * clamp(m4.a, 0.0, 1.0);
		vec3 m = m4.rgb / max(m4.a, 0.008);
		// the mirror's clip fog (under the plane) carries a marker colour: take it out, show the sky there
		float mk = clamp((min(m.r, m.b) - m.g) / MIRROR_MARK, 0.0, 1.0);
		m = max((m - vec3(MIRROR_MARK, 0.0, MIRROR_MARK) * mk) / max(1.0 - mk, 0.02), vec3(0.0));
		seen = vec4(m, there * (1.0 - mk) * mix(0.55, 1.0, fresh));
	}
#endif
	if (!mirrored && walk > 0 && fresh > 0.3 && dist < 140.0) {
		vec3 up = reflect(view, normalize(vec3(-tilt.x * 0.45, 1.0, -tilt.y * 0.45)));
		vec3 ip = vec3(INV_PROJECTION_MATRIX[3][2], INV_PROJECTION_MATRIX[2][3], INV_PROJECTION_MATRIX[3][3]);
		seen = w_walk(VERTEX, (VIEW_MATRIX * vec4(up.x, max(up.y, 0.03), up.z, 0.0)).xyz, PROJECTION_MATRIX, ip, 0.0015 + rough * 0.05);
		seen.a *= fresh * (1.0 - smoothstep(90.0, 140.0, dist));
	}
	refl = mix(refl, seen.rgb * mix(vec3(1.0), vec3(0.86, 0.95, 0.92), fresh), seen.a);       // a bank is deeper and cooler in fresh water than it stands
	float open = 1.0 - seen.a;         // how much of the reflection is sky
	// the banks read a little more than they would by angle alone, on calm water
	F = mix(F, max(F, mix(0.24, 0.62, smoothstep(0.60, 0.10, down)) * mix(0.4, 1.0, fresh)), seen.a);
	F = max(F, 0.34 * pow(1.0 - clamp(dot(-view, nw), 0.0, 1.0), 3.0) * edge_k);      // the film the sand carries (mv_shore_ground)
	F *= 1.0 - foam;
	F = max(F, 0.46 * low * smoothstep(0.20, 0.03, down) * (1.0 - foam));      // the evening sky lies on the far sea
	vec3 X = refl * F;
	X = max(X + w_dome(0.35) * drops * 0.46 * (1.0 - foam), X * 0.4);

	// ---- the sun, and at night the Moon: only where the surface can mirror them
	float sun_vis = (1.0 - night) * mv_light.w * (1.0 - smoothstep(0.55, 0.95, grey));
	// near the horizon the key light is almost gone while the disc still burns: the path keeps the disc's fire
	vec3 sun_lamp = mix(vec3(0.94, 1.00, 1.03) * dot(mv_sun_col, vec3(0.097)), vec3(1.25, 0.66, 0.34), mv_sky.y) * sun_vis * smoothstep(-0.02, 0.02, mv_sun_dir.y);
	vec3 moon_lamp = vec3(0.74, 0.82, 1.0) * mv_moon_k() * mv_light.w * 0.5;
	float sg = rough * 0.8 + 0.045, glit = 0.0;
	float near_g = 1.0 - smoothstep(0.014, 0.05, px), heap = smoothstep(-0.16, 0.22, crest) * 1.5;
	vec3 path_light = vec3(0.0);
	for (int i = 0; i < 2; i++) {
		vec3 lamp = i == 0 ? sun_lamp : moon_lamp;
		if (lamp.r < 0.004) continue;
		vec3 H = (i == 0 ? mv_sun_dir : mv_moon.xyz) - view;
		vec2 miss = -H.xz / max(H.y, 1e-3) - g;       // the slope a facet still needs
		float k = exp(-dot(miss, miss) / (2.0 * (sg * sg + 0.0005 / (H.y * H.y))));      // a low disc is wide in slopes: its path is no narrower
		if (k < 0.004) continue;
		if (i == 0) glit = k;
		vec2 gl = w_glints(FRAGCOORD.xy, k, heap, t);
		float hot = near_g > 0.0 ? smoothstep(0.45, 0.95, exp(-dot(miss, miss) / 0.0011)) : 0.0;     // a face that mirrors the disc itself
		float spark = mix(gl.x, hot * 6.0, near_g) + gl.y * 5.0;
		// the sheen between the glints is cool by day (warm light on blue turns mauve), the low sun's own at dusk; seen
		// from above it is one soft glow, or it would trace every facet with a hard edge
		vec3 sheen = mix(k * k, 0.5 * pow(k, 0.6), smoothstep(0.25, 0.60, down)) * mix(0.20 * vec3(0.66, 0.96, 1.10), vec3(1.15), i == 0 ? mv_sky.y : 0.0);
		path_light += lamp * (sheen + spark) * (0.35 + 0.65 * F) * (1.0 - foam) * open;
	}
	// the eclipse: the golden ring in a calmer copy of the surface, the dark Moon in it
	float ring_k = smoothstep(0.86, 0.995, mv_moon.w);
	if (ring_k > 0.001) {
		const float RING_R = 0.0255;
		vec3 rc = reflect(view, normalize(mix(vec3(0.0, 1.0, 0.0), nw, mix(0.22, 0.09, cm))));
		float ang = acos(clamp(dot(rc, mv_sun_dir), -1.0, 1.0));
		float rw = max(0.0035 + dist * 0.000019, fwidth(ang) * 0.85), rx = (ang - RING_R) / rw;
		float moon = (1.0 - smoothstep(RING_R - rw, RING_R + rw, ang)) * ring_k * open;
		float gold = exp(-rx * rx) * 3.2 + exp(-max(ang - RING_R, 0.0) / 0.05) * smoothstep(RING_R * 0.6, RING_R, ang) * 0.12
			+ glit * (0.10 + 0.8 * dot(w_glints(FRAGCOORD.xy, glit, heap, t), vec2(1.0, 3.0))) * (1.0 - moon) + exp(-ang / 0.16) * 0.07;
		X = X * (1.0 - 0.87 * moon) + vec3(1.0, 0.527, 0.122) * gold * ring_k * open * (1.0 - foam * 0.8);
	}

	// ---- the bed, bent by the waves, with the net of light they gather on it
	float clear = exp(-path * mix(0.24, 0.42, fresh)) * (1.0 - 0.34 * smoothstep(0.02, 0.55, depth) * (1.0 - fresh));    // how much of the bed still shows
	vec3 bed = vec3(0.0);
	float bed_k = 0.0;
	if (refraction) {
		if (clear > 0.02) {
			vec2 bend = (VIEW_MATRIX * vec4(nw, 0.0)).xz * 0.055 / (1.0 + dist * 0.03) * smoothstep(0.0, 1.2, path);
			vec2 su = clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999));
			// a bent ray that crossed something standing in front of the water keeps the straight one
			vec4 test = INV_PROJECTION_MATRIX * vec4(su * 2.0 - 1.0, mv_clip_depth(textureLod(depth_tex, su, 0.0).r), 1.0);
			su = mix(SCREEN_UV, su, smoothstep(0.015, 0.17, -test.z / test.w + VERTEX.z));
			// what lies under water has no hard edge: three taps, wider with the way through it
			vec2 soft = vec2(0.0, (1.2 + min(path, 4.0) * (0.5 + 4.0 * (1.0 - down) * (1.0 - down))) / VIEWPORT_SIZE.y);
			bed = textureLod(screen_tex, su, 0.0).rgb * 0.4 + textureLod(screen_tex, su + soft, 0.0).rgb * 0.3 + textureLod(screen_tex, su - soft, 0.0).rgb * 0.3;
			bed = w_view_light(bed) * exp(-SOAK * (path + depth * 0.7)) * (1.0 - shade);
			bed *= 1.0 + 1.1 * smoothstep(0.0, 0.35, below) * (1.0 - smoothstep(3.0, 9.0, below)) * (1.0 - 0.6 * fresh);
			bed = mix(bed, dot(bed, vec3(0.30, 0.50, 0.20)) * vec3(0.74, 1.14, 1.04), 0.60 * smoothstep(0.04, 0.70, depth) * (1.0 - fresh));     // sand under a little sea is already aqua
			bed = mix(bed, dot(bed, vec3(0.30, 0.50, 0.20)) * vec3(0.80, 1.00, 1.08), 0.6 * grey);
			vec2 cu = hit.xz + mv_sun_dir.xz * below * 0.6, cx = dFdx(cu), cy = dFdy(cu);
			// the net's cells are 0.4 m wide: it is drawn while a pixel holds a fifth of one or less, and not where the bed
			// lies edge on to the eye or stands as a wall; a low sun hardly gets into the water
			float wide = max(dot(cx, cx), dot(cy, cy)), flat_on = abs(cx.x * cy.y - cx.y * cy.x) / max(wide, 1e-9);
			vec3 wall = cross(dFdx(hit), dFdy(hit));
			float ck = smoothstep(0.02, 0.35, below) * (1.0 - smoothstep(1.6, 5.0, below)) * (1.0 - smoothstep(0.003, 0.02, wide))
				* smoothstep(0.05, 0.24, flat_on) * smoothstep(0.45, 0.80, abs(wall.y) / max(length(wall), 1e-9))
				* sun_vis * smoothstep(-0.05, 0.42, mv_sun_dir.y);
			if (ck > 0.01) {
				float c1 = texture(wave_tex, vec3(cu / 3.9 + vec2(t * 0.031, t * 0.019), 0.0)).a;
				float c2 = texture(wave_tex, vec3(mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * cu / 4.7 - vec2(t * 0.027, -t * 0.021), 0.0)).a;
				bed *= max(vec3(1.0) + (min(c1, c2) * 2.4 + c1 * c2 * 1.6 - 0.62) * ck * vec3(0.95, 1.05, 0.95), vec3(0.15));
			}
		}
		bed_k = 1.0;
	}
	float a0 = max(1.0 - clear * smoothstep(0.02, 0.05, clear), foam);
	body = mix(body, mv_foam_tone(lump) * mix(vec3(1.0), vec3(0.86, 0.96, 1.14), chill), foam);      // thin caps take more of the sky than of a warm sun
	v_foam = foam;
	v_leak = mix(0.35, 0.26, fresh);

	// the rider: her own small picture, a plane mirror of the eye's ray, so she reads on moving water
	if (rider_k > 0.001 && view.y < -0.0001) {
		vec4 ray = rider_ray * vec4(view.x, -view.y, view.z, 0.0);
		vec2 uv = ray.xy / max(ray.w, 0.0001) * vec2(0.5, -0.5) + 0.5;
		if (ray.w > 0.0 && all(lessThan(abs(uv - 0.5), vec2(0.5)))) {
			uv += vec2(g.x * 0.25, -g.y) * 0.05 * (1.0 + 0.65 * rain);
			vec4 rider = textureLod(rider_tex, uv, 0.0);   // premultiplied
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
			rider.rgb = w_view_light(rider.rgb / max(rider.a, 0.00392)) * rider.a;
#endif
			float gloss = rider_k * (0.92 - 0.10 * rain) * (1.0 - 0.94 * foam);
			F = mix(F, 1.0, gloss * rider.a);
			X = X * (1.0 - gloss * rider.a) + gloss * rider.rgb * vec3(0.87, 0.94, 1.0);
		}
	}

	// far water takes the light of the air above it, so the sea ends in the sky's own colour; clouds on the skyline only
	// colour its last strip: from high up they would stand on the sea as white posts
	float rim = 1.0 - smoothstep(0.0, 0.034, down);
	float haze = max(smoothstep(500.0, 3400.0, dist), 0.96 * rim * sqrt(rim)) * (1.0 - fresh);
	if (haze > 0.0) {
		// at dusk and under cloud half its own mirror, or the bright band under an island's foot would lift it off the sea
		vec3 ahead = normalize(vec3(view.x, 0.012, view.z));
		X = mix(X, mix(mix(mv_dome(ahead), w_sky(ahead), 0.7 * rim), refl, 0.5 * max(low, grey)), haze);
		F = mix(F, 1.0, haze);
	}
	X += path_light * (1.0 - 0.45 * haze);

	ALBEDO = body * (1.0 - F) * mix(1.0, a0, bed_k);
	EMISSION = min(X, vec3(60.0)) + bed * (1.0 - a0) * (1.0 - F) * bed_k;
	ALPHA = mix(max(1.0 - (1.0 - a0) * (1.0 - F), 0.004), 1.0, bed_k) * smoothstep(0.0, 0.06, below)
		* (1.0 - smoothstep(3000.0, 4400.0, length(p - cam.xz)));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ROUGHNESS = 1.0;
	if (debug_view > 0) {
		ALBEDO = vec3(0.0);
		EMISSION = debug_view == 1 ? refl : debug_view == 2 ? vec3(cover, foam, thread) : debug_view == 3 ? vec3(F, open, clear)
			: debug_view == 4 ? nw * 0.5 + 0.5 : debug_view == 5 ? body : debug_view == 6 ? vec3(pr.x * 2.0 + 0.5, length(pr.yz) * 2.0, pr.w)
			: vec3(depth / 10.0, off / 250.0, fresh);
		ALPHA = 1.0;
	}
	ALBEDO = mv_surface_out(ALBEDO);
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
	FOG.a *= 1.0 - haze;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float front = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
		front = mix(front * 0.6, 0.42 + 0.68 * front, v_foam);   // foam is a heap of bubbles: a low sun still lights it through
		DIFFUSE_LIGHT += (LIGHT_COLOR * front * mix(v_leak, 1.0, sh) + mv_ambient(nw, sh, 1.0) * (1.0 + 0.25 * v_foam)) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.4 / PI;
	}
}
