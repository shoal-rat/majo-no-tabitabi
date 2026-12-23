// The cumulus as one solid (docs/systems/sky.md "Clouds"), shared by the sky dome, the clouds over the land
// (cloud_veil.gdshader) and the survey of their shadows (cloud_column.gdshader). Needs render/look.gdshaderinc.
// cloud_body() is about how many metres a point lies inside a cloud (below 0: how far off the nearest stands): piles of
// round heads (cloud_solid.png holds the distance to them) cut off by a flat foot, joined under a grey sky by a deck
// (cloud_plan.png opened by the weather's threshold), and on all of it cauliflower lobes of three sizes (cloud_billow.png)
// that push the surface out and in by metres.

uniform sampler3D cloud_solid : filter_linear, repeat_enable;
uniform sampler3D cloud_billow : filter_linear_mipmap, repeat_enable;
uniform sampler2D cloud_plan : filter_linear_mipmap, repeat_enable;
uniform vec4 cloud_shape = vec4(0.62, 0.3, 1.0, 0.0);   // threshold, sheet (a grey deck) 0..1, extinction, churn 0..1
uniform bool cloud_piles = true;   // off for an eye under a closed deck, which hides them

const float CLEAR_H = 700.0;       // m: the clear day's layer, which the heads are laid out for
#ifdef CLOUD_BANKS
// the giants on the horizon (cloud_banks.gdshader): the same solid in metres of their own, laid out once round the world
#define CLOUD_Y 0.0
#define CLOUD_H CLEAR_H
#define CLOUD_FLOW vec2(4500.0)
const float CLOUD_TILE = 9000.0;
#else
#define CLOUD_Y mv_cloud.y
#define CLOUD_H mv_cloud_depth
#define CLOUD_FLOW mv_cloud_flow.xy
const float CLOUD_TILE = 12000.0;  // m: tools/look/gen-clouds.py
#endif
const float SOLID_TOP = 720.0, SOLID_SLICE = 30.0, SOLID_M = 128.0;   // m: the volume's height, its slices, the scale of its distances
const float FAIR = 0.62;           // the threshold of a fair day, at which the heads stand as they were laid out
const float GROW = 3.0;

// No thermals rise over the City of Magic's sheltered plateau, off snow or off cool water: the fair-weather clouds leave a
// hollow there that widens upward, and a wet front closes it (systems/sky mv_cloud_pocket, systems/world/landforms.gd
// mv_map_dry_*). How far (m) p lies outside the three of them.
float cloud_hollow(vec3 p) {
#ifdef CLOUD_BANKS
	return 1e4;
#else
	vec3 rx = vec3(mv_map_dry_a.z, mv_map_dry_b.z, 780.0 / mv_cloud_pocket.w), rz = vec3(mv_map_dry_a.z, mv_map_dry_b.z, 650.0 / mv_cloud_pocket.w);
	vec3 dx = (p.x - vec3(mv_map_dry_a.x, mv_map_dry_b.x, mv_cloud_pocket.x)) / rx, dz = (p.z - vec3(mv_map_dry_a.y, mv_map_dry_b.y, mv_cloud_pocket.y)) / rz;
	vec3 open = clamp(mv_cloud_pocket.z * 4.5, 0.0, 1.0) * clamp(vec3(mv_map_dry_a.w, mv_map_dry_b.w, 1.0) * 4.0, 0.0, 1.0);
	vec3 off = (sqrt(dx * dx + dz * dz) - 1.0) * rz + (1.0 - open) * 1800.0;
	return 0.9 * (min(off.x, min(off.y, off.z)) - 0.45 * (p.y - CLOUD_Y));
#endif
}

// How strongly a cloud of the clear day's size is modelled against one of a thin grey deck.
float cloud_scale() { return clamp(CLOUD_H / 420.0, 0.25, 1.0); }

