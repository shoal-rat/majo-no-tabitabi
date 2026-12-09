// Ground: biome colouring from the baked world fields + the shared toon light. Field texture layout = the web's
// terrain data texture as the bake exports it (r height m, g distance to the nearest path m, b distance to the
// nearest river m, a wall mask 0..1), mapped by field_rect (origin x, z, size x, z in metres). Without a field the
// colour comes from height and slope alone. Colours: web core/mats.js PAL (grassSun, grassSunDark, dirt, sand, rock,
// rockDark) and terrain/shader.js GRASS_TOP; steep ground (> ~35 deg) turns to stratified rock.
// Where the grass does not grow the ground carries the web's paint (terrain/shader.js, fed by Look.terrain_ground):
// settle = the settlements (raked gravel rings, flagstone plazas, dirt yards with ruts and leaves, paved lanes 0.7 m
// wider), farm = the plots round the hometown (flooded rice beds, tilled furrows, stubble, vegetable rows, grass
// dikes). Open grass is the web's painted lawn: its detail layers GRASS and CLOVER (terrain/detail.js, the tiles
// tools/look/gen-ground.mjs writes) give combed blade strokes, clover patches, a cavity, a relief normal and flower
// flecks; near the camera the ground takes the cool shade between the blades' roots and turns to the blade tops'
// colour from ~8 m on (web GRASS_TOP). The other detail layers stay cheap procedural patterns here: cell noise for
// flagstones and pebbles, mip-mapped noise for furrows, each fading to its mean before it would alias.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"
#include "res://render/marks.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;
uniform bool has_field = false;
uniform vec4 field_rect = vec4(-2560.0, -2560.0, 5120.0, 5120.0);
uniform vec3 dirt_col : source_color = vec3(0.725, 0.580, 0.408);
uniform vec3 sand_col : source_color = vec3(0.941, 0.875, 0.682);
uniform vec3 rock_col : source_color = vec3(0.722, 0.714, 0.671);    // web terrain/shader.js C.rock 0xb8b6ab (its own, not mats.js PAL)
uniform vec3 rock_dark : source_color = vec3(0.486, 0.522, 0.510);   // C.rockDark 0x7c8582
uniform float sea_level = 0.0;
uniform float path_width = 1.4;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 settle[8];                           // web trSettle: x, z, r, kind + plaza radius fraction
uniform int settle_n = 0;
uniform vec4 farm = vec4(0.0);                    // web trFarm: village x, z, inner r, outer r (w = 0: no farm)
uniform float paddy_reach = 0.0;                  // where the grass's rice hills end (Look.paddy_reach; 0 = none)
uniform sampler2D ground_noise : filter_linear_mipmap, repeat_enable;   // the bake's terrain noise (web trNoise)
uniform sampler2D wood_tex : filter_linear, repeat_disable;   // bake terrain/woodland_r8.bin (web scorch alpha)
uniform bool has_wood = false;
uniform bool lawn = true;                         // the painted lawn detail (strokes, clover, flecks, relief)
// web detail GRASS / CLOVER tiles: rgb = colour ratio x 0.5, a = height; _n: normal xy, cavity, accent (flower heads)
uniform sampler2D lawn_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lawn_nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clover_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clover_nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_lawn_tex = false;

varying vec3 v_wp;
varying vec3 v_wn;
varying float v_lawn;   // r18: how much of the fragment is open lawn, for its shade in light()

// web terrain/shader.js C (linear)
const vec3 GRAVEL_W = vec3(0.624, 0.5647, 0.4508);
const vec3 GRAVEL_A = vec3(0.5841, 0.5089, 0.3515);   // web terrain/shader.js river-bank gravel 0xc9bda0, 0xa39a86
const vec3 GRAVEL_B = vec3(0.3663, 0.3231, 0.2384);
const vec3 DIRT_A = vec3(0.5647, 0.4072, 0.2384);
const vec3 DIRT_B = vec3(0.3763, 0.2623, 0.15);
const vec3 STONE_A = vec3(0.5395, 0.5029, 0.4342);
const vec3 STONE_B = vec3(0.3613, 0.3325, 0.2874);
const vec3 MOSS = vec3(0.159, 0.2747, 0.0887);
const vec3 SNOW_SHADE = vec3(0.7231, 0.807, 0.956);
const vec3 SOIL_A = vec3(0.3231, 0.15, 0.0612);
const vec3 SOIL_B = vec3(0.1946, 0.0844, 0.0369);
const vec3 VEG_A = vec3(0.107, 0.3419, 0.0482);
const vec3 VEG_B = vec3(0.0578, 0.2086, 0.0319);
const vec3 DIKE = vec3(0.159, 0.3231, 0.0612);
const float DET_NEAR = 80.0;                      // web trDetK on high: detail full to 80 m, gone at TR_FAR 190 m
const float DET_FAR = 190.0;
const float TR_NEAR = 40.0;                       // web TR_NEAR on high: two tilings + relief normal within it
const vec3 ROCK_MOSS = vec3(0.1588, 0.3232, 0.0723);   // web lin(0x6f9a4c): moss on the lips and streaks of the rock
const vec3 GRASS_TOP = vec3(1.07, 1.1, 0.98);     // web terrain/shader.js GRASS_TOP (x 0.6 here: the client's blades)
const vec3 ROOT_SHADE = vec3(0.6, 0.68, 0.74);    // web: the cool shade between the blades' roots near the camera
const vec3 FROST_SHADE = vec3(0.36, 0.4, 0.5);    // frost under the blades near the camera (render/marks.gdshaderinc)

