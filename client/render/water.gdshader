// Sea / lake surface: port of the web water look (web src/world/water/glsl.js): painted wave layers (render/tex/
// water_wave.png, the web's waveTexture: RG normal, B crest, A caustic web) traded by slow macro masks, calmer in the
// lake / trial basin / shallows and with distance, swell on the open sea; body colour by depth (shallow / mid / deep,
// blended sun / dusk / night), optical path alpha, shore lip + swash + fringe foam, whitecaps, broom / swim wake foam
// (systems/water wake()); the rivers' flow layer and current streaks (web wFlow); the sky along each pixel's own
// reflected ray (the view's sky where it is on screen, else the analytic dome) with the planar mirror's land, trees
// and people over it (systems/water/mirror.gd, alpha = cover), bent by the waves; fresnel; the sun's glitter path + crest glints; caustics on the shallow bed; the painted
// far sea; night motes and glowing ripples; refraction of the bed from the screen (med and up); rain rings in showers
// and the eclipse ring over the lake (web wRainRings / wRingK); ripples and wake rings (web wRing); the sea's vertices
// lifted by the open sea's swell and the pressure waves (web VERT_MAIN). Thickness comes from the depth buffer, so any
// ground works.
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

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;   // no mip filter: no blurred mip chain to build
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D wave_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 zen_col = vec3(0.03, 0.25, 0.6);
uniform vec3 hor_col = vec3(0.25, 0.6, 0.8);
uniform bool refraction = true;
uniform float scene_gain = 1.0;
uniform vec3 land = vec3(1.0, 0.0, 0.0);   // the place's sun / dusk / night weights (web Veil zones wSun/wDusk/wNight)
uniform float calm = 0.0;           // 1 = sheltered pool (smaller waves, fewer swash lines)
// sheltered water on the sea plane (web wCalmAt): the lake (x, z, r), the moat ring (x, z, r0, r1), the flooded trial
// basin (x, z, rx or 0 when dry, rz)
uniform vec4 calm_lake = vec4(0.0);
uniform vec4 calm_moat = vec4(0.0);
uniform vec4 calm_trial = vec4(0.0);
// r21 (systems/world/landforms.gd, docs/systems/map-design.md): a sheltered clear bay (the Pillar Bay): x, z, rx, rz
// (rz 0 = none). Clear turquoise over the sand round the tower feet, deep teal in the drowned channels, the water's
// own colour over the reflections of the pale towers.
uniform vec4 clear_bay = vec4(0.0);
uniform vec4 wake[32];              // xyz position, w freshness 0..1 (0 = unused)
// the rivers' current (web maps.js flowTexture, systems/water flow_texture): RG velocity 0.5 + v / 6 (m/s), B river
// weight, A speed / 3; over the world square flow_rect (x0, z0, 1 / size)
uniform sampler2D flow_tex : filter_linear, repeat_disable;
uniform vec3 flow_rect = vec3(0.0);
uniform int wake_count = 0;
// planar mirror (systems/water/mirror.gd): the world above the plane drawn from the reflected camera, linear HDR; alpha
// = where something stands (no sky in it)
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
uniform sampler2D mirror_tex : filter_linear, repeat_disable;
#endif
uniform mat4 mirror_vp;             // world -> the mirror camera's clip space, as last drawn
uniform float mirror_k = 0.0;       // scenery
uniform sampler2D rider_tex : filter_linear, repeat_disable;
uniform mat4 rider_ray;             // reflected direction -> tight portrait of the live rig
uniform float rider_k = 0.0;
// the sky along the reflected rays (systems/water/sky_probe.gd, web waterEnvironment): the sky alone from the camera,
// looking along its heading tilted up; linear HDR
uniform sampler2D sky_tex : filter_linear, repeat_disable;
uniform mat4 sky_vp;                // world direction -> the probe's clip space
uniform float sky_k = 0.0;          // 0 = no probe yet
// the broom's pressure waves (systems/water/pressure.gd, web pressure-field.js): R height (m), B breaking froth, over
// the world square press_rect (x0, z0, 1 / (n * cell), half a texel; z = 0 off)
uniform sampler2D press_tex : filter_linear, repeat_disable;
uniform vec4 press_rect = vec4(0.0);
uniform float press_cell = 0.64;
uniform float w_time = 0.0;         // the surface's clock (systems/water _wtime; web wTime)
// the sea's lift (web glsl.js VERT_MAIN): the open sea's swell (masked by the bed's depth from the terrain's data
// texture, r = height, over [-data_half, data_half]²) and the pressure waves' height; 0 = flat (pools, dug ponds)
uniform float lift = 0.0;
uniform sampler2D data_tex : filter_linear, repeat_disable;
uniform float data_half = 0.0;
// expanding rings (systems/water ripple / wake, web wRipples / wWakes): x, z, birth on the rings' clock, strength
uniform vec4 ripples[12];
uniform vec4 wake_rings[24];
uniform float ring_time = -99.0;    // the rings' clock (systems/water _rclock); -99 = none alive (the loops skip)
uniform bool ring_wakes = true;     // web: the wake rings on med and up
uniform int debug_view = 0;         // 1 reflection, 2 analytic sky, 3 (F, open, a0), 4 normal, 5 body (web wDebug), 6 pressure (h, slope, froth)

varying vec3 v_wp;
const float MIRROR_MARK = 8.0;      // the mirror's clip fog colour: magenta x 8 (systems/water/mirror.gd MARK)

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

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

float w_calm_at(vec2 p) {
	float lake = calm_lake.z > 0.0 ? 1.0 - smoothstep(calm_lake.z - 25.0, calm_lake.z + 10.0, distance(p, calm_lake.xy)) : 0.0;
	float md = distance(p, calm_moat.xy);
	float moat = calm_moat.w > 0.0 ? smoothstep(calm_moat.z - 8.0, calm_moat.z + 2.0, md) * (1.0 - smoothstep(calm_moat.w - 2.0, calm_moat.w + 10.0, md)) : 0.0;
	return max(w_basin(p), max(lake, moat));
}

// Two crossing wave trains. Use the same functions on the mesh and for the
// normal. A small second harmonic sharpens the crests without folding the grid.
// k = 0.53, 0.66 / m. Deep water dispersion gives omega = sqrt(9.81 k).
vec3 w_breaker(vec2 p, float t) {
	vec2 k1 = vec2(0.512, 0.137), k2 = vec2(0.297, -0.589);
	vec2 phase = vec2(dot(k1, p), dot(k2, p)) - t * vec2(2.28, 2.544);
	vec2 s = sin(phase);
	vec2 a = vec2(0.056, 0.029) * (0.72 + 0.32 * mv_wind.z);
	vec2 slope = a * cos(phase) * (1.0 + 0.64 * s);
	return vec3(dot(a, s + 0.32 * (s * s - 0.5)), slope.x * k1 + slope.y * k2);
}

