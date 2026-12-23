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
#include "res://render/key_light.gdshaderinc"
#include "res://render/shore.gdshaderinc"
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
// round 20's landforms (systems/world/landforms.gd, docs/systems/map-design.md): year-round snow on the Frostwatch (x, z,
// radius, snow line m; w >= 1e8: none) and the rock's tint per landform (x, z, radius; colour multiplier)
uniform vec4 map_snow = vec4(0.0, 0.0, 0.0, 1e9);
uniform sampler2D map_snow_tex : filter_linear, repeat_disable;   // where the snow lies (tools/map/gen-map.mjs: ledges, high faces, couloirs)
uniform vec4 map_snow_rect = vec4(0.0, 0.0, 0.001, 0.0);           // x0, z0, 1 / size (m), on
uniform vec4 map_tint[4];
uniform vec3 map_tint_col[4];
uniform vec4 map_tint_style[4];   // r21: the landform's rock: x drip / algae streaks, y flint bands, z joints, w green on ledges
uniform int map_tint_n = 0;
uniform vec4 map_wet[6];          // r21: the rock a fall runs down, dark and wet: its lip x, z, half width (m), lip height
uniform int map_wet_n = 0;

uniform vec4 shore = vec4(0.0);          // the sea at its edge (systems/water): its clock (s), level (m), on
uniform vec4 shore_calm = vec4(0.0);     // the flooded basin (x, z, rx, rz): no surf in it
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
uniform sampler2DArray foam_tex : filter_linear_mipmap_anisotropic, repeat_enable;   // systems/water/sea_tiles.png
uniform sampler2D sky_tex : filter_linear, repeat_disable;     // the sky the water mirrors (systems/water/sky_probe.gd)
uniform sampler2D flow_tex : filter_linear, repeat_disable;    // b: fresh water, rivers and pools land closes in (systems/water flow_image)
uniform mat4 sky_vp = mat4(0.0);
#endif

varying vec3 v_wp;
varying vec3 v_wn;
varying float v_lawn;   // r18: how much of the fragment is open lawn, for its shade in light()
varying vec4 v_col;     // r21: the landform meshes' paint (systems/world/landforms.gd): r 0 = hanging roots, g 1 - weathered top
                        // (terrain tiles carry no colours: white, plain rock)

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
// the shade between the blades' roots near the camera: r19 the blades' own root colour (render/grass.gdshader ROOT_SUN),
// so no dark ground shows between the broad ribbons (web 0.6, 0.68, 0.74)
const vec3 ROOT_SHADE = vec3(0.76, 0.85, 0.88);
const vec3 ROOT_SHADE_GREY = vec3(0.745, 0.826, 0.914);   // the web's: a grey or wet day keeps it (r19)
// r19: the painted lawn's strokes, flecks and cavity at a little over half the web's strength (big soft shapes, little
// high-frequency noise in the mid field)
const float LAWN_DETAIL = 0.55;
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
// Travellers' streets. World metres keep the bond continuous across tile boundaries.
// Antialias each axis separately. The long joints survive glancing views even
// after the shorter cross joints have become smaller than one pixel.
vec3 tr_setts(vec2 xz, vec2 pixel, float dust, float shadow, float n, out vec3 relief) {
	vec2 p = xz + (texture(look_noise, xz * 0.62).gb - 0.5) * 0.031;
	float course = floor(p.y / 0.385);
	vec2 size = vec2(0.52 + 0.28 * tr_h21(vec2(9.1, course)), 0.385);
	vec2 q = p / size;
	q.x += tr_h21(vec2(course, 51.0)) * 0.36 + 0.5 * mod(course, 2.0);
	vec2 dice = tr_h22(floor(q));
	vec2 side = (fract(q) - 0.5) * size;
	vec2 margin = 0.5 * size - abs(side);
	float radius = 0.026 + 0.029 * dice.y;
	vec2 bevel = max(vec2(radius) - margin, vec2(0.0));
	float edge = min(min(margin.x, margin.y), radius - length(bevel));
	float px = mix(pixel.y, pixel.x, step(margin.x, margin.y));
	float aa = max(0.003, px * 0.52);
	float read = 1.0 - smoothstep(0.055, 0.26, px);
	float seam = (1.0 - smoothstep(0.009 - aa, 0.014 + aa, edge)) * read;
	float shoulder = (1.0 - smoothstep(0.006, 0.054 + aa, edge)) * read * (1.0 - seam);
	vec2 lip = sign(side) * bevel / max(0.001, length(bevel));
	relief = vec3(lip.x, 0.0, lip.y) * shoulder * 0.39;
	vec3 block = mix(vec3(0.58, 0.64, 0.72), vec3(1.13, 1.07, 0.96), dice.x);
	block *= 0.94 + 0.09 * smoothstep(0.04, 0.14, edge) + shoulder * (0.1 + 0.28 * dot(lip, mv_sun_dir.xz));
	block *= mix(vec3(1.08, 0.99, 0.91), vec3(0.83, 0.91, 1.0), n);
	vec3 joint = mix(vec3(0.25, 0.265, 0.3), vec3(0.28, 0.42, 0.18), shadow * smoothstep(0.25, 0.61, dust));
	return mix(vec3(0.83, 0.84, 0.84), mix(block, joint, 0.92 * seam), 1.0 - smoothstep(0.19, 0.49, max(pixel.x, pixel.y)));
}

