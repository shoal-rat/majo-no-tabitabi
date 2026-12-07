// Grass: port of the web flora/grass.js blades. Rings of MultiMesh PATCHES on world-fixed grids (Look.grass builds
// them): each instance is an S x S m cell holding B curved blades (verts carry the blade root in the cell, UV =
// (side, t), UV2 = (height hash, clump hash), COLOR = (yaw, lean, keep hash, width hash)). Instances must be
// translation-only. The blade stands on the ground height of the baked field (r height, g path m, b river m), so
// one patch mesh fits any terrain; rings hand over by a dithered band around the camera, the last ring shrinks
// away into the terrain's painted grass (same palette, x GRASS_TOP far). Dark cool roots -> light warm tips,
// near tips borrow the turf tone, dusk golds, wind gusts in bands ~140 m apart. Saturation stays at 100 %.
// Where grass does not grow (web grass.js gGround), fed by Look.grass_clear with what lies near the camera (set at
// load, when a water body comes or goes and every 16 m the camera moves): clear_zone boxes / discs (room floors, open
// pool water, the city's box, the crown country's ring, low turf under the flower sea), settle (the web's settlement
// plazas: bare gravel / flagstones, dirt yards with grass islands, wider paths, trimmed turf round the rim) and farm
// (the plots round the hometown: rice hills on the young and ripe plots, bare tilled soil, rows of vegetables).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

#include "res://render/look.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;
uniform bool has_field = false;
uniform vec4 field_rect = vec4(-2560.0, -2560.0, 5120.0, 5120.0);
uniform float ground_y = 0.0;
uniform vec3 grass_col : source_color = vec3(0.549, 0.812, 0.353);
uniform vec3 grass_dark : source_color = vec3(0.373, 0.682, 0.282);
uniform vec4 ring = vec4(0.0, 13.0, 0.0, 0.0);    // inner m, outer m, inner hand-over band, outer band
uniform float last_ring = 0.0;
uniform float cell = 0.8;                         // patch size m (each cell turns / mirrors the patch by its hash)
uniform float width_k = 1.0;
uniform float height_k = 1.0;
uniform float sway = 1.0;
uniform float water_y = 0.3;                      // no blades on ground below this (sea, ponds)
uniform float path_clear = 1.3;
uniform vec4 clear_zone[32];                      // box (x, z, half x, half z) | disc (x, z, r, -1): Look.grass_clear
uniform vec4 clear_aux[32];                       // (only where the ground lies below, band from m, band to m, inside)
uniform int clear_n = 0;
uniform vec4 settle[8];                           // web gSettle: x, z, r, kind + plaza radius fraction
uniform int settle_n = 0;
uniform vec4 farm = vec4(0.0);                    // web gFarm: village x, z, inner r, outer r (w = 0: no farm near)
uniform sampler2D ground_noise : filter_linear, repeat_enable;   // the bake's terrain noise (web gNoise)
uniform float blade_density = 100.0;              // blades per m2 in this ring (Look.grass)
uniform bool paddy_crops = false;                 // rice hills on the young / ripe plots (Look.PADDY_CROPS)
uniform float paddy_reach = 38.0;                 // rice hills fade out over the last 8 m before this
uniform vec3 land = vec3(1.0, 0.0, 0.0);   // the place's sun / dusk / night weights (web Veil zones), set by the world
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;
varying float v_t;
varying vec3 v_col;

const vec3 GRASS_TOP = vec3(1.07, 1.1, 0.98);
const vec3 VEG_A = vec3(0.0578, 0.2086, 0.0319);  // web 0x447e32, 0x5c9e3e (linear): vegetable rows
const vec3 VEG_B = vec3(0.107, 0.3419, 0.0482);
const vec3 RICE_YOUNG = vec3(0.0908, 0.2918, 0.0742);   // web terrain/ricePlant.js PALETTE (linear)
const vec3 RICE_STEM = vec3(0.4179, 0.3185, 0.0482);
const vec3 RICE_LEAF = vec3(0.4199, 0.3875, 0.0842);    // leaf / leafSun halfway
const vec3 RICE_GRAIN = vec3(0.8632, 0.552, 0.1384);
const vec3 RICE_GRAIN_LIGHT = vec3(0.956, 0.7305, 0.2623);

