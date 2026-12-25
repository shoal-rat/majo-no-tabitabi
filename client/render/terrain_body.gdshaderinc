// The ground's one body, in three shaders: render/terrain.gdshader is all of it, render/terrain_far.gdshader (TR_FAR) leaves out
// what has faded away before the distance it is used from (systems/world/ground_skin.gd says from where; `close_by` and `det_k`
// are constants there, so the compiler drops what hangs on them). Whatever a pixel is not, it does not pay for: a wall reads no
// lawn, a meadow no rock, a summer no snow. So no read of a texture here leaves its mip to the engine: tr_mip and tr_noise
// give it, taken from the pixel's size before the first branch.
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
#include "res://render/look.gdshaderinc"
#include "res://render/lands.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/shore.gdshaderinc"
#include "res://render/marks.gdshaderinc"
#include "res://render/rock.gdshaderinc"
#include "res://render/strata.gdshaderinc"
#include "res://render/dunes.gdshaderinc"
#include "res://render/cold_shore.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;
uniform bool has_field = false;
uniform vec4 field_rect = vec4(-2560.0, -2560.0, 5120.0, 5120.0);
uniform sampler2D wall_n : filter_linear, repeat_disable;   // which way a whole wall faces (systems/world/world.gd)
uniform vec3 dirt_col : source_color = vec3(0.725, 0.580, 0.408);
uniform vec3 sand_col : source_color = vec3(0.941, 0.875, 0.682);
uniform vec3 rock_col : source_color = vec3(0.722, 0.714, 0.671);    // web terrain/shader.js C.rock 0xb8b6ab (its own, not mats.js PAL)
uniform float sea_level = 0.0;
uniform float path_width = 1.4;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 settle[8];                           // web trSettle: x, z, r, kind + plaza radius fraction
uniform int settle_n = 0;
uniform vec4 farm = vec4(0.0);                    // web trFarm: village x, z, inner r, outer r (w = 0: no farm)
uniform float facet_ao = 0.0;                     // the painted planes' own share of the ambient occlusion (Look.terrain_ground; 0 = the tier has none)
uniform float paddy_reach = 0.0;                  // where the grass's rice hills end (Look.paddy_reach; 0 = none)
uniform sampler2D ground_noise : filter_linear_mipmap, repeat_enable;   // the bake's terrain noise (web trNoise)
uniform sampler2D wood_tex : filter_linear, repeat_disable;   // bake terrain/woodland_r8.bin (web scorch alpha)
uniform bool has_wood = false;
uniform bool lawn = true;                         // the painted lawn detail (strokes, clover, flecks, relief)
// web detail GRASS (0) and CLOVER (2), the client's TURF (4): rgb = colour ratio x 0.5, a = height; the next layer: normal xy,
// cavity, accent (flower heads). Layers of one array, like the rock's: on the web a material has 13 texture units and this
// one needs all.
uniform sampler2DArray lawn_tiles : filter_linear_mipmap_anisotropic, repeat_enable;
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
varying vec3 v_n;       // the ground's own normal, for light() (view space)
varying float v_lawn;   // r18: how much of the fragment is open lawn, for its shade in light()
varying float v_pool;   // how much of it is a wood's floor: where the sun gets through, the eye used to the dark sees it bright
varying vec4 v_rock;    // for light(): how much of it is bare rock, how open to the sky (its joints, feet and undersides), how
                        // deep in a crack (w), and (z) how much of it a cliff in the ground's own tiles,
varying float v_round;                      // bare clay and sand: no planes, no grid (0..1)
varying vec3 v_wall;    // whose whole wall faces this way (view space)
varying vec3 v_face;    // the way a stone's wall or hewn plane faces under the paint (view space)
varying vec4 v_col;     // the landform meshes' paint (systems/world/landforms.gd): r 0 = hanging roots, g 1 - weathered top, b its kind
                        // (terrain tiles carry no colours: white, plain rock)

// web terrain/shader.js C (linear)
const vec3 GRAVEL_W = vec3(0.624, 0.5647, 0.4508);
const vec3 GRAVEL_A = vec3(0.5841, 0.5089, 0.3515);   // web terrain/shader.js river-bank gravel 0xc9bda0, 0xa39a86
const vec3 GRAVEL_B = vec3(0.3663, 0.3231, 0.2384);
const vec3 HOME_STONE = vec3(0.381, 0.333, 0.258);   // the home land's rock (data/map/lands.json)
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
const vec4 ROCK_BIG = vec4(2.0, 1.0, 2.0, 1.6);   // the blocks of each landform (map_tint: Frostwatch, bay, tepui, chalk coast), 1 = 20 m
const vec3 ROCK_MOSS = vec3(0.1588, 0.3232, 0.0723);   // web lin(0x6f9a4c): moss on the lips and streaks of the rock
const vec3 GRASS_TOP = vec3(1.07, 1.1, 0.98);     // web terrain/shader.js GRASS_TOP (x 0.6 here: the client's blades)
// the shade between the blades' roots near the camera: r19 the blades' own root colour (render/grass.gdshader ROOT_SUN),
// so no dark ground shows between the broad ribbons (web 0.6, 0.68, 0.74)
const vec3 ROOT_SHADE = vec3(0.6, 0.73, 0.8);
const vec3 ROOT_SHADE_GREY = vec3(0.745, 0.826, 0.914);   // the web's: a grey or wet day keeps it (r19)
// r19: the painted lawn's strokes, flecks and cavity at a little over half the web's strength (big soft shapes, little
// high-frequency noise in the mid field)
const float LAWN_DETAIL = 0.55;
const vec3 FROST_SHADE = vec3(0.36, 0.4, 0.5);    // frost under the blades near the camera (render/marks.gdshaderinc)

