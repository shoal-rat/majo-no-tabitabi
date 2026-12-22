// The cumulus as one solid (docs/systems/sky.md "Clouds"), shared by the sky dome, the clouds over the land
// (cloud_veil.gdshader) and the survey of their shadows (cloud_column.gdshader). Needs render/look.gdshaderinc.
// cloud_body() is above 0 inside a cloud and falls through 0 at its surface: a plan of turrets (cloud_plan.png) opened by
// the weather's threshold, a rise that rounds every turret into a dome over a flat foot, and cauliflower lobes
// (cloud_billow.png). Both maps carry their own gradient, so a point on the surface knows which way it faces.

uniform sampler2D cloud_plan : filter_linear_mipmap, repeat_enable;
uniform sampler3D cloud_billow : filter_linear_mipmap, repeat_enable;
uniform vec4 cloud_shape = vec4(0.65, 0.3, 1.0, 0.0);   // threshold, sheet (a grey deck) 0..1, extinction, churn 0..1

const float CLOUD_TILE = 12000.0;      // m, tools/look/gen-clouds.py PLAN_M
const float PLAN_TOP = 1.25, PLAN_GRAD = 0.004;
const float BILLOW_M = 640.0, BILLOW_MEAN = 0.66, BILLOW_GRAD = 24.0;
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
	vec4 t = textureLod(cloud_plan, (xz + mv_cloud_flow.xy) / CLOUD_TILE, lod);
	return vec3(dot(t.rg, vec2(65280.0, 255.0)) * (PLAN_TOP / 65535.0) - cloud_dry(xz), (t.ba - 0.5) * (2.0 * PLAN_GRAD));
}

// How much more of the plan a height asks for: a small cloud stays low and flat, a broad one towers up, the tallest
// rounded off under the row's top; all of them over a flat foot.
float cloud_rise(float h) {
	float foot = max(0.0, 1.0 - h * 7.0);
	return mix(1.0, 0.5, cloud_shape.y) * (0.38 * h - 0.19 * h * h - 0.14 * log(max(1.0 - h * h, 0.002))) + 0.55 * foot * foot * foot;
}
float cloud_rise_slope(float h) {
	float foot = max(0.0, 1.0 - h * 7.0);
	return mix(1.0, 0.5, cloud_shape.y) * (0.38 - 0.38 * h + 0.28 * h / max(1.0 - h * h, 0.002)) - 11.55 * foot * foot;
}

// the lobes' share, less of it on the flat foot
float cloud_ruffle(float h) { return mix(0.26, 0.12, cloud_shape.y) * (0.45 + 0.55 * smoothstep(0.0, 0.3, h)); }

vec3 cloud_billow_uv(vec3 p) {
	vec2 q = p.xz + mv_cloud_flow.xy;
	return vec3(q.x * BILLOW_TURN.x - q.y * BILLOW_TURN.y, p.y, q.x * BILLOW_TURN.y + q.y * BILLOW_TURN.x) / BILLOW_M - vec3(0.0, cloud_shape.w, 0.0);
}

// the turrets alone (one read): what throws shade
float cloud_mass(vec3 p, float lod) {
	float h = (p.y - mv_cloud.y) / mv_cloud_depth;
	if (h <= 0.0 || h >= 1.0) return -1.0;
	return cloud_plan_at(p.xz, lod).x - cloud_shape.x - cloud_rise(h);
}

// the whole body; the lobes are read only where they can matter
float cloud_body(vec3 p, float lod) {
	float h = (p.y - mv_cloud.y) / mv_cloud_depth;
	if (h <= 0.0 || h >= 1.0) return -1.0;
	float m = cloud_plan_at(p.xz, max(lod - 1.8, 0.0)).x - cloud_shape.x - cloud_rise(h), r = cloud_ruffle(h);
	if (m < -0.36 * r || m > 0.68 * r) return m;
	return m + r * (textureLod(cloud_billow, cloud_billow_uv(p), lod).r - BILLOW_MEAN);
}

// 0..1 for the light's way through (the survey): soft over the first metres
float cloud_density(vec3 p) {
	return smoothstep(-0.02, 0.10, cloud_body(p, 1.0)) * cloud_shape.z;
}