// web terrain/paddyLayout.js plotGLSL: the farm weight round the hometown and its plot grid
float paddy_farm(vec2 p, float h, float slope, float road, float river, vec4 village, vec2 shrine) {
	float d = distance(p, village.xy);
	if (d <= village.z || d >= 200.0 || h <= 1.4 || h >= 22.0 || road <= 3.5 || river <= 16.0) return 0.0;
	float edge = 11.0 * sin(p.x * 0.031 + p.y * 0.018) + 12.0 * sin(p.y * 0.025 - p.x * 0.011);
	float shoulder = 5.0 * sin(p.y * 0.049 + p.x * 0.026);
	return smoothstep(village.z, village.z + 10.0, d) * (1.0 - smoothstep(village.w - 50.0, village.w, d + edge))
		* (1.0 - smoothstep(0.06, 0.13, slope)) * smoothstep(1.4, 2.2, h) * (1.0 - smoothstep(16.0, 22.0, h))
		* smoothstep(3.5, 6.0, road) * smoothstep(16.0, 22.0, river) * smoothstep(95.0, 125.0, distance(p, shrine) + shoulder);
}
float paddy_seed(vec2 c) {
	vec2 ab = mod(c + vec2(15.0, 29.0), 251.0);
	return mod(ab.x * 43.0 + ab.y * 83.0 + ab.x * ab.y * 7.0, 251.0) / 251.0;
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	// one patch mesh, eight layouts: the cell's hash turns it by quarter turns and mirrors it (no visible rows)
	float ch = fract(sin(dot(floor(origin.xz / cell + 0.5), vec2(12.9898, 78.233))) * 43758.5453);
	float turn = floor(ch * 4.0), flip = step(0.5, fract(ch * 7.13));
	vec2 lr = VERTEX.xz - cell * 0.5;
	lr.x = mix(lr.x, -lr.x, flip);
	lr = turn < 0.5 ? lr : turn < 1.5 ? vec2(-lr.y, lr.x) : turn < 2.5 ? -lr : vec2(lr.y, -lr.x);
	vec2 root = origin.xz + lr + cell * 0.5;
	float t = UV.y, side = UV.x;
	float yaw = COLOR.r * TAU;
	yaw = mix(yaw, PI - yaw, flip) + turn * PI * 0.5;
	float lean_h = COLOR.g, keep_h = fract(COLOR.b + ch * 0.618), width_h = COLOR.a;
	float height_h = fract(UV2.x + ch * 0.37), clump_h = UV2.y > 0.0 ? 0.1 + 0.9 * fract(UV2.y + ch * 0.53) : 0.0;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float d = length(root - cam.xz);
	float keep = step(ring.x + (keep_h - 0.5) * ring.z, d) * step(d, ring.y + (keep_h - 0.5) * ring.w);
	float gh = ground_y, path = 99.0, river = 99.0;
	if (has_field) {
		vec4 f = textureLod(field, (root - field_rect.xy) / field_rect.zw, 0.0);
		gh = f.r; path = f.g; river = f.b;
	}
	// settlements (web gGround): plazas bare (dirt yards keep grass islands toward the rim), paths 0.7 m wider inside,
	// grass a little thinner and shorter, trimmed low for 7 m round a plaza
	float in_set = 0.0, plaza = 0.0, set_kind = 0.0, set_d = 1e5, set_r = 1.0, n3 = 0.5, n4 = 0.5;
	if (settle_n > 0 || farm.w > 0.0) {
		n3 = textureLod(ground_noise, root / 9.1, 0.0).r;
		n4 = textureLod(ground_noise, root / 23.0 + 0.45, 0.0).g;
	}
	for (int i = 0; i < settle_n; i++) {
		vec4 s = settle[i];
		float sd = distance(root, s.xy);
		in_set = max(in_set, 1.0 - smoothstep(s.z * 0.8, s.z, sd));
		float pr = fract(s.w) * s.z;
		float pw = 1.0 - smoothstep(pr - 1.0, pr + 2.5, sd + (n3 - 0.5) * 2.0);
		if (pw > plaza) { plaza = pw; set_kind = floor(s.w); set_d = sd; set_r = pr; }
	}
	float plaza_rim = 1.0 - smoothstep(set_r, set_r + 7.0, set_d);
	float isl = (set_kind == 3.0 || set_kind == 4.0) ? smoothstep(0.62, 0.8, n4 + (n3 - 0.5) * 0.4) * smoothstep(0.45, 1.0, set_d / set_r) : 0.0;
	float path_w = path_clear + 0.7 * in_set;
	float amt = step(water_y, gh) * smoothstep(path_w * 0.5, path_w * 1.5, path + (keep_h - 0.5) * 0.8);
	amt *= (1.0 - plaza * (1.0 - isl * 0.8)) * (1.0 - in_set * 0.08);
	// farm plots round the hometown (web paddyFarm): rice hills on the young and ripe plots, no grass on tilled
	// soil, low rows of leaves on vegetable beds, the meadow thins out toward the plots
	float crop = 0.0, ripe = 0.0, rice_leaf = 0.0;
	vec3 crop_col = VEG_A;
	if (farm.w > 0.0 && has_field) {
		float hx = textureLod(field, (root + vec2(2.0, 0.0) - field_rect.xy) / field_rect.zw, 0.0).r - gh;
		float hz = textureLod(field, (root + vec2(0.0, 2.0) - field_rect.xy) / field_rect.zw, 0.0).r - gh;
		float fw = paddy_farm(root, gh, 1.0 - normalize(vec3(-hx, 2.0, -hz)).y, path, river, farm, farm.xy);
		vec2 q = mat2(vec2(0.94, -0.34), vec2(0.34, 0.94)) * root;
		vec2 cs = vec2(26.0, 17.0);
		vec2 cq = floor(q / cs);
		float r = paddy_seed(cq);
		bool paddy = paddy_crops && (r < 0.32 || (r >= 0.55 && r < 0.8));
		if (fw > 0.5 || (paddy && fw > 0.33)) {
			vec2 fc = fract(q / cs);
			if (paddy) {
				// rice (web terrain/paddies.js): a hill every 0.46 m along rows 0.57 m apart (odd rows shifted), the
				// blades round a hill gather on it as one tussock: young leaves ~0.35 m, ripe stems ~1 m with golden
				// heads and a few leaves, on the hills whose farm weight passes 0.33 + 0.29 (1 - hash) (web cover test);
				// out to 38 m (the web's reaches 60 m: the far tiny leaves cost most), the terrain paints the rows beyond
				ripe = step(0.55, r);
				vec2 lq = fc * cs;
				float u0 = 1.06 + r * 0.12;
				float rn = clamp(floor((lq.x - u0) / 0.57 + 0.5), 0.0, floor((cs.x - 0.9 - u0) / 0.57));
				float odd = mod(rn, 2.0);
				float jn = clamp(floor((lq.y - 0.98) / 0.46 - 0.28 * odd + 0.5), 0.0,
					floor((cs.y - 1.74) / 0.46 - 0.28 * odd));
				float ha = fract(sin(dot(cq * 31.0 + vec2(rn, jn * 1.7), vec2(12.9898, 78.233))) * 43758.5453);
				vec2 hq = cq * cs + vec2(u0 + 0.57 * rn + (ha - 0.5) * 0.09,
					0.98 + (jn + 0.28 * odd) * 0.46 + (fract(ha * 7.31 + 0.17) - 0.5) * 0.16);
				float pick = fract(keep_h * 31.7 + clump_h * 3.1);
				// leaves (stems) per hill by the web's rice detail levels: near < 7.2 m, mid < 21 m, far < 60 m
				float per = d < 7.2 ? mix(10.0, 5.0, ripe) : d < 21.0 ? mix(6.0, 4.0, ripe) : mix(3.0, 2.0, ripe);
				crop = step(pick, per / (blade_density * 0.262)) * step(0.33 + 0.29 * (1.0 - ha), fw)
					* (1.0 - smoothstep(paddy_reach - 8.0, paddy_reach, d));
				rice_leaf = ripe * step(0.6, fract(pick * 13.7));
				root = vec2(0.94 * hq.x - 0.34 * hq.y, 0.34 * hq.x + 0.94 * hq.y) / 0.9992;   // web plotPoint
				root += vec2(cos(yaw), sin(yaw)) * 0.015;
				amt = crop;
				crop_col = ripe > 0.5 ? mix(RICE_STEM, RICE_LEAF, rice_leaf) : RICE_YOUNG;
			} else {
				vec2 e = min(fc, 1.0 - fc) * cs;
				float dike = 1.0 - smoothstep(0.45, 0.85, min(e.x, e.y));
				crop = step(0.8, r);
				amt = crop * step(0.45, 0.5 + 0.5 * sin(q.x * 9.0 + r * 6.0)) * (1.0 - dike * 0.7);
				crop_col = mix(VEG_A, VEG_B, textureLod(ground_noise, root / 57.0 + 0.77, 0.0).b);
			}
		} else {
			amt *= 1.0 - fw * 2.0;
		}
		amt *= 1.0 - smoothstep(0.12, 0.4, fw) * (1.0 - crop);
	}
	// boxes and discs: room floors, pool water (only below its level), the city, the crown ring, the flower sea
	for (int i = 0; i < clear_n; i++) {
		vec4 c = clear_zone[i], a = clear_aux[i];
		vec2 q = abs(root - c.xy);
		float e = c.w < 0.0 ? length(q) - c.z : max(q.x - c.z, q.y - c.w);
		amt *= mix(1.0, mix(a.w, 1.0, smoothstep(a.y, a.z, e)), step(gh, a.x));
	}
	// meadow ribbons of longer leaves over low turf, taller sedges near water (web reach / lane / bh)
	float tall = smoothstep(0.34, 0.7, mv_fbm4(look_noise, root / 37.0 + 0.19));
	float wet = 1.0 - smoothstep(18.0, 33.0, river);
	float reach = mix(mix(0.48, 1.23, tall) + 0.18 * wet + 0.09 * land.y, mix(0.34, mix(0.98, 0.45, rice_leaf), ripe),
		crop);
	float lane = mix(mix(0.2, 1.0, smoothstep(path_w, path_w + 2.5, path) * (1.0 - plaza_rim * 0.5)) * (1.0 - 0.12 * in_set), 1.0, crop);
	float bh = mix((0.6 + 0.42 * height_h * height_h) * (0.78 + 0.44 * clump_h), 0.9 + 0.16 * height_h, crop);
	float shrink = last_ring > 0.5 ? 1.0 - smoothstep(ring.y * 0.55, ring.y, d) : 1.0;
	float len = reach * lane * bh * (1.0 - 0.3 * land.z) * height_k * amt * keep * shrink * smoothstep(0.2, 0.8, d);
	float w = (0.016 + 0.015 * width_h) * width_k * (1.0 + crop) * (1.0 - 0.4 * ripe * (1.0 - rice_leaf));
	vec2 fwd = vec2(cos(yaw), sin(yaw));
	vec2 sidev = vec2(-fwd.y, fwd.x);
	vec2 wd = mv_wind.xy;
	float along = dot(root, wd);
	float gust = 0.5 + 0.5 * sin(along / 140.0 * TAU - TIME * 1.3);
	float flutter = sin(TIME * 2.3 + along * 0.35 + root.x * 0.7) * 0.35 + sin(TIME * 3.7 + root.y * 1.3) * 0.15;
	vec2 bend = wd * (0.35 + 0.65 * gust + flutter) * mv_wind.z * 0.22 * sway;
	float lean = mix(0.12 + 0.38 * lean_h + 0.3 * clump_h * step(0.02, clump_h), (0.15 + 0.45 * lean_h) * 0.9, crop);
	vec2 dsp = (fwd * lean + bend) * len * t * t;
	float dl = length(dsp) / max(len, 0.01);
	vec3 p = vec3(root.x, gh - 0.06, root.y);
	p.xz += sidev * side * w * (1.0 - 0.8 * t) + dsp;
	p.y += t * len * (1.0 - min(0.6, dl * dl * 0.45));
	VERTEX = p - origin;
	v_wp = p;
	v_t = t;
	float far = smoothstep(14.0, 60.0, d);
	NORMAL = normalize(vec3(0.0, 1.0, 0.0) + vec3(fwd.x, 0.0, fwd.y) * 0.35 * t * (1.0 - far) + vec3(bend.x, 0.0, bend.y) * 0.12 * t);
	// colours (web vGCol): the terrain's own grass colour at the root point, cool dark roots, light warm tips
	float n1 = mv_fbm4(look_noise, root / 23.0), nb = mv_fbm4(look_noise, root / 97.0 + 0.71);
	vec3 col = mix(mix(grass_dark, grass_col, smoothstep(0.3, 0.7, n1 * 0.7 + nb * 0.5 - 0.1)), crop_col, crop);
	float w_sun = land.x, w_dusk = land.y;
	vec3 tip = col * mix(vec3(1.04, 1.11, 1.03), vec3(1.31, 1.34, 1.18), clump_h);
	tip *= mix(vec3(1.04, 1.0, 0.92), vec3(0.95, 1.0, 1.06), fract(clump_h * 5.3));
	float cam_dy = cam.y - gh;
	float near_g = (1.0 - smoothstep(25.0, 484.0, d * d + cam_dy * cam_dy)) * w_sun * (1.0 - crop);
	tip = mix(tip, mix(col, vec3(mv_lum(col)), 0.28), 0.64 * near_g);
	float dry = fract(keep_h * 13.7);
	vec3 dusk_tip = dry < 0.45 ? vec3(0.745, 0.456, 0.080) : dry < 0.75 ? vec3(0.631, 0.188, 0.069) : vec3(0.807, 0.631, 0.254);
	tip = mix(tip, dusk_tip, w_dusk * 0.85 * (1.0 - crop));
	vec3 root0 = mix(col * mix(vec3(0.44, 0.57, 0.63), vec3(0.64, 0.72, 0.84), w_sun), col * vec3(0.66, 0.54, 0.44), w_dusk);
	vec3 c = mix(root0, tip, smoothstep(0.0, 1.0, t)) * (0.94 + 0.12 * width_h);
	// ripe rice: the stem turns to a golden head over its top third
	c = mix(c, mix(RICE_GRAIN, RICE_GRAIN_LIGHT, clump_h), smoothstep(0.58, 0.72, t) * ripe * (1.0 - rice_leaf) * crop);
	v_col = mix(c, col * GRASS_TOP * mix(0.98, 1.12, t), far * 0.9 * (1.0 - crop));
}

void fragment() {
	ALBEDO = v_col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
	float ndl = dot(N, L);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float lit = smoothstep(-0.03, 0.09, ndl) * sh;
		float inc = clamp(ndl, 0.0, 1.0);
		DIFFUSE_LIGHT += LIGHT_COLOR * lit * (0.3 + 0.7 * inc) * (0.55 + 0.45 * v_t) / PI;
		float bt = clamp(dot(-V, L), 0.0, 1.0); bt *= bt * bt;
		DIFFUSE_LIGHT += LIGHT_COLOR * 0.3 * (0.25 + bt) * (0.4 + 0.6 * sh) * v_t / PI;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		// web grass: x0.85 on the indirect in cast shadow, darker toward the root
		DIFFUSE_LIGHT += mv_ambient(nw, lit, 1.0) * mix(0.85, 1.0, sh) * (0.6 + 0.4 * v_t) / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.6 / PI;
	}
}
