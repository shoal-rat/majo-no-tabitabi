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

uniform sampler2D field : filter_linear, repeat_disable;
uniform bool has_field = false;
uniform vec4 field_rect = vec4(-2560.0, -2560.0, 5120.0, 5120.0);
uniform vec3 grass_col : source_color = vec3(0.549, 0.812, 0.353);
uniform vec3 grass_dark : source_color = vec3(0.373, 0.682, 0.282);
uniform vec3 dirt_col : source_color = vec3(0.725, 0.580, 0.408);
uniform vec3 sand_col : source_color = vec3(0.941, 0.875, 0.682);
uniform vec3 rock_col : source_color = vec3(0.541, 0.529, 0.569);
uniform vec3 rock_dark : source_color = vec3(0.333, 0.322, 0.373);
uniform float sea_level = 0.0;
uniform float path_width = 1.4;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 settle[8];                           // web trSettle: x, z, r, kind + plaza radius fraction
uniform int settle_n = 0;
uniform vec4 farm = vec4(0.0);                    // web trFarm: village x, z, inner r, outer r (w = 0: no farm)
uniform float paddy_reach = 0.0;                  // where the grass's rice hills end (Look.PADDY_REACH; 0 = none)
uniform sampler2D ground_noise : filter_linear_mipmap, repeat_enable;   // the bake's terrain noise (web trNoise)
uniform bool lawn = true;                         // the painted lawn detail (strokes, clover, flecks, relief)
// web detail GRASS / CLOVER tiles: rgb = colour ratio x 0.5, a = height; _n: normal xy, cavity, accent (flower heads)
uniform sampler2D lawn_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lawn_nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clover_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clover_nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_lawn_tex = false;

varying vec3 v_wp;
varying vec3 v_wn;

