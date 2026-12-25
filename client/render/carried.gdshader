shader_type spatial;
// A little of a season that has come along with her (systems/regions/places/season_door.gd): petals, seeds, leaves or
// snow in a box round the node, standing still in the world while she walks through them. One MultiMesh of quads.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_opaque;
#include "res://render/look.gdshaderinc"

uniform int season = 0;
uniform float amount = 0.0;      // 0 none … 1 all of them
uniform vec3 box = vec3(7.0, 4.2, 7.0);
varying flat vec4 seed;

float h1(float n) { return fract(sin(n * 12.9898 + 4.1) * 43758.5453); }

void vertex() {
	float id = float(INSTANCE_ID);
	seed = vec4(h1(id), h1(id + 0.37), h1(id + 0.71), h1(id + 1.93));
	float t = mv_wind.w;
	vec3 mid = MODEL_MATRIX[3].xyz;                       // every copy's own transform is the node's
	vec3 vel = vec3(mv_wind.x, 0.0, mv_wind.y) * (season == 3 ? 0.35 : 0.75) * (0.6 + 0.6 * seed.w);
	vel.y = season == 1 ? 0.22 : (season == 3 ? -0.55 : -0.62) * (0.7 + 0.5 * seed.x);
	vec3 p = seed.xyz * box + vel * t + vec3(sin(t * 0.9 + seed.x * 40.0), 0.0, cos(t * 0.8 + seed.z * 40.0)) * 0.22;
	p = mod(p - mid, box) - box * 0.5;
	float edge = max(abs(p.x) / box.x, max(abs(p.y) / box.y, abs(p.z) / box.z)) * 2.0;
	float on = step(seed.w, amount) * (1.0 - smoothstep(0.80, 1.0, edge));
	float a = t * (1.0 + 1.8 * seed.y) + seed.z * 40.0;
	float size = (season == 3 ? 0.022 : season == 1 ? 0.020 : 0.036) * (0.7 + 0.6 * seed.x) * on;
	vec3 right = INV_VIEW_MATRIX[0].xyz, up = INV_VIEW_MATRIX[1].xyz;
	vec2 q = (UV - 0.5) * 2.0;
	q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * vec2(q.x, q.y * (season == 0 || season == 2 ? 0.35 + 0.65 * abs(sin(a * 1.7)) : 1.0));
	vec3 world = mid + p + (right * q.x + up * q.y) * size;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world, 1.0));
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float r = length(season == 0 ? vec2(q.x, q.y * (1.25 + 0.45 * q.x)) : q);
	if (season == 2) r = max(abs(q.x) * 0.62 + abs(q.y) * 0.95, r * 0.8) * 1.12;
	if (r > 0.95) discard;
	vec3 c = season == 0 ? mix(vec3(1.0, 0.66, 0.76), vec3(1.0, 0.88, 0.92), seed.y)
		: season == 1 ? vec3(1.0, 0.92, 0.62) : season == 2 ? mix(vec3(0.92, 0.30, 0.07), vec3(0.98, 0.62, 0.10), seed.y) : vec3(0.96, 0.98, 1.0);
	float l = 0.30 + 0.85 * mv_light.y * clamp(mv_lum(mv_sun_col) * 0.32, 0.0, 1.0) + 0.12 * mv_sky.y;
	ALBEDO = mv_surface_out(c * l * (0.92 + 0.10 * q.y));
}
