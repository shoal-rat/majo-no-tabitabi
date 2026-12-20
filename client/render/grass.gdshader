// Grass: port of the web flora/grass.js blades. Rings of MultiMesh PATCHES on world-fixed grids (Look.grass builds
// them): each instance is an S x S m cell holding B curved blades (verts carry the blade root in the cell, UV =
// (side x the level's width, t), UV2 = (height hash, clump hash), COLOR = (facing, lean, keep hash, width hash), VERTEX.y
// = the distance from the clump centre 0..1 | -1 loose | -2 a loose basal leaf: Look.grass_patch). Instances must be
// translation-only. The blade stands on the ground height of the baked field (r height, g path m, b river m), so
// one patch mesh fits any terrain; rings hand over by a dithered band around the camera, the last ring shrinks
// away into the terrain's painted grass (same palette, x GRASS_TOP far). Dark cool roots -> light warm tips,
// near tips borrow the turf tone, dusk golds, wind gusts in bands ~140 m apart. Saturation stays at 100 %.
// Where grass does not grow (web grass.js gGround), fed by Look.grass_clear with what lies near the camera (set at
// load, when a water body comes or goes and every 16 m the camera moves): clear_zone boxes / discs (room floors, open
// pool water, the city's box, the crown country's ring, low turf under the flower sea), settle (the web's settlement
// plazas: bare gravel / flagstones, dirt yards with grass islands, wider paths, trimmed turf round the rim) and farm
// (the plots round the hometown: rice hills on the young and ripe plots, bare tilled soil, rows of vegetables).
// flowers: the ring holds the meadow's wild flower sprays instead (web flora/meadowFlowers.js, Look.flower_patch: one
// spray per cell, CUSTOM0 = stem spot / yaw / variation, CUSTOM1 = role (0 stem, 1 leaf, 2 petal, 3 centre) + petal
// index / rank / side or centre rim, CUSTOM2 = head centre + petal radius 0..1 or rim index): they bloom where the grass
// grows, off the paths and banks, in the meadow's ribbons and islands, in the regional petal colours; each head is
// shaped here by its species (fl_kind from the petal colour: petals, cup, centre, nod).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/marks.gdshaderinc"
#include "res://render/wake.gdshaderinc"

#include "res://render/meadow.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;
uniform bool has_field = false;
uniform vec4 map_snow = vec4(0.0,0.0,0.0,1e9);
uniform vec4 field_rect = vec4(-2560.0, -2560.0, 5120.0, 5120.0);
// the flooded trial lake (World.set_flooded → Look.grass_flood): the bake's height patch over the field's dry heights,
// its samples 2 m apart from flood_rect.xy, flood_rect.zw = 2 m x the sample counts; zw 0 while the land is dry
uniform sampler2D flood_tex : filter_linear, repeat_disable;
uniform vec4 flood_rect = vec4(0.0);
uniform float ground_y = 0.0;
uniform vec4 ring = vec4(0.0, 13.0, 0.0, 0.0);    // inner m, outer m, inner hand-over band, outer band
uniform float last_ring = 0.0;
uniform float cell = 0.8;                         // patch size m (each cell turns / mirrors the patch by its hash)
uniform float width_k = 1.0;
uniform float segs = 3.0;                         // the ring's blade segments (rice keeps its vertices at k / segs)
uniform float height_k = 1.0;
uniform float sway = 1.0;
uniform float water_y = 0.3;                      // no blades on ground below this (sea, ponds)
uniform float path_clear = 1.3;
uniform vec4 clear_zone[32];                      // box (x, z, half x, half z) | disc (x, z, r, -1): Look.grass_clear
uniform vec4 clear_aux[32];                       // (only where the ground lies below, band from m, band to m, inside)
uniform int clear_n = 0;
uniform vec4 press_a[16];                         // things lying on the grass (Look.grass_hold): centre x, z, long axis
uniform vec4 press_b[16];                         // half length, half width, bottom y
uniform int press_n = 0;
uniform vec4 settle[8];                           // web gSettle: x, z, r, kind + plaza radius fraction
uniform int settle_n = 0;
uniform vec4 farm = vec4(0.0);                    // web gFarm: village x, z, inner r, outer r (w = 0: no farm near)
uniform sampler2D ground_noise : filter_linear, repeat_enable;   // the bake's terrain noise (web gNoise)
uniform sampler2D wood_tex : filter_linear, repeat_disable;   // bake terrain/woodland_r8.bin (web gScorch alpha)
uniform bool has_wood = false;
uniform float blade_density = 100.0;              // blades per m2 in this ring (Look.grass)
uniform bool paddy_crops = false;                 // rice hills on the young / ripe plots (Look.PADDY_CROPS)
uniform float paddy_reach = 60.0;                 // rice hills fade out over the last 8 m before this
uniform vec4 paddy_lod = vec4(7.2, 21.0, 2.0, 5.0);   // web paddies.js profile: near m, mid m, mid stride, far stride
uniform vec2 paddy_shrine = vec2(2055.0, -34.0);  // the rice's farm weight keeps off round here (web POI.forest)
uniform vec3 land = vec3(1.0, 0.0, 0.0);   // the place's sun / dusk / night weights (web Veil zones), set by the world
uniform bool flowers = false;                     // a flower ring (web grass.js flowerRings)
uniform vec4 flower_ring = vec4(0.0, 29.0, 0.0, 10.0);   // inner m, outer m, grow-in band m, fade-out band m
uniform float ray_k = 1.0;                        // the far heads' spread (wider on the far ring)
uniform float mesh_rays = 8.0;                    // petals per head in this ring's spray mesh (Look.FLOWER_RAYS)
uniform float head_r = 0.183;                     // m: a head's radius as the far rings draw it (near ones grow to it)
uniform vec3 flower_sea = vec3(-1330.0, 255.0, 64.0);    // x, z, r: grows its own flowers, no wild spray
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;
varying float v_t;
varying float v_fold;
varying vec3 v_col;
varying vec3 v_glow;
varying float v_tk;   // the back-lit translucency share (web vGTrans)

const vec3 GRASS_TOP = vec3(1.07, 1.1, 0.98);
// r19: a blade's width over the web's near the eye and from 24 m out (broad ribbon blades; farther the ring's own
// width_k already makes a blade a stroke, and wider far strokes only cost fill)
const float RIBBON_NEAR = 1.7;
const float RIBBON_FAR = 1.0;
// r19 the sunny meadow's blade colours over the ground's (mv_meadow): the root a touch deeper and cooler, never dark (web
// 0.64, 0.72, 0.84), the tips a light warm yellow-green over a narrow range (web 1.04-1.31 x, bluer)
const vec3 ROOT_SUN = vec3(0.7, 0.8, 0.86);
const vec3 TIP_A = vec3(1.04, 1.08, 0.97);
const vec3 TIP_B = vec3(1.13, 1.15, 0.98);
const vec3 VEG_A = vec3(0.0578, 0.2086, 0.0319);  // web 0x447e32, 0x5c9e3e (linear): vegetable rows
const vec3 VEG_B = vec3(0.107, 0.3419, 0.0482);
// web terrain/ricePlant.js PALETTE (linear): a leaf's two halves (folded, sunny), the stem, the grain's three faces
const vec3 RICE_YOUNG_FOLD = vec3(0.0331, 0.1683, 0.063);
const vec3 RICE_YOUNG_SUN = vec3(0.2502, 0.4793, 0.1095);
const vec3 RICE_STEM = vec3(0.4179, 0.3185, 0.0482);
const vec3 RICE_FOLD = vec3(0.2346, 0.2346, 0.063);
const vec3 RICE_LEAF_SUN = vec3(0.5776, 0.4564, 0.0999);
const vec3 RICE_GRAIN = vec3(0.8632, 0.552, 0.1384);
const vec3 RICE_GRAIN_LIGHT = vec3(0.956, 0.7305, 0.2623);
const vec3 RICE_GRAIN_SHADOW = vec3(0.5149, 0.2831, 0.0482);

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
// The meadow's wild flowers by the petal colour of the place (fl_kind): 0 ox-eye daisy (white), 1 cornflower (blue),
// 2 buttercup (yellow), 3 field poppy (red), 4 bellflower (violet). A: petals, petal width (share of its sector), cup
// (rise of the tip over the radius; a bell's mouth), radius m at life size. B: the tip's spread (x the width), the
// centre's radius (share), its dome (x radius), the head's tilt off the stem (rad; the bells nod).
const vec4 FL_SP_A[5] = vec4[5](vec4(8.0, 0.34, 0.06, 0.03), vec4(8.0, 0.55, 0.12, 0.026), vec4(5.0, 0.9, 0.42, 0.021),
	vec4(4.0, 1.0, 0.38, 0.038), vec4(5.0, 0.75, 0.8, 0.02));
const vec4 FL_SP_B[5] = vec4[5](vec4(0.9, 0.3, 0.16, 0.35), vec4(1.5, 0.2, 0.1, 0.45), vec4(1.0, 0.24, 0.08, 0.3),
	vec4(1.05, 0.2, 0.12, 0.3), vec4(0.8, 0.12, 0.0, 1.9));