float tr_h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
vec2 tr_h22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.103, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}
// jittered-grid cell noise in cell units: x = F1, y = F2, z = cell hash
vec3 tr_vor(vec2 p, float jit) {
	vec2 ip = floor(p), fp = fract(p), id = ip;
	float f1 = 8.0, f2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + 0.5 + (tr_h22(ip + g) - 0.5) * jit - fp;
			float d = dot(r, r);
			if (d < f1) { f2 = f1; f1 = d; id = ip + g; } else if (d < f2) { f2 = d; }
		}
	}
	return vec3(sqrt(f1), sqrt(f2), tr_h21(id + 7.7));
}
// web trHB: the material on top wins where it stands taller than the one below (ragged, height-blended edges)
float tr_hb(float m, float h_top, float h_bot) {
	float e = 1.0 - abs(2.0 * m - 1.0);
	return smoothstep(0.28, 0.72, m + (h_top - h_bot) * 0.9 * e);
}
// web detail GRASS (2.4 m tile): pale / cool blotches, combed strokes in light and dark greens. A colour ratio,
// divided by what it blurs to, so the far meadow keeps its tone.
// web trSamp: a detail tile (S m) under two virtual tilings picked by macro noise kq (hides the repetition); within
// TR_NEAR they blend by height and bring their normals, further one tiling and its accent only. Explicit gradients:
// the tiling offset jumps between kq cells and must not pick a blurred mip there.
void tr_samp(sampler2D ta, sampler2D tn, vec2 p, float S, float kq, bool near, out vec4 a, out vec4 n) {
	vec2 uv = p / S, dx = dFdx(uv), dy = dFdy(uv);
	float k = kq * 7.0, i = floor(k), f = fract(k);
	vec2 oa = sin(vec2(3.0, 7.0) * i) * 4.1;
	vec4 a1 = textureGrad(ta, uv + oa, dx, dy);
	if (near) {
		vec2 ob = sin(vec2(3.0, 7.0) * (i + 1.0)) * 4.1;
		vec4 a2 = textureGrad(ta, uv + ob, dx, dy);
		float b = smoothstep(0.25, 0.75, f + (a2.a - a1.a) * 0.6);
		a = mix(a1, a2, b);
		n = mix(textureGrad(tn, uv + oa, dx, dy), textureGrad(tn, uv + ob, dx, dy), b);
	} else {
		a = a1;
		n = vec4(0.5, 0.5, 0.85, textureGrad(tn, uv + oa, dx, dy).a);
	}
}
// web detail PAVE (3.4 m tile, 5 slabs across): irregular flagstones each with its own tone, paler worn middles,
// stains, dark recessed joints; rgb = colour ratio, a = moss in the joints. px = pixel size in metres.
vec4 tr_pave(vec2 xz, float px) {
	vec2 p = xz / 0.68;
	vec2 wv = vec2(texture(look_noise, xz / 2.1).r, texture(look_noise, xz / 2.1 + 0.5).g) - 0.5;
	vec3 v = tr_vor(p + wv * 0.15, 0.75);
	float edge = v.y - v.x, pc = px / 0.68;
	float joint = (1.0 - smoothstep(0.035, 0.075 + pc, edge)) * (1.0 - smoothstep(0.08, 0.3, pc));
	float body = smoothstep(0.05, 0.2, edge);
	vec3 sc = mix(vec3(0.8, 0.82, 0.88), vec3(1.14, 1.09, 1.02), v.z)
		* (0.95 + 0.1 * texture(look_noise, xz / 1.1 + v.z).g);
	sc *= 0.92 + 0.12 * body;
	sc = mix(sc, sc * 0.8, smoothstep(0.55, 0.75, texture(look_noise, xz / 0.45 + v.z * 3.1).b) * 0.5);
	float moss = joint * smoothstep(0.35, 0.65, texture(look_noise, xz / 0.6 + 0.11).r);
	return vec4(mix(sc, vec3(0.3, 0.31, 0.33), joint), moss);
}
// web detail RAKED (1.3 m tile, 36 across): dense light pebbles in grey grit, blurred to their mean once a pebble
// is smaller than ~3 px
vec3 tr_pebbles(vec2 xz, float px) {
	float k = 1.0 - smoothstep(0.012, 0.03, px);
	if (k <= 0.0) return vec3(0.86);
	vec3 v = tr_vor(xz / 0.036, 0.95);
	float st = 1.0 - smoothstep(0.28, 0.46, v.x);
	return mix(vec3(0.86), mix(vec3(0.72, 0.72, 0.74), mix(vec3(0.95, 0.95, 0.97), vec3(1.15, 1.12, 1.08), v.z), st), k);
}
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
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 xz = v_wp.xz;
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float px = max(length(dFdx(xz)), length(dFdy(xz)));
	float n1 = mv_fbm4(look_noise, xz / 23.0);
	float n2 = mv_fbm4(look_noise, xz / 6.1 + 0.37);
	float nb = mv_fbm4(look_noise, xz / 97.0 + 0.71);
	vec4 f = vec4(v_wp.y, 99.0, 99.0, 0.0);
	if (has_field) f = texture(field, (xz - field_rect.xy) / field_rect.zw);
	float h = v_wp.y - sea_level;
	float slope = 1.0 - v_wn.y;
	float rock = smoothstep(0.16, 0.27, slope + (n2 - 0.5) * 0.08);
	// meadow: the web's five greens and its large-scale tint over the bake's noise (mv_meadow, shared with the blades)
	float g0 = texture(ground_noise, xz / 1300.0).r, g1 = texture(ground_noise, xz / 270.0 + 0.31).g;
	float g2 = texture(ground_noise, xz / 57.0 + 0.77).b;
	float n3 = texture(ground_noise, xz / 9.1).r, n4 = texture(ground_noise, xz / 23.0 + 0.45).g;
	float curv = 0.0;
	if (has_field) {
		vec2 fu = (xz - field_rect.xy) / field_rect.zw, fo = vec2(8.0) / field_rect.zw;
		curv = (texture(field, fu + vec2(fo.x, 0.0)).r + texture(field, fu - vec2(fo.x, 0.0)).r
			+ texture(field, fu + vec2(0.0, fo.y)).r + texture(field, fu - vec2(0.0, fo.y)).r) * 0.25 - f.r;
	}
	vec3 c = mv_meadow(g0, g1, g2, n3, n4, curv);
	// forest floor under the established crowns (web woodFloor): humus, off the footpaths
	float wood = 0.0;
	if (has_wood && has_field)
		wood = smoothstep(0.24, 0.86, texture(wood_tex, (xz - field_rect.xy) / field_rect.zw).r) * smoothstep(2.4, 5.0, f.g);
	c = mix(c, mix(vec3(0.1683, 0.1248, 0.0723), vec3(0.1878, 0.2232, 0.107), smoothstep(0.35, 0.73, n3)) * (0.88 + 0.18 * n4), wood * 0.82);
	float dist = length(v_wp - cam);
	float det_k = 1.0 - smoothstep(DET_NEAR, DET_FAR, dist);
	// ---- settlements (web trSettle): the nearest plaza wins, kind = floor(w), plaza radius = fract(w) * r
	float in_set = 0.0, plaza = 0.0, set_kind = 0.0, set_d = 1e5, set_r = 1.0;
	vec2 set_c = vec2(0.0);
	for (int i = 0; i < settle_n; i++) {
		vec4 s = settle[i];
		float sd = distance(xz, s.xy);
		float w = 1.0 - smoothstep(s.z * 0.8, s.z, sd);
		if (w > in_set) { in_set = w; set_kind = floor(s.w); }
		float pr = fract(s.w) * s.z;
		float pw = 1.0 - smoothstep(pr, pr + 2.5, sd + (n3 - 0.5) * 2.0);
		if (pw > plaza) { plaza = pw; set_kind = floor(s.w); set_d = sd; set_r = pr; set_c = s.xy; }
	}
	float farm_w = farm.w > 0.0 ? paddy_farm(xz, v_wp.y, slope, f.g, f.b, farm, farm.xy) : 0.0;
	float farm_k = farm_w;   // web: trCol = mix(trCol, plot paint, farm)
	// the web's tone drift over metres, then its painted lawn: detail GRASS (2.4 m tile), CLOVER (1.5 m) where n4
	// runs high, and the flower heads in it in the meadow's regional petal colours; where the blades are gone (the
	// crown country, verges, trimmed rims, the farm's edge) this is the grass you see
	vec4 dn_acc = vec4(0.5, 0.5, 1.0, 0.0);
	if (lawn && has_lawn_tex && det_k > 0.0 && plaza < 0.999 && farm_k < 0.999) {
		bool near = dist < TR_NEAR;
		float kq = texture(ground_noise, xz / 31.0 + 0.19).b;
		vec4 ga, gn;
		tr_samp(lawn_tex, lawn_nrm, xz, 2.4, kq, near, ga, gn);
		float clov = smoothstep(0.56, 0.8, n4 + (n3 - 0.5) * 0.2) * 0.75;
		if (clov > 0.01) {
			vec4 ca, cn;
			tr_samp(clover_tex, clover_nrm, xz, 1.5, kq, near, ca, cn);
			clov = tr_hb(clov, ca.a, ga.a);
			ga = mix(ga, ca, clov);
			gn = mix(gn, cn, clov);
		}
		c *= mix(vec3(1.0), ga.rgb * 2.0, det_k * (1.0 - wood));
		dn_acc = gn;
		float flecks = gn.a * det_k * (1.0 - wood);
		if (flecks > 0.002) {
			float broad = texture(ground_noise, xz / 128.0 + 0.31).g;
			float drift = meadow_ribbon(xz, broad, texture(ground_noise, xz / 20.0 + 0.42).b);
			float pick = smoothstep(0.38, 0.62, texture(ground_noise, xz / 52.0 + 0.12).r);
			vec3 tone = meadow_petal(pick, smoothstep(0.47, 0.7, broad), 1.0 - smoothstep(17.0, 33.0, f.b), xz);
			float room = smoothstep(3.15, 5.5, f.g) * smoothstep(9.5, 13.0, f.b);
			c = mix(c, tone, clamp(room * drift * 0.62 * flecks, 0.0, 0.45));
		}
	}
	// ---- farm plots round the hometown (web paddyFarm + plot grid): flooded rice beds with the sky in them, tilled
	// furrows, ripe rice stubble (golden tops from afar), vegetable rows, grass dikes between the plots
	if (farm_k > 0.0) {
		vec2 q = mat2(vec2(0.94, -0.34), vec2(0.34, 0.94)) * xz;
		vec2 cs = vec2(26.0, 17.0);
		vec2 fq = fract(q / cs);
		float r = paddy_seed(floor(q / cs));
		vec2 e = min(fq, 1.0 - fq) * cs;
		float bank_d = min(e.x, e.y);
		float dike = 1.0 - smoothstep(0.37, 0.72, bank_d);
		float row_blur = smoothstep(0.14, 0.65, px);
		float rows = mix(0.5 + 0.5 * cos(TAU * (fq.x * cs.x - 1.06 - r * 0.12) / 0.57), 0.5, row_blur);
		float dmix = smoothstep(13.0, 64.0, dist);
		// the far look of a rice bed (green rows, golden tops) takes over where the grass's rice hills end
		if (paddy_reach > 0.0 && (r < 0.32 || (r >= 0.55 && r < 0.8)))
			dmix = max(dmix, smoothstep(paddy_reach - 8.0, paddy_reach, dist));
		vec2 row_id = fq * cs - vec2(1.06 + r * 0.12, 0.98);
		float row_n = floor(row_id.x / 0.57 + 0.5);
		vec2 ro = vec2(row_id.x - row_n * 0.57, (fract(row_id.y / 0.46 - 0.28 * mod(row_n, 2.0) + 0.5) - 0.5) * 0.46);
		float contact = (1.0 - smoothstep(0.035, 0.16, length(ro))) * (1.0 - dmix) * (1.0 - row_blur);
		vec3 fc;
		if (r < 0.32) {
			float refl = smoothstep(0.2, 0.96, 1.0 - abs(normalize(cam - v_wp).y)) * (0.68 + 0.24 * n3);
			vec3 water = mix(vec3(0.0844, 0.1441, 0.0887), vec3(0.2831, 0.4621, 0.4287), refl);
			float ripple = 0.5 + 0.5 * sin(q.y * 6.0 + q.x * 1.3 + sin(q.x * 0.62 + TIME * 0.46) + TIME * 0.78);
			water += vec3(0.024, 0.041, 0.041) * smoothstep(0.82, 0.97, ripple) * (1.0 - row_blur);
			float flooded = 1.0 - smoothstep(0.008, 0.045, slope);
			vec3 damp = mix(vec3(0.1683, 0.1714, 0.0595), vec3(0.2582, 0.2623, 0.0823), g2 * 0.62 + rows * 0.3);
			fc = mix(mix(damp, water, flooded), vec3(0.1559, 0.3419, 0.0802), (0.1 + 0.56 * dmix) * rows);
			fc *= 1.0 - contact * 0.13;
			fc = mix(fc, vec3(0.1946, 0.1301, 0.0595), 0.28 * (1.0 - smoothstep(0.72, 1.5, bank_d)));
		} else if (r < 0.55) {
			fc = mix(SOIL_B, SOIL_A, smoothstep(0.3, 0.7, rows));
			// web detail SOIL: furrows every 0.29 m along the rows, crumbly clods, darker damp troughs
			float fu = q.x / 0.286 + (texture(look_noise, q / 3.4).r - 0.5) * 0.12;
			float fk = 1.0 - smoothstep(0.08, 0.16, px);
			float fur = 0.5 + 0.5 * sin(fu * TAU) * fk;
			vec3 so = mix(vec3(0.72, 0.7, 0.72), vec3(1.12, 1.08, 1.02), fur);
			so *= 0.92 + 0.2 * texture(look_noise, xz / 0.5 + 0.3).g * (0.5 + 0.5 * fur);
			fc *= mix(vec3(1.0), so, det_k);
		} else if (r < 0.8) {
			vec3 stubble = mix(vec3(0.2159, 0.1356, 0.0467), vec3(0.3613, 0.314, 0.0865), rows * 0.48 + n3 * 0.32);
			vec3 tops = mix(vec3(0.3372, 0.3185, 0.0685), vec3(0.6172, 0.4287, 0.0976), rows * 0.64 + g2 * 0.29);
			fc = mix(stubble, tops, 0.25 + 0.75 * dmix) * (1.0 - contact * 0.13);
		} else {
			fc = mix(VEG_B, VEG_A, smoothstep(0.35, 0.65, rows));
		}
		fc = mix(fc, DIKE * (0.9 + 0.2 * n3), dike);
		c = mix(c, fc, farm_k);
	}
	// paths: packed earth with a ragged edge; inside a settlement 0.7 m wider and paved (dirt yards stay earth)
	float pave = in_set * ((set_kind == 3.0 || set_kind == 4.0) ? 0.0 : 1.0);
	float pw_t = path_width + 0.7 * in_set;
	float path = 1.0 - smoothstep(pw_t * 0.6, pw_t + 0.5 * n2, f.g);
	vec3 dirt = dirt_col * (0.9 + 0.2 * n2);
	vec3 stone = mix(STONE_B, STONE_A, 0.5 + (n3 - 0.5) * 0.6);
	float moss = 0.0;
	bool stone_plaza = plaza > 0.002 && set_kind != 1.0 && set_kind != 3.0 && set_kind != 4.0;
	if ((path * pave > 0.002 || stone_plaza) && det_k > 0.0) {
		vec4 pv = tr_pave(xz, px);
		stone *= mix(vec3(1.0), pv.rgb, det_k);
		moss = pv.a * det_k;
	}
	stone = mix(stone, MOSS, moss * 0.85);
	c = mix(c, mix(dirt, stone, pave), path);
	// plazas (web): raked gravel rings, packed-earth yards, flagstones; darker damp ground at the walls, grass tufts
	// creeping over the rim
	vec3 ridge_n = vec3(0.0);
	float plaza_m = 0.0;
	if (plaza > 0.001) {
		vec3 pc;
		float rr = set_d / set_r, ph = 0.5;
		if (set_kind == 1.0) {
			float phase = set_d * 5.5 + n3 * 2.0;
			float ring = sin(phase);
			pc = GRAVEL_W * (0.9 + 0.1 * ring) * (0.96 + 0.08 * n4);
			pc *= mix(1.0, 0.86, smoothstep(0.6, 1.0, rr));
			pc *= mix(vec3(1.0), tr_pebbles(xz, px), det_k * 0.4);
			// the raked ridges catch the light
			ridge_n = vec3(normalize(xz - set_c + 1e-3), 0.0).xzy * (-cos(phase) * 0.3 * (1.0 - smoothstep(10.0, 40.0, dist)));
			ph = 0.5 + 0.25 * ring;
		} else if (set_kind == 3.0 || set_kind == 4.0) {
			// packed earth: foot-worn pale centre, damp packed patches, pale dust, reddish clay, cart ruts, leaves
			vec3 yd = mix(DIRT_B, DIRT_A, n3 * 0.7 + g2 * 0.3);
			float m0 = texture(look_noise, xz / 1.1 + 0.27).r;
			yd *= mix(1.0, mix(0.88, 1.07, smoothstep(0.3, 0.72, m0)), det_k * 0.6);
			pc = yd * mix(1.1, 0.94, smoothstep(0.2, 1.0, rr));
			float m1 = texture(ground_noise, xz / 13.0 + 0.57).r, m2 = texture(ground_noise, xz / 5.3 + 0.21).g;
			pc *= mix(vec3(1.0), vec3(0.78, 0.76, 0.8), smoothstep(0.55, 0.75, m1) * 0.8);
			pc *= mix(vec3(1.0), vec3(1.12, 1.08, 1.0), smoothstep(0.5, 0.7, m2) * (1.0 - smoothstep(0.55, 0.75, m1)) * 0.7);
			pc *= mix(vec3(1.0), vec3(1.05, 0.92, 0.82), smoothstep(0.6, 0.8, n4) * 0.5);
			float m3 = texture(ground_noise, xz / 23.0 + 0.13).b;
			pc *= mix(vec3(1.0), vec3(1.09, 1.07, 1.02), smoothstep(0.45, 0.7, m3) * 0.8);
			pc *= mix(vec3(1.0), vec3(0.86, 0.82, 0.8), path * 0.85);
			float ca = tr_h21(vec2(set_r, 1.7)) * 3.14;
			vec2 cd = vec2(cos(ca), sin(ca));
			float cu = dot(xz, vec2(-cd.y, cd.x)) + sin(dot(xz, cd) * 0.06) * 4.0;
			float trk = abs(fract(cu / 9.0 + 0.5) - 0.5) * 9.0;
			float rut = (1.0 - smoothstep(0.15, 0.45, abs(trk - 0.75))) * (1.0 - smoothstep(0.6, 0.95, rr))
				* smoothstep(0.3, 0.5, m2 * 0.5 + n4 * 0.5);
			pc *= 1.0 - 0.2 * rut * det_k;
			float lv = texture(look_noise, xz / 0.9 + 0.4).g;
			float drift = f.a * 0.75 + smoothstep(0.7, 1.0, rr) * 0.35;
			float lw = set_kind == 4.0
				? smoothstep(0.45, 0.72, n3 + n4 * 0.3 + drift * 0.3 + (lv - 0.5) * 0.3) * 0.88
					* (1.0 - 0.45 * (1.0 - smoothstep(0.25, 0.6, rr)))
				: smoothstep(0.55, 0.85, n3 * 0.5 + n4 * 0.3 + drift * 0.6 + (lv - 0.5) * 0.4) * 0.35;
			vec3 leaf = mix(vec3(1.35, 0.95, 0.7), vec3(1.25, 1.15, 0.75), texture(look_noise, xz / 0.35).b);
			pc = mix(pc, yd * mix(vec3(0.72, 0.68, 0.66), leaf, smoothstep(0.42, 0.58, lv)), lw * det_k);
			ph = 0.4 + 0.15 * (m0 - 0.5) - rut * 0.2;
		} else {
			// flagstones (town, palace, shrines on the peak / isle): worn paler lanes, darker stained slabs, moss in the
			// joints toward the rim, snow drifted against the stones on the peak
			pc = stone * mix(1.06, 0.95, smoothstep(0.25, 1.0, rr));
			float m1 = texture(ground_noise, xz / 11.0 + 0.41).r;
			pc *= mix(vec3(1.0), vec3(0.84, 0.83, 0.86), smoothstep(0.58, 0.78, m1) * 0.7);
			pc *= 1.0 + 0.08 * path;
			pc = mix(pc, MOSS, moss * smoothstep(0.35, 0.9, rr) * 0.5);
			if (set_kind == 6.0) pc = mix(pc, SNOW_SHADE, smoothstep(0.4, 0.75, n3 * 0.6 + n4 * 0.4 + rr * 0.3) * 0.75);
			ph = 0.6;
		}
		pc *= mix(vec3(1.0), vec3(0.7, 0.7, 0.76), f.a * (set_kind == 1.0 ? 0.45 : 0.75));
		float isl = (set_kind == 3.0 || set_kind == 4.0)
			? smoothstep(0.6, 0.78, n4 + (n3 - 0.5) * 0.4) * smoothstep(0.45, 1.0, rr) : 0.0;
		float pm = tr_hb(plaza * (1.0 - rock * 0.8) * (1.0 - isl), ph, 0.5);
		c = mix(c, pc, pm);
		ridge_n *= pm;
		plaza_m = pm;
	}
	// the river's banks (web): grey gravel out to 8-11.5 m from its line at any height, damp darker ground beyond;
	// beach sand near the sea's water line, none within 30-60 m of a river (web awayRiver: the banks stay gravel and
	// grass down to the water)
	float gbank = 1.0 - smoothstep(8.0, 11.5 + g2 * 3.0, f.b);
	float damp = (1.0 - smoothstep(10.0, 24.0, f.b)) * (1.0 - gbank);
	c = mix(c, c * vec3(0.8, 0.9, 0.84), damp * 0.7);
	c = mix(c, mix(GRAVEL_B, GRAVEL_A, n3) * (0.92 + 0.16 * n4), gbank);
	float sand_l = 0.9 + n2 * 1.8;
	float sea_bank = (1.0 - smoothstep(sand_l, sand_l + 1.1, h)) * smoothstep(30.0, 60.0, f.b);
	c = mix(c, sand_col * (0.92 + 0.12 * n2), clamp(sea_bank, 0.0, 1.0));
	float bank = clamp(sea_bank + gbank, 0.0, 1.0);
	// wet sand / damp ground at the water line and along walls (a plaza has its own damp foot of the wall)
	float wet = (1.0 - smoothstep(0.0, 0.5, h)) + f.a * 0.5 * (1.0 - plaza);
	c = mix(c, c * vec3(0.66, 0.69, 0.72), clamp(wet, 0.0, 1.0) * 0.85);
	// steep ground: the web's stratified rock (terrain/shader.js, without its painted rock tile): beds of 5.5 m at the
	// levels of the built contour bands, a lit lip at each bed's top and a shadowed undercut below (where the ledge runs),
	// vertical joints splitting the beds into leaning blocks on real cliffs, warm / cool formations of about three beds,
	// rain streaks and moss low on the mountain
	vec3 rock_n = vec3(0.0);
	float sw = v_wp.y + (g2 - 0.5) * 0.9 + (n3 - 0.5) * 0.3;
	float sy = (sw - 5.75) / 5.5 + 0.02;
	float my = sw / 1.37 + 0.4 * n3;
	float fw_sy = fwidth(sy), fw_my = fwidth(my);   // outside the branch: derivatives need the whole quad
	if (rock > 0.01) {
		float bid = floor(sy), fs = fract(sy);
		float bh = tr_h21(vec2(bid, 3.1) * 13.7);
		float jw = 3.0 + 5.0 * tr_h21(vec2(bid, 9.7) * 13.7);
		vec3 jv = tr_vor(xz / jw + bh * 7.0, 0.8);
		float steep_j = smoothstep(0.32, 0.6, slope);
		float blk = mix(0.5, tr_h21(vec2(bid * 1.7, jv.z * 251.0)), steep_j);
		float lf = 1.0 - smoothstep(0.06, 0.25, fw_sy);
		float aa_j = px / jw + 1e-4;
		float jf = 1.0 - smoothstep(0.08, 0.3, aa_j);
		float seg = texture(ground_noise, xz / (14.0 + 20.0 * bh) + bh * 3.7).r * 0.8 + 0.1;
		float ledge_on = smoothstep(0.25, 0.45, seg) * (fract(bid * 0.5) < 0.25 ? 1.0 : 0.2);
		float lip = smoothstep(0.9, 0.975, fs) * lf * ledge_on * (0.55 + 0.45 * bh);
		float under = (1.0 - smoothstep(0.0, 0.08, fs)) * lf * ledge_on;
		float minor = smoothstep(0.85, 1.0, abs(fract(my) - 0.5) * 2.0) * (1.0 - smoothstep(0.15, 0.5, fw_my)) * smoothstep(0.3, 0.5, slope);
		float joint = (1.0 - smoothstep(0.0, 0.06 + aa_j * 1.5, jv.y - jv.x)) * step(0.45, tr_h21(vec2(bid, jv.z * 251.0 + 0.5)))
			* jf * steep_j * (1.0 - smoothstep(0.85, 0.95, fs));
		vec3 bj = vec3(tr_h21(vec2(blk, 1.3) * 31.0), tr_h21(vec2(blk, 7.1) * 31.0), tr_h21(vec2(blk, 3.7) * 31.0)) - 0.5;
		vec3 rn = normalize(v_wn + bj * vec3(0.35, 0.15, 0.35) * lf * steep_j);
		rn = normalize(rn + vec3(0.0, 1.6, 0.0) * lip - vec3(0.0, 0.7, 0.0) * under);
		rock_n = (rn - v_wn) * rock;
		vec3 rc = mix(rock_dark, rock_col, smoothstep(0.2, 0.8, g2 * 0.45 + blk * 0.35 + bh * 0.2));
		float fid = floor(sy / 3.0 + 0.5 * tr_h21(vec2(floor(sy / 3.0), 5.5) * 13.7));
		float tone = mix(tr_h21(vec2(fid, 3.1) * 13.7), bh, 0.3 * lf);
		rc *= mix(vec3(1.0), mix(vec3(1.04, 1.0, 0.96), vec3(0.95, 0.98, 1.04), tone), 0.7) * (0.93 + 0.12 * tone);
		rc *= (1.0 - 0.04 * minor) * (1.0 + 0.12 * lip) * (1.0 - 0.22 * under) * (1.0 - 0.42 * joint);
		float st = texture(ground_noise, xz / 11.0 + 0.37).r;
		float st2 = texture(ground_noise, xz / 3.7 + 0.61).g;
		float streak = smoothstep(0.56, 0.74, st * 0.7 + st2 * 0.3) * (1.0 - smoothstep(0.35, 0.9, fs)) * jf;
		rc *= 1.0 - 0.18 * streak;
		float low = 1.0 - smoothstep(35.0, 95.0, v_wp.y + (g2 - 0.5) * 30.0);
		float moss = clamp(lip * 0.9 + streak * 0.55 + (1.0 - smoothstep(0.18, 0.3, slope)) * 0.35, 0.0, 1.0) * low
			* smoothstep(0.4, 0.62, n4 + st2 * 0.3);
		rc = mix(rc, ROCK_MOSS * (0.85 + 0.3 * st2), moss * 0.75);
		c = mix(c, rc, rock);
	}
	// sea bed below the water line
	c = mix(c, c * vec3(0.62, 0.72, 0.74), 1.0 - smoothstep(-1.5, 0.0, h));
	float bare = 0.0, frost = 0.0;   // magic's bare earth, burn / wet / frost (render/marks.gdshaderinc)
	c = mv_marks_ground(c, xz, n3, 1.0 - smoothstep(-0.3, 0.0, h), bare, frost);
	// open grass (web 'grassy'): the lawn's cavity, then near the camera the cool shade between the blades' roots,
	// turning into the blade tops' colour from ~8 m on (x 0.6 of the web's GRASS_TOP: the client's blades)
	float grassy = (1.0 - path) * (1.0 - clamp(bank, 0.0, 1.0)) * (1.0 - rock) * (1.0 - farm_k) * (1.0 - plaza_m)
		* smoothstep(-1.5, 0.0, h) * (1.0 - bare);
	c *= mix(1.0, 0.55 + 0.45 * dn_acc.b, 0.5 * det_k * grassy);
	v_lawn = grassy;
	c *= mix(vec3(1.0), mix(ROOT_SHADE, mix(vec3(1.0), GRASS_TOP, 0.6), smoothstep(3.0, 32.0, dist)), grassy);
	// frost on the lawn near the eye lies in the blades' shade (the web's frosted carpet shows dark slate between white
	// tips there, its blades' shadow map; the client's grass casts none, so a white ground glared between the blades)
	c *= mix(vec3(1.0), FROST_SHADE, frost * grassy * (1.0 - smoothstep(3.0, 6.0, dist)));
	// the lawn's relief normal (web: gentle, the toon ramp turns strong relief into speckle)
	vec2 dn = (dn_acc.xy * 2.0 - 1.0) * 0.55 * (1.0 - smoothstep(TR_NEAR * 0.5, TR_NEAR * 0.95, dist)) * grassy;
	ridge_n += vec3(dn.x, 0.0, dn.y) + rock_n;
	// ---- story seasons (systems/look/seasons.gd: the zone round a chapter's home ground, mv_season_map)
	float snow_cov = 0.0;
	float glint = 0.0;
	if (mv_season.x + mv_season.y > 0.001) {
		vec4 sm = mv_season_at(xz);
		float sa = sm.x * mv_season.y;
		if (sa > 0.001) {
			// autumn: the meadow dries toward straw gold; fallen leaves gather under the broadleaf crowns (a dull bed of
			// older leaves toward the trunk, fresh reds, oranges, golds and browns over it, a few blown out further)
			float dry = sa * grassy * (0.68 + 0.32 * smoothstep(0.35, 0.7, nb + (n1 - 0.5) * 0.6));
			c = mix(c, c * vec3(1.4, 0.86, 0.36), dry);
			c = mix(c, vec3(mv_lum(c)), 0.2 * dry);
			float lt = sm.y * sa;
			if (lt > 0.002) {
				float lv = texture(look_noise, xz / 0.7 + 0.4).g;
				float lb = texture(look_noise, xz / 3.1 + 0.83).r;
				float leaf = smoothstep(0.6, 0.68, lv + lt * 0.42 + (lb - 0.5) * 0.3) * (1.0 - rock) * smoothstep(-0.5, 0.0, h);
				float lc = texture(look_noise, xz / 0.45 + 0.17).b;
				vec3 lcol = lc < 0.3 ? vec3(0.5, 0.11, 0.03) : lc < 0.55 ? vec3(0.78, 0.3, 0.04)
					: lc < 0.8 ? vec3(0.8, 0.52, 0.08) : vec3(0.34, 0.2, 0.08);
				lcol *= 0.85 + 0.3 * n2;
				c = mix(c, mix(c, vec3(0.36, 0.2, 0.07), 0.55), smoothstep(0.2, 0.8, lt) * 0.7 * (1.0 - rock));
				c = mix(c, lcol, leaf * mix(0.5, 0.95, det_k));
			}
		}
		float sw = sm.x * mv_season.x;
		if (sw > 0.001) {
			// winter: fresh snow over the glade, ragged and patchy toward the zone's edge, thin on steep rock; trodden
			// grey-white along the paths with the earth showing in the ruts; a touch of blue where it lies in hollows
			// (the light's own shade is blue already); a few crystals glint in the sun near the camera
			snow_cov = smoothstep(0.0, 0.25, sw * 1.35 - 0.35 + (n1 - 0.5) * 0.55 + (n2 - 0.5) * 0.35) * (1.0 - rock * 0.75);
			float drift = mv_fbm4(look_noise, xz / 11.0 + 0.3);
			vec3 sc = MV_SNOW * (0.94 + 0.08 * drift);
			sc = mix(sc, SNOW_SHADE, 0.2 * smoothstep(0.55, 0.25, n2));
			float rut = smoothstep(0.55, 0.8, texture(look_noise, xz / 1.7 + 0.61).r);
			sc = mix(sc, mix(vec3(0.62, 0.63, 0.66), dirt * 0.75, rut * 0.5), path * 0.6);
			c = mix(c, sc, snow_cov);
			ridge_n *= 1.0 - snow_cov;
			if (dist < 26.0) {
				vec3 vd0 = normalize(cam - v_wp);
				float gh = tr_h21(floor(xz / 0.06) + floor(vd0.xz * 9.0) * 17.0);
				glint = step(0.9975, gh) * snow_cov * (1.0 - path) * mv_light.y * (1.0 - smoothstep(10.0, 26.0, dist));
			}
		}
	}
	// showers (systems/weather, mv_weather.y): the ground darkens as it soaks, and puddles gather in flat hollows and
	// in the ruts of the paths (the web's dusk-wood puddles: dark water film, the sky shows in it)
	float soak = mv_weather.y;
	float puddle = 0.0;
	if (soak > 0.002 && dist < 140.0) {
		float pz = texture(look_noise, xz / 7.0 + 0.83).g;
		float flat_k = 1.0 - smoothstep(0.04, 0.1, slope);
		float site = max((1.0 - smoothstep(0.35, 0.6, n1)) * flat_k, path * 0.9);
		puddle = smoothstep(0.64, 0.69, pz + site * 0.25 - (1.0 - site) * 0.35) * smoothstep(0.35, 0.9, soak)
			* (1.0 - rock) * (1.0 - smoothstep(0.3, 0.8, bank)) * smoothstep(-0.2, 0.3, h) * (1.0 - smoothstep(90.0, 140.0, dist));
	}
	puddle *= 1.0 - snow_cov;
	c *= mix(vec3(1.0), vec3(0.74, 0.75, 0.79), soak * (1.0 - 0.5 * rock) * (1.0 - snow_cov));
	c = mix(c, c * vec3(0.34, 0.31, 0.36), puddle);
	ALBEDO = c;
	if (dot(ridge_n, ridge_n) > 1e-6) NORMAL = normalize((VIEW_MATRIX * vec4(normalize(v_wn + ridge_n), 0.0)).xyz);
	vec3 vd = normalize(v_wp - cam);
	EMISSION = mix(mv_fog_col, mv_hemi_sky * 0.35, 0.4) * puddle * (0.06 + 0.3 * pow(clamp(1.0 + vd.y, 0.0, 1.0), 3.0))
		+ mv_sun_col * glint * 0.35;
	ROUGHNESS = 1.0;
	AO_LIGHT_AFFECT = mv_ao_affect(ALBEDO, length(VERTEX));   // web post.js GTAO share (look.gdshaderinc)
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);   // the env fog with the web's near fade (look.gdshaderinc)
	METALLIC = 0.0;
}