// A noise (256 px a tile, m metres wide) at p, shifted; mip = log2 of the metres a pixel covers. The mip is the one the
// screen's derivatives would pick, but this may stand in a branch.
vec4 tr_noise(sampler2D t, vec2 p, float m, float shift, float mip) {
	return textureLod(t, p / m + shift, mip + log2(256.0 / m));
}
float tr_fbm(vec2 p, float m, float shift, float mip) {   // mv_fbm4 of the look's noise
	return dot(tr_noise(look_noise, p, m, shift, mip), vec4(0.533333, 0.266667, 0.133333, 0.0666667));
}
// The slow bend of a wall's joints and beds (r, g: the bake's noise at its 16 x 16 mip). A sampler blends in steps of 1/256,
// 8 cm here, and near by every joint would be a stair: there it is blended by hand.
vec2 tr_bend(vec2 p, bool fine) {
	if (!fine) return textureLod(ground_noise, p, 4.0).rg;
	ivec2 n = textureSize(ground_noise, 4);
	vec2 t = fract(p) * vec2(n) - 0.5, f = fract(t);
	ivec2 i = ivec2(floor(t)) + n;
	return mix(mix(texelFetch(ground_noise, i % n, 4).rg, texelFetch(ground_noise, (i + ivec2(1, 0)) % n, 4).rg, f.x),
		mix(texelFetch(ground_noise, (i + ivec2(0, 1)) % n, 4).rg, texelFetch(ground_noise, (i + ivec2(1, 1)) % n, 4).rg, f.x), f.y);
}
float tr_mip(vec2 a, vec2 b) { return 0.5 * log2(max(max(dot(a, a), dot(b, b)), 1e-8)); }   // a, b: texels a pixel covers, across and down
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
// Clay the rain has run over and the sun has dried (the painted downs), within a few dozen steps. q: metres along the face
// and up it, steep: 1 on a wall. Small rills between the great ones, and here and there a skin burst into plates.
// x: how light, yz: how a plate leans along and up. (Its scales are fixed: one that followed the slope would tear the noise
// to threads this far from the map's middle.)
vec3 tr_crust(vec2 q, float steep, float aa) {
	vec4 a = textureLod(look_noise, q / vec2(4.3, 41.0), log2(max(aa * 60.0, 1.0))), b = textureLod(look_noise, q / 6.7, log2(max(aa * 38.0, 1.0)));
	float runs = steep * (1.0 - smoothstep(0.05, 0.18, aa)), fine = 1.0 - smoothstep(0.010, 0.034, aa);
	vec3 o = vec3(1.0 - 0.24 * runs * smoothstep(0.10, 0.0, abs(a.g - 0.48)) + 0.22 * runs * (a.a - 0.5), (a.r - 0.5) * 0.45 * runs, 0.0);
	o.x *= 1.0 + 0.16 * (b.r - 0.5);
	float burst = fine * smoothstep(0.50, 0.62, b.b);
	if (burst > 0.01) {
		vec3 v = tr_vor(q * vec2(3.7, 2.2) + 0.9 * (b.ra - 0.5), 0.92);
		float w = 0.02 + 3.0 * aa;
		o.x *= (1.0 - 0.26 * burst * (1.0 - smoothstep(0.3 * w, w + 0.04, v.y - v.x))) * (1.0 + 0.12 * burst * (v.z - 0.5));
		o.yz += (vec2(v.z, fract(v.z * 7.3)) - 0.5) * 0.30 * burst;
	}
	return o;
}
float tr_slow(vec2 xz, float px) {   // a slow noise, 97 m a tile, for the few pixels that ask for it
	return dot(textureLod(look_noise, xz / 97.0 + 0.71, log2(max(px * 2.64, 1.0))), vec4(0.533, 0.267, 0.133, 0.067));
}
// How thick the i-th ledge of a wall stands out at x (metres along it / the rock's scale), 0..1: 40-120 m long, thin at its
// ends; one in five runs on and on.
float tr_ledge(float i, float x) {
	vec2 h = tr_h22(vec2(i, 9.1));
	return smoothstep(0.15, 0.95, sin(x / (13.0 + 17.0 * h.x) + TAU * h.y) + 0.55 * sin(x / (6.1 + 3.0 * h.y) + 17.0 * h.x)
		+ 0.9 * step(0.8, tr_h21(vec2(i, 2.7))) - 0.15);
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
void tr_samp(float t, vec2 p, float S, float kq, bool near, out vec4 a, out vec4 n) {
	vec2 uv = p / S, dx = dFdx(uv), dy = dFdy(uv);
	float k = kq * 7.0, i = floor(k), f = fract(k);
	vec2 oa = sin(vec2(3.0, 7.0) * i) * 4.1;
	vec4 a1 = textureGrad(lawn_tiles, vec3(uv + oa, t), dx, dy);
	if (near) {
		vec2 ob = sin(vec2(3.0, 7.0) * (i + 1.0)) * 4.1;
		vec4 a2 = textureGrad(lawn_tiles, vec3(uv + ob, t), dx, dy);
		float b = smoothstep(0.25, 0.75, f + (a2.a - a1.a) * 0.6);
		a = mix(a1, a2, b);
		n = mix(textureGrad(lawn_tiles, vec3(uv + oa, t + 1.0), dx, dy), textureGrad(lawn_tiles, vec3(uv + ob, t + 1.0), dx, dy), b);
	} else {
		a = a1;
		n = vec4(0.5, 0.5, 0.85, textureGrad(lawn_tiles, vec3(uv + oa, t + 1.0), dx, dy).a);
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

// What a stone wears down to: three parts of it, two of the plain sand or gravel.
vec3 tr_grains(vec3 plain, vec3 stone) {
	return min(pow(plain, vec3(0.4)) * pow(stone * 1.8, vec3(0.6)), vec3(0.86, 0.8, 0.72));
}

// Loose stones lying on c: k cells to the metre, cover = how many of them hold one. A stone keeps to its cell (one look-up,
// no search): its own size, turn, tone, broken outline; lit toward the key light, dark at its foot on the far side.
// of: the rock they broke from (w 1), or river stones of every colour (w 0).
vec3 tr_shingle(vec3 c, vec2 xz, float k, float cover, float amount, float px, float mip, vec4 of) {
	const mat2 R = mat2(vec2(0.86, 0.51), vec2(-0.51, 0.86));
	// (the cells bent by a slow noise and every row slid along: stones washed together, never in lines)
	vec2 p = R * xz * k + (tr_noise(look_noise, xz * k, 1.0 / 0.018, 0.0, mip + log2(k)).rg - 0.5) * 3.4;
	p.x += 7.0 * tr_h21(vec2(floor(p.y), 5.3));
	vec2 id = floor(p), h = tr_h22(id + 3.1);
	amount *= (1.0 - smoothstep(0.14, 0.42, px * k)) * step(tr_h21(id * 1.7 + 9.2), cover);
	if (amount <= 0.0) return c;
	float r = 0.12 + 0.2 * h.y * h.y, a = h.x * 43.0;
	vec2 o = (p - id - 0.5 - (h - 0.5) * (0.98 - 2.0 * r)) / r;
	vec2 sun = R * mv_fog.xz;
	vec2 q = vec2(o.x * cos(a) + o.y * sin(a), (o.y * cos(a) - o.x * sin(a)) * 1.4);
	float d = max(length(q) * 0.9, max(abs(q.x + 0.3 * q.y), abs(q.y) * 1.06)), aa = px * k / r + 0.04;
	float top = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, d), foot = 1.0 - smoothstep(1.05 - aa, 1.2 + aa, length(o + sun * 0.28));
	vec3 stone = mix(vec3(0.5, 0.5, 0.5), mix(vec3(0.68, 0.61, 0.5), vec3(0.46, 0.34, 0.26), step(0.7, fract(a * 3.1))), step(0.35, fract(a * 1.7)));
	stone = mix(stone, of.rgb * mix(vec3(1.08, 1.0, 0.9), vec3(0.86, 0.95, 1.08), fract(a * 2.3)), of.w) * (0.42 + 0.54 * fract(a * 5.3));   // (darker than what they lie on, mostly: pale ones read as pits)
	stone *= mix(1.0, 0.74, smoothstep(0.35, 0.65, mv_lum(of.rgb)));      // (on chalk and white scree they would drown in the light)
	stone *= (1.0 + 0.16 * (1.0 - d)) * (1.0 + 0.55 * dot(o, sun) * smoothstep(0.35, 0.95, d));
	return mix(c * (1.0 - 0.6 * foot * amount), stone, top * amount);
}

// Compacted sand, intermittent tracks and different sizes of aggregate.
// Path is the unsigned distance to the nearest road from the bake.
vec3 tr_trail(vec2 xz, float path, float width, float px, float mip, float n, float soil, float moisture) {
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
		float gather = smoothstep(0.42, 0.95, 0.5 * dust + 0.25 * grain + 0.45 * shoulder);
		d = tr_shingle(d, xz + 2.9, 10.5, 0.12 + 0.4 * gather, clear, px, mip, vec4(0.0));
		d = tr_shingle(d, xz, 4.3, 0.06 + 0.26 * gather, clear, px, mip, vec4(0.0));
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
// Snow close by: thin plates the wind has packed and laid over each other, longer with it than across, each with a lit lip and
// blue shade at its foot, glazed patches between the powder; trod: where feet have packed it, way: which way they went (rad).
vec3 tr_snow(vec3 c, vec2 xz, float lain, float trod, float way, float px, float mip, out vec3 bend) {
	const vec2 go = vec2(0.8645, 0.5026);
	vec2 q = vec2(dot(xz, go), dot(xz, vec2(-go.y, go.x)));
	float near_ = lain * (1.0 - smoothstep(0.045, 0.16, px));
	vec4 a = textureLod(look_noise, q / vec2(11.0, 3.6) + 0.13, mip + log2(256.0 / 3.6));
	vec4 b = tr_noise(look_noise, xz, 14.0, 0.57, mip), d = tr_noise(look_noise, xz, 1.3, 0.21, mip);
	float s = 6.0 * (0.66 * a.r + 0.26 * a.g + 0.08 * d.r), f = fract(s), aa = clamp(5.0 * px, 0.015, 0.3);
	float come = smoothstep(0.34, 0.58, 0.6 * b.r + 0.4 * b.b) * (1.0 - 0.8 * trod);
	float foot = smoothstep(0.52, 0.95 - aa, f) * (1.0 - smoothstep(1.0 - aa, 1.0, f));
	float lip = 1.0 - smoothstep(0.03, 0.24 + aa, f);
	c *= mix(vec3(1.0), vec3(0.76, 0.855, 0.975), 0.80 * foot * come * near_);
	c *= mix(vec3(1.0), vec3(1.12, 1.09, 1.05), lip * come * near_);
	c *= mix(vec3(1.0), vec3(0.88, 0.94, 1.0), smoothstep(0.52, 0.57, 0.55 * b.g + 0.45 * a.b) * 0.8 * near_);
	c *= 1.0 + 0.10 * (d.b - 0.5) * near_;
	// the way through it: packed grey-blue, and over that prints a foot long, one deeper than the next, each with a lit rim
	float worn_in = trod * near_;
	if (worn_in > 0.02) {
		c *= mix(vec3(1.0), vec3(0.88, 0.925, 0.98), worn_in * (0.55 + 0.45 * smoothstep(0.35, 0.65, d.r)));
		float sharp = 1.0 - smoothstep(0.02, 0.07, px);
		for (int i = 0; i < 2 && sharp > 0.0; i++) {
			vec2 g = xz / 0.41 + float(i) * vec2(0.37, 0.61), at = floor(g);
			vec3 r = vec3(tr_h21(at), tr_h21(at + 17.3), tr_h21(at + 41.9));
			vec2 o = (g - at - 0.5 - 0.42 * (r.xy - 0.5)) * 0.41;
			float turn = way + 0.9 * (r.z - 0.5), cs = cos(turn), sn = sin(turn);
			o = vec2(cs * o.x + sn * o.y, cs * o.y - sn * o.x);
			float e = length(vec2(o.x / 0.125, o.y / (0.048 + 0.12 * max(o.x, 0.0)))), soft = 0.10 + 6.0 * px;
			float there = worn_in * sharp * smoothstep(0.25, 0.75, fract(r.x * 7.0 + r.z)) * smoothstep(0.30, 0.62, trod);
			c *= mix(vec3(1.0), vec3(0.76, 0.85, 0.955), there * (1.0 - smoothstep(1.0 - soft, 1.0 + soft, e)));
			c *= 1.0 + 0.10 * there * smoothstep(1.0, 1.0 + soft, e) * (1.0 - smoothstep(1.15, 1.75, e));
		}
	}
	bend = vec3(go.x, 0.0, go.y) * 0.22 * (foot - lip) * come * near_;
	return c;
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
// pattern never smears straight down a wall from the plan. s = 1 / scale along the face, 1 / scale up; w: how much it faces
// each way, (x, sky, z); planes that hardly count are not read. ax, ay: how far v_wp moves over a pixel.
vec4 tr_face(sampler2D t, vec3 p, vec3 w, vec2 s, vec3 ax, vec3 ay) {
	vec4 sum = vec4(0.0);
	w *= step(vec3(0.012), w);
	w /= w.x + w.y + w.z;
	vec2 k = 256.0 * s;
	if (w.x > 0.0) sum += w.x * textureLod(t, p.zy * s, tr_mip(ax.zy * k, ay.zy * k));
	if (w.z > 0.0) sum += w.z * textureLod(t, p.xy * s + 0.37, tr_mip(ax.xy * k, ay.xy * k));
	if (w.y > 0.0) sum += w.y * textureLod(t, p.xz * s.x + 0.61, tr_mip(ax.xz * k.x, ay.xz * k.x));
	return sum;
}
// The land at lu (mv_land, layer n); round a chapter's season it stays the home meadow.
vec4 tr_land(vec2 lu, float n, float home) {
	vec4 l = textureLod(mv_land, vec3(lu, n), 0.0);
	return home > 0.0 ? mix(l, textureLod(mv_land, vec3(MV_HOME, n), 0.0), home) : l;
}
// Forest floor under the established crowns (web woodFloor), off the footpaths (path m away).
float tr_wood(vec2 at_field, float path) {
	return has_wood && has_field ? smoothstep(0.24, 0.86, textureLod(wood_tex, at_field, 0.0).r) * smoothstep(2.4, 5.0, path) : 0.0;
}
// The sward before anything wears, floods or paves it: the land's meadow, mossy under the crowns, humus in its gaps.
vec3 tr_sward(vec4 land_a, vec4 land_b, float swell, vec4 lie, float g1, float n3, float n4, float calm, float brush, float wood) {
	vec3 c = mv_woodland(mv_meadow(land_a, land_b, swell, lie, g1, mix(n3, 0.52, calm), brush), wood);
	float gaps = smoothstep(0.46, 0.73, n3 * 0.62 + n4 * 0.38);
	return mix(c, mix(vec3(0.185, 0.116, 0.063), vec3(0.324, 0.255, 0.103), n4), wood * gaps * 0.76);
}
// From above and afar the speckle sinks into its mean and the brush takes over: broad dabs half again to twice as long as
// wide, laid with the wind, in the tone of the field and through every edge in it. The noise's channels are an octave apart
// (r the broadest) and the distance picks among them, 3 m wide at 30 m, 20 m at 240 m: on the canvas it is one and the same
// brush. (Longer and thinner ones read as combed sand, as wood, as motion blur.)
float tr_stroke(vec2 xz, float dist, float px, float pix_k) {
	vec4 hairs = clamp(1.0 - abs(clamp(log2(dist / 30.0), 0.0, 3.0) - vec4(3.0, 2.0, 1.0, 0.0)), 0.0, 1.0);
	hairs.gba += 0.9 * hairs.rgb;
	// (the pixel's mean width picks the mip: by its length the dabs would blur away along a flat field)
	vec4 lay_on = textureLod(look_noise, mv_laid(xz, vec2(96.0, 52.0)) + 0.37, log2(max(4.0 * sqrt(px * max(dist * pix_k, 0.1 * px)), 1.0))) - 0.5;
	float stroke = dot(lay_on, hairs) / length(hairs);
	// (a dab has an edge: without one a field looks airbrushed. From a hill away the edges go, or the slope wears a camouflage)
	float far = smoothstep(90.0, 300.0, dist);
	return mix(0.5, 0.42, far) * stroke + mix(0.26, 0.07, far) * (smoothstep(-0.07, 0.07, stroke) - 0.5);
}
#include "res://render/lake_front.gdshaderinc"

// The key light and the sky's on the ground, before its own colour: N the painted normal, L the way to the light, V to the eye
// (view space), open how much of the light nothing takes; glow = what the ground gives back whatever its colour. The rest
// as fragment() leaves it for light(). Past the end of the sun's shadow maps (TR_OUT) fragment() asks for it itself.
vec3 ground_light(vec3 N, vec3 L, vec3 V, vec3 key, float open, vec3 albedo, vec3 wp, mat4 inv_view, vec3 face, vec3 wall, vec4 rock,
		float turf, float pool, float rounded, out vec3 glow) {
	float ndl = dot(N, L);
	vec3 lay = vec3(0.0);
	glow = vec3(0.0);
	// a painted plane takes part of its light by the way the stone really faces: turned from the sun it is a tone, not a hole
	ndl = mix(ndl, dot(normalize(face), L), 0.42 * rock.x);
	// where the sun grazes a cliff the flutes' shadows run far along it: there the wall's own facing decides
	float facing = dot(wall, L) / max(rock.z, 0.01);
	float sh = mix(open, smoothstep(-0.3, -0.02, facing), rock.z * (1.0 - smoothstep(0.2, 0.5, facing)))
		* mv_cloud_shadow(look_noise, wp);
	// (on a round slope the grid's triangles would show where the sun leaves it: there it fades out before they shadow each other)
	sh *= mix(1.0, smoothstep(0.0, 0.22, ndl), rounded) * (1.0 - 0.85 * rock.w);   // (no sun runs down inside a crack: it would be a bright string)
	float lit = smoothstep(-0.03 - 0.09 * rock.x, 0.09 + 0.2 * rock.x, ndl) * sh;   // (rock has faces in half light)
	float soft = clamp((ndl + 0.4) / 1.4, 0.0, 1.0);
	float inc = clamp(ndl, 0.0, 1.0);
	float planes = 0.27 + 0.32 * smoothstep(0.16, 0.35, inc) + 0.41 * smoothstep(0.57, 0.79, inc);
	lay += key * mix(vec3(1.0), vec3(2.3, 2.2, 1.5), pool * lit) * (lit * mix(0.17 + 0.83 * inc, planes, 0.62) + (1.0 - lit) * soft * 0.075 * sh) / PI;
	// the rim toward the sun (the web's terrain look rim 0.3, 35 % white; r17: 0.12, 15 %, the web's paled the ground):
	// ground seen at a grazing angle brightens toward the light
	float ndv = clamp(dot(N, V), 0.0, 1.0);
	float fres = (1.0 - ndv) * (1.0 - ndv); fres *= fres;
	float back = 0.4 + 0.6 * clamp(dot(-V, L), 0.0, 1.0);
	glow += key * mix(albedo, vec3(1.0), 0.15) * (1.7 * 0.12 * fres * clamp(ndl * 0.6 + 0.55, 0.0, 1.0) * back * sh * mv_light.z) / PI;
	vec3 nw = normalize((inv_view * vec4(N, 0.0)).xyz);
	// lawn out of the sun (r18): the open sky's blue on the blades and a slow value drift, so a verge in a wall's
	// shadow reads as cool shaded grass rather than a flat green (its albedo has no blue for the sky fill to tint)
	float shade = (1.0 - lit) * turf;
	float drift = shade > 0.0 ? texture(look_noise, wp.xz * 0.09 + 0.17).g : 0.5;
	// rock out of the sun still turns: the faces on the sun's side take more of the bright air, the ones away less. Dark
	// stone is lifted more than pale: a gorge stays cool and clear, and a shadow on chalk is no pane of glass
	float turn = dot(nw.xz, normalize(mv_sun_dir.xz + 1e-4)) * (1.0 - lit) * rock.x;
	// (red sandstone and the painted beds keep more of their colour there than grey stone does of its own)
	float vivid = smoothstep(0.35, 0.8, 1.0 - min(albedo.r, min(albedo.g, albedo.b)) / max(max(albedo.r, max(albedo.g, albedo.b)), 0.02));
	lay += mv_ambient_at(nw, lit, 1.0, wp, inv_view[3].xyz) * (1.0 - shade * (0.12 - (drift - 0.5) * 0.3))
		* mix(vec3(1.0), mix(vec3(4.0, 4.0, 4.1), vec3(1.66, 1.66, 1.78), smoothstep(0.05, 0.42, mv_lum(albedo))), (1.0 - lit) * rock.x) * (1.0 + 0.45 * turn) * rock.y / PI
		* mix(vec3(1.0), dot(albedo, vec3(0.3, 0.5, 0.2)) * vec3(0.92, 0.975, 1.12) / max(albedo, vec3(0.03)), (1.0 - lit) * mix(0.2 * (1.0 - min(turf, 1.0)), mix(0.52, 0.26, vivid), rock.x));
	glow += mv_hemi_sky * vec3(0.44, 0.81, 0.68) * (0.026 + 0.046 * drift) * shade / PI;
	// (and on rock and bare ground, the darker the more: black cinder in the shade is no hole in the picture)
	glow += mv_hemi_sky * vec3(1.0, 0.82, 0.95) * mix(0.13, 0.03, smoothstep(0.02, 0.2, mv_lum(albedo))) * (1.0 - lit) * (1.0 - min(turf, 1.0)) * mix(1.0, rock.y, rock.x) / PI;
	return lay;
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bank = mv_lake_bank(v_wp.xz, UV2);
	VERTEX.y += bank;
	v_wp.y += bank;
	// the water's mirror (systems/water/mirror.gd) looks up through the bed: a shelf before the far bank would stand in front
	// of the bank's whole picture, so in there the drowned ground lies flat in the plane, its back to the lens
	if ((CAMERA_VISIBLE_LAYERS & MV_MIRROR_LAYERS) == 0u && PROJECTION_MATRIX[3][3] < 0.5 && v_wp.y < mv_fog_clip) {
		VERTEX.y += mv_fog_clip - v_wp.y;
		v_wp.y = mv_fog_clip;
	}
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_col = COLOR;
}

#include "res://render/lee_snow.gdshaderinc"

void fragment() {
	// What a pixel covers here: metres of plan (px), of the face it lies on (face_px), of height (rise_px). Every noise is read
	// at the mip this gives it (tr_noise), with no derivatives of its own, so it may stand in a branch.
	vec2 xz = v_wp.xz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz, wp_dx = dFdx(v_wp), wp_dy = dFdy(v_wp);
	float px = max(length(wp_dx.xz), length(wp_dy.xz)), mip = log2(max(px, 1e-4));
	float face_px = max(length(wp_dx), length(wp_dy)), rise_px = abs(wp_dx.y) + abs(wp_dy.y);
	float dist = length(v_wp - cam), pix_k = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float n1 = tr_fbm(xz, 23.0, 0.0, mip), n2 = tr_fbm(xz, 6.1, 0.37, mip);
	vec2 at_field = (xz - field_rect.xy) / field_rect.zw;
	vec4 f = vec4(v_wp.y, 99.0, 99.0, 0.0);
	if (has_field) f = textureLod(field, at_field, 0.0);
	float h = v_wp.y - sea_level;
	vec4 kind = clamp(v_col, 0.0, 1.0);      // (in a crack thinner than a pixel what is drawn between the corners runs far past them)
	float on_ground = step(0.75, kind.b);    // 0: a landform's mesh
#ifdef TR_FAR
	const bool close_by = false;             // (constants: what hangs on them is compiled away)
	const float det_k = 0.0;
#else
	const bool close_by = true;
	float det_k = 1.0 - smoothstep(DET_NEAR, DET_FAR, dist);
#endif
	vec4 sm = vec4(0.0);
	float home = 0.0;                        // round a chapter's season the land stays the home meadow
	if (mv_season.x + mv_season.y > 0.001) {
		sm = mv_season_at(xz);
		home = sm.x * max(mv_season.x, mv_season.y);
	}
	// the island's south-eastern shore is bare: dunes (render/dunes.gdshaderinc), further east coloured clay in level beds
	// (render/strata.gdshaderinc). Both are round, whatever the grid makes of them.
	float clay = 0.0, dune = 0.0;
	if (xz.x > -80.0 && xz.y > 460.0) {
		float bare_k = smoothstep(0.25, 0.75, 1.0 - textureLod(mv_land, vec3((xz + 2560.0) / 5120.0, 7.0), 0.0).a + 0.6 * (n1 - 0.5)) * on_ground;
		clay = bare_k * smoothstep(1.2, 4.0, h) * smoothstep(1050.0, 1115.0, xz.x + 60.0 * (n1 - 0.5));
		dune = bare_k * smoothstep(1115.0, 1050.0, xz.x + 60.0 * (n1 - 0.5));
	}
	// and behind the Frostwatch the shore is black sand, snow and a glacier (render/cold_shore.gdshaderinc)
	float cold = 0.0, ice = 0.0;
	if (xz.y < -1120.0 && abs(xz.x) < 560.0) {
		cold = smoothstep(0.38, 0.58, 1.0 - textureLod(mv_land, vec3((xz + 2560.0) / 5120.0, 7.0), 0.0).a + 0.9 * (n1 - 0.5) + 0.8 * (n2 - 0.5)) * on_ground;      // (its last snow lies in patches on the turf)
		ice = cold * smoothstep(1.10, 1.03, length((xz - vec2(20.0, -1168.0)) / vec2(168.0, 104.0)) + 0.14 * (n1 - 0.5)) * smoothstep(0.2, 2.6, h) * smoothstep(74.0, 62.0, h + 14.0 * (n1 - 0.5)) * smoothstep(0.40, 0.66, v_wn.y);
	}
	// a tile's own plane where a cliff drops a whole step of the grid: the corners' normals there still look up, and
	// would stripe the wall with turf; and on the last level tile before a drop, where they look over its edge already and
	// would draw every brink with a dark pen
	vec3 lay = cross(wp_dy, wp_dx);
	// (the web's renderer has no derivatives in the lone pixels along a triangle's edge. Where the plane is smaller than a
	// pixel can be, the corners decide, taken steeper than they are: else those edges are dotted with grass)
	float known = step(0.2 * pow(dist * pix_k, 2.0), length(lay));
	lay = normalize(lay + vec3(0.0, 1e-9, 0.0));
	lay *= sign(lay.y + 1e-9);
	float brink = known * on_ground * smoothstep(0.06, 0.26, lay.y - v_wn.y);
	lay = normalize(mix(v_wn - vec3(0.0, 0.3 * on_ground * (1.0 - known), 0.0), lay, known * (1.0 - max(max(clay, dune), ice)) * max(on_ground * smoothstep(0.6, 0.35, lay.y), brink)));
	float slope = 1.0 - lay.y;
	// The landform it belongs to (map_tint), feathered so ordinary ground is unchanged: its rock's tint and style, the size of
	// its blocks, and scr, how much of a talus it has (map_tint.w, the Frostwatch).
	float scr = 0.0, big = 1.0, own = 0.0;
	vec2 fan = vec2(1.0, 0.0);
	vec3 tint = vec3(1.0);
	vec4 sty = vec4(0.0, 0.0, 0.6, 0.4);   // the island's own rock outside the landforms
	for (int i = 0; i < map_tint_n; i++) {
		vec2 away = xz - map_tint[i].xy;
		float tk = 1.0 - smoothstep(map_tint[i].z * 0.75, map_tint[i].z, length(away));
		if (tk <= 0.0) continue;
		if (map_tint[i].w * tk > scr) {
			scr = map_tint[i].w * tk;
			fan = away;
		}
		vec3 tc = map_tint_col[i], hue = tc / max(tc.r, max(tc.g, tc.b));
		tint *= mix(vec3(1.0), tc * hue * hue, tk);
		sty = mix(sty, map_tint_style[i], tk);
		if (tk > 0.5) big = ROCK_BIG[i];
		own = max(own, tk * mix(0.25, 0.9, smoothstep(1.12, 1.24, min(tc.r, min(tc.g, tc.b)))));   // (chalk: far paler than the land's)
	}
	// Steep ground is rock (on a beach and on a brook's bank only a real step is: sand and gravel lie as steep as a meadow).
	float loose_k = 0.14 * on_ground * (1.0 - smoothstep(0.32, 0.5, slope)) * max(1.0 - smoothstep(1.6, 3.4, h), 1.0 - smoothstep(9.0, 13.0, f.b));
	// (what is a wall is asked of the whole wall: a bank the 2 m grid climbs in flutes is no row of green and grey teeth)
	vec3 broad = vec3(0.0, 0.0, 1.0);       // the heights' normal smoothed over 16 m (forward differences: half a texel off)
	bool sloping = on_ground > 0.5 && has_field && slope > 0.1;
	if (sloping) broad = textureLod(wall_n, at_field - 0.5 / vec2(textureSize(wall_n, 0)), 0.0).xyz * 2.0 - 1.0;
	float tilt = mix(slope, 1.0 - broad.z, sloping ? 0.64 * smoothstep(0.1, 0.2, slope) : 0.0) - loose_k + (n2 - 0.5) * 0.08 * (1.0 - 0.6 * scr);
	tilt = max(tilt, 0.3 * smoothstep(0.4, 0.52, slope));      // (and a wall is stone down to its foot, flat as the river's bed before it may be)
	// r21: a landform's talus: pale scree from ~28 deg, in long tongues down the fans (35 round the mountain's foot, 11 m wide
	// and less) that the grass runs up between
	float tongue = 0.0;
	if (scr > 0.0 && tilt > 0.11 && tilt < 0.27) {
		vec4 run = textureLod(look_noise, vec2(atan(fan.y, fan.x) / TAU * 35.0 + 0.4 * (n1 - 0.5), length(fan) / 240.0), log2(max(px * 4.3, 1.0)));
		tongue = smoothstep(0.42, 0.58, 0.55 * run.r + 0.3 * run.g + 0.15 * n2);
	}
	float rock = smoothstep(0.18 - 0.07 * scr * tongue, 0.285 - 0.145 * scr * tongue, tilt);
	float brow = kind.b + (1.0 - on_ground) * step(0.02, kind.b) * 0.4 * (n2 - 0.5);   // (across a ledge it runs from stone to turf: a torn rim)
	float outcrop = 1.0 - step(0.12, brow);   // a broken piece of the face: stone on its upper side too
	float shelf = (1.0 - outcrop) * (1.0 - step(0.38, brow));   // a landform's narrow ledge: turf in clumps
	rock = max(rock, outcrop);
	rock *= 1.0 - max(dune, cold * smoothstep(9.0, 5.0, h)) * smoothstep(0.42, 0.28, slope);
	rock *= 1.0 - ice;
	// the land's own ground (mv_meadow, shared with the blades' roots)
	float g1 = textureLod(ground_noise, xz / 270.0 + 0.31, 2.0).g, g2 = tr_noise(ground_noise, xz, 57.0, 0.77, mip).b;
	vec2 cone = xz - vec2(-1665.0, -1290.0);
	float cone_d = length(cone), ash = 1.0 - smoothstep(480.0, 640.0, cone_d);    // the fire mountain's black land
	vec4 lie = mv_lie(ground_noise, xz);
	vec2 lu = mv_land_uv(xz, g1, lie);
	// Turf ends torn, never airbrushed; a slope that is neither one nor the other all over parts into big ribs of each (the
	// brush moves the rim by a sixth at the most: what is stone or turf beyond that needs no brush to say so).
	float rim = 4.0 * rock * (1.0 - rock);
	bool bare_rock = outcrop > 0.5 || shelf < 0.5 && clay + dune + cold <= 0.0 && rock + rim * (1.5 * (g2 - 0.5) - 0.12) > 0.64;
	float n3 = 0.5, n4 = 0.5, calm = 0.0, stroke = 0.0, brush = 0.5, hem = 0.0;
	if (!bare_rock) {
		n3 = tr_noise(ground_noise, xz, 9.1, 0.0, mip).r;
		n4 = tr_noise(ground_noise, xz, 23.0, 0.45, mip).g;
		rock = max(rock, shelf * (1.0 - smoothstep(0.55, 0.63, 0.7 * n3 + 0.3 * n4)));
		calm = smoothstep(0.12, 0.5, px);
		stroke = tr_stroke(xz, dist, px, pix_k);
		brush = mix(n4, 0.42, calm) + 1.8 * stroke * smoothstep(10.0, 60.0, dist);
		// (near by the rim is frayed by tufts and stones and has an edge)
		float frill = 0.0, by = close_by && rim * det_k > 0.03 ? 1.0 - smoothstep(0.012, 0.035, px) : 0.0;
		if (close_by && rim * det_k > 0.03) {
			frill = dot(tr_noise(look_noise, xz, 2.7, 0.13, mip) - 0.5, vec4(0.3, 1.0, 0.9, 0.8));
			if (by > 0.0) frill += 0.8 * by * dot(tr_noise(look_noise, xz, 0.8, 0.41, mip) - 0.5, vec4(0.5, 0.7, 0.6, 0.4));     // (single tufts)
			frill *= det_k * (1.0 - 0.7 * ash);
		}
		float edge = rock + rim * (0.25 * stroke * (1.0 - 0.65 * smoothstep(0.12, 0.45, px)) + 1.5 * (mix(g2, g1, 0.7 * smoothstep(0.15, 0.6, px)) - 0.5) + 1.1 * frill);
		rock = mix(smoothstep(0.36 + 0.11 * det_k, 0.64 - 0.11 * det_k, edge), rock, max(outcrop, shelf));
		// (turf is a cushion: it throws a little shade on the stone beside it, and its own lip is in the light)
		hem = by * (1.0 - max(outcrop, shelf)) * (rock > 0.5 ? -smoothstep(0.75, 0.54, edge) : smoothstep(0.24, 0.45, edge));
	} else {
		rock = 1.0;
	}
	float det_dry = det_k * smoothstep(-0.65, -0.12, h);      // the bed is plain: through clear water no edge of the beach's detail shows
	// what the open ground leaves for later
	vec3 c = vec3(0.0), dirt = vec3(0.0), ridge_n = vec3(0.0), beds = vec3(0.0), sand_n = vec3(0.0), cold_n = vec3(0.0);
	vec3 paddy_sky = vec3(0.0);      // what the flooded beds mirror
	vec4 dn_acc = vec4(0.5, 0.5, 1.0, 0.0), land_t = vec4(0.0);
	float cold_lain = 0.0, trod = 0.0;      // the cold shore's snow, and the way through it
	float swell = 0.7, wood = 0.0, bald = 0.0, flecks = 0.0, stand = 0.5, path = 0.0, worn = 0.0, farm_k = 0.0, bank = 0.0, plaza_m = 0.0;
	if (!bare_rock) {
		vec4 land_a = tr_land(lu, 1.0, home), land_b = tr_land(lu, 2.0, home);
		land_t = tr_land(lu, 4.0, 0.0);
		swell = mix(0.7, land_t.a, on_ground);   // (a landform's top is a crown, whatever lies below it)
		land_t = mix(land_t, textureLod(mv_land, vec3(MV_HOME, 4.0), 0.0), home);
		wood = tr_wood(at_field, f.g);
		c = tr_sward(land_a, land_b, swell, lie, g1, n3, n4, calm, brush, wood);
		bald = mv_bald(land_b.a, g2, mix(n3, 0.52 + 1.6 * stroke, calm), n4);
		// (from afar the few bare spots of a rich meadow close; a stony land keeps its earth)
		bald *= mix(0.85, 0.65 * (1.0 - smoothstep(0.5, 0.62, land_b.a)), smoothstep(12.0, 50.0, dist));
		// (from a hill away they pale, and on a hillside, where they would read as blotches, they are gone)
		bald *= 1.0 - max(0.5, smoothstep(0.035, 0.10, slope)) * smoothstep(50.0, 130.0, dist);
		vec3 sand_c = vec3(0.0), cold_c = vec3(0.0);
		if (dune > 0.0) {
			sand_c = mv_dunes(look_noise, v_wp, lay, g1, px, stroke, sand_n);
			bald = max(bald, dune);
		}
		if (cold > 0.0) {
			cold_c = mv_cold(look_noise, v_wp, lay, ice, px, stroke, cold_n, cold_lain);
			if (close_by && px < 0.095 && cold_lain < 0.9)      // (what the wind has laid bare: black sand with the sea's stones in it)
				cold_c = mix(tr_shingle(tr_shingle(cold_c, xz + 2.9, 9.0, 0.45, 1.0 - smoothstep(0.03, 0.095, px), px, mip, vec4(0.0)), xz, 2.6, 0.34, 1.0 - smoothstep(0.03, 0.095, px), px, mip, vec4(0.0)), cold_c, cold_lain);
			cold_lain *= cold;
			bald = max(bald, cold);
		}
		// (whatever slopes on the clay lies bare)
		if (clay > 0.0) {
			beds = mv_beds(v_wp, rise_px, g1, n3, stroke);
			bald = max(bald, clay * smoothstep(0.015, 0.07, slope + 0.06 * (n4 - 0.42) + 0.05 * stroke));
		}
		// ---- settlements (web trSettle): the nearest plaza wins, kind = floor(w), plaza radius = fract(w) * r
		float in_set = 0.0, plaza = 0.0, set_kind = 0.0, set_d = 1e5, set_r = 1.0;
		vec2 set_c = vec2(0.0);
		for (int i = 0; i < settle_n; i++) {
			vec4 s = settle[i];
			float sd = distance(xz, s.xy);
			if (sd > s.z + 4.0) continue;
			float w = 1.0 - smoothstep(s.z * 0.8, s.z, sd);
			if (w > in_set) { in_set = w; set_kind = floor(s.w); }
			float pr = fract(s.w) * s.z;
			float pw = 1.0 - smoothstep(pr, pr + 2.5, sd + (n3 - 0.5) * 2.0);
			if (pw > plaza) { plaza = pw; set_kind = floor(s.w); set_d = sd; set_r = pr; set_c = s.xy; }
		}
		if (farm.w > 0.0) farm_k = paddy_farm(xz, v_wp.y, slope, f.g, f.b, farm, farm.xy);   // web: trCol = mix(trCol, plot paint, farm)
		// the web's tone drift over metres, then its painted lawn: detail GRASS (2.4 m tile), CLOVER (1.5 m) where n4
		// runs high, and the flower heads in it where a drift stands; where the blades are gone (the
		// crown country, verges, trimmed rims, the farm's edge) this is the grass you see
		float tuft = 0.5;
		if (det_k > 0.0) stand = mix(textureLod(mv_land, vec3(lu, 0.0), 0.0).a, 0.5, home);   // half the grass's height (m)
		if (lawn && has_lawn_tex && det_k > 0.0 && plaza < 0.999 && farm_k < 0.999 && rock < 0.995) {
			bool near = dist < TR_NEAR;
			float kq = tr_noise(ground_noise, xz, 31.0, 0.19, mip).b;
			vec4 ga, gn;
			float low = step(stand + 0.14 * (n4 - 0.42) + 0.1 * (n3 - 0.5), 0.41);   // a land's short turf: a sward of its own
			tr_samp(4.0 * low, xz, 2.4, kq, near, ga, gn);
			float clov = smoothstep(0.56, 0.8, n4 + (n3 - 0.5) * 0.2) * 0.75 * (1.0 - low);
			if (clov > 0.01) {
				vec4 ca, cn;
				tr_samp(2.0, xz, 1.5, kq, near, ca, cn);
				clov = tr_hb(clov, ca.a, ga.a);
				ga = mix(ga, ca, clov);
				gn = mix(gn, cn, clov);
			}
			c *= mix(vec3(1.0), ga.rgb * 2.0, det_k * mix((1.0 - wood) * LAWN_DETAIL * (1.0 - 0.6 * ash), 1.0, low));      // (on black ash every pale stroke of it would show as scribble)
			dn_acc = gn;
			flecks = gn.a * det_k * (1.0 - wood);
			tuft = mix(0.5, ga.a, det_k);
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
		// paths: packed earth worn to a ragged edge: tufts of the lawn stand into it, its own scuffs run out between them, and
		// the turf beside it is short and dry; inside a settlement 0.7 m wider and paved (dirt yards stay earth)
		float pave = max(1.0 - smoothstep(-1.1, 0.1, f.g), in_set * ((set_kind == 3.0 || set_kind == 4.0) ? 0.0 : 1.0));
		float pw_t = path_width + 0.7 * in_set;
		float verge = (n3 - 0.5) * 0.7 + (n2 - 0.5) * 0.9;
		float at_path = f.g - verge * (1.0 - pave);
		path = smoothstep(0.3, 0.7, 1.0 - smoothstep(pw_t * 0.7, pw_t * 1.2, at_path) + (0.5 - tuft) * 0.7 * (1.0 - pave));
		worn = (1.0 - smoothstep(pw_t, pw_t + 1.7, at_path)) * (1.0 - in_set);
		c = mix(c, mix(c * vec3(1.02, 0.88, 0.72), vec3(0.3, 0.22, 0.095) * (0.75 + 0.5 * n3), 0.55), worn * 0.7);
		bald *= (1.0 - path) * (1.0 - farm_k) * (1.0 - in_set);
		dirt = mv_linear_input(dirt_col) * (0.9 + 0.2 * n2);
		if (max(path, bald) > 0.001 && det_k > 0.0 && pave < 0.999) {
			float shade = min(1.0, 0.43 * mv_weather.y + 0.55 * (1.0 - smoothstep(8.0, 24.0, f.b)) + 0.28 * smoothstep(0.42, 0.68, n4));
			dirt = mix(dirt, tr_trail(xz, mix(pw_t * 0.8, f.g, step(0.001, path)), pw_t, px, mip, n3, n2, shade), det_k);
		}
		dirt *= mix(vec3(1.06, 1.043, 0.995), vec3(0.905, 0.905, 0.97), wood);
		// bare earth: the land's own soil, much of it the stone it weathered from (chalk shows white), darker under the
		// turf's ragged rim
		if (bald > 0.02) {
			vec3 own = textureLod(mv_land, vec3(lu, 3.0), 0.0).rgb;
			own *= own;
			own = mix(own, mix(vec3(mv_lum(own)), own, 0.38), smoothstep(0.02, 0.09, c.g - c.r));      // (among green turf a red land's earth is brown: humus)
			vec3 soil = mix(dirt * vec3(0.9, 0.87, 0.84), own * (0.45 + 1.3 * mv_lum(dirt)), mix(0.25, 0.95, smoothstep(0.15, 0.6, mv_lum(own))));
			soil = mix(soil, beds * (0.6 + 1.3 * mv_lum(dirt)), clay);
			if (close_by && clay > 0.02 && px < 0.05) {      // (at her feet: crumbs, hair cracks, and a skin burst into plates here and there)
				vec3 skin = tr_crust(xz, 0.0, px);
				vec4 crumb = tr_noise(look_noise, xz, 0.62, 0.17, mip);
				float k = clay * (1.0 - smoothstep(0.02, 0.05, px));
				soil *= mix(1.0, skin.x * (0.86 + 0.28 * crumb.g) * (1.0 - 0.20 * smoothstep(0.030, 0.006, abs(crumb.b - 0.5)) * smoothstep(0.40, 0.55, crumb.r)), k);
				ridge_n += vec3(skin.y, 0.0, skin.z) * k;
			}
			// (its rim is broken by the turf's own tufts near by, by the brush from afar)
			float grit = mix(n2 - 0.5, 0.8 * stroke, smoothstep(0.05, 0.2, px));
			soil *= mix(vec3(0.66, 0.7, 0.8), mix(vec3(0.96, 0.97, 1.0), vec3(1.2, 1.12, 0.98), smoothstep(0.4, 0.62, n1)), smoothstep(0.3, 0.95, bald + grit));
			c = mix(c, mix(soil, c, (0.18 + 0.5 * smoothstep(0.02, 0.1, grit)) * (1.0 - 0.8 * clay)), smoothstep(0.4, 0.6, bald + (0.5 - tuft) * 0.9 + 1.6 * grit));
		}
		c = mix(c, sand_c, dune);
		c = mix(c, cold_c, cold);
		trod = path * cold_lain * (1.0 - pave);
		path *= 1.0 - max(0.90 * dune, cold * mix(0.75, 0.94, cold_lain)) * (1.0 - pave);      // (feet leave only a trace in it)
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
		if (plaza > 0.001) {
			vec3 pc;
			float rr = set_d / set_r, ph = 0.5;
			if (set_kind == 1.0) {
				// The central market was raked gravel. Keep its ochre rim and
				// set the travelled part in warm, staggered limestone courses.
				vec3 slope_n;
				vec3 ashlar = tr_setts(xz, abs(wp_dx.xz) + abs(wp_dy.xz), n4, f.a, n3, slope_n);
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
				float m0 = tr_noise(look_noise, xz, 1.1, 0.27, mip).r;
				yd *= mix(1.0, mix(0.88, 1.07, smoothstep(0.3, 0.72, m0)), det_k * 0.6);
				pc = yd * mix(1.1, 0.94, smoothstep(0.2, 1.0, rr));
				float m1 = tr_noise(ground_noise, xz, 13.0, 0.57, mip).r, m2 = tr_noise(ground_noise, xz, 5.3, 0.21, mip).g;
				pc *= mix(vec3(1.0), vec3(0.78, 0.76, 0.8), smoothstep(0.55, 0.75, m1) * 0.8);
				pc *= mix(vec3(1.0), vec3(1.12, 1.08, 1.0), smoothstep(0.5, 0.7, m2) * (1.0 - smoothstep(0.55, 0.75, m1)) * 0.7);
				pc *= mix(vec3(1.0), vec3(1.05, 0.92, 0.82), smoothstep(0.6, 0.8, n4) * 0.5);
				float m3 = tr_noise(ground_noise, xz, 23.0, 0.13, mip).b;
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
				float m1 = tr_noise(ground_noise, xz, 11.0, 0.41, mip).r;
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
		// the river's banks: gravel in the bed and in a ragged strip above the water, damp darker ground beyond; beach sand near
		// the sea's water line, none within 30-60 m of a river
		float gbank = mv_gravel(h + (0.5 - tuft) * 0.3, f.b, g2, n3, n4);
		float damp = (1.0 - smoothstep(10.0, 24.0, f.b)) * (1.0 - gbank);
		c = mix(c, c * vec3(0.8, 0.9, 0.84), damp * 0.7);
		// (gravel, sand and pebbles are the land's own stone ground down: grey under the heather, ochre by the painted downs)
		vec3 stone_c = HOME_STONE;
		if (gbank > 0.01 || h < 5.0) {
			vec3 own = textureLod(mv_land, vec3(lu, 3.0), 0.0).rgb;
			stone_c = mix(own * own, stone_c, home);
		}
		c = mix(c, tr_grains(mix(GRAVEL_B, GRAVEL_A, n3), stone_c) * (0.92 + 0.16 * n4), gbank);
		float flats = mv_flats(xz, n1), crust = 0.0;
		float sand_l = mix(mv_sand(g2, n3, n4), 0.16 + 0.42 * (n3 - 0.5), flats);
		float sea_bank = smoothstep(0.3, 0.7, 1.0 - smoothstep(sand_l - 0.1, sand_l + mix(0.7, 0.18, flats), h) + (0.5 - tuft) * mix(0.7, 0.3, flats)) * smoothstep(30.0, 60.0, f.b);
		if (sea_bank > 0.01) {
			vec3 sand = mix(stone_c * vec3(0.52, 0.55, 0.66), mv_linear_input(sand_col), smoothstep(0.08, 0.115, mv_lum(stone_c)));     // black under the fire mountain and the basalt
			sand = mix(sand, vec3(0.046, 0.049, 0.058), cold);
			if (flats > 0.0) {
				sand = mix(sand, mix(vec3(0.70, 0.60, 0.50), vec3(0.86, 0.87, 0.88), smoothstep(0.03, -0.12, h)), mix(0.55, 0.85, smoothstep(0.03, -0.12, h)) * flats);   // (salt lies white on the bed of the pans)
				crust = flats * smoothstep(-0.05, 0.02, h) * smoothstep(0.42, 0.60, 0.6 * n3 + 0.4 * n2 + 0.10);       // salt, dried out in plates
				vec3 plate = tr_vor(xz * 0.62 + 0.7 * vec2(n2, n3), 0.9);
				sand = mix(sand, vec3(0.93, 0.915, 0.90) * mix(0.84, 1.0, smoothstep(0.02, 0.10 + px, plate.y - plate.x)), 0.92 * crust);
			}
			c = mix(c, sand * mix(vec3(0.86, 0.84, 0.8), vec3(1.06, 1.03, 0.98), smoothstep(0.3, 0.7, 0.6 * n2 + 0.4 * n3)), sea_bank);
		}
		bank = clamp(sea_bank + gbank, 0.0, 1.0);
		vec3 plain_sand = mv_linear_input(sand_col);
		c *= mix(vec3(1.0), tr_grains(plain_sand, stone_c) / plain_sand, sea_bank * smoothstep(0.08, 0.115, mv_lum(stone_c)) * (1.0 - max(cold, flats)));
		// wet sand / damp ground at the water line and along walls (a plaza has its own damp foot of the wall)
		float wet = (1.0 - smoothstep(0.0, 0.5, h)) * (1.0 - flats * smoothstep(-0.06, 0.05, h)) + f.a * 0.5 * (1.0 - plaza);
		c = mix(c, c * mix(vec3(0.66, 0.69, 0.72), vec3(0.76, 0.71, 0.66), sea_bank), clamp(wet, 0.0, 1.0) * 0.85);
		// shingle: cobbles and pebbles in bars along the water, thicker on a river's bank
		float grain_px = sqrt(px * dist * pix_k), cobbles = bank * (1.0 - smoothstep(0.03, 0.09, grain_px)) * smoothstep(-0.6, 0.0, h) * (1.0 - flats);
		if (cobbles > 0.01) {
			float bars = max(smoothstep(0.45, 0.62, 0.55 * n3 + 0.45 * n4 + 0.16 * (1.0 - smoothstep(0.2, 1.5, h))), 0.75 * gbank);
			vec4 of = vec4(stone_c * 1.2, 0.85 - 0.45 * smoothstep(0.08, 0.3, mv_lum(stone_c)));
			vec3 bare_c = c;
			c = tr_shingle(c, xz + 7.3, 8.7, bars * 0.8, cobbles, grain_px, mip, of);
			c = tr_shingle(c, xz, 3.4, bars * 0.5, cobbles, grain_px, mip, of);
			c = mix(c, bare_c * (0.80 + 1.5 * mv_lum(c)), cold);              // (black pebbles on black sand)
		}
		// the tide: wet sand, its uneven upper edge, ripples in the dry sand, and what the last high water left on it: a thread of
		// dark weed with bright shell in it, as wide on a flat beach as on a steep one
		if (sea_bank > 0.01 && det_dry > 0.0 && flats < 0.5) {
			float tide = h + (n3 - 0.5) * 0.7 + (n2 - 0.5) * 0.5;
			float ripple = sin(dot(xz, vec2(4.1, 9.3)) + 7.0 * n3 + 4.7 * n2);
			vec3 beach = c * mix(vec3(1.0), vec3(0.72, 0.69, 0.66), 1.0 - smoothstep(0.3, 0.75, tide));
			beach *= 1.0 + 0.06 * ripple * smoothstep(0.7, 1.1, tide) * smoothstep(0.37, 0.72, n4) * (1.0 - smoothstep(0.06, 0.18, px));
			// (how far off its line, in metres along the ground; it winds, thins out and starts again)
			float off = abs((h - 0.95) / max(length(v_wn.xz) / v_wn.y, 0.04) + 5.0 * (n3 - 0.5) + 6.0 * (n4 - 0.42));
			vec4 bit = texture(look_noise, xz * 0.63);
			float weed = (1.0 - smoothstep(0.0, 0.12 + px, off - 0.55 * smoothstep(0.35, 0.7, bit.r) * smoothstep(0.36, 0.5, n2))) * smoothstep(0.44, 0.54, 0.6 * bit.b + 0.4 * bit.a);
			beach = mix(beach, vec3(0.17, 0.13, 0.07), 0.75 * weed * (1.0 - cold));
			beach = mix(beach, vec3(0.86, 0.82, 0.74), (1.0 - cold) * smoothstep(0.76, 0.8, bit.a) * (1.0 - smoothstep(0.5, 1.1, off)) * (1.0 - smoothstep(0.02, 0.06, px)));
			c = mix(c, beach, det_dry * sea_bank);
		}
	}
	// steep ground: painted rock (render/rock.gdshaderinc; docs/systems/map-design.md §6). Broken faces with straight
	// edges, each one plane and one tone; uneven beds whose hard layers stand out as ledges over a shaded, recessed
	// foot, both running out along the face; warm and cool zones; grass on the ledges, a dark wet foot at the sea.
	vec3 rock_n = vec3(0.0);
	float rock_ao = 1.0;
	vec3 off_wall = vec3(0.0), face_n = v_wn;   // a cliff in the ground's own tiles: the way it faces; any stone's wall
	float moss_k = 0.0, crack = 0.0, basalt = 0.0;
	float torn = 0.0;   // the rock's brush: it tears the snow's rim too
	if (rock > 0.01) {
		float steep = smoothstep(0.32, 0.6, sloping ? mix(slope, 1.0 - broad.z, 0.6) : slope);   // (as above: the wall's, not each triangle's)
		// The way the whole wall faces. The grid's own flutes, 2-4 m wide, would stripe it like a bar code. The landforms'
		// meshes keep their planes.
		vec3 wn = lay;
		if (sloping && steep > 0.01) {
			float run = length(broad.xy), ny = mix(lay.y, min(broad.z, 0.35), 0.75);
			wn = normalize(mix(lay, vec3(vec2(broad.x, -broad.y) / max(run, 1e-3) * sqrt(1.0 - ny * ny), ny).xzy, steep * smoothstep(0.1, 0.3, run)));
		}
		// The fire mountain (systems/world/dykes.gd gully()): rain has cut its flanks into gullies that run straight down, and on
		// some of the ribs between them the last lava lies in long dark tongues.
		float cut = 0.0, cinder = 0.0;
		basalt = cone_d < 560.0 ? 1.0 - on_ground : 0.0;      // (its dykes, and what has broken off them)
		if (cone_d < 560.0 && on_ground > 0.5) {
			float ca = atan(cone.y, cone.x), k = smoothstep(130.0, 205.0, cone_d) * (1.0 - smoothstep(420.0, 560.0, cone_d)) * smoothstep(0.1, 0.22, slope);
			float ph = 15.0 * ca + 1.7 * sin(cone_d / 90.0) + 2.1 * sin(2.0 * ca + 0.7);
			cut = k * smoothstep(0.1, 1.0, cos(ph) + 0.8 * (g2 - 0.5));
			wn = normalize(wn - vec3(-cone.y, 0.0, cone.x) / cone_d * (0.42 * k * sin(ph)));
			float lp = 7.0 * ca + 1.1 * sin(cone_d / 120.0 + 2.0) + 1.2 * sin(3.0 * ca + 1.9), li = floor(lp / TAU + 0.5);
			float reach = 230.0 + 230.0 * tr_h21(vec2(mod(li + 14.0, 7.0), 3.1)), off = abs(lp / TAU - li) + 0.10 * (g2 - 0.5) + 0.05 * (n2 - 0.5);
			scr = max(scr, 0.85 * k);      // (cinder lies loose, and no joint opens in it)
			cinder = k;
			basalt = k * smoothstep(0.012, -0.012, off - mix(0.05, 0.15, smoothstep(170.0, reach, cone_d))) * smoothstep(12.0, -12.0, cone_d + 60.0 * (g2 - 0.5) - reach);
		}
		face_n = wn;
		// the face's own plane: metres along it and up it (the plan where it faces the sky)
		bool top = wn.y > 0.8, side = abs(wn.x) > abs(wn.z);
		vec2 q = top ? v_wp.xz : side ? v_wp.zy : v_wp.xy;
		// a pixel's size there, from the distance: the derivatives jump between the flutes, and with them all that fades
		float aa = dist * pix_k / sqrt(max(abs(dot(wn, v_wp - cam)) / max(dist, 0.1), 0.1)) + 1e-3;
		float amip = log2(aa * 256.0);
		vec4 zA = textureLod(ground_noise, q / vec2(105.0, 45.0), amip - log2(45.0));   // (long along the beds)
		vec4 zB = textureLod(look_noise, q / vec2(9.0, 7.0), amip - log2(7.0));
		float zf = dot(zB, vec4(0.42, 0.28, 0.18, 0.12));
		float talus = scr * (1.0 - smoothstep(0.26, 0.38, slope));   // scree: no beds, no ledges, small tilts
		// ledges: one every 30 m or so (x big), at uneven heights, each on its own stretch of the wall, and a buttress carries
		// its own higher or lower than the next: never a course that runs round the mountain. Between them the stone is bedded,
		// 3-8 m a bed, a shade paler or deeper than its neighbours, gone here and there.
		vec2 at = q + (tr_bend(q / 340.0 + 0.37, close_by && aa < 0.02) - vec2(0.5, 0.42)) * vec2(6.0, 4.5) * big;
		float hewn = (1.0 - on_ground) * (1.0 - outcrop);
		MvRock fr = mv_rock(at, aa, big, hewn, close_by);
		fr.joint *= smoothstep(0.36, 0.5, 0.7 * zA.g + 0.3 * zA.r) * (1.0 - max(talus, 0.9 * cinder * (1.0 - basalt)));   // (they open here and close there: never a net)
		// (basalt stands in columns, a pace wide: each a shade of its own and turned a little, a joint between, cracked across)
		float post = 0.0;
		if (basalt * (1.0 - on_ground) > 0.5 && !top && aa < 0.4) {
			vec2 at_post = vec2(q.x / 1.55 + 0.16 * sin(q.y * 0.31 + 0.2 * q.x), 0.0);
			float pi = floor(at_post.x), pf = at_post.x - pi - 0.5, ps = 1.0 - smoothstep(0.12, 0.4, aa), pw = aa / 1.55;
			at_post.y = q.y / 2.9 + 7.0 * tr_h21(vec2(pi, 5.1));
			float seam = smoothstep(0.455 - pw, 0.485, abs(pf)), across = smoothstep(0.475 - 0.5 * pw, 0.492, abs(fract(at_post.y) - 0.5)) * step(0.35, tr_h21(vec2(pi, floor(at_post.y))));
			fr.tilt.x += 1.1 * pf * ps;
			fr.tone += ps * (1.5 * (tr_h21(vec2(pi, 3.7)) - 0.5) + 1.3 * smoothstep(0.30, 0.43, abs(pf)) * (1.0 - seam));
			post = ps * max(seam, 0.7 * across);
		}
		// (loose cinder shows its planes from afar; whoever walks along it sees rills and grit)
		float slack = 0.85 * cinder * (1.0 - basalt) * (1.0 - smoothstep(0.05, 0.30, aa));
		fr.tilt *= 1.0 - slack; fr.tone *= 1.0 - slack; fr.rim *= 1.0 - slack; fr.lip *= 1.0 - slack;
		if (clay > 0.0) {   // (clay breaks into no blocks)
			fr.tilt *= 1.0 - 0.65 * clay; fr.tone *= 1.0 - 0.75 * clay; fr.joint *= 1.0 - 0.9 * clay; fr.rim *= 1.0 - 0.8 * clay;
		}
		float part = floor(fr.part * 3.99);
		float yb = (v_wp.y + dot(xz, vec2(0.05, -0.034)) + (g1 - 0.5) * 16.0 + (zA.r - 0.5) * 2.4) / (30.0 * big) + 0.31 * part + 40.0;
		float yi = floor(yb), y0 = yi + 0.5 + 0.62 * (tr_h21(vec2(yi, 4.7)) - 0.5);
		float tier = yb > y0 ? yi + 1.0 : yi;      // the ledge above is this tier's
		float head = (tier + 0.5 + 0.62 * (tr_h21(vec2(tier, 4.7)) - 0.5) - yb) * 30.0;           // how far down from it, how far up from the
		float down = (yb - tier + 0.5 - 0.62 * (tr_h21(vec2(tier - 1.0, 4.7)) - 0.5)) * 30.0;     // one below (m / big)
		float sy = yb * 4.3 + 0.5 * sin(yb * 2.1), th = tr_h21(vec2(part, 8.3) * 5.1);
		// Each face is painted: a slow wash of its own, and a few strokes laid the way it leans, about as big on the canvas from
		// 50 m to a kilometre off (the noise's channels are an octave apart, two tiles of it make eight steps; two neighbours
		// together make them gather and thin out), on one face more, on the next hardly any.
		float step_k = clamp(log2(max(aa, 0.03) / 0.0135), 0.0, 7.0), way = floor(clamp(fr.face, 0.0, 0.99) * 3.0) - 1.0;
		vec2 run = vec2(q.x + 0.55 * way * q.y, 0.42 * q.y) + 50.0 * th + 23.0 * way;
		vec4 wash = textureLod(look_noise, run / 62.0, amip - log2(62.0)) - 0.5;
		vec4 oct = step_k - vec4(7.0, 6.0, 5.0, 4.0);
		float stroke_k = dot(wash, clamp(1.0 - abs(oct), 0.0, 1.0) + 0.7 * clamp(1.0 - abs(oct + 1.0), 0.0, 1.0));
		if (close_by && step_k < 4.0)
			stroke_k += dot(textureLod(look_noise, run / 4.0, amip - log2(4.0)) - 0.5, clamp(1.0 - abs(oct + 4.0), 0.0, 1.0) + 0.7 * clamp(1.0 - abs(oct + 5.0), 0.0, 1.0));
		stroke_k *= 0.82;
		torn = stroke_k;
		float dab = stroke_k * (0.3 + 0.9 * fract(fr.face * 5.0) + 0.4 * fr.rim);
		dab = smoothstep(0.08, 0.17, dab) - smoothstep(0.08, 0.17, -dab);
		float runs = steep * (1.0 - talus) * (1.0 - smoothstep(0.7, 2.2, aa / big)) * (1.0 - 0.85 * clay);
		// (a ledge: turf or a lit edge on top, a dark undercut below that runs out into the wall; a slope one can walk up has none)
		float leans = (1.0 - hewn) * smoothstep(0.06, 0.3, runs);
		float along = (q.x + 0.3 * q.y) / big, wide = tr_ledge(tier, along) * runs * leans, over = tr_ledge(tier - 1.0, along) * runs * leans;
		float led = (1.0 - smoothstep(0.75 * wide, 1.05 * wide + 0.02, (head + 1.1 * stroke_k) / 1.1)) * step(0.03, wide);
		float foot = over * (0.75 * exp(-down / 1.1) + 0.45 * exp(-down / 5.0));
		vec3 lr = tr_land(lu, 3.0, 0.0).rgb;
		vec3 rc = mix(lr * lr, mv_linear_input(rock_col), own) * vec3(1.06, 1.03, 0.98) * 0.92;
		vec3 crust = vec3(1.0, 0.0, 0.0);
		if (clay > 0.0) {
			// rain has cut it into rills that run straight down: narrow, dark at the bottom, one every metre or two
			vec2 rq = vec2(q.x + 0.5 * sin(q.y * 0.19 + q.x * 0.05), q.y);
			vec4 rl = textureLod(look_noise, rq / vec2(16.0, 190.0), amip - log2(16.0));
			float rill = smoothstep(0.10, 0.0, abs(rl.b - 0.5)) * 0.6 + smoothstep(0.13, 0.0, abs(rl.g - 0.5)) * 0.7;
			rc = mix(rc, beds * mix(vec3(1.06, 1.04, 1.0), vec3(0.66, 0.68, 0.76), clamp(rill, 0.0, 1.0) * steep), clay);
			if (close_by) crust = mix(crust, tr_crust(q, steep, aa), clay);
			rc *= crust.x;
		}
		if (close_by && slack > 0.02) {
			crust = mix(crust, tr_crust(q, max(steep, 0.6), max(aa, 0.034)), slack);
			rc *= mix(1.0, crust.x * (0.84 + 0.32 * zB.b), slack);
		}
		rc *= 1.0 - vec3(0.24, 0.27, 0.2) * cut;
		// (no stone is darker than a painter would lay it in: slate and gorge walls are a mid grey, or their shade is a hole)
		rc *= 1.0 + 0.045 * (1.0 - smoothstep(0.06, 0.32, mv_lum(rc))) / max(mv_lum(rc), 0.03);
		// (warm and cool zones, and a buttress of rusty stone here and there)
		rc *= mix(vec3(1.08, 1.0, 0.88), vec3(0.91, 0.985, 1.09), smoothstep(-0.16, 0.16, wash.r + 0.12 * (th - 0.5)));
		rc *= mix(vec3(1.0), vec3(1.06, 0.93, 0.76), 0.6 * step(0.72, fract(th * 5.3)) * steep * (1.0 - clay));
		rc *= tint * (1.0 + 0.32 * fr.tone) * (1.0 + 0.12 * led);
		float plain = mv_lum(rc) / (1.0 + 0.32 * fr.tone);   // the stone's own value
		rc *= 1.0 - 0.42 * foot;
		// (near by a face's edge is worn and the joints are thinner)
		float near = close_by ? 1.0 - smoothstep(0.03, 0.09, aa) : 0.0;
		rc *= 1.0 + 0.24 * (tr_h21(vec2(floor(sy), 7.7)) - 0.5) * runs * smoothstep(0.52, 0.72, zA.a) * (1.0 - smoothstep(0.35, 1.1, aa / big));
		rc *= 1.0 + 0.55 * dot(wash.rg, vec2(0.6, 0.5)) * (1.0 - smoothstep(3.5, 5.5, step_k));
		rc *= 1.0 + dab * vec3(0.10, 0.08, 0.045) * (1.0 - 0.2 * near);
		fr.joint *= 1.0 - 0.45 * near;
		rc *= 1.0 - fr.joint * (0.5 + 0.5 * sty.z);
		rc *= 1.0 + 0.3 * fr.lip * smoothstep(0.38, 0.52, zf);
		// where water seeps out under a ledge it leaves a few broad dark stains down the wall below (style x); chalk has a bed
		// of dark flint at every such height (style y)
		if (steep > 0.3 && !top && sty.x + sty.y > 0.01) {
			float seep = textureLod(look_noise, q / vec2(19.0 * big, 260.0) + vec2(0.37 * tier, 0.0), amip - log2(19.0 * big)).g;
			rc *= mix(vec3(1.0), vec3(0.56, 0.6, 0.66), sty.x * runs * smoothstep(0.54, 0.64, seep) * smoothstep(0.2, 1.0, head) * (1.0 - smoothstep(3.0, 18.0, head)) * 0.75);
			float flint = smoothstep(0.3, 0.45, head) * (1.0 - smoothstep(1.1, 1.35, head + 0.85 * (zB.g - 0.45)));
			rc = mix(rc, vec3(0.13, 0.135, 0.16), 0.62 * sty.y * runs * flint * smoothstep(0.4, 0.48, zA.a));
		}
		// weathered tops: what faces the sky and the landforms' crowns (v_col.g) bleach a little
		float wtop = clamp(smoothstep(0.1, 0.42, lay.y + 0.7 * stroke_k + 0.3 * (zf - 0.5)) * 0.55 * (1.0 - 0.6 * steep) + (1.0 - kind.g) * 0.8, 0.0, 1.0);
		rc *= mix(vec3(1.0), vec3(1.12, 1.1, 1.05), wtop);
		vec3 rn;
		if (top) {
			rn = normalize(vec3(wn.x + fr.tilt.x * 0.55, wn.y, wn.z + fr.tilt.y * 0.9));
		} else {
			float az = atan(wn.z, wn.x);
			// (a wall turns in steps of 40 deg, every buttress on its own side of them)
			az = mix(az, (floor(az / 0.698 + fr.part) + 0.5 - fr.part) * 0.698, 0.25 * steep * (1.0 - hewn)) + 0.85 * fr.tilt.x * (1.0 - 0.6 * talus);
			float ny = clamp(wn.y + 2.0 * fr.tilt.y * (1.0 - 0.6 * talus) + 0.6 * led - 0.2 * foot, -0.6, 0.93);
			rn = vec3(cos(az), 0.0, sin(az)) * sqrt(1.0 - ny * ny) + vec3(0.0, ny, 0.0);
		}
		rn = normalize(mix(rn, v_wn, 0.85 * clay));
		rn = normalize(rn + (side && !top ? vec3(0.0, 0.0, crust.y) : vec3(crust.y, 0.0, 0.0)) + (top ? vec3(0.0, 0.0, crust.z) : vec3(0.0, crust.z, 0.0)));
		// the painter's light: whatever the hour, a facet turned to the sun's side of its wall is pale and warm, one turned
		// from it deep and cool, so the planes read under a frontal sun and in the wall's own shade
		float relief = dot(rn - wn, mv_fog.xyz) * (1.0 + 1.4 * near);
		vec3 lee = mix(vec3(0.94, 0.97, 1.0), vec3(0.74, 0.80, 0.94), smoothstep(-0.05, 0.3, dot(rn, mv_fog.xyz)));
		rc *= mix(lee, vec3(1.15, 1.07, 0.96), smoothstep(-0.42, 0.34, relief));
		// (the corners behind a pillar and the cracks in it: v_col.a. High up the stone is paler and colder, at the foot warm)
		rc *= mix(vec3(1.0), vec3(0.52, 0.53, 0.62), hewn * (1.0 - kind.a));
		crack = hewn * smoothstep(0.45, 0.9, 1.0 - kind.a);
		rc *= mix(vec3(1.05, 1.01, 0.94), vec3(0.94, 0.99, 1.09), smoothstep(90.0, 420.0, v_wp.y));
		// (where foot, stain and lee meet it stays stone, no black hole; the dark stone of the lakes and gorges, too)
		rc *= max(1.0, max(0.55 * plain, 0.10) / max(mv_lum(rc), 1e-3));
		rc = mix(rc, mv_lum(rc) * vec3(0.42, 0.38, 0.46), 0.9 * basalt);   // (the last lava: the one stone that is all but black)
		rc *= 1.0 - 0.5 * post;
		// (within a few steps a block has a skin: rain-dark and worn places, a hair crack, crusts of lichen on its back; a whole
		// wall of it would wear a net)
		float touch = close_by ? (1.0 - smoothstep(0.008, 0.019, aa)) * (1.0 - on_ground) : 0.0;
		if (touch > 0.01) {
			vec4 sa = textureLod(look_noise, q / 1.7, amip - log2(1.7)), sb = textureLod(look_noise, q / 0.43 + 0.3, amip - log2(0.43));
			rc *= mix(vec3(1.0), mix(vec3(0.80, 0.84, 0.92), vec3(1.10, 1.075, 1.01), smoothstep(0.38, 0.62, 0.55 * sa.g + 0.45 * sb.r)), touch);
			rc *= 1.0 - 0.30 * touch * smoothstep(0.030, 0.012, abs(sa.r - 0.5)) * smoothstep(0.42, 0.55, sb.b) * smoothstep(0.46, 0.56, zB.a);
			rc = mix(rc, mv_lum(rc) * vec3(1.20, 1.26, 0.74), 0.55 * touch * smoothstep(0.575, 0.60, 0.6 * sb.g + 0.4 * sa.b) * smoothstep(0.0, 0.5, v_wn.y));
		}
		// grass and moss on the ledges and on what lies flat, little above the tree line
		float high = smoothstep(175.0, 235.0, v_wp.y + (zA.r - 0.5) * 50.0);
		float green = max(led * smoothstep(0.38, 0.54, zA.a - 0.17 + 0.12 * sty.w), smoothstep(0.55, 0.7, lay.y + 0.35 * fr.tilt.y + 0.45 * (zA.g - 0.42) + 0.4 * (zA.a - 0.67) + 0.5 * (zf - 0.5) * (1.0 - smoothstep(0.15, 0.6, aa))));
		// (here and there a garden hangs a few metres down from a ledge)
		green = max(green, 0.7 * wide * smoothstep(0.5, 0.62, zA.b + 0.12 * sty.w) * (1.0 - smoothstep(1.0, 6.5, head + 5.0 * (0.5 - zB.g))));
		green *= (1.0 - high) * (1.0 - max(outcrop, shelf) * 0.85) * smoothstep(5.0, 13.0, h) * (1.0 - 0.8 * talus);
		green *= 1.0 - 0.94 * clay;      // (hardly a blade holds on it, and none in the hard outline of a plane)
		// (what tears its rim: the wall's own strokes, which run down it; near by, on a slope one can stand on, round cushions,
		// or the slope looks smeared)
		float fray = mix(stroke_k, dot(zB - 0.5, vec4(0.25, 0.55, 0.5, 0.3)), near * (1.0 - steep));
		if (green + 0.9 * fray > 0.42) {
			vec4 land_b = tr_land(lu, 2.0, home);
			// (none on ash; near by its rim is an edge, not a mist, and it throws a little shade on the stone)
			float ge = mix(0.015, 0.08, smoothstep(0.004, 0.05, aa)), gk = green * smoothstep(0.5, 0.66, land_b.a) + 0.9 * fray;
			if (close_by && aa < 0.035)     // (single tufts)
				gk += 0.34 * (1.0 - smoothstep(0.012, 0.035, aa)) * dot(textureLod(look_noise, q / 0.8, amip - log2(0.8)) - 0.5, vec4(0.5, 0.7, 0.6, 0.4));
			green = smoothstep(0.5 - ge, 0.5 + ge, gk);
			rc *= 1.0 - 0.4 * near * smoothstep(0.33, 0.5, gk) * (1.0 - green);
			float lip = 1.0 + 0.24 * near * smoothstep(0.66, 0.5, gk);
			vec3 turf = c;
			if (bare_rock) {   // on a ledge grows what the land round the wall does
				float m3 = tr_noise(ground_noise, xz, 9.1, 0.0, mip).r, m4 = tr_noise(ground_noise, xz, 23.0, 0.45, mip).g, sunk = smoothstep(0.12, 0.5, px);
				turf = tr_sward(tr_land(lu, 1.0, home), land_b, mix(0.7, tr_land(lu, 4.0, 0.0).a, on_ground), lie, g1, m3, m4, sunk,
					mix(m4, 0.42, sunk) + 1.8 * tr_stroke(xz, dist, px, pix_k) * smoothstep(10.0, 60.0, dist), tr_wood(at_field, f.g));
			}
			// (near by it is turf with leaves of its own, not a smear)
			vec3 leaves = vec3(1.0);
			if (has_lawn_tex && green * near > 0.01)
				leaves = mix(leaves, textureGrad(lawn_tiles, vec3(q / 2.4, 4.0), vec2(aa / 2.4, 0.0), vec2(0.0, aa / 2.4)).rgb * 2.0, near);
			rc = mix(rc, mix(ROCK_MOSS * vec3(0.95, 0.72, 0.6), turf * 0.85, 0.35 + 0.4 * lay.y) * leaves * lip * (0.8 + 0.4 * zB.r + 1.4 * fray * (1.0 - 0.6 * near)), green * (0.78 + 0.16 * smoothstep(0.44, 0.56, zf)));
		} else {
			green = 0.0;
		}
		// the sea: dark wet rock up to an uneven tide line, weed below the water line
		float wetb = (1.0 - smoothstep(-0.2, 0.2, h - 1.3 - 2.6 * zB.b - 0.9 * stroke_k)) * smoothstep(-1.4, -0.3, h) * smoothstep(20.0, 45.0, f.b);
		if (wetb > 0.0 && has_field)      // (a wall behind a beach or a meadow, however low it stands, has none)
			wetb *= smoothstep(1.0, 0.1, max(textureLod(field, at_field + normalize(v_wn.xz + 1e-4) * 9.0 / field_rect.zw, 0.0).r, textureLod(field, at_field + normalize(v_wn.xz + 1e-4) * 4.0 / field_rect.zw, 0.0).r));
		rc *= mix(vec3(1.0), mix(vec3(0.8, 0.85, 0.95), vec3(0.42, 0.47, 0.5), smoothstep(0.03, 0.2, mv_lum(rc))), wetb);   // (dark stone loses less by it)
		rc = mix(rc, vec3(0.11, 0.13, 0.08), 0.5 * (1.0 - smoothstep(-0.2, 0.6, h)) * smoothstep(-2.5, -0.5, h));
		// a wall that stands in a river: dark and wet a hand's breadth to a metre up, moss in its joints above that
		if (close_by && steep > 0.5 && h < 9.0 && f.b < 45.0) {
			float soaked = (1.0 - smoothstep(-0.12, 0.12, h - 0.5 - 1.1 * zB.b - 0.8 * stroke_k)) * smoothstep(0.5, 0.8, steep);
			rc *= mix(vec3(1.0), vec3(0.6, 0.65, 0.7), soaked);
			float seams = clamp(1.6 * fr.joint + 0.5 * fr.rim * smoothstep(0.5, 0.62, zB.g), 0.0, 1.0) * smoothstep(0.42, 0.6, zA.b + 0.25) * (1.0 - smoothstep(4.0, 9.0, h)) * (1.0 - soaked);
			rc = mix(rc, ROCK_MOSS * (0.7 + 0.9 * zB.r), 0.8 * seams * near);
		}
		// the rock a fall runs down: dark and wet (so the white sheet reads against it)
		float wetf = 0.0;
		for (int i = 0; i < map_wet_n; i++) {
			float dw = length(xz - map_wet[i].xy);
			float below = 1.0 - smoothstep(map_wet[i].w - 1.0, map_wet[i].w + 2.0, v_wp.y);
			wetf = max(wetf, (1.0 - smoothstep(map_wet[i].z * 0.6, map_wet[i].z, dw)) * below);
		}
		rc = mix(rc, rc * vec3(0.4, 0.43, 0.42), wetf * 0.85);
		// hanging roots and vines under the floating isles (v_col.r)
		rc = mix(rc, mix(vec3(0.17, 0.11, 0.06), vec3(0.11, 0.25, 0.05), smoothstep(0.42, 0.58, zf)), 1.0 - kind.r);
		rc *= mix(1.0, 0.62 + 0.47 * kind.a, outcrop);
		// loose stones where it lies no steeper than they do
		float loose = on_ground * (1.0 - smoothstep(0.28, 0.42, slope)) * (1.0 - 0.9 * green);
		loose *= 1.0 - clay;
		if (loose > 0.02) {
			vec4 of = vec4(rc * mix(1.45, 1.3, scr), 1.0);   // (on a talus they lie close, all sizes of them, in grit)
			rc *= 1.0 - 0.14 * scr * loose;
			if (close_by) rc *= 1.0 + 0.9 * loose * (1.0 - smoothstep(0.05, 0.16, px)) * dot(textureLod(look_noise, xz / 1.7, amip - log2(1.7)) - 0.5, vec4(0.2, 0.4, 0.5, 0.5));
			if (close_by) rc = tr_shingle(rc, q + 5.7, 3.3, 0.2 + 0.4 * scr, loose, px, mip, of);
			rc = tr_shingle(rc, q + 3.1, 1.3, 0.45 + 0.35 * scr, loose, px, mip, of);
			rc = tr_shingle(rc, q, 0.5, 0.3 + 0.2 * scr, loose, px, mip, of);
		}
		rock_ao = (1.0 - 0.45 * fr.joint) * (1.0 - 0.4 * foot) * (1.0 - 0.3 * smoothstep(0.0, -0.5, rn.y));
		rock_n = (rn - v_wn) * rock;
		off_wall = wn * (steep * on_ground * rock * (1.0 - clay));
		moss_k = green;
		c = mix(c, rc, rock);
	}
	c *= 1.0 + (hem < 0.0 ? 0.36 : 0.22) * hem;
	vec3 aw = v_wn * v_wn;       // which way it faces: x, the sky, z
	aw *= aw;
	aw /= aw.x + aw.y + aw.z + 1e-5;
	// round 20: the Frostwatch's snow where tools/map/gen-map.mjs lays it (map_snow_tex: ledges and gentle ground above
	// the line, the high faces, the couloirs' floors far below it), broken by noise; meshes over the ground take ledges
	float map_snow_k = 0.0;
	if (map_snow.w < 1e8) {
		float zr = 1.0 - smoothstep(map_snow.z * 0.8, map_snow.z, length(xz - map_snow.xy));
		float mask = zr > 0.0 && map_snow_rect.w > 0.5 ? textureLod(map_snow_tex, (xz - map_snow_rect.xy) * map_snow_rect.z, 0.0).r * on_ground : 0.0;
		float line = map_snow.w + (g2 - 0.5) * 42.0 + (n1 - 0.5) * 18.0;
		float above = smoothstep(line - 19.0, line + 8.0, h) * zr;
		if (above + mask > 0.0) {
			float lain = mask * smoothstep(0.08, 0.26, v_wn.y) * zr;
			// Snow lies on what looks at the sky: ledges, heads and gullies, and up the crown on ever steeper faces. Its shapes
			// are the mountain's (some 100 m of drift, longer down the fall line than across), its rim is torn by the brush:
			// nothing in it is so small that the wall turns to cloth from afar.
			vec4 drift = tr_face(look_noise, v_wp, aw, vec2(0.0083, 0.0034), wp_dx, wp_dy);
			float gust = dot(v_wn.xz, vec2(0.094, -0.084));
			float crown = smoothstep(line + 18.0, line + 438.0, h + 135.0 * (g2 - 0.5)) * zr;
			float lies = 1.35 * v_wn.y - 0.06 + 0.55 * (drift.r - 0.5) + 0.25 * (g1 - 0.45) + gust + 0.46 * crown;
			map_snow_k = max(above * smoothstep(0.36, 0.45, lies), lain * smoothstep(0.1, 0.26, lies));
			map_snow_k = smoothstep(0.3, 0.7, map_snow_k + 1.1 * torn * step(0.02, map_snow_k) * step(map_snow_k, 0.98));
			// the bare stone between is colder up here, faces and joints stay; a dusting greys what leans back a little
			float wall = above * (1.0 - smoothstep(0.31, 0.71, v_wn.y));
			c = mix(c, mix(c, vec3(mv_lum(c)), 0.6) * vec3(0.46, 0.57, 0.80), 0.9 * wall);
			c = mix(c, vec3(0.58, 0.67, 0.82), 0.3 * above * smoothstep(0.2, 0.45, lies) * smoothstep(0.45, 0.65, drift.g + 0.8 * torn));
			// (blue where it lies steep or in a hollow, white on the crowns of the drifts)
			vec3 cover = mix(vec3(0.60, 0.74, 0.94), vec3(0.95, 0.98, 1.0), smoothstep(0.1, 0.62, v_wn.y + 0.5 * (drift.b - 0.45) + 0.1 * crown));
			c = mix(c, cover, map_snow_k);
			rock_n *= 1.0 - map_snow_k;
		}
	}
	if (xz.x > 108.0 && xz.x < 466.0 && xz.y < -424.0 && xz.y > -766.0) {
		float east = lee_snow(xz, g2);
		map_snow_k = max(map_snow_k, east);
		c = mix(c, mix(vec3(0.63, 0.79, 0.93), vec3(0.96, 0.98, 1.0), n1), east);
		rock_n *= 1.0 - east;
	}
	// the wall behind the glacier never sees the sun: snow along its ledges down to the foot, thicker where it leans back
	if (xz.y < -1070.0 && h > 26.0 && abs(xz.x - 20.0) < 430.0) {
		float shade = smoothstep(-1084.0, -1124.0, xz.y + 30.0 * (n1 - 0.5)) * (1.0 - smoothstep(300.0, 420.0, abs(xz.x - 20.0) + 60.0 * (g1 - 0.5))) * smoothstep(26.0, 44.0, h) * (1.0 - ice);
		vec4 run = tr_face(look_noise, v_wp, aw, vec2(0.024, 0.118), wp_dx, wp_dy), fine = tr_face(look_noise, v_wp, aw, vec2(0.11, 0.46), wp_dx, wp_dy);
		float on = 0.52 * run.g + 0.26 * run.r + 0.22 * mix(fine.g, 0.5, smoothstep(0.4, 1.4, face_px)) + 0.95 * (v_wn.y - 0.40) + 0.10 * (g2 - 0.5);
		float rime = shade * smoothstep(0.535, 0.60 + 0.05 * min(face_px, 2.0), on);
		map_snow_k = max(map_snow_k, rime);
		c = mix(c, mix(vec3(0.60, 0.72, 0.88), vec3(0.84, 0.90, 0.96), smoothstep(0.56, 0.74, on)), rime * 0.94);
		rock_n *= 1.0 - rime;
	}
	// sea bed below the water line
	c = mix(c, c * vec3(0.62, 0.72, 0.74), 1.0 - smoothstep(-1.5, 0.0, h));
	float bare = 0.0, frost = 0.0;   // magic's bare earth, burn / wet / frost (render/marks.gdshaderinc)
	if (mv_marks_rect.z > 0.0)
		c = mv_marks_ground(c, xz, bare_rock ? tr_noise(ground_noise, xz, 9.1, 0.0, mip).r : n3, 1.0 - smoothstep(-0.3, 0.0, h), bare, frost);
	// open grass (web 'grassy'): the lawn's cavity, then near the camera the cool shade between the blades' roots,
	// turning into the blade tops' colour from ~8 m on (x 0.6 of the web's GRASS_TOP: the client's blades)
	float grassy = (1.0 - path) * (1.0 - clamp(bank, 0.0, 1.0)) * (1.0 - rock) * (1.0 - farm_k) * (1.0 - plaza_m)
		* smoothstep(-1.5, 0.0, h) * (1.0 - bare) * (1.0 - map_snow_k) * (1.0 - bald);
	c *= mix(1.0, 0.55 + 0.45 * dn_acc.b, 0.5 * LAWN_DETAIL * (1.0 - 0.6 * ash) * det_dry * grassy);
	v_lawn = grassy;
	v_pool = wood;
	// (turf on a ledge has turf's shade; clay is one stuff, whether it lies as soil or stands as a wall, and the fire
	// mountain's cinder and black soil take the sky's light in its shade as its stone does)
	float stony = mix(rock * (1.0 - 0.7 * moss_k) * (1.0 - 0.55 * basalt), 0.7, max(clay, ash * (1.0 - rock) * (1.0 - 0.6 * wood)));
	v_rock = vec4(stony * (1.0 - map_snow_k), mix(1.0, rock_ao, rock), length(off_wall), crack);
	// (deep under tall grass, thin where a land's short tufts leave the ground in the light)
	if (close_by && dist < 32.0)
		c *= mix(vec3(1.0), mix(mix(ROOT_SHADE, ROOT_SHADE_GREY, mv_sky.z), vec3(1.0), smoothstep(3.0, 32.0, dist)), grassy * mix(0.45, 1.0, smoothstep(0.24, 0.44, stand)));
	// frost on the lawn near the eye lies in the blades' shade (the web's frosted carpet shows dark slate between white
	// tips there, its blades' shadow map; the client's grass casts none, so a white ground glared between the blades)
	if (close_by && frost > 0.0)
		c *= mix(vec3(1.0), FROST_SHADE, frost * grassy * (1.0 - smoothstep(3.0, 6.0, dist)));
	// the lawn's relief normal (web: gentle, the toon ramp turns strong relief into speckle)
	vec2 dn = (dn_acc.xy * 2.0 - 1.0) * 0.55 * (1.0 - smoothstep(TR_NEAR * 0.5, TR_NEAR * 0.95, dist)) * grassy;
	ridge_n += vec3(dn.x, 0.0, dn.y) + rock_n + (sand_n * dune + cold_n * cold + (lay - v_wn) * brink) * (1.0 - rock);
	// The far field is its blades' tips: the land's tip colour comes up over the ground's from 8 m on, the wind runs
	// through it in crests, and a flower drift lies on it as a patch of its colour (near by, as heads in the lawn).
	if (grassy > 0.01) {
		vec3 tus_k = mix(vec3(1.0), mv_tussock(0.5 + 0.9 * stroke), 0.42);
		vec3 field_c = mv_meadow_far(c, land_t.rgb, swell, lie, brush) * tus_k;
		c = mix(c * mix(vec3(1.0), tus_k, grassy), field_c, grassy * (1.0 - wood) * smoothstep(8.0, 60.0, dist));
		if (dist > 12.0 && dist < 1100.0)
			c *= 1.0 + 0.32 * grassy * mv_wind_wave(ground_noise, xz) * smoothstep(12.0, 50.0, dist) * (1.0 - smoothstep(500.0, 1100.0, dist));
		vec4 fa = tr_land(lu, 6.0, 0.0);
		vec2 drift = mv_drift(ground_noise, xz, fa.a, g1);
		drift.x *= on_ground * smoothstep(2.6, 5.0, f.g) * smoothstep(6.0, 11.0, f.b) * (1.0 - 0.7 * wood) * grassy;
		if (drift.x > 0.01) {
			// Heads as dabs of 0.2-0.6 m, in clumps of 2-7 m with green between them, close in the drift's heart and
			// scattered at its rim. Where they pass under a pixel each clump is one dab, with an edge, a little greyer than its
			// flowers. They lie on the grass's tussocks and swells, as light and as dark as the field.
			vec4 heads = tr_noise(look_noise, xz, 3.4, 0.0, mip);
			float clumps = 0.55 * n3 + 0.45 * n4;
			float share = drift.x * mix(0.12, 0.68, smoothstep(0.30, 0.74, clumps + 0.35 * (lie.a - 0.67)));
			float wash = smoothstep(0.08, 0.35, px), aa = 0.03 + 0.12 * smoothstep(0.03, 0.2, px);
			float thin = 0.72 - 0.46 * share, k = 0.9 * smoothstep(thin - aa, thin + aa, 0.45 * heads.b + 0.3 * heads.a + 0.25 * heads.g);
			clumps = 0.38 * n3 + 0.32 * n4 + 0.3 * heads.r;
			thin = 0.66 - 0.24 * drift.x - 0.35 * stroke;
			float hazy = smoothstep(0.08, 0.5, px);   // (from a hill away: broad and soft, or the slope wears a camouflage)
			aa = 0.05 + 0.24 * hazy;
			k = mix(k, mix(0.55, 0.3, hazy) * smoothstep(thin - aa, thin + aa, clumps) * smoothstep(0.0, mix(0.12, 0.8, hazy), drift.x), wash);
			vec3 petal = mix(fa.rgb, tr_land(lu, 7.0, 0.0).rgb, mix(step(heads.r, drift.y), drift.y, max(wash, 0.4)));
			// (and as they merge with the light between them the deep blues and reds pale)
			float merged = max(wash, smoothstep(12.0, 55.0, dist));
			petal = mv_petal(petal);
			petal = mix(vec3(max(mv_lum(petal), 0.22 * merged)), petal, mix(0.96, 0.62, merged));
			k *= mix(flecks * 0.5, 1.0, smoothstep(10.0, 45.0, dist)) * (1.0 - 0.5 * smoothstep(400.0, 1500.0, dist)) * (1.0 - bald) * (1.0 - worn) * (1.0 - 0.4 * mv_lum(petal));
			c = mv_petals(c, petal * tus_k * mix(vec3(0.66, 0.72, 0.9), vec3(1.12, 1.06, 1.0), smoothstep(0.2, 0.8, 0.6 * swell + 0.4 * heads.g)), k);
		}
	}
	// ---- story seasons (systems/look/seasons.gd: the zone round a chapter's home ground, mv_season_map)
	float snow_cov = 0.0;
	float glint = 0.0;
	if (mv_season.x + mv_season.y > 0.001) {
		float sa = sm.x * mv_season.y;
		if (sa > 0.001) {
			// autumn: the meadow dries toward straw gold; fallen leaves gather under the broadleaf crowns (a dull bed of
			// older leaves toward the trunk, fresh reds, oranges, golds and browns over it, a few blown out further)
			float dry = sa * grassy * (0.68 + 0.32 * smoothstep(0.35, 0.7, tr_slow(xz, px) + (n1 - 0.5) * 0.6));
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
				c = mix(c, lcol, leaf * mix(0.5, 0.95, det_dry));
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
			if (close_by && dist < 26.0) {
				vec3 vd0 = normalize(cam - v_wp);
				float gh = tr_h21(floor(xz / 0.06) + floor(vd0.xz * 9.0) * 17.0);
				glint = step(0.9975, gh) * snow_cov * (1.0 - path) * mv_light.y * (1.0 - smoothstep(10.0, 26.0, dist));
			}
		}
	}
	if (close_by && px < 0.16) {
		float lain = max(max(map_snow_k, cold_lain), snow_cov) * smoothstep(0.5, 0.75, v_wn.y);
		if (lain > 0.03) {
			vec3 plates;
			float feet = max(trod, path * snow_cov), way = 0.0;
			if (feet > 0.02 && has_field) {       // along the trail, square to the fall of the distance from it
				vec2 one = 3.0 / field_rect.zw;
				float ex = textureLod(field, at_field + vec2(one.x, 0.0), 0.0).g + textureLod(field, at_field - vec2(one.x, 0.0), 0.0).g;
				float ez = textureLod(field, at_field + vec2(0.0, one.y), 0.0).g + textureLod(field, at_field - vec2(0.0, one.y), 0.0).g;
				float d1 = textureLod(field, at_field + 0.7 * one, 0.0).g, d2 = textureLod(field, at_field + vec2(0.7, -0.7) * one, 0.0).g;
				way = atan(ex, d1 > d2 ? -ez : ez);
			}
			c = tr_snow(c, xz, lain, feet, way, px, mip, plates);
			ridge_n += plates;
		}
	}
	// showers (systems/weather, mv_weather.y): the ground darkens as it soaks, and puddles gather in flat hollows and
	// in the ruts of the paths (the web's dusk-wood puddles: dark water film, the sky shows in it)
	float soak = mv_weather.y;
	float puddle = 0.0;
	if (close_by && soak > 0.002 && dist < 140.0) {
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
	if (shore.z > 0.0 && has_field && abs(v_wp.y - shore.y - 0.4) < 0.8) {
		float open_k = smoothstep(16.0, 42.0, f.b) * (1.0 - mv_calm(xz));
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		open_k *= 1.0 - textureLod(flow_tex, at_field, 0.0).b;
#endif
		if (shore_calm.z > 0.0) open_k *= smoothstep(1.0, 1.3, length((xz - shore_calm.xy) / shore_calm.zw));
		float falls = sqrt(max(1.0 - v_wn.y * v_wn.y, 0.0)) / max(v_wn.y, 0.05);
		vec3 to = normalize(v_wp - cam), beach = mv_beach(field, at_field, 3.0 / field_rect.z);
		beach.z = mix(beach.z, falls, smoothstep(0.5, 1.4, falls));   // rock feet and towers stand steeper than the field knows
		vec4 froth;
		sheen = mv_shore_ground(look_noise, xz, v_wp.y - shore.y, rise_px, beach, shore.x, open_k, dist, to, v_wn, c, froth);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		vec2 lace = mv_lace(foam_tex, froth.zw, froth.x, wp_dx.xz, wp_dy.xz, dist * 0.0011 / sqrt(max(-to.y, 0.04)));
#else
		vec2 lace = vec2(smoothstep(0.35, 0.9, froth.x) * 0.8, 0.6);      // no texture unit left there for the foam's own tile
#endif
		c = mix(c, mv_foam_tone(lace.y), lace.x * froth.y * 0.96);
		sheen *= 1.0 - lace.x * froth.y;
	}
	ALBEDO = c;
	v_n = dot(ridge_n, ridge_n) > 1e-6 ? normalize((VIEW_MATRIX * vec4(normalize(v_wn + ridge_n), 0.0)).xyz) : NORMAL;
#ifdef TR_NORMAL
	NORMAL = v_n;
#endif
	// (shadows are looked up 3 m in front of a cliff, or the grid's flutes stripe it with their own)
	v_wall = (VIEW_MATRIX * vec4(off_wall, 0.0)).xyz;
	v_face = (VIEW_MATRIX * vec4(face_n, 0.0)).xyz;
	v_round = max(max(clay, dune), ice);
	LIGHT_VERTEX = VERTEX + 3.0 * v_wall;
	vec3 vd = normalize(v_wp - cam);
	EMISSION = mix(mv_fog_col, mv_hemi_sky * 0.35, 0.4) * puddle * (0.06 + 0.3 * pow(clamp(1.0 + vd.y, 0.0, 1.0), 3.0))
		+ mv_sun_col * glint * 0.35;
#ifdef TR_FAR
	AO_LIGHT_AFFECT = 0.0;
#else
	// The screen's occlusion goes by the mesh (v_n above): what a painted plane, turned away from its wall, takes on top of it.
	// (thinner with the distance, as the engine's own: whole at 50 m, gone at 300)
	AO = pow(clamp(1.0 - facet_ao * clamp(1.2 - 0.004 * dist, 0.0, 1.0) * max(length(cross(normalize(v_wn + ridge_n), v_wn)) / PI - 0.03, 0.0), 0.0, 1.0), 1.5);
	AO_LIGHT_AFFECT = mv_ao_affect(ALBEDO, length(VERTEX));   // web post.js GTAO share (look.gdshaderinc)
#endif
	ROUGHNESS = 1.0;
	EMISSION += sheen + paddy_sky;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);   // the env fog with the web's near fade (look.gdshaderinc)
#ifdef TR_OUT
	vec3 own_glow, own_light = ground_light(normalize(v_n), mat3(VIEW_MATRIX) * mv_fog.xyz, -normalize(VERTEX), mv_sun_col, 1.0, c, v_wp,
		INV_VIEW_MATRIX, v_face, v_wall, v_rock, v_lawn, v_pool, v_round, own_glow);
	ALBEDO = mix(c * own_light + own_glow + EMISSION, FOG.rgb, FOG.a);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#elif CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	METALLIC = 0.0;
	ALBEDO = mv_surface_out(ALBEDO);
}

#ifndef TR_OUT
void light() {
	vec3 N = normalize(v_n);
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 glow;
		DIFFUSE_LIGHT += ground_light(N, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION, ALBEDO, v_wp, INV_VIEW_MATRIX, v_face, v_wall, v_rock, v_lawn, v_pool, v_round, glow);
		SPECULAR_LIGHT += glow;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(dot(N, LIGHT) * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
#endif