// The two nearest foam cells give both a net_k edge and a bubble centre.
// Coordinates travel with the water. Keep the small pattern off the horizon.
vec2 w_cells(vec2 p) {
	vec2 base = floor(p);
	vec2 f = fract(p);
	vec2 best = vec2(9.0);
	for (int j = -1; j <= 1; ++j) {
		for (int i = -1; i <= 1; ++i) {
			vec2 cell = vec2(float(i), float(j));
			vec3 r = fract((base + cell).xyx * vec3(0.1031, 0.1030, 0.0973));
			r += dot(r, r.yzx + 33.33);
			vec2 v = cell + 0.16 + 0.68 * fract((r.xx + r.yz) * r.zy) - f;
			float d = dot(v, v);
			best = vec2(min(best.x, d), min(best.y, max(d, best.x)));
		}
	}
	vec2 dist = sqrt(best);
	return vec2(dist.y - dist.x, dist.x);
}

// long open-sea swell (web wSwell): the height lifts the sea's vertices, the gradient bends the normal
float w_swell_h(vec2 p, float t) {
	vec2 d1 = vec2(0.8, 0.6), d2 = vec2(-0.3, 0.954), d3 = vec2(0.954, -0.3);
	float a1 = 0.165 * dot(d1, p) - 1.27 * t, a2 = 0.262 * dot(d2, p) - 1.60 * t, a3 = 0.419 * dot(d3, p) - 2.03 * t;
	return 0.18 * sin(a1) + 0.10 * sin(a2) + 0.05 * sin(a3);
}

vec2 w_swell(vec2 p, float t) {
	vec2 d1 = vec2(0.8, 0.6), d2 = vec2(-0.3, 0.954), d3 = vec2(0.954, -0.3);
	float a1 = 0.165 * dot(d1, p) - 1.27 * t, a2 = 0.262 * dot(d2, p) - 1.60 * t, a3 = 0.419 * dot(d3, p) - 2.03 * t;
	return d1 * (0.18 * 0.165 * cos(a1)) + d2 * (0.10 * 0.262 * cos(a2)) + d3 * (0.05 * 0.419 * cos(a3));
}

float w_hash(vec2 c) { return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453); }

// smooth value noise (web glsl.js wWakeNoise): the trail foam's lumps, lace and flecks
float w_noise(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(w_hash(i), w_hash(i + vec2(1.0, 0.0)), f.x), mix(w_hash(i + vec2(0.0, 1.0)), w_hash(i + 1.0), f.x), f.y);
}

// an expanding ring (web glsl.js wRing): returns the crest's strength, adds its radial slope to g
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