// x metres p lies inside the round heads (below 0: to the nearest), y how open the sky is there 0..1, z how strongly
// cauliflower grows there (the greater the head, the greater its lobes). A brighter day wears all of them away by some
// metres, a duller one lets them grow.
vec3 cloud_heads(vec3 p) {
	if (!cloud_piles) return vec3(-1000.0, 1.0, 0.9);
	float squash = CLOUD_H / CLEAR_H, y = (p.y - CLOUD_Y) / squash, at = clamp(y, 0.5 * SOLID_SLICE, SOLID_TOP - 0.5 * SOLID_SLICE);
	vec3 t = textureLod(cloud_solid, vec3(p.x + CLOUD_FLOW.x, at, p.z + CLOUD_FLOW.y) / vec3(CLOUD_TILE, SOLID_TOP, CLOUD_TILE), 0.0).rgb;
	float d = (t.r > 0.5 ? (t.r * 2.0 - 1.0) * SOLID_M : SOLID_M - 0.5 * SOLID_M / max(t.r, 0.02)) - abs(y - at);
	return vec3((d + (FAIR - cloud_shape.x) * (cloud_shape.x < FAIR ? 380.0 : 250.0)) * squash, t.g, clamp(t.b * GROW, 0.12, 1.35));
}

// The deck of a grey sky: a height field over the plan, low lumps that close to one sheet as the threshold sinks.
#ifndef CLOUD_BANKS
const float DECK_FROM = 0.585, PLAN_TOP = 1.25, PLAN_GRAD = 0.005;
const float DECK_H = 260.0;        // m: the deck stays low between the towers
float cloud_plan_at(vec2 xz, float lod) { return dot(textureLod(cloud_plan, (xz + CLOUD_FLOW) / CLOUD_TILE, lod).rg, vec2(65280.0, 255.0)) * (PLAN_TOP / 65535.0); }

// x metres inside its crowns, y how far the plan stands over the threshold (how thick the deck is there)
vec2 cloud_deck(vec3 p) {
	vec4 t = textureLod(cloud_plan, (p.xz + CLOUD_FLOW) / CLOUD_TILE, 1.0);
	float plan = dot(t.rg, vec2(65280.0, 255.0)) * (PLAN_TOP / 65535.0), q = min(plan, DECK_FROM) - cloud_shape.x;
	float full = mix(0.52, 0.30, cloud_shape.y), left = 1.0 - q / full, high = min(CLOUD_H, DECK_H);
	float crown = high * 0.93 * (q > 0.0 ? 1.0 - max(left, 0.0) * max(left, 0.0) : 2.0 * q / full);
	vec2 g = (t.ba - 0.5) * (2.0 * PLAN_GRAD * high * 1.86 / full * clamp(left, 0.0, 1.0));
	return vec2((crown - 30.0 * (1.0 - mv_sky.z) - p.y + CLOUD_Y) / sqrt(1.0 + dot(g, g)), q);   // in fair weather no scraps, only whole lumps
}

// It hangs in long rolls across the wind: how far one hangs down there 0..1 (0 the thin seam between two). The survey of
// the shadows does without them.
const vec2 ROLL_M = vec2(1500.0, 3300.0), ROLL_TURN = vec2(0.629, 0.777);   // m of one tile across and along them; cos, sin
const float ROLL_H = 74.0;         // m from the seams down to the lowest bellies under a closed deck
float cloud_roll(vec2 xz) {
	xz += CLOUD_FLOW;
	return smoothstep(0.36, 0.86, textureLod(cloud_billow, vec3((xz.x * ROLL_TURN.x - xz.y * ROLL_TURN.y) / ROLL_M.x, 0.31, (xz.x * ROLL_TURN.y + xz.y * ROLL_TURN.x) / ROLL_M.y), 0.0).r);
}
#endif

// The smooth body: metres p lies inside the heads and the deck, foot those it lies over the flat foot, which curves up
// toward a cloud's edge; grow = how strongly cauliflower grows there.
float cloud_smooth(vec3 p, out float foot, out float grow) {
	vec3 heads = cloud_heads(p);
	float top = heads.x, s = cloud_scale();
	grow = heads.z * s;
	foot = p.y - CLOUD_Y;
#ifndef CLOUD_BANKS
	if (cloud_shape.x < DECK_FROM) {
		vec2 deck = cloud_deck(p);
		grow *= mix(clamp(deck.y * 12.0, 0.12, 1.0), 1.0, smoothstep(-15.0, 15.0, top - deck.x));   // where it is thin the lobes are small
		top = max(top, deck.x) + 6.0 * exp(-abs(top - deck.x) / 12.0);
	}
	float dry = cloud_hollow(p);
	top = min(top, dry) - 14.0 * s * exp(-abs(top - dry) / (28.0 * s));
#ifndef CLOUD_SURVEY
	if (mv_sky.z > 0.01 && foot < 1.5 * ROLL_H) foot = (foot - min(ROLL_H * mv_sky.z * (1.0 - cloud_roll(p.xz)), 0.6 * max(top + foot, 0.0))) * 0.8;   // however thin, the deck stays whole
#endif
#endif
	foot -= 22.0 * s * exp(-max(top, 0.0) / (70.0 * s));
	return top;
}

