// The cumulus as one solid (docs/systems/sky.md "Clouds"), shared by the sky dome, the clouds over the land
// (cloud_veil.gdshader) and the survey of their shadows (cloud_column.gdshader). Needs render/look.gdshaderinc.
// cloud_body() is about how many metres a point lies inside a cloud (below 0: outside of all): a plan of towers
// (cloud_plan.png) opened by the weather's threshold, a rise that rounds every tower into a dome over a flat foot, and
// cauliflower lobes (cloud_billow.png) that push that surface out and in by metres. Both maps carry their own gradient,
// so a point on the surface knows which way it faces.

uniform sampler2D cloud_plan : filter_linear_mipmap, repeat_enable;
uniform sampler3D cloud_billow : filter_linear_mipmap, repeat_enable;
uniform vec4 cloud_shape = vec4(0.62, 0.3, 1.0, 0.0);   // threshold, sheet (a grey deck) 0..1, extinction, churn 0..1

#ifdef CLOUD_BANKS
// the giants on the horizon (cloud_banks.gdshader): the same solid in metres of their own, a plan drawn once round the world
#define CLOUD_Y 0.0
#define CLOUD_H 700.0
#define CLOUD_FLOW vec2(0.0)
const float CLOUD_TILE = 9000.0, PLAN_GRAD = 0.012, BILLOW_M = 860.0;
#else
#define CLOUD_Y mv_cloud.y
#define CLOUD_H mv_cloud_depth
#define CLOUD_FLOW mv_cloud_flow.xy
const float CLOUD_TILE = 12000.0, PLAN_GRAD = 0.005, BILLOW_M = 740.0;   // m, 1/m, m: tools/look/gen-clouds.py
#endif
const float PLAN_TOP = 1.25;
const float BILLOW_MEAN = 0.52, BILLOW_GRAD = 24.0;
const vec2 BILLOW_TURN = vec2(0.857, 0.515);   // cos, sin: the lobes' tile stands askew to the plan's

// No thermals rise over the City of Magic's sheltered plateau, off snow or off cool water: the fair-weather clouds open
// there, and a wet front closes the gaps (systems/sky mv_cloud_pocket, systems/world/landforms.gd mv_map_dry_*).
float cloud_dry(vec2 xz) {
	// the three hollows side by side: 1 at the middle, 0 from 1.4 radii (the city's: 780 x 650 m) outward
	vec3 dx = (xz.x - vec3(mv_map_dry_a.x, mv_map_dry_b.x, mv_cloud_pocket.x)) * vec3(0.714 / mv_map_dry_a.z, 0.714 / mv_map_dry_b.z, mv_cloud_pocket.w / 780.0);
	vec3 dz = (xz.y - vec3(mv_map_dry_a.y, mv_map_dry_b.y, mv_cloud_pocket.y)) * vec3(0.714 / mv_map_dry_a.z, 0.714 / mv_map_dry_b.z, mv_cloud_pocket.w / 650.0);
	vec3 w = max(1.0 - dx * dx - dz * dz, 0.0);
	float fair = clamp(mv_cloud_pocket.z * 4.5, 0.0, 1.0);
	return dot(w * w, vec3(mv_map_dry_a.w * fair, mv_map_dry_b.w * fair, mv_cloud_pocket.z * 1.6));
}

// x the plan's height field, yz its gradient (1/m)
vec3 cloud_plan_at(vec2 xz, float lod) {
#ifdef CLOUD_BANKS
	vec4 t = textureLod(cloud_plan, xz / CLOUD_TILE + 0.5, lod);
	float dry = 0.0;
#else
	vec4 t = textureLod(cloud_plan, (xz + CLOUD_FLOW) / CLOUD_TILE, lod);
	float dry = cloud_dry(xz);
#endif
	return vec3(dot(t.rg, vec2(65280.0, 255.0)) * (PLAN_TOP / 65535.0) - dry, (t.ba - 0.5) * (2.0 * PLAN_GRAD));
}

// A grey deck hangs in long rolls across the wind: x how far one hangs down there 0..1 (0 the thin seam between two), yz its
// gradient (1/m). The survey of the shadows does without them.
#if !defined(CLOUD_BANKS) && !defined(CLOUD_SURVEY)
#define CLOUD_ROLLS
const vec2 ROLL_M = vec2(1500.0, 3300.0), ROLL_TURN = vec2(0.629, 0.777);   // m of one tile across and along them; cos, sin
const float ROLL_H = 74.0;   // m from the seams down to the lowest bellies under a closed deck
vec3 cloud_roll(vec2 xz, float lod) {
	xz += CLOUD_FLOW;
	vec4 t = textureLod(cloud_billow, vec3((xz.x * ROLL_TURN.x - xz.y * ROLL_TURN.y) / ROLL_M.x, 0.31, (xz.x * ROLL_TURN.y + xz.y * ROLL_TURN.x) / ROLL_M.y), lod);
	float k = clamp((t.r - 0.36) / 0.50, 0.0, 1.0);
	vec2 g = (t.ga * 2.0 - 1.0) * BILLOW_GRAD / ROLL_M * (12.0 * k * (1.0 - k));
	return vec3(k * k * (3.0 - 2.0 * k), g.x * ROLL_TURN.x + g.y * ROLL_TURN.y, -g.x * ROLL_TURN.y + g.y * ROLL_TURN.x);
}
#endif