// rain rings (web water/glsl.js wRainRings): two staggered 0.85 m cells of expanding rings, bending the normal
float rain_rings(vec2 p, float t, inout vec2 g) {
	float s = 0.0;
	for (int L = 0; L < 2; L++) {
		vec2 q = p / 0.85 + float(L) * vec2(0.37, 0.71);
		vec2 c = floor(q), f = fract(q);
		float h = fract(sin(dot(c + float(L) * 17.0, vec2(127.1, 311.7))) * 43758.5453), h2 = fract(h * 91.7);
		vec2 dv = f - (vec2(0.3) + 0.4 * vec2(h, h2));
		float ph = fract(t * 1.15 + h * 7.0);
		float d = length(dv), x = (d - ph * 0.3) / 0.022;
		float e = exp(-x * x) * (1.0 - ph);
		g += (dv / max(d, 1e-3)) * (-x * e) * 0.04;
		s += e;
	}
	return s;
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (lift > 0.0) {
		// web VERT_MAIN: swell x wsea (deep open water near the camera) + the pressure waves' height
		float dep = data_half > 0.0 ? max(0.0, -textureLod(data_tex, (v_wp.xz + data_half) / (2.0 * data_half), 0.0).r) : 10.0;
		vec3 cpos = INV_VIEW_MATRIX[3].xyz;
		float wsea = smoothstep(4.0, 10.0, dep) * (1.0 - w_calm_at(v_wp.xz)) * (1.0 - smoothstep(140.0, 380.0, distance(v_wp.xz, cpos.xz)));
		float h = wsea > 0.0 ? (w_swell_h(v_wp.xz, w_time) + w_breaker(v_wp.xz, w_time).x) * wsea : 0.0;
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
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 view = normalize(v_wp - cam);
	float dist = length(v_wp - cam);
	// thickness of water along the ray from the depth buffer
	float zb = texture(depth_tex, SCREEN_UV).r;
	vec4 vb = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mv_clip_depth(zb), 1.0);
	float bed_z = -vb.z / vb.w;
	float surf_z = -VERTEX.z;
	float thick = max(bed_z - surf_z, 0.0);
	float depth = thick * max(0.12, -view.y);   // vertical depth estimate
	float night = land.z, dusk = land.y, sun_w = land.x;
	float basin = w_basin(v_wp.xz);
	float cm = max(calm, w_calm_at(v_wp.xz));
	float sea_k = smoothstep(4.0, 10.0, depth) * (1.0 - cm);
	float amp_d = 1.0 / (1.0 + dist / 70.0);

	// ---- waves (web glsl.js): three painted layers, mip-filtered so they calm with distance, traded by macro masks
	vec2 p = v_wp.xz;
	vec4 s1 = texture(wave_tex, p / 41.0 + vec2(t * 0.0105, t * 0.0062));
	vec4 s2 = texture(wave_tex, mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * p / 14.0 + vec2(-t * 0.0175, t * 0.0118));
	vec4 s4 = texture(wave_tex, mat2(vec2(0.31, 0.95), vec2(-0.95, 0.31)) * p / 97.0 + vec2(t * 0.0047, -t * 0.0069));
	// the rivers' current: a fourth layer carried along the flow (two phases cross-faded), taking over from the 14 m
	// layer on the rivers (web wFlow); a shallow inlet widens into the flooded trial basin and loses its current there
	vec4 fl = flow_rect.z > 0.0 ? texture(flow_tex, (p - flow_rect.xy) * flow_rect.z) : vec4(0.5, 0.5, 0.0, 0.0);
	float basin0 = w_basin(p);
	if (basin0 > 0.0) {
		float cx = p.x - 1505.0;
		float axis = -80.0 + cx * 0.39 + 2.2 * sin(cx * 0.10);
		float inlet = basin0 * smoothstep(2.0, 14.0, cx) * (1.0 - smoothstep(65.0, 105.0, cx)) * (1.0 - smoothstep(1.0, 9.0, abs(p.y - axis)));
		fl = mix(fl, vec4(0.57, 0.53, 0.57, 0.16), inlet);
	}
	float river = fl.b;
	float speed = fl.a * 3.0;
	vec4 s3 = vec4(0.5, 0.5, 0.0, 0.0);
	if (river > 0.01) {
		vec2 vel = (fl.rg - 0.5) * 6.0;
		float ph0 = fract(t * 0.4), ph1 = fract(t * 0.4 + 0.5);
		vec2 fb = p / 6.5;
		vec4 fa = texture(wave_tex, fb - vel * ph0 * 2.5 / 6.5);
		vec4 fc = texture(wave_tex, fb - vel * ph1 * 2.5 / 6.5 + vec2(0.37, 0.61));
		s3 = mix(fa, fc, abs(ph0 * 2.0 - 1.0));
		s2 = mix(s2, s3, river * 0.85);
	}
	vec4 mac = texture(look_noise, p / 430.0 + vec2(t * 0.0011, t * 0.0007));
	float ma = smoothstep(0.25, 0.75, mac.r), mb = smoothstep(0.3, 0.7, mac.g);
	float far_k = smoothstep(70.0, 360.0, dist) * (1.0 - cm);
	vec2 g = ((s1.rg - 0.5) * 0.7 * (0.55 + 0.9 * ma) + (s2.rg - 0.5) * 0.42 * (1.0 - 0.55 * cm) * (1.35 - 0.7 * mb * ma)
		+ (s4.rg - 0.5) * 0.55 * (0.4 + 0.6 * mb)) * 2.0 * mix(1.0, 0.45, far_k);
	g *= 1.2 * mix(1.0, 0.25, cm) * mix(0.3, 1.0, smoothstep(0.3, 4.0, depth)) * amp_d * (1.0 - river * 0.4 + sea_k * 0.25);
	g *= mix(1.0, clamp(0.11 + 0.17 * ma + 0.16 * mv_weather.x, 0.0, 1.0), basin);   // the basin is sheltered
	// Calm the painted high frequencies, especially around a low camera.
	vec3 breaker = w_breaker(p, t);
	float fetch = (1.0 - cm) * (1.0 - river) * smoothstep(0.45, 5.0, depth);
	float near_sea = 1.0 - smoothstep(72.0, 310.0, dist);
	g *= 1.0 - fetch * (0.41 + 0.17 * near_sea);
	g += (w_swell(p, t) * sea_k + breaker.yz * fetch) * near_sea * 1.12;
	// Short capillaries run across the large ridges and fade before aliasing.
	vec2 comb = vec2(dot(p, vec2(2.72, 6.21)), dot(p, vec2(4.44, 1.26))) - t * vec2(8.15, 6.72);
	vec2 ripple = cos(comb + vec2(2.7 * s1.b, 4.1 * s2.b));
	g += (vec2(0.37, 0.93) * ripple.x + vec2(0.96, 0.27) * ripple.y)
		* (0.007 + 0.011 * ma) * (1.0 - smoothstep(9.0, 46.0, dist)) * (1.0 - cm * 0.87);
	// Capillary slope in screen space breaks the far reflection into short
	// dashes. A filtered wave octave holds up at near-horizontal angles.
	float offshore = fetch * (1.0 - smoothstep(560.0, 1700.0, dist));
	vec2 chop = vec2(p.x*0.13 + p.y*0.08, p.y*0.55 - p.x*0.27);
	float chop_width = max(length(dFdx(chop)), length(dFdy(chop)));
	float shimmer = (texture(look_noise, chop*0.21 + vec2(t*0.013, -t*0.061)).g - 0.5)
		* (1.0 - smoothstep(1.0, 6.0, chop_width));
	// showers: rings on the surface near the camera (mv_weather.x, systems/weather)
	// In light air the long swells still lift the sea, but the near surface
	// reflects a continuous band of clouds. Keep rain and the pressure wake sharp.
	float stillness = (1.0 - smoothstep(0.20, 1.15, mv_wind.z)) * (1.0 - mv_weather.x)
		* (1.0 - smoothstep(18.0, 130.0, dist)) * (1.0 - river);
	g *= 1.0 - 0.80 * stillness;
	float rain_s = 0.0;
	if (mv_weather.x > 0.01 && dist < 50.0) rain_s = rain_rings(p, t, g) * mv_weather.x * (1.0 - smoothstep(25.0, 50.0, dist));
	// ripples and wake rings (web wRip: foam on their crests, a glow at night)
	float rip = rain_s * 0.6;
	if (ring_time > -90.0 && dist < 160.0) {
		for (int i = 0; i < 12; i++) rip += w_ring(p, ripples[i], 2.4, 2.6, 0.12, g);
		if (ring_wakes) for (int i = 0; i < 24; i++) rip += 0.8 * w_ring(p, wake_rings[i], 1.5, 2.6, 0.09, g);
	}
	// the broom's pressure waves: height, slopes and froth follow the free surface, after lift-off too (web glsl.js)
	vec4 pr = vec4(0.0);   // height, dh/dx, dh/dz, froth
	if (press_rect.z > 0.0) {
		vec2 uvP = (p - press_rect.xy) * press_rect.z + press_rect.w;
		if (all(greaterThanEqual(uvP, vec2(press_rect.w))) && all(lessThanEqual(uvP, vec2(1.0 - press_rect.w)))) {
			vec2 tx = vec2(press_rect.w * 2.0, 0.0);
			vec4 c0 = textureLod(press_tex, uvP, 0.0);
			float sx = textureLod(press_tex, uvP + tx, 0.0).r - textureLod(press_tex, uvP - tx, 0.0).r;
			float sz = textureLod(press_tex, uvP + tx.yx, 0.0).r - textureLod(press_tex, uvP - tx.yx, 0.0).r;
			pr = vec4(c0.r, vec2(sx, sz) / (2.0 * press_cell), c0.b) * smoothstep(0.04, 0.8, depth);   // the web's wet mask
		}
	}
	g += pr.yz;
	float pmask = smoothstep(0.016, 0.23, max(abs(pr.x), length(pr.yz) * 0.76));
	float facet = clamp(dot(pr.yz, normalize(-mv_sun_dir.xz + vec2(0.0001))) * 1.65 + pr.x * 0.52, -0.84, 0.85);
	// the steep shoulder: a sky-facing lip and a darker opposite face
	float bank_face = (0.21 * smoothstep(0.025, 0.16, pr.x) - 0.16 * smoothstep(0.035, 0.21, -pr.x)) * smoothstep(0.025, 0.17, length(pr.yz));
	float flight_foam = 0.0;
	if (pmask > 0.001) {
		vec2 fq = p + pr.yz * 0.45;
		// capillary ripples over the big wave face break up the reflected sky
		vec2 capil = texture(wave_tex, fq * 0.24 + vec2(0.045 * t, -0.064 * t)).rg - 0.5;
		float rough_lip = smoothstep(0.015, 0.18, pr.x) * pmask;
		g += capil * 0.085 * rough_lip;
		facet += rough_lip * 0.09 * dot(capil, vec2(0.8, -0.6));
		float islands = w_noise(fq * 1.43 + vec2(0.23 * t, -0.19 * t));
		float grain = w_noise(fq * 5.4 + vec2(-0.19 * t, 0.16 * t));
		float filament = 1.0 - smoothstep(0.035, 0.16, abs(grain - 0.52));
		float plip = smoothstep(0.070, 0.29, pr.x);
		// thin bubble filaments and specks over part of each breaking crest; the rest keeps its glassy colour
		flight_foam = plip * smoothstep(0.045, 0.32, pr.w + 0.18 * plip) * smoothstep(0.45, 0.71, islands + 0.09 * grain)
			* (0.37 * filament + 0.19 * smoothstep(0.70, 0.92, grain));
	}
	vec3 nw = normalize(vec3(-g.x, 1.0, -g.y));

	// ---- body colour by depth and land
	float bay = clear_bay.w > 0.0 ? 1.0 - smoothstep(0.82, 1.12, length((v_wp.xz - clear_bay.xy) / clear_bay.zw)) : 0.0;
	vec3 shallow = lin(vec3(0.384, 0.910, 0.831)) * sun_w + lin(vec3(0.957, 0.722, 0.565)) * dusk + lin(vec3(0.086, 0.290, 0.384)) * night;
	vec3 mid = lin(vec3(0.102, 0.675, 0.800)) * sun_w + lin(vec3(0.737, 0.455, 0.565)) * dusk + lin(vec3(0.047, 0.173, 0.275)) * night;
	vec3 deep = lin(vec3(0.063, 0.322, 0.557)) * sun_w + lin(vec3(0.333, 0.220, 0.455)) * dusk + lin(vec3(0.016, 0.055, 0.133)) * night;
	shallow = mix(shallow, lin(vec3(0.298, 0.776, 0.620)), basin * 0.86);
	mid = mix(mid, lin(vec3(0.075, 0.561, 0.576)), basin * 0.79);
	deep = mix(deep, lin(vec3(0.071, 0.337, 0.455)), basin * 0.88);
	shallow = mix(shallow, lin(vec3(0.3, 0.86, 0.76)), bay * sun_w);
	mid = mix(mid, lin(vec3(0.04, 0.53, 0.56)), bay * sun_w);
	deep = mix(deep, lin(vec3(0.02, 0.27, 0.33)), bay * sun_w);
	float wb1 = texture(look_noise, p / 83.0 + vec2(t * 0.003, t * 0.002)).b;
	// r19: in a sunny place the clear turquoise reaches further out from the shore (the shallows to ~6 m of depth, the
	// deep blue from ~5 m, full by ~24 m; 3.5 / 3 / 14 m before)
	float tq = mix(1.0 + 0.7 * sun_w, 0.75, bay);   // the bay: turquoise only over the shelves round the feet
	vec3 base = mix(shallow, mid, smoothstep(0.3, 3.5 * tq, depth));
	base = mix(base, deep, smoothstep(3.0 * tq, 14.0 * tq, depth + (wb1 - 0.5) * 3.0));
	base *= (0.9 + 0.2 * wb1) * (0.94 + 0.12 * ma * sea_k);   // choppy patches a touch lighter
	base *= 1.0 + 0.36 * facet - 0.20 * smoothstep(0.035, 0.49, -pr.x);
	base += vec3(0.030, 0.105, 0.12) * smoothstep(0.045, 0.36, pr.x) * (1.0 - 0.78 * night);
	// Subsurface scattering on the sun-facing lip, jade in the shallows,
	// broken by broad patches of deeper water on the shelf.
	float rolls = smoothstep(0.025, 0.092, breaker.x + (s4.b - 0.5) * 0.042) * fetch * near_sea;
	float blue = smoothstep(0.28, 0.78, wb1 * 0.58 + 0.42 * mb);
	base = mix(base, mix(vec3(0.019, 0.208, 0.424), vec3(0.021, 0.481, 0.519), blue),
		fetch * sun_w * (0.36 + 0.36 * (1.0 - sea_k)));
	base += vec3(0.014, 0.133, 0.128) * rolls * sun_w * mv_light.w;
	// optical path: see-through shallows, opaque in the deep and at grazing angles
	float a0 = 1.0 - exp(-thick * mix(0.42, 0.62, night)) * (1.0 - smoothstep(0.0, 1.0, dist / 700.0));
	a0 = clamp(a0 + 0.06, 0.0, 1.0);
	// ---- foam: shore lip, swash lines rolling in, fringe, whitecaps, wake trail
	float wn = texture(look_noise, p / 7.0 + vec2(t * 0.02, -t * 0.013)).g;
	float wn2 = texture(look_noise, p / 19.0 - vec2(t * 0.008, 0.0)).r;
	float lip = (1.0 - smoothstep(0.08, 0.24 + wn * 0.3, depth)) * smoothstep(0.0, 0.05, depth);
	float fringe = (1.0 - smoothstep(0.2, 1.1 + wn2 * 0.6, depth)) * smoothstep(0.45, 0.7, wn * 0.7 + wn2 * 0.5);
	float swash = fract(depth * mix(0.75, 1.4, cm) - t * mix(0.3, 0.12, cm) + wn2 * 0.7);
	float line = smoothstep(0.76, 0.86, swash) * (1.0 - smoothstep(0.88, 0.99, swash));
	line *= (1.0 - smoothstep(0.6, 2.4, depth)) * smoothstep(0.3, 0.55, wn + 0.15) * mix(1.0, 0.5, cm);
	float streak = smoothstep(0.5, 0.85, s3.b) * river * smoothstep(0.9, 2.2, speed);   // current streaks (web wStreak)
	// Make the flow readable between the bank and the mirror. Use the same two-phase
	// advected wave as the current so the light moves with the floating pieces.
	float stream = river * smoothstep(0.32, 1.9, speed) * (1.0 - smoothstep(42.0, 155.0, dist));
	float trail_light = smoothstep(0.50, 0.72, s3.b + (wn - 0.5) * 0.18);
	base = mix(base, base * vec3(0.83, 0.99, 1.12) + vec3(0.032, 0.105, 0.110) * trail_light,
		stream * sun_w * (1.0 - smoothstep(4.5, 9.0, depth)));
	// A thin moving rim interrupted by the curl of wavelets, with pockets of clear shallows.
	float shallows = 1.0 - smoothstep(14.0, 80.0, dist);
	float breaks = smoothstep(0.36, 0.59, 0.48 * wn + 0.26 * wn2 + 0.26 * s1.b);
	lip *= mix(1.0, 0.32 + 0.68 * breaks, shallows * smoothstep(0.04, 0.16, depth));
	line *= mix(1.0, 0.17 + 0.83 * breaks, shallows);
	fringe *= mix(1.0, 0.27 + 0.51 * breaks, shallows);
	float cap = smoothstep(0.72, 0.95, s1.b * 0.55 + s2.b * 0.6 + (ma - 0.5) * 0.25) * sea_k * 0.55 * amp_d;
	// the foam the broom leaves on its track (web glsl.js trail): fresh churn, then lace, then flecks; far off the lace
	// would shimmer below a pixel, so it settles into its mean cover
	float fresh = 0.0;
	for (int i = 0; i < 32; i++) {
		if (i >= wake_count) break;
		vec4 w = wake[i];
		float d = length(p - w.xz);
		float r = 0.6 + (1.0 - w.w) * 2.2;
		fresh = max(fresh, w.w * (1.0 - smoothstep(r * 0.4, r, d + (wn - 0.5) * 0.6)));
	}
	fresh *= 0.55;   // (the broom's own points, without systems/wake)
	// the broom's trail: the freshness the wake map holds (systems/wake, web wake-field.js sweep: a churned track right
	// under the brush, the surface torn where the vortices sweep over it, fading as exp(-age / 9 s)), read as the web's
	// water reads its copy (render/wake.gdshaderinc mv_wake_foam)
	fresh = max(fresh, mv_wake_foam(p));
	fresh = max(fresh, pr.w * 0.85);   // + the whitewater just behind the brush
	float trail = 0.0;
	if (fresh > 0.012 && dist < 260.0) {
		vec2 fuv = p * 0.9 + vec2(0.05 * t, -0.04 * t);
		float lump = w_noise(fuv * 0.55);
		float lace = 1.0 - smoothstep(0.07, 0.25, abs(w_noise(fuv * 1.25 + 3.1) - 0.5));
		float churn = smoothstep(0.30, 0.66, fresh + 0.28 * (lump - 0.5));
		float lace_k = smoothstep(0.06, 0.42, fresh) * (0.85 * lace + 0.4 * smoothstep(0.58, 0.82, lump));
		float fleck = smoothstep(0.02, 0.12, fresh) * smoothstep(0.78, 0.9, w_noise(fuv * 2.9 - 1.7));
		trail = clamp(max(churn, max(lace_k, fleck)), 0.0, 1.0);
		trail = mix(trail, smoothstep(0.04, 0.5, fresh) * 0.8, smoothstep(18.0, 70.0, dist)) * (1.0 - smoothstep(130.0, 260.0, dist));
	}
	float foam = clamp(max(max(lip, line), max(max(streak * 0.75, cap), fringe * 0.42)) + rip * 0.55, 0.0, 1.0) * (1.0 - smoothstep(250.0, 900.0, dist) * 0.7);
	flight_foam = max(flight_foam, trail);
	// Break the solid chalk contours into a rolling ribbon with receding
	// foam. The cap and the optical highlight travel with the displaced crest.
	float white = rolls * smoothstep(0.44, 0.76, 0.62 * wn + 0.38 * s2.b);
	float net_k = 0.0;
	if (dist < 53.0 && (depth < 2.65 || flight_foam > 0.03 || white > 0.1)) {
		vec2 drift = vec2(0.11, 0.06) + (fl.rg - 0.5) * river * 0.08;
		vec2 curl = p - t * vec2(0.11, 0.06) - (drift - vec2(0.11, 0.06)) * sin(t) * 3.0;
		curl += s2.rg * 0.26 + vec2(wn2, wn) * 0.45;
		vec2 cell = w_cells(curl * 3.3);
		float web = 1.0 - smoothstep(0.018, 0.113, cell.x);
		float beads = 1.0 - smoothstep(0.022, 0.084, cell.y);
		float detail = 1.0 - smoothstep(11.0, 51.0, dist);
		float roll = sin(depth * 5.6 + t * 1.68 + 2.9 * wn + 1.65 * wn2);
		float runup = smoothstep(0.67, 0.98, roll) * (1.0 - smoothstep(0.44, 2.65, depth))
			* smoothstep(0.08, 0.29, depth) * (1.0 - cm * 0.84) * breaks;
		net_k = max(web, beads) * detail;
		float torn = mix(0.21, 1.0, max(web, beads));
		foam *= mix(1.0, torn, detail * smoothstep(0.064, 0.31, depth) * 0.82);
		foam = max(foam, runup * detail * (0.13 + 0.53 * torn));
		flight_foam *= mix(1.0, 0.55 + 0.45 * web, detail * (1.0 - flight_foam));
	}
	foam = max(foam, white * (0.25 + 0.48 * net_k) * near_sea);
	// A quiet bank has eddies and glimpses of the wet riverbed. Break
	// the continuous white contour even where the bank rises steeply.
	float bank = river * (1.0 - smoothstep(0.27, 1.32, depth));
	float pocket = smoothstep(0.54, 0.74, 0.48 * wn + 0.27 * wn2 + 0.25 * s3.b);
	foam *= mix(1.0, 0.048 + 0.42 * pocket + 0.21 * net_k, bank);
	foam = max(foam, bank * rip * 0.55);
	float core = smoothstep(0.45, 0.7, max(foam, flight_foam));
	vec3 foam_hi = vec3(1.0) * sun_w + lin(vec3(1.0, 0.902, 0.824)) * dusk + lin(vec3(0.416, 0.604, 0.714)) * night;
	vec3 foam_lo = lin(vec3(0.749, 0.910, 0.941)) * sun_w + lin(vec3(0.910, 0.722, 0.753)) * dusk + lin(vec3(0.180, 0.353, 0.471)) * night;
	vec3 foam_c = mix(foam_lo, foam_hi, core);
	float foam_a = max(smoothstep(0.08, 0.4, foam), flight_foam * 0.92);
	vec3 body = mix(base, foam_c, foam_a);
	a0 = max(a0, foam_a);

	// ---- reflection: fresnel; the sky along the reflected ray, the mirror's land, trees and people over it
	float cs = clamp(dot(-view, nw), 0.0, 1.0);
	float F = 0.02 + 0.98 * pow(1.0 - cs, 5.0);
	F = clamp(mix(0.14 + 0.11 * cm - 0.07 * bay, 0.96, F), 0.0, 0.96) * (1.0 - foam_a);
	// At low angles preserve some ocean colour through the overcast sky.
	F = mix(F, max(F, 0.67 * (1.0 - foam_a) * smoothstep(0.18, 2.4, depth)), stillness);
	F *= 1.0 - (1.0 - stillness * 0.85) * (0.22 + 0.08 * blue) * fetch * sun_w * (0.57 + 0.43 * near_sea);
	vec3 R = reflect(view, nw);
	R.y = abs(R.y) + 0.002;
	R = normalize(R);
	vec3 sky = mix(hor_col, zen_col, pow(clamp(R.y, 0.0, 1.0), 0.6));
	sky = mix(sky, mv_fog_col, exp(-R.y * 16.0) * 0.45);
	// the sky probe along R (clouds, the sun's glow), the analytic dome at its edges
	if (sky_k > 0.0) {
		vec4 pc = sky_vp * vec4(R, 0.0);
		if (pc.w > 1e-4) {
			vec2 pu = pc.xy / pc.w * vec2(0.5, -0.5) + 0.5;
			vec2 pe = min(pu, 1.0 - pu);
			sky = mix(sky, w_view_light(textureLod(sky_tex, clamp(pu, 0.002, 0.998), 0.0).rgb), sky_k * smoothstep(0.0, 0.04, min(pe.x, pe.y)));
		}
	}
	// the view's own sky along R where it is on screen (clouds, the sun's glow; web wSkyLow): the sky pixel there, or
	// land further than 200 m; off screen or behind nearer things, the analytic dome
	vec4 cl = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(R, 0.0));
	if (cl.w > 1e-4) {
		vec2 su = clamp(cl.xy / cl.w * 0.5 + 0.5, vec2(0.003), vec2(0.997));
		vec4 hp = INV_PROJECTION_MATRIX * vec4(su * 2.0 - 1.0, 0.5, 1.0);
		vec3 sdir = normalize((INV_VIEW_MATRIX * vec4(hp.xyz / hp.w, 0.0)).xyz);
		float e = smoothstep(0.82, 0.97, dot(sdir, R)) * smoothstep(0.0, 0.06, sdir.y);
		if (e > 0.001) {
			float zs = texture(depth_tex, su).r;
			vec4 sp = INV_PROJECTION_MATRIX * vec4(su * 2.0 - 1.0, mv_clip_depth(zs), 1.0);
			e *= zs <= 0.0 ? 1.0 : smoothstep(200.0, 320.0, -sp.z / sp.w);
			// web: x 0.82, fading out as the camera climbs 12-55 m (from high up the probe's sky does the job)
			sky = mix(sky, w_view_light(textureLod(screen_tex, su, 0.0).rgb), e * 0.82 * (1.0 - smoothstep(12.0, 55.0, abs(cam.y))));
		}
	}
	vec3 refl = sky;
	float open = 1.0;   // how much of the reflection is sky (glints and the far-sea bands ride on it)
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if (mirror_k > 0.001) {
		// the plane point projected into the reflected camera's picture, bent by the waves more with distance (calm
		// and readable at her feet; web water/glsl.js wReflTex)
		// (web: the plane point at the pressure waves' height, not the swell's: wP.x, vPressure.x, wP.z)
		vec4 rp = mirror_vp * vec4(v_wp.x, pr.x, v_wp.z, 1.0);
		vec4 flat_ray = mirror_vp * vec4(view.x, -view.y, view.z, 0.0);
		rp = mix(rp, flat_ray * dist, stillness);
		vec2 ru = rp.xy / max(rp.w, 1e-4) * vec2(0.5, -0.5) + 0.5;
		// the offsets move the sample the web's way on screen: both mirrors' pictures are left-right flipped (a proper
		// rotation, mirror.gd / web reflect.js), but this one's v runs down where the web's runs up
		ru += vec2(g.x, -g.y * 0.64) * mix(0.018, 0.008, cm) * (0.4 + 0.6 * amp_d) * mix(0.35, 1.0, smoothstep(3.0, 28.0, dist));
		// the pressure waves' slopes bend the reflected ray (web bentRay)
		vec3 bent = (VIEW_MATRIX * vec4(pr.y, 0.0, pr.z, 0.0)).xyz;
		ru += vec2(bent.x, bent.z) * 0.023;
		// Resolve the near bank in long, gently broken strokes. Keep the chop offshore.
		float chop_k = mix(0.18, 0.76, smoothstep(8.0, 105.0, dist)) * (1.0 - 0.74 * stillness);
		ru += offshore * chop_k * vec2(0.026 * shimmer, 0.113 * shimmer + 0.035 * (s4.r - 0.5));
		vec2 edge = min(ru, 1.0 - ru);
		vec4 m4 = textureLod(mirror_tex, clamp(ru, 0.001, 0.999), 0.0);
		// alpha: where land, trees or people stand (the mirror clears to 0 and draws no sky)
		float cover = mirror_k * smoothstep(-0.002, 0.008, min(edge.x, edge.y)) * step(0.001, rp.w) * clamp(m4.a, 0.0, 1.0);
		vec3 m = m4.rgb / max(m4.a, 0.008);
		// the mirror's clip fog (under the plane) carries a marker colour: take it out, show the sky there
		float mk = clamp((min(m.r, m.b) - m.g) / MIRROR_MARK, 0.0, 1.0);
		m = max((m - vec3(MIRROR_MARK, 0.0, MIRROR_MARK) * mk) / max(1.0 - mk, 0.02), vec3(0.0));
		cover *= 1.0 - mk;
		// From above, read through the water. A near-horizontal view
		// still picks up the entire bank. Do not dim the rider tile.
		float overhead = smoothstep(14.0, 76.0, cam.y - v_wp.y) * smoothstep(0.09, 0.49, -view.y);
		cover *= 1.0 - 0.82 * overhead;
		cover *= 1.0 - fetch * chop_k * (0.32 + 0.44 * smoothstep(0.02,0.22,abs(shimmer)));
		refl = mix(sky, m, cover);
		open = 1.0 - cover;
		// a broad directional fill keeps the shore and the rider whole across the waves (web: wF up to 0.38)
		float floor_f = (0.52 + 0.10 * cm - 0.20 * bay) * (1.0 - 0.77 * overhead);
		F = mix(F, max(F, floor_f), cover * (1.0 - foam_a));
	}