void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
	float ndl = dot(N, L);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float lit = smoothstep(-0.03, 0.09, ndl) * sh;
		float soft = clamp((ndl + 0.4) / 1.4, 0.0, 1.0);
		float inc = clamp(ndl, 0.0, 1.0);
		float planes = 0.27 + 0.32 * smoothstep(0.16, 0.35, inc) + 0.41 * smoothstep(0.57, 0.79, inc);
		DIFFUSE_LIGHT += LIGHT_COLOR * (lit * mix(0.17 + 0.83 * inc, planes, 0.62) + (1.0 - lit) * soft * 0.075 * sh) / PI;
		// the rim toward the sun (the web's terrain look rim 0.3, 35 % white; r17: 0.12, 15 %, the web's paled the ground):
		// ground seen at a grazing angle brightens toward the light
		float ndv = clamp(dot(N, V), 0.0, 1.0);
		float fres = (1.0 - ndv) * (1.0 - ndv); fres *= fres;
		float back = 0.4 + 0.6 * clamp(dot(-V, L), 0.0, 1.0);
		SPECULAR_LIGHT += LIGHT_COLOR * mix(ALBEDO, vec3(1.0), 0.15) * (1.7 * 0.12 * fres * clamp(ndl * 0.6 + 0.55, 0.0, 1.0) * back * sh * mv_light.z) / PI;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		// lawn out of the sun (r18): the open sky's blue on the blades and a slow value drift, so a verge in a wall's
		// shadow reads as cool shaded grass rather than a flat green (its albedo has no blue for the sky fill to tint)
		float shade = (1.0 - lit) * v_lawn;
		float drift = shade > 0.0 ? texture(look_noise, v_wp.xz * 0.09 + 0.17).g : 0.5;
		DIFFUSE_LIGHT += mv_ambient_at(nw, lit, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * (1.0 - shade * (0.2 - (drift - 0.5) * 0.4)) / PI;
		SPECULAR_LIGHT += mv_hemi_sky * mv_shadow_tint * (0.08 + 0.07 * drift) * shade / PI;
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