// Compacted sand, intermittent tracks and different sizes of aggregate.
// Path is the unsigned distance to the nearest road from the bake.
vec3 tr_trail(vec2 xz, float path, float width, float px, float n, float soil, float moisture) {
	float across = path / max(width, 0.01);
	float grain = texture(look_noise, xz * 0.79).g;
	float dust = texture(ground_noise, xz / 2.82).r;
	float shoulder = smoothstep(0.48, 1.07, across + (grain - 0.5) * 0.26);
	float rut = 1.0 - smoothstep(0.025, 0.19, abs(across - 0.5 + (dust - 0.5) * 0.16));
	float tracks = rut * smoothstep(0.27, 0.68, n) * (1.0 - smoothstep(0.06, 0.31, px));
	vec3 d = mix(vec3(0.64, 0.445, 0.253), vec3(0.40, 0.207, 0.124), clamp(shoulder * 0.62 + soil * 0.35, 0.0, 1.0));
	d *= (0.91 + 0.18 * n + 0.13 * (grain - 0.5) + 0.17 * (dust - 0.5)) * (1.0 - 0.19 * tracks);
	d *= mix(vec3(1.0), vec3(0.62, 0.73, 0.86), moisture);
	float clear = 1.0 - smoothstep(0.023, 0.095, px);
	if (clear > 0.0) {
		vec3 cell = tr_vor(xz * vec2(3.9, 5.4), 0.86);
		float gather = 0.34 * dust + 0.19 * grain + 0.26 * shoulder + 0.37 * cell.z;
		float visible = smoothstep(0.53, 0.71, gather) * clear;
		float radius = 0.05 + 0.201 * fract(17.8 * cell.z);
		float top = 1.0 - smoothstep(radius - 0.068, radius + 0.055 + 1.5 * px, cell.x);
		float foot = 1.0 - smoothstep(radius, radius + 0.2, cell.x);
		vec3 chip = mix(vec3(0.58, 0.53, 0.47), vec3(0.95, 0.81, 0.61), fract(9.8 * cell.z));
		d = mix(d * (1.0 - 0.29 * foot * visible), chip, top * visible * 0.79);
	}
	return d;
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

// r21 rock: a noise on the face's own plane (x-facing: z, y; z-facing: x, y; the plan where it faces the sky), so a
// pattern never smears straight down a wall from the plan. s = 1 / scale along the face, 1 / scale up.
vec4 tr_face(sampler2D t, vec3 p, float wxz, float wy, vec2 s) {
	vec4 a = texture(t, vec2(p.z * s.x, p.y * s.y));
	vec4 b = texture(t, vec2(p.x * s.x, p.y * s.y) + 0.37);
	vec4 c = texture(t, p.xz * s.x + 0.61);
	return mix(mix(b, a, wxz), c, wy);
}
// r21 rock: vertical joints along a face (u m along it, y m up, sy the bed coordinate, aa the pixel size m). Master
// joints every ~14 m wander a little and run through the whole wall; cracks between them each live over their own
// span of beds and fade out at both ends, the spans staggered from crack to crack (never a brick grid).
// x = the dark joint 0..1, y = the chipped light edge beside it, z = the facet between master joints (id 0..1)
vec3 tr_joints(float u, float y, float sy, float aa) {
	float uw = u + 1.8 * sin(y * 0.047 + u * 0.013) + 0.7 * sin(y * 0.13 + u * 0.05);
	float cm = floor(uw / 14.0), fm = fract(uw / 14.0);
	float dm = (fm - 0.2 - 0.6 * tr_h21(vec2(cm, 1.7))) * 14.0;
	float wm = 0.16 + 0.22 * tr_h21(vec2(cm, 4.3));
	float on_m = step(0.3, tr_h21(vec2(cm, 2.9))) * (1.0 - smoothstep(0.35, 1.4, aa));
	float m = on_m * (1.0 - smoothstep(wm, wm + aa * 1.5, abs(dm)));
	float lit = on_m * smoothstep(wm, wm + aa, dm) * (1.0 - smoothstep(wm + 0.3, wm + 0.65 + aa * 1.5, dm));
	float cc = floor(uw / 6.0 + 0.5), fc = fract(uw / 6.0 + 0.5);
	float hc = tr_h21(vec2(cc, 8.1));
	float sp = sy / 2.6 + hc;
	float dc = abs(fc - 0.25 - 0.5 * tr_h21(vec2(cc, 5.3)) - 0.06 * sin(y * 0.37 + hc * 6.0)) * 6.0;
	float on_c = step(0.5, tr_h21(vec2(cc, floor(sp)) * 1.31)) * (1.0 - smoothstep(0.12, 0.5, aa));
	float c = on_c * (1.0 - smoothstep(0.06, 0.06 + aa * 1.5, dc)) * smoothstep(0.0, 0.18, fract(sp)) * smoothstep(1.0, 0.75, fract(sp));
	return vec3(max(m, c * 0.75), lit, tr_h21(vec2(cm, 0.3)));
}

#include "res://render/lake_front.gdshaderinc"

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bank = mv_lake_bank(v_wp.xz, UV2);
	VERTEX.y += bank;
	v_wp.y += bank;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_col = COLOR;
}

#include "res://render/lee_snow.gdshaderinc"

void fragment() {
	vec2 xz = v_wp.xz;
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 pixel = fwidth(xz);
	float px = max(length(dFdx(xz)), length(dFdy(xz)));
	float face_px = max(length(dFdx(v_wp)), length(dFdy(v_wp)));
	float n1 = mv_fbm4(look_noise, xz / 23.0);
	float n2 = mv_fbm4(look_noise, xz / 6.1 + 0.37);
	float nb = mv_fbm4(look_noise, xz / 97.0 + 0.71);
	vec4 f = vec4(v_wp.y, 99.0, 99.0, 0.0);
	if (has_field) f = texture(field, (xz - field_rect.xy) / field_rect.zw);
	float h = v_wp.y - sea_level;
	float slope = 1.0 - v_wn.y;
	// r21: a landform's talus (map_tint.w, the Frostwatch): pale scree from ~28 deg, in tongues the grass runs up between
	float scr = 0.0;
	for (int i = 0; i < map_tint_n; i++)
		scr = max(scr, map_tint[i].w * (1.0 - smoothstep(map_tint[i].z * 0.75, map_tint[i].z, length(xz - map_tint[i].xy))));
	float tongue = smoothstep(0.38, 0.62, n1 * 0.7 + n2 * 0.3);
	float rock = smoothstep(0.16 - 0.05 * scr * tongue, 0.27 - 0.13 * scr * tongue, slope + (n2 - 0.5) * 0.08);
	// A broken piece of the face is still stone on its upper surface.
	float outcrop = 1.0 - step(0.5, v_col.b);
	rock = max(rock, outcrop);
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
	c = mv_woodland(c, wood);
	float gaps = smoothstep(0.46, 0.73, n3 * 0.62 + n4 * 0.38 + 0.08 * curv);
	vec3 humus = mix(vec3(0.185, 0.116, 0.063), vec3(0.324, 0.255, 0.103), n4);
	c = mix(c, humus, wood * gaps * 0.76);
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
		c *= mix(vec3(1.0), ga.rgb * 2.0, det_k * (1.0 - wood) * LAWN_DETAIL);
		dn_acc = gn;
		float flecks = gn.a * det_k * (1.0 - wood);
		if (flecks > 0.002) {
			float broad = texture(ground_noise, xz / 128.0 + 0.31).g;
			float drift = meadow_ribbon(xz, broad, texture(ground_noise, xz / 20.0 + 0.42).b);
			float pick = smoothstep(0.38, 0.62, texture(ground_noise, xz / 52.0 + 0.12).r);
			vec3 tone = meadow_petal(pick, smoothstep(0.47, 0.7, broad), 1.0 - smoothstep(17.0, 33.0, f.b), xz);
			float room = smoothstep(3.15, 5.5, f.g) * smoothstep(9.5, 13.0, f.b);
			c = mix(c, tone, clamp(room * drift * 0.62 * flecks * LAWN_DETAIL, 0.0, 0.3));
		}
	}
	// ---- farm plots round the hometown (web paddyFarm + plot grid): flooded rice beds with the sky in them, tilled
	// furrows, ripe rice stubble (golden tops from afar), vegetable rows, grass dikes between the plots
	vec3 paddy_sky = vec3(0.0);      // what the flooded beds mirror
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
			float flooded = 1.0 - smoothstep(0.008, 0.045, slope);
			vec3 water = vec3(0.0), damp = mix(vec3(0.1683, 0.1714, 0.0595), vec3(0.2582, 0.2623, 0.0823), g2 * 0.62 + rows * 0.3);
			vec3 eye = normalize(v_wp - cam), ray = mv_paddy_ray(look_noise, xz, eye, px), sky = mix(mv_hor, mv_zen, pow(ray.y, 0.6));
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
			vec4 at = sky_vp * vec4(ray, 0.0);
			if (at.w > 1e-4) {
				vec2 su = at.xy / at.w * vec2(0.5, -0.5) + 0.5, se = min(su, 1.0 - su);
				sky = mix(sky, textureLod(sky_tex, clamp(su, 0.002, 0.998), 0.0).rgb, smoothstep(0.0, 0.05, min(se.x, se.y)));
			}