// where the crowns' side and the foot meet, in a round: x the metres inside both, y 1 on the crowns' side .. 0 on the foot
vec2 cloud_meet(float foot, float top) {
	float r = 24.0 * cloud_scale(), k = clamp(0.5 + 0.5 * (foot - top) / r, 0.0, 1.0);
	return vec2(mix(foot, top, k) - r * k * (1.0 - k), k);
}

// the smooth body alone: metres inside it, for what stands far off or throws a shadow
float cloud_mass(vec3 p) {
	float foot, grow, top = cloud_smooth(p, foot, grow);
	return cloud_meet(foot, top).x;
}

// The cauliflower: how far (m) the lobes of three sizes stand out at p, for a head of a hundred metres. The small ones grow
// on the crests of the greater and leave the creases between them deep and clean. fine 0..1 = how much of a second, finer
// growth shows (close by).
const float BILLOW_M = 740.0, BILLOW_MEAN = 0.70;
const vec2 BILLOW_TURN = vec2(0.857, 0.515);   // cos, sin: the lobes' tile stands askew to the heads'
const vec3 LOBES = vec3(42.0, 40.0, 20.0);     // m from the deepest crease to the highest crest: 148, 67 and 32 m across
const vec3 LOBES_FINE = vec3(9.0, 6.0, 3.0);   // 31, 14 and 7 m across
const float LOBES_OUT = 31.0, LOBES_IN = 71.0; // m: the most they push out and in
const float LOBES_CORE = 22.0;                 // m: how deep a crease may cut
vec3 cloud_billow_uv(vec3 p) {
	vec2 q = p.xz + CLOUD_FLOW;
	return vec3(q.x * BILLOW_TURN.x - q.y * BILLOW_TURN.y, p.y, q.x * BILLOW_TURN.y + q.y * BILLOW_TURN.x) / BILLOW_M - vec3(0.0, cloud_shape.w, 0.0);
}
float cloud_lobes(vec3 p, float lod, float fine) {
	vec3 uv = cloud_billow_uv(p), b = textureLod(cloud_billow, uv, lod).rgb;
	float h = LOBES.x * b.r + LOBES.y * mix(BILLOW_MEAN, b.g, 0.45 + 0.85 * b.r) + LOBES.z * mix(BILLOW_MEAN, b.b, 0.30 + 1.10 * b.g);
	if (fine > 0.0) h += fine * (0.25 + 1.2 * b.b) * dot(textureLod(cloud_billow, uv * 4.7 + 0.37, lod + 0.6).rgb - BILLOW_MEAN, LOBES_FINE);
	return h - BILLOW_MEAN * (LOBES.x + LOBES.y + LOBES.z);
}

// the whole body
const float RIPPLE = 0.25;         // the lobes are but a ripple on the flat foot
float cloud_body(vec3 p, float lod, float fine) {
	float foot, grow, top = cloud_smooth(p, foot, grow), out_m = LOBES_OUT * grow, in_m = LOBES_IN * grow;
	if (top < -0.6 * out_m || foot < -out_m * RIPPLE) return cloud_meet(foot, top).x;   // no lobe reaches farther out
	if (top > in_m && foot > in_m * RIPPLE) return min(foot, top) - 0.2 * in_m;
	float h = cloud_lobes(p, lod, fine) * grow * smoothstep(-0.6 * out_m, 0.1 * out_m, top);   // and none stands loose in the air:
	float core = top - LOBES_CORE * grow, skin = top + h;                                      // under the creases the head is whole
	return cloud_meet(foot + RIPPLE * h * smoothstep(-RIPPLE * out_m, 0.0, foot), max(skin, core) + 4.0 * grow * exp(-abs(skin - core) / (8.0 * grow))).x;
}