// web terrain/shader.js C (linear)
const vec3 GRAVEL_W = vec3(0.624, 0.5647, 0.4508);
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
const vec3 GRASS_TOP = vec3(1.07, 1.1, 0.98);     // web terrain/shader.js GRASS_TOP (x 0.6 here: the client's blades)
const vec3 ROOT_SHADE = vec3(0.6, 0.68, 0.74);    // web: the cool shade between the blades' roots near the camera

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
// web flora/meadowPattern.js: the meadow's flower ribbons and the petal colour by region (flecks in the lawn)
float meadow_ribbon(vec2 p, float broad, float detail) {
	float band = sin(dot(p, vec2(0.78, 0.62)) * 0.175 + 2.5 * sin(dot(p, vec2(-0.61, 0.79)) * 0.069) + 2.6 * broad);
	return smoothstep(-0.55, 0.64, band + (broad - 0.5) * 1.4 + (detail - 0.5) * 0.8);
}
vec3 meadow_petal(float pc, float forest, float wet, vec2 p) {
	vec3 open = mix(vec3(0.055, 0.28, 0.85), vec3(0.93, 0.96, 0.99), smoothstep(0.16, 0.67, pc));
	vec3 base = mix(open, mix(vec3(0.18, 0.21, 0.76), vec3(0.48, 0.68, 0.98), pc), max(0.72 * forest, wet));
	float patchy = 0.5 + 0.5 * sin(p.x * 0.0061 + 1.7 * sin(p.y * 0.0047)) * sin(p.y * 0.0053 - 0.8 + 1.3 * sin(p.x * 0.0029));
	vec3 yellow = mix(vec3(0.93, 0.72, 0.10), vec3(0.95, 0.93, 0.84), smoothstep(0.3, 0.75, pc));
	vec3 red = mix(vec3(0.83, 0.16, 0.08), vec3(0.95, 0.93, 0.86), smoothstep(0.45, 0.85, pc));
	vec3 violet = mix(vec3(0.42, 0.26, 0.78), vec3(0.86, 0.52, 0.70), smoothstep(0.35, 0.7, pc));
	float east = smoothstep(700.0, 1300.0, p.x), mid = smoothstep(-450.0, 100.0, p.x) * (1.0 - east);
	float west = 1.0 - smoothstep(-1300.0, -800.0, p.x);
	vec3 c = mix(base, yellow, east * smoothstep(0.25, 0.65, patchy));
	c = mix(c, red, mid * smoothstep(0.45, 0.8, patchy) * 0.85);
	c = mix(c, violet, west * smoothstep(0.3, 0.7, patchy));
	return mix(c, base, max(0.72 * forest, wet));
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
	// meadow: two greens in big soft patches, a little warm / cool drift
	vec3 c = mix(grass_dark, grass_col, smoothstep(0.3, 0.7, n1 * 0.7 + nb * 0.5 - 0.1));
	c *= vec3(1.0 + 0.06 * (nb - 0.5), 1.0, 1.0 - 0.06 * (nb - 0.5));
	float dist = length(v_wp - cam);
	float det_k = 1.0 - smoothstep(DET_NEAR, DET_FAR, dist);
	float n3 = 0.5, n4 = 0.5, g2 = 0.5;
	if (settle_n > 0 || farm.w > 0.0) {
		n3 = texture(ground_noise, xz / 9.1).r;
		n4 = texture(ground_noise, xz / 23.0 + 0.45).g;
		g2 = texture(ground_noise, xz / 57.0 + 0.77).b;
	}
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
	c *= 0.9 + 0.12 * n3 + 0.08 * n4;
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
		c *= mix(vec3(1.0), ga.rgb * 2.0, det_k);
		dn_acc = gn;
		float flecks = gn.a * det_k;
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
	// beach / river bank: sand near the water line and along rivers
	float bank = (1.0 - smoothstep(0.6, 2.2 + n1, h)) + (1.0 - smoothstep(2.0, 5.0 + 2.0 * n1, f.b)) * (1.0 - smoothstep(1.0, 4.0, h));
	c = mix(c, sand_col * (0.92 + 0.12 * n2), clamp(bank, 0.0, 1.0));
	// wet sand / damp ground at the water line and along walls (a plaza has its own damp foot of the wall)
	float wet = (1.0 - smoothstep(0.0, 0.5, h)) + f.a * 0.5 * (1.0 - plaza);
	c = mix(c, c * vec3(0.66, 0.69, 0.72), clamp(wet, 0.0, 1.0) * 0.85);
	// steep ground: rock strata
	float strata = 0.5 + 0.5 * sin(v_wp.y / 5.5 * TAU + n1 * 3.0);
	vec3 rc = mix(rock_dark, rock_col, 0.35 + 0.5 * strata * n2 + 0.3 * n1);
	c = mix(c, rc, rock);
	// sea bed below the water line
	c = mix(c, c * vec3(0.62, 0.72, 0.74), 1.0 - smoothstep(-1.5, 0.0, h));
	// open grass (web 'grassy'): the lawn's cavity, then near the camera the cool shade between the blades' roots,
	// turning into the blade tops' colour from ~8 m on (x 0.6 of the web's GRASS_TOP: the client's blades)
	float grassy = (1.0 - path) * (1.0 - clamp(bank, 0.0, 1.0)) * (1.0 - rock) * (1.0 - farm_k) * (1.0 - plaza_m)
		* smoothstep(-1.5, 0.0, h);
	c *= mix(1.0, 0.55 + 0.45 * dn_acc.b, 0.5 * det_k * grassy);
	c *= mix(vec3(1.0), mix(ROOT_SHADE, mix(vec3(1.0), GRASS_TOP, 0.6), smoothstep(3.0, 32.0, dist)), grassy);
	// the lawn's relief normal (web: gentle, the toon ramp turns strong relief into speckle)
	vec2 dn = (dn_acc.xy * 2.0 - 1.0) * 0.55 * (1.0 - smoothstep(TR_NEAR * 0.5, TR_NEAR * 0.95, dist)) * grassy;
	ridge_n += vec3(dn.x, 0.0, dn.y);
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
	c *= mix(vec3(1.0), vec3(0.74, 0.75, 0.79), soak * (1.0 - 0.5 * rock));
	c = mix(c, c * vec3(0.34, 0.31, 0.36), puddle);
	ALBEDO = c;
	if (dot(ridge_n, ridge_n) > 1e-6) NORMAL = normalize((VIEW_MATRIX * vec4(normalize(v_wn + ridge_n), 0.0)).xyz);
	vec3 vd = normalize(v_wp - cam);
	EMISSION = mix(mv_fog_col, mv_hemi_sky * 0.35, 0.4) * puddle * (0.06 + 0.3 * pow(clamp(1.0 + vd.y, 0.0, 1.0), 3.0));
	ROUGHNESS = 1.0;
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
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		DIFFUSE_LIGHT += mv_ambient(nw, lit, 1.0) / PI;
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e, 0.9, 1.6);
	}
}