const vec3 FL_CENTRE[5] = vec3[5](vec3(0.86, 0.5, 0.04), vec3(0.13, 0.05, 0.36), vec3(0.5, 0.56, 0.05),
	vec3(0.025, 0.02, 0.03), vec3(0.75, 0.75, 0.6));
int fl_kind(vec3 c) {
	float mx = max(c.r, max(c.g, c.b)), mn = min(c.r, min(c.g, c.b));
	if ((mx - mn) / max(mx, 1e-4) < 0.35) return 0;
	if (c.b >= mx) return c.r > c.g * 1.3 ? 4 : 1;
	return (c.g - c.b) / max(c.r - c.b, 1e-4) < 0.45 ? 3 : 2;
}
float fl_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }   // web gHash
// The meadow's drifts: patches 3-8 m across where one flower stands thick, plain grass between them, as wild flowers
// spread. x = how far inside a drift (0..1), y = which flower of the place it is (a ~10 m noise: one per drift).
// r19: in a sunny place (calm = land.x) the drifts are fewer and smaller (about a sixth of the meadow, two fifths before)
vec2 fl_drift(vec2 p, float calm) {
	vec4 n = textureLod(look_noise, p / 56.0 + vec2(0.61, 0.23), 0.0);
	return vec2(smoothstep(mix(0.49, 0.57, calm), mix(0.61, 0.66, calm), n.g * 0.72 + n.b * 0.28 + (n.r - 0.5) * 0.35),
		textureLod(look_noise, p / 80.0 + vec2(0.13, 0.77), 0.0).r);
}
// The drift's flower by day, one flower in full colour: the place's own (meadow_petal at its deep end: blue, the
// east's buttercups, the middle's poppies, the west's violets) on most, then daisies, buttercups, poppies, clover;
// by the water and in the woods the place's own (its spikes and bells).
// r19, a sunny place (calm): most drifts white daisies and buttercups, the place's own colour on a quarter, the poppies
// and clover rare, every colour a little softer (a quiet meadow, not confetti)
vec3 fl_drift_petal(float pick, float mixc, float forest, float fwet, vec2 p, float calm) {
	vec3 own = meadow_petal(0.3 * mixc, forest, fwet, p);
	vec3 c = pick < mix(0.42, 0.24, calm) ? own : pick < mix(0.52, 0.62, calm) ? vec3(0.93, 0.94, 0.9)
		: pick < mix(0.64, 0.86, calm) ? vec3(0.95, 0.8, 0.2) : pick < mix(0.78, 0.92, calm) ? vec3(0.88, 0.2, 0.14)
		: vec3(0.8, 0.34, 0.66);
	c = mix(c, own, max(0.72 * forest, fwet));
	return mix(c, mix(vec3(mv_lum(c)), c, 0.72) + 0.06, 0.6 * calm);
}
float paddy_seed(vec2 c) {
	vec2 ab = mod(c + vec2(15.0, 29.0), 251.0);
	return mod(ab.x * 43.0 + ab.y * 83.0 + ab.x * ab.y * 7.0, 251.0) / 251.0;
}

// the ground height at p: the flood patch's inside its rect when the lake is flooded, else the field's (dry)
float g_ground(vec2 p, float dry) {
	if (flood_rect.z > 0.0) {
		vec2 u = (p - flood_rect.xy + 1.0) / flood_rect.zw;
		if (u.x > 0.0 && u.y > 0.0 && u.x < 1.0 && u.y < 1.0)
			return textureLod(flood_tex, u, 0.0).r;
	}
	return dry;
}

#include "res://render/lee_snow.gdshaderinc"

// A blade (or the entire flowering stem) shares one root and density
// sample. Collapse absent plants before reading the rest of the terrain,
// pressure, weather and light maps. Dropping individual vertices instead
// would draw triangles all the way back to the cell origin.
struct MeadowVertex {
	vec3 wp;
	vec3 n;
	vec3 col;
	vec3 glow;
	float t;
	float tk;
	float fold;
};