#endif
			// close by the plants themselves stand in the water, farther off their rows close to a tint
			vec4 bed = mv_paddy(look_noise, v_wp, eye, v_wn, mix(rows, 0.5, 0.7) * mix(0.08, 0.62, dmix), px, sky, water);
			// the other plots thin out into the meadow; water ends at a bund
			dike = max(dike, max(bed.w * step(0.5, flooded), max(1.0 - smoothstep(0.05, 0.12, abs(farm_k - 0.40)), 1.0 - smoothstep(0.05, 0.14, abs(flooded - 0.5))) * smoothstep(0.3, 0.5, flooded)));
			flooded = smoothstep(0.45, 0.55, flooded);
			farm_k = mix(farm_k, smoothstep(0.26, 0.34, farm_k), flooded);
			paddy_sky = bed.rgb * flooded * farm_k * (1.0 - dike);
			fc = mix(mix(damp, vec3(0.1559, 0.3419, 0.0802), (0.1 + 0.56 * dmix) * rows), water, flooded);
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
			// The lip catches a narrow warm highlight. The sheltered side
			// retains moisture and a broken line of dark soil after rain.
			float furrow_grain = texture(look_noise, xz * 1.74).r;
			float furrow_cut = TAU * fu + (furrow_grain - 0.5) * 1.3;
			float furrow_moist = smoothstep(0.23, 0.79, 0.57 * n3 + 0.43 * furrow_grain);
			float furrow_clod = smoothstep(0.63, 0.81, furrow_grain + 0.091 * sin(furrow_cut));
			vec3 furrow_ridge = mix(vec3(0.64, 0.58, 0.59), vec3(1.46, 1.22, 0.93), smoothstep(-0.6, 0.71, sin(furrow_cut + 0.67)));
			furrow_ridge *= 1.04 - furrow_moist * 0.25 + 0.28 * furrow_clod;
			fc *= mix(vec3(1.0), so * mix(vec3(1.0), furrow_ridge, fk), det_k);
		} else if (r < 0.8) {
			vec3 stubble = mix(vec3(0.2159, 0.1356, 0.0467), vec3(0.3613, 0.314, 0.0865), rows * 0.48 + n3 * 0.32);
			vec3 tops = mix(vec3(0.3372, 0.3185, 0.0685), vec3(0.6172, 0.4287, 0.0976), rows * 0.64 + g2 * 0.29);
			fc = mix(stubble, tops, 0.25 + 0.75 * dmix) * (1.0 - contact * 0.13);
		} else {
			fc = mix(VEG_B, VEG_A, smoothstep(0.35, 0.65, rows));
		}
		float furrow_bank = 1.0 - smoothstep(0.43, 0.92, bank_d + 0.17 * (n3 - 0.5));
		fc = mix(fc, DIKE * (0.72 + 0.33 * n3 + 0.22 * g2), dike);
		fc *= 1.0 - 0.31 * max(0.0, furrow_bank - dike);
		c = mix(c, fc, farm_k);
	}
	// paths: packed earth with a ragged edge; inside a settlement 0.7 m wider and paved (dirt yards stay earth)
	float pave = max(1.0 - smoothstep(-1.1, 0.1, f.g), in_set * ((set_kind == 3.0 || set_kind == 4.0) ? 0.0 : 1.0));
	float pw_t = path_width + 0.7 * in_set;
	float verge = (n3 - 0.5) * 0.47 + (n2 - 0.5) * 0.28;
	float path = 1.0 - smoothstep(pw_t * 0.64, pw_t + 0.5 * n2, f.g - verge * (1.0 - pave));
	vec3 dirt = mv_linear_input(dirt_col) * (0.9 + 0.2 * n2);
	if (path > 0.001 && det_k > 0.0 && pave < 0.999) {
		float shade = min(1.0, 0.43 * mv_weather.y + 0.55 * (1.0 - smoothstep(8.0, 24.0, f.b)) + 0.28 * smoothstep(0.42, 0.68, n4));
		dirt = mix(dirt, tr_trail(xz, f.g, pw_t, px, n3, n2, shade), det_k);
	}
	dirt *= mix(vec3(1.06, 1.043, 0.995), vec3(0.905, 0.905, 0.97), wood);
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
			// The central market was raked gravel. Keep its ochre rim and
			// set the travelled part in warm, staggered limestone courses.
			vec3 slope_n;
			vec3 ashlar = tr_setts(xz, pixel, n4, f.a, n3, slope_n);
			float apron = 1.0 - smoothstep(0.88, 0.99, rr + (n3 - 0.5) * 0.045);
			float ring = abs(set_d - set_r * 0.83);
			float ribbon = 1.0 - smoothstep(0.29, 0.315 + px, ring);
			vec3 bond = mix(vec3(0.68, 0.587, 0.465), vec3(0.38, 0.36, 0.375), 0.94 * ribbon);
			bond += vec3(0.19, 0.134, 0.06) * (1.0 - smoothstep(0.016, 0.04 + px, abs(ring - 0.225)));
			vec3 gravel = GRAVEL_W * (0.82 + 0.24 * n4) * mix(vec3(1.0), tr_pebbles(xz, px), det_k * 0.47);
			pc = mix(gravel, bond * mix(vec3(0.84), ashlar, det_k), apron);
			ridge_n = slope_n * (apron * det_k);
			ph = mix(0.43, 0.64, apron);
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
	c = mix(c, mv_linear_input(sand_col) * (0.92 + 0.12 * n2), clamp(sea_bank, 0.0, 1.0));
	float bank = clamp(sea_bank + gbank, 0.0, 1.0);
	// wet sand / damp ground at the water line and along walls (a plaza has its own damp foot of the wall)
	float wet = (1.0 - smoothstep(0.0, 0.5, h)) + f.a * 0.5 * (1.0 - plaza);
	det_k *= smoothstep(-0.65, -0.12, h);      // the bed is plain: through clear water no edge of the beach's detail shows
	c = mix(c, c * vec3(0.66, 0.69, 0.72), clamp(wet, 0.0, 1.0) * 0.85);
	// Near the bank pick out small groups of smooth shingle. Fade with pixel footprint,
	// then use the existing broad wet colour at distance and below the surface.
	float shingle = bank * (1.0 - smoothstep(0.009, 0.028, px)) * smoothstep(-0.45, 0.14, h);
	if (shingle > 0.01) {
		vec3 cobble = tr_vor(xz * vec2(7.7, 11.0), 0.77);
		float bead = (1.0 - smoothstep(0.19, 0.38, cobble.x)) * smoothstep(0.14, 0.57, cobble.y - cobble.x);
		float group = smoothstep(0.43, 0.69, n3 * 0.42 + n4 * 0.18 + cobble.z * 0.4);
		c *= mix(vec3(1.0), mix(vec3(0.69, 0.74, 0.81), vec3(1.48, 1.38, 1.24), bead),
			shingle * group * (0.48 + 0.37 * gbank));
	}
	// The high tide leaves contour bands of wet sand, a fine bright
	// seam of shell and ripples skewed by the prevailing wind.
	if (sea_bank > 0.01 && h > -0.65 && det_k > 0.0) {
		float tide = h + (n3 - 0.5) * 0.28 + (n2 - 0.5) * 0.28;
		float damp_sand = 1.0 - smoothstep(0.18, 0.89, tide);
		float shell = 1.0 - smoothstep(0.015, 0.064 + px, abs(tide - 0.56));
		float ripple = sin(dot(xz, vec2(6.5, 14.8)) + 6.0 * n3 + 3.7 * n2);
		vec3 beach = c * mix(vec3(1.04, 0.99, 0.9), vec3(0.63, 0.76, 0.89), damp_sand);
		beach *= 1.0 + (0.09 * ripple * ripple + 0.08 * ripple) * smoothstep(0.37, 0.72, n4) * (1.0 - smoothstep(0.06, 0.18, px));
		beach += shell * vec3(0.19, 0.17, 0.14) * smoothstep(0.23, 0.6, n4);
		c = mix(c, beach, det_k * sea_bank);
	}
	// steep ground: painted natural rock (r21, docs/systems/map-design.md §6: Zhangjiajie, Ha Long, Étretat, the
	// Dolomites; the web's stratified rock before). Beds of varied thickness (3.6-30 m) that dip and undulate, their
	// bedding planes pinching out along the face, hard beds standing out as chipped ledges over recessed soft ones;
	// long vertical master joints through the whole wall and shorter cracks ending at staggered heights; tall facets
	// between the joints; warm / cool zones, wet dark rock at the sea with weed below, paler weathered tops, grass and
	// moss on the ledges, dark drip stains hanging from the lips; per landform (map_tint_style) black algae streaks,
	// flint bands in chalk, joint and ledge-green strength. Big flat shapes in two tones, no fine noise.
	vec3 rock_n = vec3(0.0);
	vec3 grass_c = c;
	float yb = v_wp.y + (g1 - 0.5) * 14.0 + (nb - 0.5) * 7.0;   // beds dip and undulate a few metres over hundreds
	float sy = (yb + 2.2 * sin(yb * 0.117 + 0.4) + 1.0 * sin(yb * 0.29 + 1.3) + 0.4 * sin(yb * 0.61 + 2.1)) / 6.4;
	float fw_sy = fwidth(sy);   // outside the branch: derivatives need the whole quad
	vec3 aw = pow(abs(v_wn), vec3(4.0));
	aw /= aw.x + aw.y + aw.z + 1e-5;
	float wxz = aw.x / max(aw.x + aw.z, 1e-4);   // 1: an x-facing face (its plane z, y), 0: z-facing (x, y)
	if (rock > 0.01) {
		float bid = floor(sy), fs = fract(sy);
		float bh = tr_h21(vec2(bid, 3.1) * 13.7), bh0 = tr_h21(vec2(bid - 1.0, 3.1) * 13.7);
		float lf = 1.0 - smoothstep(0.06, 0.25, fw_sy);
		float steep_j = smoothstep(0.32, 0.6, slope);
		float aa = face_px + 1e-3;
		vec3 tint = vec3(1.0);
		// In the map bake the four tints are scree, karst, tepui and chalk.
		// Use their existing feathered masks so ordinary ground is unchanged.
		vec4 region = vec4(0.0);
		vec4 sty = vec4(0.0, 0.0, 0.6, 0.4);   // the island's own rock outside the landforms
		for (int i = 0; i < map_tint_n; i++) {
			float tk = 1.0 - smoothstep(map_tint[i].z * 0.75, map_tint[i].z, length(xz - map_tint[i].xy));
			region[i] = tk;
			tint *= mix(vec3(1.0), map_tint_col[i], tk);
			sty = mix(sty, map_tint_style[i], tk);
		}
		// the face's noises: tone zones (~45 m), patches (~9 m along, 7 m up), streaks (2.4 m across, 28 m down)
		vec4 zA = tr_face(ground_noise, v_wp, wxz, aw.y, vec2(1.0 / 45.0, 1.0 / 45.0));
		vec4 zB = tr_face(look_noise, v_wp, wxz, aw.y, vec2(1.0 / 9.0, 1.0 / 7.0));
		vec4 zS = tr_face(ground_noise, v_wp, wxz, aw.y, vec2(1.0 / 2.4, 1.0 / 28.0));
		vec3 jt = mix(tr_joints(v_wp.x, v_wp.y, sy, aa), tr_joints(v_wp.z, v_wp.y, sy, aa), wxz);
		float joint = jt.x * steep_j * (0.55 + 0.6 * sty.z);
		// bedding: a hard bed ends in a ledge (its lip lit, chipped into lengths), the soft bed over a hard one is
		// recessed (its foot in shade); the planes pinch out along the face
		float hard = smoothstep(0.55, 0.75, bh);
		float pinch = smoothstep(0.35, 0.6, zA.g + 0.25 * (bh - 0.5));
		float chip = smoothstep(0.3, 0.55, zB.r);
		float lip = smoothstep(0.86 + 0.06 * zB.g, 0.975, fs) * lf * pinch * mix(0.2, 1.0, hard) * chip;
		float under = (1.0 - smoothstep(0.0, 0.14, fs)) * lf * pinch * smoothstep(0.55, 0.75, bh0);
		// colour: warm / cool zones, a faint tone per bed, the facets a touch apart
		// talus: no beds, no ledges; the gravel in soft two-tone patches and runnels
		float talus = scr * (1.0 - smoothstep(0.26, 0.38, slope));
		lip *= 1.0 - talus;
		under *= 1.0 - talus;
		vec3 rc = mix(mv_linear_input(rock_dark), mv_linear_input(rock_col), 0.35 + 0.65 * smoothstep(0.15, 0.85, 0.55 * zA.r + 0.25 * bh + 0.2 * jt.z));
		vec3 grav = mv_linear_input(rock_col) * mix(0.74, 1.04, smoothstep(0.44, 0.56, zB.r * 0.55 + zS.r * 0.45));
		grav *= mix(vec3(1.04, 1.0, 0.94), vec3(0.95, 0.98, 1.04), smoothstep(0.4, 0.6, zA.b));
		rc = mix(rc, grav, talus);
		rc *= mix(vec3(1.06, 1.0, 0.91), vec3(0.94, 0.98, 1.05), smoothstep(0.38, 0.62, zA.b)) * (0.95 + 0.1 * bh);
		// weathered tops: what faces the sky and the landforms' crowns (v_col.g) bleach paler and warmer
		float wtop = clamp(smoothstep(0.1, 0.42, v_wn.y) * 0.55 + (1.0 - v_col.g) * 0.8, 0.0, 1.0);
		rc = mix(rc, rc * vec3(1.17, 1.14, 1.08), wtop);
		rc *= (1.0 + 0.13 * lip) * (1.0 - 0.3 * under) * (1.0 - 0.5 * joint) * (1.0 + 0.1 * jt.y * steep_j);
		// drip stains hanging from the lips (and, by style, black algae streaks down the whole wall: Roraima)
		float drip = smoothstep(0.5, 0.7, zS.r);
		float below = smoothstep(0.25, 0.9, fs) * (1.0 - smoothstep(0.95, 0.985, fs)) * pinch * mix(0.25, 1.0, hard);
		float stain = drip * max(below * 0.85, sty.x * smoothstep(0.42, 0.75, zS.g)) * steep_j;
		rc = mix(rc, rc * vec3(0.5, 0.49, 0.48), stain * 0.7);
		// flint bands in the chalk: thin dark nodule rows along the bedding, broken into lengths (Étretat)
		if (sty.y > 0.01) {
			float fy = yb / 3.4 + 0.3 * sin(yb * 0.21) + 0.15 * (zA.g - 0.5);
			float fd = abs(fract(fy) - 0.5) * 3.4;
			float flint = (1.0 - smoothstep(0.12, 0.12 + aa * 1.5, fd)) * smoothstep(0.36, 0.5, zB.b) * (1.0 - smoothstep(0.15, 0.5, aa))
				* step(0.3, tr_h21(vec2(floor(fy), 2.3)));
			rc = mix(rc, vec3(0.16, 0.16, 0.17), flint * 0.5 * sty.y * steep_j);
			rc *= 1.0 - 0.03 * sty.y * smoothstep(0.15, 0.5, aa);
		}
		// grass and moss on the ledges and shelves, a green seep under the greener lips; little above the tree line
		float high = smoothstep(175.0, 235.0, v_wp.y + (zA.r - 0.5) * 50.0);
		float tuft = smoothstep(0.42, 0.62, zB.g + 0.3 * sty.w);
		float green = clamp(smoothstep(0.3, 0.6, v_wn.y) * (0.55 + 0.45 * tuft) + lip * tuft * (0.5 + 0.7 * sty.w), 0.0, 1.0) * (1.0 - high);
		green *= 1.0 - talus * (1.0 - 0.85 * smoothstep(0.55, 0.72, zB.g));   // the scree mostly bare
		rc = mix(rc, mix(ROCK_MOSS * (0.85 + 0.3 * zB.r), grass_c, 0.55), green * (0.85 - 0.74 * outcrop));
		float seep = drip * below * smoothstep(0.5, 0.72, zS.b) * sty.w * (1.0 - high);
		rc = mix(rc, ROCK_MOSS * 0.75, seep * 0.45);
		// Larger colour planes survive flight distances. Preserve the existing
		// joints, bench lip light and tide line when pushing the hues apart.
		float stratum = smoothstep(0.36, 0.55, zA.g * 0.58 + zS.b * 0.21 + 0.21 * jt.z);
		float bench = smoothstep(0.26, 0.43, v_wn.y + lip * 0.27 + 0.15 * (zB.b - 0.5));
		float dark = 1.0 - smoothstep(6.0, 98.0, h + 18.0 * (zA.b - 0.5));
		rc *= mix(vec3(1.0), mix(vec3(0.35,0.54,0.89), vec3(0.69,0.83,1.08), stratum), region.x * smoothstep(92.0, 163.0, h));
		rc *= mix(vec3(1.0), mix(vec3(0.32,0.56,0.79), vec3(0.85,0.93,0.93), stratum * 0.81 + 0.19 * wtop), region.y);
		rc = mix(rc, vec3(0.065,0.18,0.22) + rc * 0.35, region.y * dark * 0.64);
		rc *= mix(vec3(1.0), mix(vec3(0.27,0.28,0.4), vec3(0.88,0.58,0.49), stratum) * (1.0 - 0.31 * dark), region.z);
		float algae = smoothstep(0.51, 0.68, zS.r * 0.45 + zA.g * 0.4 + zB.b * 0.15 + 0.16 * dark);
		rc = mix(rc, vec3(0.034, 0.083, 0.064), region.z * algae * 0.76);
		rc = mix(rc, mix(vec3(0.033,0.12,0.084), vec3(0.29,0.42,0.09), zB.r), bench * max(region.y, region.z) * (0.81 - 0.61 * outcrop));
		float notch = 1.0 - smoothstep(2.1, 7.8, h - 1.6 * zB.b);
		float chalk = smoothstep(0.15, 0.24, abs(fs - 0.58) + 0.18 * (zB.r - 0.5));
		rc *= mix(vec3(1.0), mix(vec3(1.0,1.12,1.24) * (0.82 + 0.19 * chalk), vec3(0.34,0.52,0.62), notch), region.w);
		// the sea: dark wet rock up to an uneven tide line, weed below the water line
		float tide = 1.5 + 1.1 * zB.b;
		float wetb = (1.0 - smoothstep(tide - 0.15, tide + 0.15 + aa, h)) * smoothstep(-1.4, -0.3, h);
		rc = mix(rc, rc * vec3(0.48, 0.5, 0.5), wetb * 0.85);
		rc = mix(rc, vec3(0.11, 0.13, 0.08), 0.5 * (1.0 - smoothstep(-0.2, 0.6, h)) * smoothstep(-2.5, -0.5, h));
		// the rock a fall runs down: dark and wet, moss at its edges (so the white sheet reads against it)
		float wetf = 0.0, wedge = 0.0;
		for (int i = 0; i < map_wet_n; i++) {
			float dw = length(xz - map_wet[i].xy);
			float below = 1.0 - smoothstep(map_wet[i].w - 1.0, map_wet[i].w + 2.0, v_wp.y);
			wetf = max(wetf, (1.0 - smoothstep(map_wet[i].z * 0.6, map_wet[i].z, dw)) * below);
			wedge = max(wedge, smoothstep(map_wet[i].z * 0.6, map_wet[i].z, dw) * (1.0 - smoothstep(map_wet[i].z, map_wet[i].z * 1.5, dw)) * below);
		}
		rc = mix(rc, rc * vec3(0.4, 0.43, 0.42), wetf * 0.85);
		rc = mix(rc, ROCK_MOSS * 0.9, wedge * smoothstep(0.4, 0.6, zB.g) * 0.6);
		// Tilted cleavage on the alpine faces, low dipping sandstone
		// benches on the table and thin, near-horizontal chalk beds.
		// World y remains a separate coordinate even on a sheer wall.
		float site_rock = max(max(region.x,region.y),max(region.z,region.w));
		float bevel = 0.0;
		if (site_rock > 0.001) {
			float dip = dot(xz,vec2(0.39,-0.27)) * (0.072+region.x*0.88+region.y*0.36);
			float seam_y = h + dip + (zB.b-0.5)*0.45 + (zA.r-0.5)*3.2;
			float pitch = 2.73+region.x*1.63+region.z*1.55-region.w*0.92;
			float bed = seam_y / pitch + 0.145*sin(seam_y*0.69+zA.g*4.3);
			float split = (fract(bed)-0.5)*pitch;
			float widths = smoothstep(0.2,0.72,zB.r*0.68+0.32*jt.z);
			float flake = (1.0-smoothstep(0.026,0.12+aa*0.7,abs(split)))*widths;
			float facing = smoothstep(0.08,0.48,v_wn.y);
			float weight = site_rock * (1.0-talus*0.85) * (1.0-0.63*facing);
			float ledge = (1.0-smoothstep(0.04,0.17+aa,abs(split-0.19))) * widths;
			float fossil = smoothstep(0.5,0.72, zA.b*0.38 + zB.b*0.32 + tr_h21(vec2(floor(bed),4.7))*0.30);
			float fine = 1.0-smoothstep(0.16,0.83,aa);
			bevel = weight * fine * (ledge-0.91*flake);
			rc *= 1.0 + weight*(0.14*fossil - 0.105 + fine*(0.19*ledge-0.54*flake));
			// A second set of fractures terminates against the bedding.
			float tilt = dot(xz,vec2(0.86,0.71)) + 0.32*h + 0.48*zB.a + 0.51*zA.r;
			float crack = abs(fract(tilt*0.51+floor(bed)*0.34)-0.5);
			float fleck = (1.0-smoothstep(0.005,0.023+aa*0.45,crack))*smoothstep(0.32,0.66,zB.g);
			rc *= 1.0-weight*fine*fleck*0.42;
			float rust = region.z*smoothstep(0.32,0.76,zB.g)*(1.0-wetf);
			rc *= mix(vec3(1.0),vec3(1.36,0.93,0.75),rust*0.71);
			float fern = max(region.y,region.z)*smoothstep(0.20,0.62,v_wn.y+ledge*0.48)
				* smoothstep(0.32,0.61,zB.b+0.09*wedge);
			rc = mix(rc, mix(vec3(0.048,0.17,0.091),vec3(0.27,0.39,0.094),zB.r),fern*0.78);
			float splash = smoothstep(-0.15,0.32,h)*(1.0-smoothstep(1.2,3.8,h+zB.g*1.8));
			rc = mix(rc,vec3(0.079,0.139,0.087)+0.15*rc,region.w*splash*0.76);
		}
		// hanging roots and vines under the floating isles (v_col.r)
		rc = mix(rc, mix(vec3(0.17, 0.11, 0.06), vec3(0.11, 0.25, 0.05), smoothstep(0.35, 0.65, zB.g)), 1.0 - v_col.r);
		rc *= tint * mix(1.0, 0.62 + 0.47 * v_col.a, outcrop);
		// normals: the facets turn a little about the vertical, ledges tip up, recesses down
		float ang = (jt.z - 0.5) * 0.6 * steep_j;
		vec3 rn = vec3(v_wn.x * cos(ang) - v_wn.z * sin(ang), v_wn.y, v_wn.x * sin(ang) + v_wn.z * cos(ang));
		rn = normalize(rn + vec3(0.0, 1.5, 0.0) * lip + vec3(0.0,0.81*bevel,0.0) - vec3(0.0, 0.6, 0.0) * under);
		rock_n = (rn - v_wn) * rock;
		c = mix(c, rc, rock);
	}
	// round 20: the Frostwatch's snow where tools/map/gen-map.mjs lays it (map_snow_tex: ledges and gentle ground above
	// the line, the high faces, the couloirs' floors far below it), broken by noise; meshes over the ground take ledges
	float map_snow_k = 0.0;
	if (map_snow.w < 1e8) {
		float zr = 1.0 - smoothstep(map_snow.z * 0.8, map_snow.z, length(xz - map_snow.xy));
		if (zr > 0.0) {
			float on_ground = 1.0 - smoothstep(1.5, 4.0, abs(f.r - v_wp.y));
			float mask = map_snow_rect.w > 0.5 ? texture(map_snow_tex, (xz - map_snow_rect.xy) * map_snow_rect.z).r : 0.0;
			float lie = mask * on_ground * smoothstep(0.08, 0.26, v_wn.y) * zr;
			float line = map_snow.w + (g2 - 0.5) * 42.0 + (n1 - 0.5) * 18.0;
			float above = smoothstep(line - 19.0, line + 8.0, h) * zr;
			// Wind scour exposes the ribs. Snow stays in vertical gullies and
			// runs much lower on shelves than on the steep, sun-facing fins.
			vec4 flake = tr_face(look_noise, v_wp, wxz, aw.y, vec2(0.103, 0.026));
			float gust = dot(v_wn.xz, vec2(0.094,-0.084));
			float chute = (flake.r - 0.5) * 0.49 + (g1 - 0.5) * 0.23 + (n2 - 0.5) * 0.09;
			float crest = smoothstep(line - 4.0, line + 85.0, h);
			float ledge = smoothstep(0.31, 0.44, v_wn.y + chute + gust + 0.14 * crest);
			float glacial = above * ledge;
			// Dark fractured ribs between wind-packed cornices. The highest
			// point still carries snow on top, not down every exposed face.
			float shelf = smoothstep(0.18,0.52,v_wn.y + chute + gust);
			float cuts = sin(dot(xz,vec2(0.65,-0.49)) + h*0.38 + flake.r*5.2);
			float scour = smoothstep(-0.72,0.22,cuts+0.58*gust) * (1.0-shelf);
			glacial *= 1.0 - 0.94*scour;
			lie *= 1.0 - 0.72*scour;
			float strata = smoothstep(0.33,0.69,flake.g+0.21*(flake.a-0.5)+0.127*cuts);
			float wall = above * (1.0 - smoothstep(0.31,0.71,v_wn.y));
			vec3 shale = mix(vec3(0.083,0.123,0.21),vec3(0.32,0.36,0.47),strata);
			c = mix(c,shale*(0.76+0.38*flake.b),wall*(0.62+0.28*scour));
			// Broken dipping seams and finer wind-driven rime. Only sample at
			// walking distance on the upper headwall.
			if (above > 0.02 && dist < 104.0) {
				vec4 grain = tr_face(look_noise, v_wp, wxz, aw.y, vec2(0.41,0.23));
				float near_k = above * (1.0-smoothstep(38.0,104.0,dist)) * (1.0-smoothstep(0.037,0.133,face_px));
				float joint = abs(fract(0.47*flake.g+0.124*grain.g+0.089*h+dot(xz,vec2(-0.19,0.23)))-0.5);
				float seam = (1.0-smoothstep(0.002,0.026,joint))*smoothstep(0.21,0.49,grain.r);
				c *= 1.0 + near_k*(0.19*(grain.g-0.5) - 0.28*seam);
				rock_n += (grain.rgg-0.5)*0.099*near_k;
				glacial *= 1.0-0.24*wall*near_k*smoothstep(0.46,0.61,grain.r);
			}
			// At mountain scale the smaller ledges merge into snowfields.
			// Keep the vertical ribs visible through the snow, even from the shore.
			float crown = smoothstep(line + 18.0, line + 438.0, h + 135.0 * (g2 - 0.5)) * zr;
			float fold = clamp(v_wn.y + 0.41 * (g1 - 0.45) + 0.21 * gust + 0.09 * chute, -0.1, 1.0);
			float pack = crown * smoothstep(0.04, 0.31, fold + 0.13 * crown);
			map_snow_k = clamp(max(max(lie, glacial), pack), 0.0, 1.0);
			vec3 ice = mix(vec3(0.42,0.68,0.9), vec3(0.94,0.98,1.0), smoothstep(0.06,0.52,v_wn.y + 0.22 * crest + chute));
			ice = mix(ice*vec3(0.57,0.73,0.97), ice, smoothstep(0.08,0.67,v_wn.y+0.23+chute-scour*0.31));
			c = mix(c, ice * (0.91 + 0.13 * flake.b), map_snow_k);
			rock_n *= 1.0 - map_snow_k;
		}
	}
	if (xz.x > 108.0 && xz.x < 466.0 && xz.y < -424.0 && xz.y > -766.0) {
		float east = lee_snow(xz, g2);
		map_snow_k = max(map_snow_k, east);
		c = mix(c, mix(vec3(0.63, 0.79, 0.93), vec3(0.96, 0.98, 1.0), n1), east);
		rock_n *= 1.0 - east;
	}
	// sea bed below the water line
	c = mix(c, c * vec3(0.62, 0.72, 0.74), 1.0 - smoothstep(-1.5, 0.0, h));
	float bare = 0.0, frost = 0.0;   // magic's bare earth, burn / wet / frost (render/marks.gdshaderinc)
	c = mv_marks_ground(c, xz, n3, 1.0 - smoothstep(-0.3, 0.0, h), bare, frost);
	// open grass (web 'grassy'): the lawn's cavity, then near the camera the cool shade between the blades' roots,
	// turning into the blade tops' colour from ~8 m on (x 0.6 of the web's GRASS_TOP: the client's blades)
	float grassy = (1.0 - path) * (1.0 - clamp(bank, 0.0, 1.0)) * (1.0 - rock) * (1.0 - farm_k) * (1.0 - plaza_m)
		* smoothstep(-1.5, 0.0, h) * (1.0 - bare) * (1.0 - map_snow_k);
	c *= mix(1.0, 0.55 + 0.45 * dn_acc.b, 0.5 * LAWN_DETAIL * det_k * grassy);
	v_lawn = grassy;
	c *= mix(vec3(1.0), mix(mix(ROOT_SHADE, ROOT_SHADE_GREY, mv_sky.z), mix(vec3(1.0), GRASS_TOP, 0.6), smoothstep(3.0, 32.0, dist)), grassy);
	// frost on the lawn near the eye lies in the blades' shade (the web's frosted carpet shows dark slate between white
	// tips there, its blades' shadow map; the client's grass casts none, so a white ground glared between the blades)
	c *= mix(vec3(1.0), FROST_SHADE, frost * grassy * (1.0 - smoothstep(3.0, 6.0, dist)));
	// the lawn's relief normal (web: gentle, the toon ramp turns strong relief into speckle)
	vec2 dn = (dn_acc.xy * 2.0 - 1.0) * 0.55 * (1.0 - smoothstep(TR_NEAR * 0.5, TR_NEAR * 0.95, dist)) * grassy;
	ridge_n += vec3(dn.x, 0.0, dn.y) + rock_n;
	// Distant grass loses its individual blades. Shape the valley by the
	// measured curvature, with bands of cool woodland below the actual crowns.
	float panorama = smoothstep(92.0, 520.0, dist) * (1.0 - plaza_m);
	float cut = smoothstep(-0.38, 0.58, curv + (g1 - 0.5) * 0.92);
	float hollow = clamp(0.42 * cut + 0.6 * wood + 0.26 * (1.0 - g0), 0.0, 1.0);
	vec3 meadow_tint = mix(vec3(1.07, 1.06, 0.71), vec3(0.41, 0.78, 1.14), hollow);
	c *= mix(vec3(1.0), meadow_tint, panorama * grassy * 0.84);
	c += vec3(0.006, 0.019, 0.043) * hollow * panorama * grassy;
	// Break broad slopes into windward gold and cooler, damper folds.
	// Flattened shapes span a few tens of metres without adding fine grain.
	float swale = 0.47 * g1 + 0.29 * g2 + 0.24 * n4 - v_wn.x * 0.32 + v_wn.z * 0.16;
	float ridge = smoothstep(0.45, 0.56, swale - 0.07 * wood);
	vec3 plane = mix(vec3(0.58, 0.84, 1.19), vec3(1.29, 1.10, 0.78), ridge);
	c *= mix(vec3(1.0), plane, grassy * smoothstep(26.0, 130.0, dist) * (0.80 - 0.38 * mv_sky.z));
	// Thin tilted seams over long exposed faces. The warp follows world
	// metres, with wider spacing at distance, never screen-space hatching.
	float cliffs = panorama * rock * (1.0 - bank);
	float shelf_phase = h * 0.51 + dot(xz, vec2(0.067, -0.11)) + g1 * 4.7 + g2 * 1.21;
	float shelf = smoothstep(0.4, 0.96, sin(shelf_phase)) * smoothstep(0.22, 0.77, g1);
	vec3 mineral = mix(vec3(0.68, 0.78, 0.99), vec3(1.18, 1.10, 0.95), g0 + 0.24 * shelf);
	c *= mix(vec3(1.0), mineral * (0.93 + 0.21 * shelf), cliffs * 0.94);
	// At a distance resolve large, inclined beds rather than repeating the
	// same few-metre fracture pattern hundreds of times up the headwall.
	float wall_scale = smoothstep(128.0, 372.0, dist) * smoothstep(92.0, 203.0, h) * rock * (1.0 - smoothstep(-410.0, -315.0, xz.y));
	if (wall_scale > 0.001) {
		float bed_y = h + dot(xz, vec2(0.13, -0.16)) + g1 * 21.0 + g0 * 54.0;
		float sediment = 0.55 + 0.23 * sin(0.059 * bed_y) + 0.17 * cos(0.021 * bed_y + g1 * 5.2);
		float edge_lit = 0.86 + 0.27 * smoothstep(-0.4, 0.75, v_wn.x * 0.8 - v_wn.z * 0.3);
		vec3 bed_color = mix(vec3(0.10, 0.14, 0.22), vec3(0.39, 0.41, 0.47), sediment);
		vec3 wet_rock = mix(vec3(0.14, 0.066, 0.071), vec3(0.50, 0.23, 0.132), sediment);
		float mesa = smoothstep(800.0, 880.0, xz.x) * smoothstep(-824.0, -764.0, xz.y) * (1.0 - smoothstep(-398.0, -324.0, xz.y));
		vec3 mass = mix(bed_color, wet_rock, mesa) * edge_lit;
		c = mix(c, mass, wall_scale * 0.63 * (1.0 - map_snow_k));
	}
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
	c *= mix(vec3(1.0), vec3(0.79, 0.818, 0.86), soak * (1.0 - 0.5 * rock) * (1.0 - snow_cov));
	c = mix(c, c * vec3(0.34, 0.31, 0.36), puddle);
	// the sea's edge: wet sand, the sheet each wave runs up it, foam round the rocks' feet (render/shore.gdshaderinc)
	vec3 sheen = vec3(0.0);
	float dh = fwidth(v_wp.y);
	if (shore.z > 0.0 && has_field && abs(v_wp.y - shore.y - 0.4) < 0.8) {
		float open_k = smoothstep(16.0, 42.0, f.b) * (1.0 - mv_calm(xz));
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		open_k *= 1.0 - textureLod(flow_tex, (xz - field_rect.xy) / field_rect.zw, 0.0).b;
#endif
		if (shore_calm.z > 0.0) open_k *= smoothstep(1.0, 1.3, length((xz - shore_calm.xy) / shore_calm.zw));
		float own = sqrt(max(1.0 - v_wn.y * v_wn.y, 0.0)) / max(v_wn.y, 0.05);
		vec3 to = normalize(v_wp - cam), beach = mv_beach(field, (xz - field_rect.xy) / field_rect.zw, 3.0 / field_rect.z);
		beach.z = mix(beach.z, own, smoothstep(0.5, 1.4, own));   // rock feet and towers stand steeper than the field knows
		vec4 froth;
		sheen = mv_shore_ground(look_noise, xz, v_wp.y - shore.y, dh, beach, shore.x, open_k, dist, to, v_wn, c, froth);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		vec2 lace = mv_lace(foam_tex, froth.zw, froth.x, dFdx(xz), dFdy(xz), dist * 0.0011 / sqrt(max(-to.y, 0.04)));
#else
		vec2 lace = vec2(smoothstep(0.35, 0.9, froth.x) * 0.8, 0.6);      // no texture unit left there for the foam's own tile
#endif
		c = mix(c, mv_foam_tone(lace.y), lace.x * froth.y * 0.96);
		sheen *= 1.0 - lace.x * froth.y;
	}
	ALBEDO = c;
	if (dot(ridge_n, ridge_n) > 1e-6) NORMAL = normalize((VIEW_MATRIX * vec4(normalize(v_wn + ridge_n), 0.0)).xyz);
	vec3 vd = normalize(v_wp - cam);
	EMISSION = mix(mv_fog_col, mv_hemi_sky * 0.35, 0.4) * puddle * (0.06 + 0.3 * pow(clamp(1.0 + vd.y, 0.0, 1.0), 3.0))
		+ mv_sun_col * glint * 0.35;
	ROUGHNESS = 1.0;
	EMISSION += sheen + paddy_sky;
	AO_LIGHT_AFFECT = mv_ao_affect(ALBEDO, length(VERTEX));   // web post.js GTAO share (look.gdshaderinc)
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);   // the env fog with the web's near fade (look.gdshaderinc)
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	METALLIC = 0.0;
	ALBEDO = mv_surface_out(ALBEDO);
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
		DIFFUSE_LIGHT += mv_ambient_at(nw, lit, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * (1.0 - shade * (0.12 - (drift - 0.5) * 0.3)) / PI;
		SPECULAR_LIGHT += mv_hemi_sky * vec3(0.44, 0.81, 0.68) * (0.026 + 0.046 * drift) * shade / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