// Metres from p to the surface of the smooth body (> 0 inside), g the way out of it (unit), h the height in the layer 0..1,
// q how far the plan stands over the threshold (how thick the cloud is there).
// The crown is a height field over the plan: a small cloud stays low, a broad one towers up, and its walls steepen toward
// the foot. The foot is flat, its rim curving up toward the cloud's edge. The two meet in a round.
const float CLOUD_ROUND = 46.0;   // m
const float CROWN = 0.93;         // the tallest smooth crown in the layer's height; its lobes fill the rest
float cloud_full() { return mix(0.52, 0.30, cloud_shape.y); }   // the plan's height over the threshold that fills the layer
float cloud_mass(vec3 p, float lod, out vec3 g, out float h, out float q) {
	float y = p.y - CLOUD_Y;
	h = y / CLOUD_H;
	vec3 pl = cloud_plan_at(p.xz, lod);
	q = pl.x - cloud_shape.x;
	float full = cloud_full(), left = 1.0 - q / full;
	float rise = CLOUD_H * CROWN * 2.0 / full * clamp(left, 0.0, 1.0);        // m of crown per unit of the plan
	float crown = CLOUD_H * CROWN * (q > 0.0 ? 1.0 - max(left, 0.0) * max(left, 0.0) : 2.0 * q / full);
	vec3 gt = vec3(-rise * pl.y, 1.0, -rise * pl.z);
	float slope = length(gt), top = (crown - y) / slope;
	float rim = 26.0 * exp(-14.0 * max(q, -0.08)) * clamp(CLOUD_H / 420.0, 0.2, 1.0);
	float foot = y - rim;
	vec2 gf = -14.0 * rim * pl.yz;
#ifdef CLOUD_ROLLS
	if (mv_sky.z > 0.01) {
		float hang = ROLL_H * mv_sky.z;
		vec3 roll = cloud_roll(p.xz, lod);
		foot = (foot - hang * (1.0 - roll.x)) * 0.8;
		gf -= hang * roll.yz;
	}
#endif
	float k = clamp(0.5 + 0.5 * (foot - top) / CLOUD_ROUND, 0.0, 1.0);   // 1 the crown's side, 0 the foot's
	g = normalize(mix(vec3(gf.x, -1.0, gf.y), gt / slope, k));
	return mix(foot, top, k) - CLOUD_ROUND * k * (1.0 - k);
}

// how far the lobes stand out (m, from the deepest crease to the highest crest): less on the flat foot, less on a thin deck
float cloud_ruffle(float h) {
	return mix(24.0, 128.0, smoothstep(0.02, 0.13, h)) * clamp(CLOUD_H / 420.0, 0.25, 1.0);
}

vec3 cloud_billow_uv(vec3 p) {
	vec2 q = p.xz + CLOUD_FLOW;
	return vec3(q.x * BILLOW_TURN.x - q.y * BILLOW_TURN.y, p.y, q.x * BILLOW_TURN.y + q.y * BILLOW_TURN.x) / BILLOW_M - vec3(0.0, cloud_shape.w, 0.0);
}

// the whole body; the lobes are read only where they can matter, and the farther out they reach the flatter they are (on a
// steep wall, whose distance is a slim guess, very soon), so that none comes loose
float cloud_body(vec3 p, float lod) {
	vec3 g;
	float h, q, s = cloud_mass(p, max(lod - 1.2, 0.0), g, h, q), r = cloud_ruffle(h);
	if (s < -0.40 * r) return s;
	if (s > 0.70 * r) return s - 0.66 * r;
	vec3 uv = cloud_billow_uv(p);
	float b = textureLod(cloud_billow, uv, lod).r - BILLOW_MEAN;
#ifdef CLOUD_BANKS
	b += 0.16 * (textureLod(cloud_billow, uv * 4.3 + 0.37, lod + 2.1).r - BILLOW_MEAN);   // a finer growth on the lobes
#endif
	float out_by = s < 0.0 ? s / r * clamp(0.36 / max(abs(g.y), 0.02), 1.0, 9.0) : 0.0;
	return s + r * b * smoothstep(-0.24, -0.04, out_by);
}