MeadowVertex grow(vec3 model, vec2 uv, vec2 seed_uv, vec4 blade, vec4 spot, vec4 role_data, vec4 centre,
		vec3 origin, vec3 cam, mat4 view_from_world, uint layers, vec2 lens) {
	MeadowVertex sampled = MeadowVertex(origin, vec3(0., 1., 0.), vec3(0.), vec3(0.), 0., 0., 0.);
	// one patch mesh, eight layouts: the cell's hash turns it by quarter turns and mirrors it (no visible rows)
	float ch = fract(sin(dot(floor(origin.xz / cell + 0.5), vec2(12.9898, 78.233))) * 43758.5453);
	float turn = floor(ch * 4.0), flip = step(0.5, fract(ch * 7.13));
	vec2 lr = model.xz - cell * 0.5;
	lr.x = mix(lr.x, -lr.x, flip);
	lr = turn < 0.5 ? lr : turn < 1.5 ? vec2(-lr.y, lr.x) : turn < 2.5 ? -lr : vec2(lr.y, -lr.x);
	vec2 root = origin.xz + lr + cell * 0.5;
	float t = uv.y, side = sign(uv.x);
	float yaw = blade.r * TAU;
	yaw = mix(yaw, PI - yaw, flip) + turn * PI * 0.5;
	float lean_h = blade.g, keep_h = fract(blade.b + ch * 0.618), width_h = blade.a;
	float height_h = fract(seed_uv.x + ch * 0.37), clump_h = fract(seed_uv.y + ch * 0.53);
	// web aBlade3: cR (out from the clump centre), the loose flag; the basal leaves are loose blades with a hash > .72
	float c_r = max(model.y, 0.0), loose = step(model.y, -0.5), basal = step(model.y, -1.5);
	if (flowers) {
		// the spray's stem on its cell (web flowerVertex): jittered, mirrored and swapped by the cell's hashes
		vec2 jit = vec2(fl_hash(origin.xz * 0.58 + 0.14), fl_hash(origin.xz * 0.79 + 9.0));
		keep_h = fl_hash(origin.xz * 0.42 + 11.5);
		height_h = spot.w;
		vec2 local = spot.xy - 0.5;
		local.x = keep_h > 0.5 ? -local.x : local.x;
		local = jit.x > 0.5 ? local.yx : local;
		root = origin.xz + cell * (vec2(0.5) + local * 0.65 + (jit - 0.5) * 0.53);
	}
	float d = length(root - cam.xz);
	float keep = step(ring.x + (keep_h - 0.5) * ring.z, d) * step(d, ring.y + (keep_h - 0.5) * ring.w);
	if (flowers)
		keep = (flower_ring.x < 0.5 ? 1.0 : smoothstep(flower_ring.x, flower_ring.x + flower_ring.z, d))
			* (1.0 - smoothstep(flower_ring.y - flower_ring.w, flower_ring.y, d));
	if (keep <= 0.0) return sampled;
	float gh = ground_y, path = 99.0, river = 99.0;
	if (has_field) {
		vec4 f = textureLod(field, (root - field_rect.xy) / field_rect.zw, 0.0);
		gh = g_ground(root, f.r); path = f.g; river = f.b;
	}
	// Plane/sphere separation in the actual view (including camera roll).
	// Keep room for bent tips, seed spikes and wind. Rice can collect
	// at a neighbouring hill, up to a row group's spacing from its seed.
	vec3 eye = (view_from_world * vec4(root.x, gh, root.y, 1.0)).xyz;
	float margin = flowers ? 3.0 : (farm.w > 0.0 ? 8.0 : 5.0);
	if (lens.x > 0.0 && any(greaterThan(abs(eye.xy) * lens + eye.z, margin * sqrt(lens * lens + 1.0)))) return sampled;
	// settlements (web gGround): plazas bare (dirt yards keep grass islands toward the rim), paths 0.7 m wider inside,
	// grass a little thinner and shorter, trimmed low for 7 m round a plaza
	float in_set = 0.0, plaza = 0.0, set_kind = 0.0, set_d = 1e5, set_r = 1.0;
	float n3 = textureLod(ground_noise, root / 9.1, 0.0).r, n4 = textureLod(ground_noise, root / 23.0 + 0.45, 0.0).g;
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
	// web gGround: none on steep ground (> ~35 deg: the terrain's rock shows), on the river's gravel banks, on the beach
	// sand away from the rivers or at the sea's edge; damp, darker turf beyond the river banks
	float n2 = textureLod(ground_noise, root / 57.0 + 0.77, 0.0).b, slope = 0.0;
	vec3 tn = vec3(0.0, 1.0, 0.0);   // the ground's normal (web gGround tn): the blades' shading starts from it
	if (has_field) {
		float hx = g_ground(root + vec2(2.0, 0.0), textureLod(field, (root + vec2(2.0, 0.0) - field_rect.xy) / field_rect.zw, 0.0).r) - gh;
		float hz = g_ground(root + vec2(0.0, 2.0), textureLod(field, (root + vec2(0.0, 2.0) - field_rect.xy) / field_rect.zw, 0.0).r) - gh;
		tn = normalize(vec3(-hx, 2.0, -hz));
		slope = 1.0 - tn.y;
	}
	float bank = 1.0 - smoothstep(8.0, 11.5 + n2 * 3.0, river);
	float damp = (1.0 - smoothstep(10.0, 24.0, river)) * (1.0 - bank);
	float sand_l = 0.9 + n2 * 1.8;
	amt *= (1.0 - smoothstep(0.35, 1.0, bank)) * smoothstep(0.25, 0.5, gh)
		* (1.0 - (1.0 - smoothstep(sand_l + 0.3, sand_l + 1.5, gh)) * smoothstep(30.0, 60.0, river))
		* (1.0 - smoothstep(0.17, 0.27, slope + (n2 - 0.5) * 0.12));
	if (root.x > 108.0 && root.x < 466.0 && root.y < -424.0 && root.y > -766.0) {
		amt *= 1.0 - lee_snow(root, n2);
	}
	// Match the patchy upper limit on the Frostwatch. The last turf
	// gives way to cushion plants below the wind-scoured rock.
	if (gh > map_snow.w - 42.0) {
		float alpine = 1.0 - smoothstep(map_snow.z*0.8,map_snow.z,length(root-map_snow.xy));
		amt *= 1.0 - alpine * smoothstep(map_snow.w-42.0,map_snow.w-12.0,gh+(n2-0.5)*12.0);
	}
	// forest floor under the established crowns (web woodFloor): thinner, shorter, darker blades
	float wood = 0.0;
	if (has_wood && has_field)
		wood = smoothstep(0.24, 0.85, textureLod(wood_tex, (root - field_rect.xy) / field_rect.zw, 0.0).r);
	amt *= 1.0 - wood * 0.65;
	// farm plots round the hometown (web paddyFarm): rice hills on the young and ripe plots, no grass on tilled
	// soil, low rows of leaves on vegetable beds, the meadow thins out toward the plots
	float crop = 0.0, ripe = 0.0, rice_leaf = 0.0, rice = 0.0, rice_lod = 0.0;
	vec3 crop_col = VEG_A;
	if (farm.w > 0.0 && has_field) {
		float fw = paddy_farm(root, gh, slope, path, river, farm, farm.xy);
		vec2 q = mat2(vec2(0.94, -0.34), vec2(0.34, 0.94)) * root;
		vec2 cs = vec2(26.0, 17.0);
		vec2 cq = floor(q / cs);
		float r = paddy_seed(cq);
		bool paddy = paddy_crops && (r < 0.32 || (r >= 0.55 && r < 0.8));
		// rice only where the ground is painted a plot (the hometown's farm weight) and off Fran's glade (paddy_shrine):
		// the web's CPU weight alone also planted it 64-110 m from the village, in the open meadow's grass
		float fr = paddy ? min(fw, paddy_farm(root, gh, slope, path, river, farm, paddy_shrine)) : 0.0;
		if (flowers && (fw > 0.5 || (paddy && fw > 0.33))) {
			amt = 0.0;   // no wild flowers on the plots (web: none where the field holds a crop)
		} else if (paddy && fr > 0.33) {
			// rice (web terrain/paddies.js, ricePlant.js): a hill every 0.46 m along rows 0.57 m apart (odd rows
			// shifted), on the hills whose farm weight passes 0.33 + 0.29 (1 - hash) (web cover test); the blades
			// round a hill gather on it as one plant. The web's detail levels (paddy_lod): within near m every hill
			// (young 10 leaves; ripe 3 stems, 6 leaves), to mid m one hill in `stride` (young 6; ripe 2 stems and
			// 1 leaf, the web 2), to paddy_reach one in `stride` far (young 2, the web 3; ripe 1 stalk twice as
			// wide, the web 2 stems): the fewer mid and far blades keep the frame's cost. A row's hills go in groups of
			// `stride` and one of them, by hash, takes the blades of the group, so a far ring's few blades still
			// make whole plants; past the reach the terrain paints the rows. The blades left over stay the plot's
			// grass (none where the ground is the hometown's farm, web gGround)
			vec2 lq = fract(q / cs) * cs;
			float u0 = 1.06 + r * 0.12;
			float rn = clamp(floor((lq.x - u0) / 0.57 + 0.5), 0.0, floor((cs.x - 0.9 - u0) / 0.57));
			float odd = mod(rn, 2.0);
			float jmax = floor((cs.y - 1.74) / 0.46 - 0.28 * odd);
			float jn = clamp(floor((lq.y - 0.98) / 0.46 - 0.28 * odd + 0.5), 0.0, jmax);
			rice_lod = d < paddy_lod.x ? 0.0 : d < paddy_lod.y ? 1.0 : 2.0;
			float stride = rice_lod < 0.5 ? 1.0 : rice_lod < 1.5 ? paddy_lod.z : paddy_lod.w;
			float jg = floor(jn / stride);
			jn = min(jg * stride + floor(fract(sin(dot(cq * 17.0 + vec2(rn * 1.3, jg + stride * 0.37),
				vec2(39.346, 11.135))) * 43758.5453) * stride), jmax);
			float ha = fract(sin(dot(cq * 31.0 + vec2(rn, jn * 1.7), vec2(12.9898, 78.233))) * 43758.5453);
			float pick = fract(keep_h * 31.7 + clump_h * 3.1);
			float ripe_k = step(0.55, r);
			float per = rice_lod < 0.5 ? mix(10.0, 9.0, ripe_k) : rice_lod < 1.5 ? mix(6.0, 3.0, ripe_k) : mix(2.0, 1.0, ripe_k);
			// the group's blades: 1 in 5 lies evenly scattered (Look.grass_patch), the rest in clumps that hit a hill or
			// miss it; the scattered ones go first, so every plant gets about its count, the clumps make up the rest
			float cand = blade_density * 0.262 * stride, even = 0.2 * cand;
			float take = loose > 0.5 ? per / even : max(per - even, 0.0) / (cand - even);
			crop = step(pick, take) * step(0.33 + 0.29 * (1.0 - ha), fr);
			if (crop > 0.5) {
				vec2 hq = cq * cs + vec2(u0 + 0.57 * rn + (ha - 0.5) * 0.09,
					0.98 + (jn + 0.28 * odd) * 0.46 + (fract(ha * 7.31 + 0.17) - 0.5) * 0.16);
				root = vec2(0.94 * hq.x - 0.34 * hq.y, 0.34 * hq.x + 0.94 * hq.y) / 0.9992;   // web plotPoint
				root += vec2(cos(yaw), sin(yaw)) * 0.015;
				ripe = ripe_k;
				// ripe: two leaves on a stem near, one on the plant mid, none far (the far plant is its stalk and grain)
				rice_leaf = ripe * step(rice_lod < 0.5 ? 0.333 : rice_lod < 1.5 ? 0.667 : 1.01, fract(pick * 13.7));
				rice = 1.0;
				amt = 1.0 - smoothstep(paddy_reach - 8.0, paddy_reach, d);
			} else {
				amt *= fw > 0.5 ? 0.0 : 1.0 - fw * 2.0;
			}
		} else if (fw > 0.5) {
			// the hometown's farm: rice beds without their plants stay bare (painted), tilled soil bare, vegetables in rows
			vec2 fc = fract(q / cs);
			vec2 e = min(fc, 1.0 - fc) * cs;
			float dike = 1.0 - smoothstep(0.45, 0.85, min(e.x, e.y));
			crop = step(0.8, r);
			amt = crop * step(0.45, 0.5 + 0.5 * sin(q.x * 9.0 + r * 6.0)) * (1.0 - dike * 0.7);
			crop_col = mix(VEG_A, VEG_B, textureLod(ground_noise, root / 57.0 + 0.77, 0.0).b);
		} else {
			amt *= 1.0 - fw * 2.0;
		}
		amt *= 1.0 - smoothstep(0.12, 0.4, fw) * (1.0 - crop);
		// A ragged, low line of meadow blades along the shared bank.
		// Retain the untouched rice hills and leave the tilled rows clear.
		if (!flowers && fw > 0.12 && crop < 0.5 && d < 57.0) {
			vec2 dike_edge = abs(fract(q / cs + 0.5) - 0.5) * cs;
			float dyke = 1.0 - smoothstep(0.21, 0.54, min(dike_edge.x, dike_edge.y) + 0.18 * (clump_h - 0.5));
			float cover_dike = smoothstep(0.12, 0.49, fw) * (1.0 - smoothstep(36.0, 57.0, d));
			amt = max(amt, dyke * cover_dike * (0.24 + 0.29 * height_h));
		}
	}
	// boxes and discs: room floors, pool water (only below its level), the city, the crown ring, the flower sea
	for (int i = 0; i < clear_n; i++) {
		vec4 c = clear_zone[i], a = clear_aux[i];
		vec2 q = abs(root - c.xy);
		float e = c.w < 0.0 ? length(q) - c.z : max(q.x - c.z, q.y - c.w);
		amt *= mix(1.0, mix(a.w, 1.0, smoothstep(a.y, a.z, e)), step(gh, a.x));
	}
	// Fields can restore density on a paddy, so wait until after that
	// decision. All subsequent local pressures can only reduce it.
	if (amt <= 0.0 || (flowers && amt <= 0.19)) return sampled;
	// logs, crates, chests lying on the ground (not up on a roof or a table): none under them, short at their edge
	for (int i = 0; i < press_n; i++) {
		vec4 a = press_a[i], b = press_b[i];
		vec2 q = root - a.xy;
		vec2 l = abs(vec2(dot(q, a.zw), dot(q, vec2(-a.w, a.z)))) - b.xy;
		amt *= mix(1.0, smoothstep(-0.05, 0.32, max(l.x, l.y)), step(b.z, gh + 0.6));
	}
	// story seasons (systems/look/seasons.gd): under the winter snow most blades are gone (where the terrain's snow lies:
	// the same ragged cover) and the rest stand short and dry; in autumn the turf thins under the broadleaf crowns where
	// the fallen leaves lie, and the meadow dries toward straw
	float s_w = 0.0, s_a = 0.0, s_lit = 0.0;
	if (mv_season.x + mv_season.y > 0.001) {
		vec4 sm = mv_season_at(root);
		s_w = sm.x * mv_season.x;
		s_a = sm.x * mv_season.y;
		s_lit = sm.y * s_a;
		float pick = fract(keep_h * 7.31 + height_h * 3.7);
		if (s_w > 0.0) {
			float sn1 = mv_fbm4(look_noise, root / 23.0), sn2 = mv_fbm4(look_noise, root / 6.1 + 0.37);
			s_w = smoothstep(0.0, 0.25, s_w * 1.35 - 0.35 + (sn1 - 0.5) * 0.55 + (sn2 - 0.5) * 0.35);
			amt *= step(pick, 1.0 - 0.93 * s_w) * (1.0 - 0.55 * s_w);
		}
		amt *= step(pick, 1.0 - 0.75 * s_lit) * (1.0 - 0.35 * s_lit);
	}
	// the terrain's own grass colour at the root (web gGround col) and the wind's bend (breeze, gust bands, flutter)
	float curv = 0.0;
	if (has_field) {
		vec2 fu = (root - field_rect.xy) / field_rect.zw, fo = vec2(8.0) / field_rect.zw;
		curv = (textureLod(field, fu + vec2(fo.x, 0.0), 0.0).r + textureLod(field, fu - vec2(fo.x, 0.0), 0.0).r
			+ textureLod(field, fu + vec2(0.0, fo.y), 0.0).r + textureLod(field, fu - vec2(0.0, fo.y), 0.0).r) * 0.25 - gh;
	}
	vec3 col = mv_meadow(textureLod(ground_noise, root / 1300.0, 0.0).r, textureLod(ground_noise, root / 270.0 + 0.31, 0.0).g,
		n2, n3, n4, curv);
	col = mv_woodland(col, wood);
	col = mix(col, col * vec3(0.8, 0.9, 0.84), damp * 0.7);
	vec2 wd = mv_wind.xy;
	float along = dot(root, wd);
	float gust = 0.5 + 0.5 * sin(along / 140.0 * TAU - TIME * 1.3);
	float flutter = sin(TIME * 2.3 + along * 0.35 + root.x * 0.7) * 0.35 + sin(TIME * 3.7 + root.y * 1.3) * 0.15;
	vec2 bend = wd * (0.35 + 0.65 * gust + flutter) * mv_wind.z * 0.22 * sway;
	// magic's marks (render/marks.gdshaderinc): no blades on a burn, wet ground darker, blasts bend the field outward
	vec4 mk = mv_marks_at(root);
	float flat_k = 0.0;
	bend += mv_marks_bend(root, flat_k);
	// the broom's wake (render/wake.gdshaderinc, web gBend): a channel combed outward and laid over, rising again over
	// 18-40 s; the flower sprays lose their petals where she passed (back over 70-120 s)
	vec4 wk = mv_wake_read(root, false);
	bend += wk.xy * 1.55;
	flat_k = max(flat_k, wk.z * 0.94);
	// The same springs drive blades and whole flower stems. Magic and broom
	// marks keep their independent, much longer recovery.
	vec3 press = meadow_contact(root, gh);
	// In a low reverse shot, comb a passage in the direction of the
	// lens. Use the actual root so an entire spray follows its stem,
	// keeping opaque grass in the early depth pass on small devices.
	if (mv_follow_focus.w < 0.0 && d < 10.0 && (layers & MV_MIRROR_LAYERS) != 0u) {
		vec3 low = eye;
		float front = -mv_follow_focus.z;
		float width = mix(0.31, -mv_follow_focus.w, clamp(-low.z / max(front, 0.35), 0.0, 1.0));
		float comb = (1.0 - smoothstep(width, width + 0.51, abs(low.x)))
			* smoothstep(-0.49, -0.02, -low.z)
			* (1.0 - smoothstep(front + 0.06, front + 0.55, -low.z))
			* (1.0 - smoothstep(1.38, 2.0, -low.y));
		flat_k = max(flat_k, 0.83 * comb);
		amt *= 1.0 - (flowers ? 0.88 : 0.41) * comb;
	} else if (mv_follow_focus.w > 0.0 && mv_follow_focus.w < 0.9 && d < 8.0 && (layers & MV_MIRROR_LAYERS) != 0u) {
		// Looking uphill on foot, a few near stems can hide the entire
		// silhouette. Ease their reach only in the cone to the chest.
		// Keep the contact field at her feet and the skyline behind her.
		float depth = -eye.z;
		float front = -mv_follow_focus.z;
		float frac = clamp(depth / max(front, 0.35), 0.0, 1.0);
		vec2 offset = eye.xy - mv_follow_focus.xy * frac;
		float radius = mix(0.20, mv_follow_focus.w * 0.87, frac);
		float opening = smoothstep(-0.41, 0.06, depth)
			* (1.0 - smoothstep(front - 1.08, front - 0.18, depth))
			* (1.0 - smoothstep(radius, radius + 0.48, abs(offset.x)))
			* (1.0 - smoothstep(0.9, 1.67, -offset.y))
			* (1.0 - smoothstep(0.28, 0.64, offset.y));
		flat_k = max(flat_k, opening * 0.78);
		amt *= 1.0 - (flowers ? 0.9 : 0.26) * opening;
	}
	bend += press.xy * (flowers ? 1.24 : 0.97);
	if (flowers) flat_k = max(flat_k, press.z * 0.68);
	amt *= mv_marks_keep(mk);
	col = mv_marks_wet(col, mk);
	if (flowers) {
		// the spray blooms where the grass grows, off the paths and the banks, out of the flower sea, in the meadow's
		// ribbons and islands; taller with drooping heads by the water and in the woods
		float tile = keep_h, var_h = height_h;
		float broad = textureLod(ground_noise, root / 128.0 + 0.31, 0.0).g, detail = textureLod(ground_noise, root / 20.0 + 0.42, 0.0).b;
		float ribbon = meadow_ribbon(root, broad, detail);
		float fwet = 1.0 - smoothstep(17.0, 33.0, river);
		float forest = smoothstep(0.47, 0.7, broad);
		float dusk = land.y, night = land.z;
		// r19: a sunny place's meadow is calm by day: fewer sprays between the drifts, most of them small white daisies
		// and buttercups, the heads smaller with distance (specks, not dabs); the dusk and night places keep theirs
		float calm = land.x;
		// A colony can follow one shoulder, leaving the centre clear.
		float verge = (1.0 - smoothstep(3.0, 6.5, path)) * (1.0 - in_set) * smoothstep(0.32, 0.62, n3 * 0.65 + n4 * 0.35);
		float amount = amt * smoothstep(1.68, 2.62, path) * smoothstep(4.0, 6.5, river)
			* smoothstep(flower_sea.z - 8.0, flower_sea.z + 4.0, distance(root, flower_sea.xy));
		float islands = textureLod(ground_noise, root / 15.0 + 0.74, 0.0).r;
		float bloom = smoothstep(0.1, 0.73, 0.14 + 0.7 * ribbon + 0.31 * islands + 0.18 * fwet - 0.1 * forest);
		// drifts (fl_drift, read at the spray's cell so its stems agree): every cell of a drift blooms; between drifts
		// the ribbons keep fewer sprays
		vec2 drift = fl_drift(origin.xz + cell * 0.5, calm);
		float dk = max(0.94 * verge, drift.x * (1.0 - 0.6 * forest));
		bloom = max(bloom * mix(0.7, 0.42, calm), dk * mix(0.85, 1.0, bloom));
		float grow = keep * smoothstep(0.19, 0.73, amount) * smoothstep(tile * 0.44 + 0.035, tile * 0.44 + 0.25, bloom);
		vec3 p = vec3(origin.x, -1e4, origin.z);
		vec3 fc = vec3(0.0), glow = vec3(0.0);
		float tk = 0.0;
		vec2 rc = vec2(cos(spot.z + tile * TAU), sin(spot.z + tile * TAU));   // the spray's turn (rot column 0)
		vec3 nrm = vec3(0.0, 1.0, 0.0);
		if (grow > 0.015) {
			float role = role_data.x;
			// the petal colour: in a drift its own flower on all but a few stems; between drifts the place's colours
			// (regional colours) with a share of white daisies; dusk reds and moon blues over both
			float mixc = smoothstep(0.38, 0.62, textureLod(ground_noise, root / 52.0 + 0.12, 0.0).r);
			vec3 petal = meadow_petal(mixc, forest, fwet, root);
			float st_h = fract(spot.w * 7.31 + tile * 3.7 + var_h * 1.9);   // this stem's own hash
			vec3 pale = mix(vec3(0.9, 0.91, 0.86), fract(st_h * 5.7) < 0.55 ? vec3(0.9, 0.91, 0.86) : vec3(0.95, 0.82, 0.25), calm);
			petal = mix(petal, pale, step(st_h, mix(0.22, 0.84, calm)));
			petal = mix(petal, mix(vec3(mv_lum(petal)), petal, 0.75) + 0.05, 0.6 * calm);
			petal = mix(petal, fl_drift_petal(drift.y, mixc, forest, fwet, root, calm), step(0.12, st_h) * step(0.3, dk));
			petal = mix(petal, mix(vec3(0.91, 0.22, 0.18), vec3(0.96, 0.54, 0.15), mixc), dusk * (1.0 - 0.83 * fwet));
			vec3 moon = mix(vec3(0.43, 0.74, 0.82), vec3(0.58, 0.48, 0.86), mixc);
			petal = mix(petal, moon, night);
			int sp = fl_kind(petal);
			vec4 sa = FL_SP_A[sp], sb = FL_SP_B[sp];
			float spike = max(fwet * 0.84, forest * (1.0 - 0.7 * dusk)) * (1.0 - night * 0.55);
			// within a few metres of the eye a head is life size; farther it keeps about the same size on screen (a
			// painter's dab: 1.3 cm of radius per metre away, plus one) until it reaches the far rings' size at 12-24 m, so the
			// meadow keeps its colour from the path and from the broom; the stems rise over the grass, as a meadow's do
			float far_k = smoothstep(12.0, 24.0, d);
			// (in the long grass between the ribbons the stems reach a little higher, so the heads stand over the tips)
			float stature = (mix(0.94, 1.18, fwet) + 0.1 * dusk - 0.035 * forest) * mix(1.0, 1.16, 1.0 - ribbon) * (1.0 + 0.23 * verge);
			float len = stature * (0.88 + 0.31 * var_h + 0.16 * tile) * grow;
			float xz_k = grow * (0.96 + 0.32 * var_h);
			vec2 lean = vec2(0.09, 0.02);
			vec2 lean_r = vec2(rc.x * lean.x - rc.y * lean.y, rc.y * lean.x + rc.x * lean.y);
			// a point of the spray (stem space: y up the stem) in the world: turned, leaning, bent by the wind
			vec3 form = role < 1.5 ? model : centre.xyz;
			vec2 fxz = form.xz * xz_k;
			p = vec3(root.x, gh - 0.032, root.y);
			p.xz += vec2(rc.x * fxz.x - rc.y * fxz.y, rc.y * fxz.x + rc.x * fxz.y) + len * form.y * form.y * (bend * 0.54 + lean_r);
			p.y += form.y * len * (1.0 - flat_k * 0.68);
			vec3 green = mix(col * vec3(0.53, 0.67, 0.54), vec3(0.1, 0.26, 0.12), 0.36);
			green = mix(green, col * vec3(0.84, 0.92, 0.86), 0.75 * calm);   // r19: stems of the grass's own green, no dark lines
			if (role < 1.5) {
				fc = role < 0.5 ? green : green * 1.38;
				tk = role < 0.5 ? 0.25 : 0.45;
				nrm = normalize(vec3(bend.x * 0.08, 0.9, bend.y * 0.08) + vec3(rc.x * 0.15, 0.0, rc.y * 0.15));
			} else {
				// a head: its own hash, size, facing (tilted off the stem toward its own side, the bells nodding, the
				// wind pushing it), then the petal or the centre on it
				vec3 hk = centre.xyz * vec3(17.1, 5.3, 23.7);
				float hh = fract(sin(dot(hk + vec3(origin.x, 0.0, origin.z) * 0.37 + st_h * 11.0, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
				float main_ = step(0.95, centre.y);
				float bud = step(hh, mix(0.12, 0.05, dk)) * (1.0 - main_);   // a few side heads are still buds
				float r_near = sa.w * (0.82 + 0.36 * fract(hh * 5.7)) * mix(0.8, 1.0, main_);
				float r_far = head_r * mix(1.0, 0.7, calm) * mix(0.79, 1.0, main_) * xz_k * ray_k;
				r_near = max(r_near, (d + 1.0) * mix(0.013, 0.0085, calm) * sa.w / 0.028 * mix(0.8, 1.0, main_));
				// a drift's heads grow a little more with distance, so at 20-60 m it reads as a patch of its colour
				float R = mix(r_near, r_far, far_k) * mix(1.0, 0.72, spike) * mix(1.0, 0.4, bud)
					* mix(1.0, mix(1.7, 1.25, calm), dk * smoothstep(18.0, 45.0, d));
				float az = hh * TAU * 3.0 + spot.z;
				float tilt = sb.w * (0.55 + 0.9 * fract(hh * 3.3)) + 0.9 * spike;
				vec3 fn = normalize(vec3(cos(az) * sin(tilt) + bend.x * 0.5, cos(tilt), sin(az) * sin(tilt) + bend.y * 0.5));
				vec3 ft = normalize(cross(fn, abs(fn.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
				vec3 fb = cross(ft, fn);
				float cup = mix(mix(sa.z, -0.5, spike), 0.95, bud);   // a bud is a closed cup; by the water the petals hang
				float nn = min(sa.x, mesh_rays);
				float th0 = hh * TAU;
				// each petal shrinks into the head at its own threshold where her broom passed (the wake), the same stable
				// order bringing them back as the spray regrows
				float wake_k = smoothstep(-0.035, 0.035, 0.045 + 0.91 * fract(role_data.z + tile * 0.97) - wk.w);
				if (role < 2.5) {
					float k = role_data.y, r = centre.w;
					float l = role_data.w * mix(1.0, sb.x, smoothstep(0.5, 0.92, r));
					float th = th0 + TAU * (k + 0.5 * l * sa.y) / nn + 0.3 * (fract(hh * 7.0 + k * 0.618) - 0.5) / nn;
					float rr = r * R * wake_k * step(k, nn - 0.5) * (0.88 + 0.24 * fract(hh * 13.0 + k * 0.37));
					vec3 rd = ft * cos(th) + fb * sin(th);
					float fold = (1.0 - 0.67 * far_k) * role_data.w * role_data.w * 0.19;
					fold += 0.086 * sin(k * 2.39 + hh * 6.28) * r * r;
					float lift = cup * r * r + 0.2 * fract(hh * 3.1 + k * 0.41) * r + fold;
					p += rd * rr + fn * lift * R * wake_k * step(k, nn - 0.5);
					nrm = normalize(fn - rd * 2.0 * cup * r - cross(fn, rd) * role_data.w * 0.46);
					// a petal deepens toward its base and lightens toward its tip; daisies are greenish-gold at the heart
					float vary = 0.86 + 0.24 * fract(hh * 9.1);
					fc = petal * vary * mix(0.62, 1.06, smoothstep(0.08, 0.85, r));
					fc = mix(fc, fc * vec3(0.85, 0.92, 0.55), (sp == 0 ? 1.0 : 0.0) * (1.0 - smoothstep(0.1, 0.4, r)));
					tk = 0.9;
				} else {
					float rim = role_data.w, e = centre.w;
					float th = th0 + TAU * e / (mesh_rays > 6.5 ? 7.0 : 4.0);
					vec3 rd = ft * cos(th) + fb * sin(th);
					float rc_ = sb.y * R * rim;
					p += rd * rc_ + fn * (cup * R * sb.y * sb.y * rim + sb.z * R * (1.0 - rim) + 0.004);
					nrm = normalize(fn + rd * 0.6 * rim);
					fc = FL_CENTRE[sp] * (0.85 + 0.3 * fract(hh * 4.3)) * mix(1.0, 0.55, rim * 0.5);
					fc = mix(fc, vec3(0.81, 0.46, 0.07), dusk * 0.3);
					tk = 0.15;
				}
				glow = moon * (role > 2.5 ? 0.34 : 0.11) * night;
			}
			fc *= 0.91 + 0.12 * var_h + 0.09 * detail;
		}
		sampled.wp = p;
		sampled.t = 0.0;
		sampled.tk = tk;
		sampled.col = fc;
		sampled.glow = glow;
		sampled.n = nrm;
	} else {
		// meadow ribbons of longer leaves over low turf, taller sedges near water (web reach / lane / bh): the long
		// leaves grow between the flower ribbons (web meadowRibbon), the turf in them stays low
		float ribbon = meadow_ribbon(root, textureLod(ground_noise, root / 128.0 + 0.31, 0.0).g,
			textureLod(ground_noise, root / 20.0 + 0.42, 0.0).b);
		float tall = smoothstep(0.12, 0.85, (1.0 - ribbon) * 0.8 + n2 * 0.27);
		float wet = 1.0 - smoothstep(18.0, 33.0, river);
		float reach = mix(mix(0.48, 1.23, tall) + 0.18 * wet + 0.09 * land.y, mix(0.34, mix(0.98, 0.45, rice_leaf), ripe),
			crop);
		float lane = mix(mix(0.2, 1.0, smoothstep(path_w, path_w + 2.5, path) * (1.0 - plaza_rim * 0.5)) * (1.0 - 0.12 * in_set), 1.0, crop);
		// rare seeding stems in a few clumps, in broad patches of the meadow: taller, thin, pale seed heads (web seed;
		// r19: about half as many in a sunny place)
		float seed = step(mix(0.82, 0.9, land.x), height_h) * step(0.66, clump_h) * (1.0 - crop) * (1.0 - land.z)
			* smoothstep(0.38, 0.62, textureLod(ground_noise, root / 270.0 + 0.31, 0.0).g);
		// flower stalks among the blades of a drift (fl_drift): a share of its blades (more in the far rings, whose
		// blades are fewer) stands a little over the rest, thin, with its top third a spike of the drift's flower, so
		// from 5 m out a drift reads as a patch of flowers, thick as a meadow's, where single sprays would be too few
		float fl_b = 0.0;
		vec3 fl_c = vec3(0.0);
		float fl_sel = fract(keep_h * 17.31 + width_h * 3.7);
		float fl_share = mix(0.08, 0.36, smoothstep(10.0, 45.0, d)) * smoothstep(3.0, 6.0, d) * mix(1.0, 0.3, land.x);
		if (fl_sel < fl_share && crop < 0.5 && seed < 0.5 && basal < 0.5 && land.z < 0.5) {
			vec2 dr = fl_drift(root, land.x);
			float g_broad = textureLod(ground_noise, root / 128.0 + 0.31, 0.0).g;
			float g_forest = smoothstep(0.47, 0.7, g_broad);
			// (and along the water's edge, from 3 m out, a loose drift of tall violet-pink spikes)
			float bank = wet * smoothstep(3.0, 5.5, river) * 0.75;
			float dk = max(dr.x * (1.0 - 0.6 * g_forest), bank) * smoothstep(3.15, 5.5, path)
				* smoothstep(flower_sea.z - 8.0, flower_sea.z + 4.0, distance(root, flower_sea.xy));
			fl_b = step(fl_sel, fl_share * dk);
			if (fl_b > 0.5) {
				float g_mixc = step(0.5, textureLod(ground_noise, root / 52.0 + 0.12, 0.0).r);   // one colour, not a mix
				fl_c = fl_drift_petal(dr.y, g_mixc, g_forest, wet, root, land.x);
				fl_c = mix(fl_c, vec3(0.74, 0.27, 0.72), step(dr.x * (1.0 - 0.6 * g_forest), bank) * mix(0.85, 0.5, land.x));
				fl_c = mix(fl_c, mix(vec3(0.91, 0.22, 0.18), vec3(0.96, 0.54, 0.15), g_mixc), land.y * (1.0 - 0.83 * wet));
				fl_c *= 0.86 + 0.24 * fract(keep_h * 5.3);
			}
		}
		// soft field-scale height noise (web clumpN)
		float clump_n = textureLod(ground_noise, root / 1.9 + 0.13, 0.0).r;
		// web bh: the blades at a clump's heart a little taller than at its rim (1.12 - .3 cR); the loose basal leaves
		// (one blade in 18) low, broad in the middle and lying out from the root, a second layer under the seed grasses
		basal *= 1.0 - crop;
		float bh = mix((0.6 + 0.42 * height_h * height_h) * (0.78 + 0.44 * clump_h) * (1.12 - 0.3 * c_r) * (0.82 + 0.36 * clump_n)
			+ seed * 0.55, 0.9 + 0.16 * height_h, crop) * mix(1.0, 0.55, basal);
		// the last ring shrinks into the painted grass; rice keeps its height to the reach (it fades out by count)
		float shrink = last_ring > 0.5 && rice < 0.5 ? 1.0 - smoothstep(ring.y * 0.55, ring.y, d) : 1.0;
		float len = reach * lane * bh * (1.0 - 0.3 * land.z) * height_k * amt * keep
			* shrink * smoothstep(0.2, 0.8, d) * (1.0 + 0.22 * fl_b);
		// the lens stays clear: within 3 m a blade that would reach the camera's height stops 0.3 m under it (never
		// under a quarter of its length), so a low camera still stands in grass, not on a bare disc
		len = mix(min(len, max(cam.y - gh - 0.3, len * 0.25)), len, smoothstep(0.55, 2.8, d));
		if (rice > 0.5) t = round(t * segs) / segs;   // the rice plant's shape keeps its vertices at k / segs
		// r19 broad ribbons: a meadow blade near the eye is a wide flat leaf (about twice the web's hair-thin blade),
		// so the near field closes into one soft mass with no ground between; farther it eases back to the web's
		// width, where the ring's own width_k already makes it a stroke
		float ribbon_w = mix(1.0, mix(RIBBON_NEAR, RIBBON_FAR, smoothstep(3.0, 24.0, d)), (1.0 - crop) * (1.0 - seed) * (1.0 - fl_b));
		float w = (0.016 + 0.015 * width_h) * ribbon_w * width_k * (1.0 + crop) * (1.0 - 0.1 * land.y * (1.0 - crop))
			* (seed > 0.5 ? (t > 0.6 ? 1.3 : 0.5) : 1.0) * mix(1.0, 0.56 + 3.0 * smoothstep(0.02, 0.4, t), basal)
			* (fl_b > 0.5 ? (t > 0.5 || segs < 1.5 ? mix(3.2, 2.5, land.x) : 0.45) : 1.0);
		float stem = rice * ripe * (1.0 - rice_leaf);
		if (rice > 0.5) {
			// web ricePlant.js half-widths: a ripe stem 1.1 cm (mid 2.2, far a stalk card 3.7, here one for the web's
			// two: 5.5), a leaf 2.3, a young leaf 1.8 (2.3 past near); never under about half a pixel at 1080p
			float rw = stem > 0.5 ? (rice_lod < 0.5 ? 0.011 : rice_lod < 1.5 ? 0.022 : 0.055)
				: ripe > 0.5 ? 0.023 : (rice_lod < 0.5 ? 0.018 : 0.023);
			w = max(rw * (0.85 + 0.3 * width_h), d * 0.0005);
		}
		vec2 fwd = vec2(cos(yaw), sin(yaw));
		vec2 sidev = vec2(-fwd.y, fwd.x);
		// web: a clump opens like a fountain (the rim's blades lean out further), the dusk grass leans more, the basal
		// leaves lie out from the root
		// (r19: straighter ribbons, a little less fountain: 0.12 + 0.38 + 0.42 before)
		float lean = mix((0.08 + 0.26 * lean_h + 0.3 * c_r) * (1.0 - max(seed, fl_b) * 0.6) * (1.0 + 0.3 * land.y) + 0.73 * basal,
			(0.15 + 0.45 * lean_h) * 0.9 + 0.25 * rice_leaf, crop);
		vec2 dsp = (fwd * lean + bend) * len * t * t;
		float dl = length(dsp) / max(len, 0.01);
		vec3 p = vec3(root.x, gh - 0.06, root.y);
		// blade width along it: tapering; a rice stem stays round to its peak, then its panicle swells; a rice leaf is
		// widest halfway (web ricePlant.js blade: base, the arc at 48 %, the tip)
		float taper = stem > 0.5 ? (1.0 - 0.45 * t) * (1.0 + 1.1 * smoothstep(0.62, 0.8, t) * (1.0 - 0.6 * t))
			: rice > 0.5 ? 0.45 + 2.2 * t * (1.0 - t) : abs(uv.x);   // grass: the web's level widths
		float close_blade = (1.0 - smoothstep(3.7, 15.0, d)) * (1.0 - rice);
		// Distinct curved tips and a slight twist keep adjacent blades
		// from folding into parallel planes. Anchor the roots and retain
		// the length-conserving arc under foot / broom pressure.
		float curl = (0.35 + lean_h) * t * t * (1.0 - flat_k) * close_blade;
		dsp += sidev * (width_h - 0.5) * curl * len * 0.23;
		dsp += fwd * curl * len * t * 0.092;
		sampled.fold = uv.x;
		float twist = close_blade * t * (0.86 * lean_h - 0.43);
		vec2 edge = normalize(sidev + fwd * (twist + 0.32 * curl));
		// A collapsed blade still had a full-width fold. Viewed from
		// above a crater it appeared as a bright floating triangle.
		w *= smoothstep(.003,.084,len) * (1.0 - 0.17 * close_blade * (1.0 - basal));
		p.xz += edge * side * w * taper;
		// The innermost ring has a longitudinal fold. Keep its ridge rooted.
		p.xz += fwd * close_blade * w * 0.39 * (1.0 - abs(side)) * sin(PI * t);
		// slope of the blade at t (horizontal along fwd, vertical) for the rice's solid shading below
		vec2 tg = vec2(2.0 * lean * t, 1.0);
		if (stem > 0.5) {
			// web ricePlant.js ripe stem: up to its peak at 2/3 of the way (0.13 out), then the panicle arcs over and
			// hangs its tip 0.2 lower, 0.3 out
			float up = t < 0.667 ? 1.425 * t : 0.95 - 0.45 * (t - 0.667);
			float out_ = t < 0.667 ? 0.2925 * t * t : 0.13 + 0.51 * (t - 0.667);
			tg = t < 0.667 ? vec2(0.585 * t, 1.425) : vec2(0.51, -0.45);
			p.xz += (fwd * out_ + bend * t * t) * len;
			p.y += up * len * (1.0 - flat_k);
		} else {
			float rise = t * len * (1.0 - min(0.6, dl * dl * 0.45));
			// Under a foot, bend along a circular arc of length len. Avoid
			// stretching the tips far beyond the root on a fast crossing.
			if (press.z > 0.015 && rice < 0.5) {
				float angle = 2.45 * press.z;
				float arc = angle * t;
				float weight = smoothstep(0.035, 0.55, press.z);
				vec2 dir = normalize(press.xy + 0.16 * (fwd * lean + bend) + vec2(1e-5));
				dsp = mix(dsp, dir * (1.0 - cos(arc)) * len / angle, weight);
				rise = mix(rise, sin(arc) * len / angle, weight);
			}
			p.xz += dsp;
			p.y += rise * (1.0 - flat_k);
			// a ripe plant's leaves grow from its stems, 0.4 m up (web: from the stem's shoulder)
			p.y += 0.4 * rice * ripe * step(0.001, len);
		}
		sampled.wp = p;
		sampled.t = t;
		sampled.glow = vec3(rice, 0.0, 0.0);   // grass: x = rice (its own light in light(); no emission on blades)
		// web: past 5 m the blade turns into a stroke of the ground colour, all of it by 42 m
		float far = smoothstep(5.0, 42.0, d);
		// web gNrm: the ground's normal, rounded over the clump toward the tips, tilted with the bend (a hillside's
		// blades take its light, as the terrain beyond them does)
		// (web dome: (dir0 + fwd x .2 loose) x .6 t; a clumped blade faces about its way out, dir0 = that x cR)
		// (r19: the dome turns a third as far out in a sunny place, so the near field takes one soft light, not a light per blade)
		sampled.n = normalize(tn + vec3(fwd.x, 0.0, fwd.y) * mix(0.6, 0.22, land.x) * (c_r + 0.2 * loose) * t * (1.0 - far)
			+ vec3(bend.x, 0.0, bend.y) * 0.19 * t
			+ vec3(edge.x, 0.0, edge.y) * side * close_blade * 0.32);
		if (rice > 0.5) {
			// web rice is lit as a solid (its own toon material, both sides): the face toward the eye, rounded across
			// a stem, folded across a leaf, so a plant seen against the sun stands dark with lit edges
			vec3 nf = normalize(vec3(-tg.y * fwd.x, tg.x, -tg.y * fwd.y));
			nf *= dot(nf, cam - p) < 0.0 ? -1.0 : 1.0;
			sampled.n = normalize(nf + vec3(sidev.x, 0.0, sidev.y) * side * (stem > 0.5 ? 0.75 : 0.5));
		}
		// colours (web vGCol): the terrain's own grass colour at the root point, cool dark roots, light warm tips
		float n1 = mv_fbm4(look_noise, root / 23.0), nb = mv_fbm4(look_noise, root / 97.0 + 0.71);
		col = mix(col, crop_col, crop);
		float w_sun = land.x, w_dusk = land.y;
		// r19's painted colours are a clear sunny day's: a grey or wet day keeps the web's (round 18's) blades
		float w_clear = w_sun * (1.0 - mv_sky.z);
		// each clump a little lighter or darker by the field-scale noise and its own hash (web clump); the basal leaves
		// a cooler, deeper green
		// r19 (a sunny place): a gentle rise from the root to a light warm yellow-green tip, clumps close in value
		vec3 tip = col * mix(mix(vec3(1.04, 1.11, 1.03), vec3(1.31, 1.34, 1.18), clump_n * 0.55 + clump_h * 0.45),
			mix(TIP_A, TIP_B, clump_n * 0.55 + clump_h * 0.45), w_clear);
		tip *= mix(vec3(1.0), mix(vec3(0.74, 1.05, 0.89), vec3(0.9, 1.0, 0.95), w_clear), basal);
		tip *= mix(vec3(1.0), mix(vec3(1.04, 1.0, 0.92), vec3(0.95, 1.0, 1.06), fract(clump_h * 5.3)), 1.0 - 0.6 * w_clear);
		float cam_dy = cam.y - gh;
		float near_g = (1.0 - smoothstep(25.0, 484.0, d * d + cam_dy * cam_dy)) * w_sun * (1.0 - crop);
		tip = mix(tip, col * vec3(1.03, 1.08, 0.97), 0.5 * near_g);
		float flush = smoothstep(0.47, 0.62, n3 * 0.46 + n4 * 0.54);
		tip *= mix(vec3(1.0), mix(vec3(0.84, 0.97, 1.14), vec3(1.35, 1.14, 0.81), flush), w_clear * (1.0 - crop));
		float dry = fract(keep_h * 13.7);
		vec3 dusk_tip = dry < 0.45 ? vec3(0.745, 0.456, 0.080) : dry < 0.75 ? vec3(0.631, 0.188, 0.069) : vec3(0.807, 0.631, 0.254);
		tip = mix(tip, dusk_tip, w_dusk * 0.85 * (1.0 - crop));
		vec3 root_sun = mix(vec3(0.69, 0.77, 0.91), ROOT_SUN, 1.0 - mv_sky.z);
		vec3 root0 = mix(col * mix(vec3(0.44, 0.57, 0.63), root_sun, w_sun), col * vec3(0.66, 0.54, 0.44), w_dusk);
		vec3 c = mix(root0, tip, smoothstep(0.0, 1.0, t)) * (1.0 + (width_h - 0.5) * mix(0.12, 0.05, w_clear));
		c *= 1.0 + close_blade * ((1.0 - abs(side)) * 0.098 + side * 0.055 - 0.146 * (1.0 - t) - press.z * 0.14);
		c = mix(c, mix(vec3(0.61, 0.497, 0.231), vec3(0.485, 0.254, 0.102), w_dusk), seed * smoothstep(0.55, 0.8, t) * 0.85);
		if (rice > 0.5) {
			// web ricePlant.js vertex colours: a leaf's folded and sunny halves, the stem, the panicle's grains
			// (shadow / grain / light faces) over its top third; cropMaterial: x (.95, .965, .95), the tops a touch
			// lighter, lighter still as a gust runs over them
			float half_ = 0.5 + 0.5 * side;
			c = ripe > 0.5 ? (rice_leaf > 0.5 ? mix(RICE_FOLD, RICE_LEAF_SUN, half_) : RICE_STEM)
				: mix(RICE_YOUNG_FOLD, RICE_YOUNG_SUN, half_);
			c = mix(c, mix(RICE_GRAIN_SHADOW, mix(RICE_GRAIN, RICE_GRAIN_LIGHT, clump_h), half_), smoothstep(0.62, 0.74, t) * stem);
			// a far plant is one stalk for the whole hill: its grain tints it down to the middle, so a ripe plot reads
			// golden from afar, not as dark sticks on the painted gold
			c = mix(c, mix(RICE_GRAIN, RICE_GRAIN_LIGHT, clump_h), smoothstep(0.15, 0.6, t) * stem * step(1.5, rice_lod) * 0.7);
			float ph = dot(root, vec2(0.17, 0.23));
			float wave = smoothstep(0.18, 0.88, sin(ph + TIME * 1.3) + 0.23 * sin(ph * 0.46 + TIME * 0.66));
			c *= vec3(0.95, 0.965, 0.95) + vec3(0.18, 0.14, 0.075) * smoothstep(0.32, 0.87, t) * (wave * min(1.0, mv_wind.z * 0.5) + 0.12);
		}
		// the wind's sheen (web gSheen): broad soft waves of lighter, silvered tips travelling across the field; the
		// web's breeze (2.1 m/s) is the client's wind 1.0
		float wsk = clamp(mv_wind.z * 0.35, 0.15, 1.6);
		vec2 gp = root * 0.014 - wd * TIME * (0.05 + 0.03 * wsk);
		float gn = textureLod(ground_noise, gp, 0.0).g * 0.7 + textureLod(ground_noise, gp * 2.3 + 0.37, 0.0).b * 0.3;
		float sheen = smoothstep(0.38, 0.74, gn) * min(1.0, wsk * 1.4);
		c = mix(c, c * 1.2 + vec3(0.022, 0.026, 0.016), sheen * t * 0.7 * (1.0 - 0.65 * near_g) * (1.0 - rice));
		// a drift's flower stalk: green below, its spike in the flower's colour (not the far grass's stroke colour)
		c = mix(c, mix(c * vec3(0.8, 0.95, 0.8), fl_c, smoothstep(0.44, 0.54, t)), fl_b);
		sampled.col = mix(c, col * GRASS_TOP * mix(0.98, 1.12, t) * (1.0 + 0.12 * sheen), far * 0.9 * (1.0 - crop) * (1.0 - fl_b));
		// Peach-gold tips over cool bases. Large interlocking colour masses use
		// the same world noise as the clumps instead of sparkling per blade.
		float fresh = (1.0 - crop) * (1.0 - fl_b) * (1.0 - far) * (1.0 - w_dusk) * (1.0 - mv_sky.x);
		float tier = smoothstep(0.36, 0.74, n1 * 0.72 + nb * 0.28);
		float tips = smoothstep(0.44, 0.95, t) * (0.3 + tier * 0.7);
		vec3 canopy = mix(vec3(0.87, 0.94, 1.12), vec3(1.275, 1.11, 0.85), tips);
		sampled.col = mix(sampled.col, sampled.col * canopy + vec3(0.008, 0.017, 0.018) * (1.0 - tips), fresh);
		// the laid swath reads like a mown stripe (web laidTone)
		sampled.col = mix(sampled.col, mv_wake_laid_tone(sampled.col, wk.xy, root - cam.xz), smoothstep(0.04, 0.6, wk.z));
		// back-lit translucency (web vGTrans): less far off, on the plots and near the eye; the rice's leaves and grain
		// let the low sun through too (gold against it)
		sampled.tk = 0.35 * (0.35 + 0.65 * t) * t * (w_sun + w_dusk * 0.8) * (1.0 - crop * 0.5) * (1.0 - far * 0.7) * (1.0 - 0.32 * near_g)
			* (1.0 - 0.3 * rice);
		// seasons: dry straw standing out of the snow (frost-pale tips); a golder autumn meadow, fallen-leaf browns on the
		// tips of the blades left under the crowns
		if (s_w > 0.0)
			sampled.col = mix(sampled.col, mix(vec3(0.24, 0.17, 0.07), vec3(0.6, 0.52, 0.34), smoothstep(0.0, 1.0, t)), min(1.0, s_w * 1.5) * 0.92);
		if (s_a > 0.0) {
			float dry = s_a * (0.68 + 0.32 * smoothstep(0.35, 0.7, nb + (n1 - 0.5) * 0.6));
			sampled.col = mix(sampled.col, sampled.col * vec3(1.4, 0.86, 0.36), dry);
			sampled.col = mix(sampled.col, vec3(mv_lum(sampled.col)), 0.2 * dry);
			float lp = fract(keep_h * 19.3 + clump_h * 5.1);
			vec3 lc = lp < 0.4 ? vec3(0.62, 0.22, 0.04) : lp < 0.7 ? vec3(0.72, 0.46, 0.08) : vec3(0.36, 0.2, 0.08);
			sampled.col = mix(sampled.col, lc, step(fract(lp * 7.7), s_lit * 0.9) * smoothstep(0.1, 0.6, t));
		}
		sampled.col = mv_marks_frost(sampled.col, mk, t, fract(keep_h * 5.7 + height_h * 2.3), d);
	}
	return sampled;
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	// The screen gate is only valid for a centred perspective.
	vec2 lens = PROJECTION_MATRIX[3].w == 0.0 && length(PROJECTION_MATRIX[2].xy) < 0.00001
		? abs(vec2(PROJECTION_MATRIX[0].x, PROJECTION_MATRIX[1].y)) : vec2(0.0);
	MeadowVertex sprout = grow(VERTEX, UV, UV2, COLOR, CUSTOM0, CUSTOM1, CUSTOM2,
		origin, INV_VIEW_MATRIX[3].xyz, VIEW_MATRIX, CAMERA_VISIBLE_LAYERS, lens);
	VERTEX = sprout.wp - origin;
	NORMAL = sprout.n;
	v_wp = sprout.wp;
	v_t = sprout.t;
	v_fold = sprout.fold;
	v_tk = sprout.tk;
	v_col = sprout.col;
	v_glow = sprout.glow;
}

void fragment() {
	// a blade lit from its back face keeps the vertex normal (web grass: normal = vNormal, no face flip): Godot turns the
	// normal round on back faces of a double-sided surface, which left every blade seen from behind in its own shade
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = v_col;
	if (!flowers && v_glow.x < 0.5 && -VERTEX.z < 12.0) {
		float z = abs(v_fold);
		float aa = max(fwidth(v_fold), 0.018);
		float rib = 1.0 - smoothstep(0.012, aa + 0.038, z);
		float edge = smoothstep(0.53, 0.92, z);
		float f = (1.0 - smoothstep(2.8, 12.0, -VERTEX.z)) * (1.0 - smoothstep(0.11, 0.53, aa));
		ALBEDO *= 1.0 + (0.122 * rib + 0.087 * edge - 0.037) * f;
	}
	if (flowers)
		EMISSION = v_glow;   // the night petals' moonlit glow (web vGGlow)
	ROUGHNESS = 1.0;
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
		// the web's sun on its grass material (veilhook mvSun, look rim 0.12, wrap 0.4, trans 0.55) and the blades'
		// own back-lit translucency (grass.js vGTrans); the roots' darkness is in the colour, not in the light
		// rice: the web's own crop material (rim .3, no translucency) instead of the grass look
		float rice = flowers ? 0.0 : v_glow.x;
		// r19: a meadow blade wraps the light round itself (a blade turned a little from the sun still reads lit, the
		// near field one soft mass) and keeps a fainter rim (thin bright edges read as glitter)
		float blade = flowers ? 0.0 : 1.0 - rice;
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float lit = smoothstep(mix(-0.03, -0.32, blade), 0.09, ndl) * sh;
		float soft = clamp((ndl + 0.4) / 1.4, 0.0, 1.0);
		float inc = clamp(mix(ndl, (ndl + 0.35) / 1.35, blade), 0.0, 1.0);
		float planes = 0.27 + 0.32 * smoothstep(0.16, 0.35, inc) + 0.41 * smoothstep(0.57, 0.79, inc);
		DIFFUSE_LIGHT += LIGHT_COLOR * (lit * mix(0.17 + 0.83 * inc, planes, 0.62) + (1.0 - lit) * soft * 0.075 * sh) / PI;
		float ndv = clamp(dot(N, V), 0.0, 1.0);
		float fres = (1.0 - ndv) * (1.0 - ndv); fres *= fres;
		float bt = clamp(dot(-V, L), 0.0, 1.0);
		float toL = clamp(ndl * 0.6 + 0.55, 0.0, 1.0);
		SPECULAR_LIGHT += LIGHT_COLOR * mix(ALBEDO, vec3(1.0), mix(0.35, 0.12, blade)) * (1.7 * mix(mix(0.12, 0.05, blade), 0.3, rice) * fres * toL * (0.4 + 0.6 * bt) * sh * mv_light.z) / PI;
		float bt3 = bt * bt * bt;
		DIFFUSE_LIGHT += LIGHT_COLOR * 0.55 * (1.0 - 0.5 * rice) * (0.25 + bt3) * (0.4 + 0.6 * sh) * clamp(0.7 - ndl * 0.5, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += LIGHT_COLOR * v_tk * (bt3 * 0.22 + 0.01) * lit;
		// the light that has come through a blade, a petal or a rice leaf seen against the sun: the leaf's own colour,
		// deepened and warmed by the leaf (a clear yellow-green glow on grass, gold on rice, a lit petal), never grey
		float bt2 = bt * bt;
		SPECULAR_LIGHT += LIGHT_COLOR * ALBEDO * ALBEDO * vec3(2.3, 2.1, 1.0) * v_tk * (0.15 + 0.85 * bt2) * bt2 * lit * 0.8;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		// web grass: x0.85 on the indirect where the sun does not reach (mvLitK: cast and cloud shadow, and the faces
		// turned from the sun)
		// Golden transmission at the tip, cooler reflected skylight at
		// the root. Leave rice, cut flowers and distant bloom colours intact.
		float tip = blade * smoothstep(0.5, 0.97, v_t);
		vec3 through = mix(vec3(1.0), vec3(1.18, 1.042, 0.83), tip * lit);
		DIFFUSE_LIGHT += mv_ambient(nw, lit, 1.0) * through * mix(0.91, 1.0, lit) / PI;
		SPECULAR_LIGHT += mv_hemi_sky * vec3(0.01, 0.022, 0.032) * blade * (1.0 - lit) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.6 / PI;
	}
}