#endif
	refl *= 1.0 + 0.34 * facet + bank_face;
	refl += vec3(0.014, 0.037, 0.040) * max(0.0, bank_face) * (1.0 - 0.8 * night);
	refl = mix(refl, hor_col, 0.19 * max(0.0, facet));
	F = mix(F, min(F, 0.68), pmask * open * 0.85);
	// painted far sea: long soft bands across the view (brighter crests catching the sky, darker troughs)
	if (far_k > 0.001) {
		vec2 vd = vec2(0.966, 0.259);   // world locked, never rotates with the camera
		vec2 bq = vec2(dot(p, vec2(-vd.y, vd.x)) / 340.0, dot(p, vd) / 34.0);
		float band = texture(look_noise, bq + vec2(t * 0.0009, -t * 0.006)).r * 0.65 + texture(look_noise, bq * vec2(2.3, 2.9) + vec2(0.31, t * 0.011)).g * 0.35;
		band = smoothstep(0.3, 0.75, band);
		refl = mix(refl, refl * (0.91 + 0.17 * band) + hor_col * 0.028 * band, far_k * open);
		F = mix(F, clamp(F * (0.92 + 0.16 * band), 0.0, 0.96), far_k);
	}
	// Crests catch the cool sky between the darker, broken reflections
	// of the headlands. Retain the calm planar mirror in the lakes.
	refl = mix(refl, mix(refl * vec3(0.72,0.93,1.0), hor_col, 0.18 + 0.31 * abs(shimmer)), fetch * sun_w * (1.0 - 0.76 * stillness));
	F *= 1.0 - 0.11 * sun_w * fetch * (1.0 - stillness);
	vec3 X = refl * F;
	// sun: broad glitter path + crisp glints on the crests
	vec3 sun_c = mv_sun_col / 3.45;
	float sun_vis = (1.0 - mv_sky.x) * mv_light.w;
	float sd = max(dot(R, mv_sun_dir), 0.0);
	float crest = smoothstep(0.35, 0.85, s2.b + s1.b * 0.5);
	float glint = pow(sd, 980.0) * 7.0 + pow(sd, 165.0) * 0.95 * crest + pow(sd, 22.0) * 0.12;
	X += sun_c * glint * sun_vis * open * (1.0 - foam_a) * (0.35 + 0.65 * amp_d + cm * 0.4);
	// Broken flat highlights complement the tight reflected sun, fading before they alias.
	float flecks = (1.0 - 0.78 * stillness) * smoothstep(0.70, 0.86, 0.65 * s1.b + 0.35 * s2.b + 0.11 * trail_light);
	X += sun_c * (0.21 + 0.52 * sd) * flecks * sun_vis * open * shallows * (1.0 - foam_a);
	float points = smoothstep(0.77, 0.96, ripple.x * ripple.y) * smoothstep(0.12, 0.7, rolls);
	X += sun_c * (1.4 + 2.4 * sd) * points * open * sun_vis * (1.0 - smoothstep(12.0, 48.0, dist)) * (1.0 - foam_a);
	X += sun_c * sun_vis * offshore * smoothstep(0.27, 0.39, abs(shimmer))
		* (0.12 + 0.55 * sd * sd) * (1.0 - foam_a);
	X += sky * rain_s * 0.25 * (1.0 - foam_a);
	X += foam_c * trail * 0.62 * (1.0 - 0.8 * night);   // churned white water holds its own against a bright mirror
	// the night Moon's path on the water (render/sky.gdshader's Moon)
	float moon_k = mv_moon_k();
	if (moon_k > 0.001) {
		float mg = max(dot(R, mv_moon.xyz), 0.0);
		X += vec3(0.74, 0.82, 1.0) * (pow(mg, 900.0) * 7.0 + pow(mg, 90.0) * 0.35) * moon_k * open * (1.0 - foam_a) * mv_light.w;
	}
	// the eclipse: the golden ring mirrored off a calmer copy of the surface, the lunar disc dimming the sky behind it
	// (web water/glsl.js wRingK; ring radius = the sun's angular radius x 1.02)
	float ring_k = smoothstep(0.86, 0.995, mv_moon.w);
	if (ring_k > 0.001) {
		const float RING_R = 0.0255;
		vec3 nc = normalize(mix(vec3(0.0, 1.0, 0.0), nw, mix(0.22, 0.09, cm)));
		vec3 rc = reflect(view, nc);
		float ang = acos(clamp(dot(rc, mv_sun_dir), -1.0, 1.0));
		float rw = max(0.0035 + dist * 0.000019, fwidth(ang) * 0.85);
		float rx = (ang - RING_R) / rw;
		float ring = exp(-rx * rx) * 3.2 + exp(-max(ang - RING_R, 0.0) / 0.05) * smoothstep(RING_R * 0.6, RING_R, ang) * 0.12;
		float path = pow(max(dot(R, mv_sun_dir), 0.0), 70.0);
		float spark = smoothstep(0.55, 0.9, s2.b) * (0.6 + 0.4 * sin(t * 3.0 + s1.b * 20.0));
		float halo = exp(-ang / 0.16) * 0.07;
		float lunar = (1.0 - smoothstep(RING_R - rw, RING_R + rw, ang)) * ring_k * open;
		X *= 1.0 - 0.87 * lunar;
		X += vec3(1.0, 0.527, 0.122) * (ring + path * (0.16 + spark * mix(2.2, 0.6, max(calm, basin))) * (1.0 - lunar) + halo) * ring_k * open * (1.0 - foam_a * 0.8);
	}
	// caustics on the shallow bed (seen through the water), day and dusk
	float ck = (1.0 - smoothstep(0.3, 4.5, depth)) * smoothstep(0.02, 0.2, depth) * (1.0 - night) * (1.0 - foam_a) * sun_vis;
	if (refraction && ck > 0.001 && dist < 120.0) {
		// Reconstruct the receiver. Sliding the camera no longer drags the
		// caustics over a fixed riverbed or a submerged pier support.
		vec3 bed_wp = (INV_VIEW_MATRIX * vec4(vb.xyz / vb.w, 1.0)).xyz;
		vec2 cu = bed_wp.xz + mv_sun_dir.xz * (depth * 0.52) + g * depth * 0.48;
		float c1 = texture(wave_tex, cu / 6.3 + vec2(t * 0.021, t * 0.013)).a;
		float c2 = texture(wave_tex, mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * cu / 4.9 - vec2(t * 0.016, -t * 0.011)).a;
		float c = pow(clamp(c1 * c2 * 1.6 + max(c1, c2) * 0.25, 0.0, 2.0), 1.3);
		if (dist < 39.0) {
			vec2 q = cu * 1.61 + 0.25 * sin(cu.yx * 3.22 + vec2(0.92, -0.76) * t);
			float ray = 1.0 - smoothstep(0.0, 0.079, w_cells(q + 0.18 * cos(q.yx - t)).x);
			c = mix(c, ray * (0.43 + 0.85 * c2) + 0.22 * c, 0.87 * (1.0 - smoothstep(13.0, 39.0, dist)));
		}
		X += sun_c * c * ck * 0.87 * (1.0 - a0) * (1.0 - F) * (1.0 - smoothstep(60.0, 120.0, dist));
	}
	// night: glowing motes drifting at two depths (parallax), faint glowing ripple lines, lit foam
	if (night > 0.01) {
		float mo = 0.0;
		for (int L = 0; L < 2; L++) {
			float dl = 0.5 + float(L) * 1.1;
			if (depth > dl) {
				vec2 q = (p + view.xz / max(-view.y, 0.2) * dl + vec2(t * 0.06, t * 0.04) * (1.0 + float(L))) / 1.7;
				vec2 c = floor(q), f = fract(q) - 0.5;
				float h = w_hash(c + float(L) * 31.0);
				vec2 off = vec2(fract(h * 13.7), fract(h * 29.3)) - 0.5;
				float d = length(f - off * 0.6);
				mo += step(0.78, h) * exp(-d * d / 0.0035) * (0.55 + 0.45 * sin(t * (1.5 + h * 3.0) + h * 40.0)) / (1.0 + float(L));
			}
		}
		float gl = smoothstep(0.62, 0.92, s2.b) * smoothstep(0.4, 0.7, wn2) * 0.10;
		float shore_glow = 1.0 - smoothstep(0.5, 6.0, depth);
		X += (lin(vec3(0.435, 0.953, 1.0)) * (gl * (0.5 + shore_glow) + mo * 0.9 * (1.0 - F)) + lin(vec3(1.0, 0.851, 0.541)) * mo * 0.25) * night * (1.0 - smoothstep(60.0, 500.0, dist));
		X += lin(vec3(0.561, 0.965, 1.0)) * rip * night * 1.2;   // web 0x8ff6ff
		X += foam_c * foam_a * night * 0.14;
	}
	// refraction: the bed from the screen, bent by the waves in proportion to the thickness, tinted by the shallows
	vec3 bed = vec3(0.0);
	float bed_k = 0.0;
	if (refraction) {
		vec2 off = (VIEW_MATRIX * vec4(nw, 0.0)).xz * 0.05 / (1.0 + surf_z * 0.03) * smoothstep(0.0, 1.2, thick) * mix(1.0, 0.45, cm);
		vec2 su = clamp(SCREEN_UV + off, vec2(0.001), vec2(0.999));
		// Reject bent rays that crossed a foreground silhouette, e.g. a
		// boot above the wake. Avoid sampling that object as the seabed.
		if (a0 < 0.994) {
			vec4 test = INV_PROJECTION_MATRIX * vec4(su * 2.0 - 1.0, mv_clip_depth(textureLod(depth_tex, su, 0.0).r), 1.0);
			su = mix(SCREEN_UV, su, smoothstep(0.015, 0.17, -test.z / test.w - surf_z));
		}
		bed = w_view_light(textureLod(screen_tex, su, 0.0).rgb);
		float tm = max(max(shallow.r, shallow.g), max(shallow.b, 1e-3));
		bed *= mix(vec3(1.0), shallow / tm, 0.4 * smoothstep(0.0, 1.5, thick));
		bed_k = 1.0;
	}
	// A plane mirror reflects the viewing ray, even when the sea mesh is lifted by
	// the swell. A few millimetres of moving ripple keep the image in the water.
	if (rider_k > 0.001 && view.y < -0.0001) {
		vec4 ray = rider_ray * vec4(view.x, -view.y, view.z, 0.0);
		vec2 uv = ray.xy / max(ray.w, 0.0001) * vec2(0.5, -0.5) + 0.5;
		if (ray.w > 0.0 && all(lessThan(abs(uv - 0.5), vec2(0.5)))) {
			vec2 wobble = vec2(g.x, -g.y) * 0.009 + vec2(0.002, 0.007) * shimmer * offshore;
			uv += wobble * (1.0 - 0.58 * cm + 0.65 * mv_weather.x);
			vec4 rider = textureLod(rider_tex, uv, 0.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
			// Undo premultiplication before decoding the translucent edge.
			rider.rgb = w_view_light(rider.rgb / max(rider.a, 0.00392)) * rider.a;
#endif
			// The tile is premultiplied. Keep the white wake, bright spray and rain on top.
			float gloss = rider_k * (0.94 - 0.10 * mv_weather.x) * (1.0 - 0.52 * foam_a - 0.18 * pmask);
			float mask = gloss * rider.a;
			F = mix(F, 1.0, mask);
			X = X * (1.0 - mask) + gloss * rider.rgb * vec3(0.87, 0.94, 1.0);
		}
	}
	X = min(X, vec3(60.0));
	ALBEDO = body * (1.0 - F) * mix(1.0, a0, bed_k);   // web: (1 - F) * (a * body + (1 - a) * bed) + X
	EMISSION = X + bed * (1.0 - a0) * (1.0 - F) * bed_k;
	ALPHA = mix(max(1.0 - (1.0 - a0) * (1.0 - F), 0.004), 1.0, bed_k) * smoothstep(0.0, 0.1, depth);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ROUGHNESS = 1.0;
	if (debug_view > 0) {
		vec3 dv = debug_view == 6 ? vec3(pr.x * 2.0 + 0.5, length(pr.yz) * 2.0, pr.w) : debug_view == 1 ? refl : debug_view == 2 ? sky : debug_view == 3 ? vec3(F, open, a0) : debug_view == 4 ? nw * 0.5 + 0.5 : body;
		ALBEDO = vec3(0.0);
		EMISSION = dv;
		ALPHA = 1.0;
	}
	ALBEDO = mv_surface_out(ALBEDO);
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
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
		DIFFUSE_LIGHT += (LIGHT_COLOR * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * (0.35 + 0.65 * sh) * 0.6 + mv_ambient(nw, sh, 1.0)) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.4 / PI;
	}
}
