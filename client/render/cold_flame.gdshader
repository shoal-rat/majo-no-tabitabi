shader_type spatial;
// Cold flames on the giant rushes, and the small ones that wander (systems/regions/places/lampwick_fen.gd). Two crossed
// ideas in one quad: a tongue that licks upwards, a round halo that the damp air makes. Faces the eye, upright.
// INSTANCE_CUSTOM: x which rush (-1: a wanderer, no sway; -2: a lantern's flame, warm), y how bright, z size (m), w phase.
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://render/additive.gdshaderinc"
#include "res://render/look.gdshaderinc"
#include "res://render/rush_sway.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
varying flat vec4 who;
varying flat float far_k;

void vertex() {
	who = INSTANCE_CUSTOM;
	vec3 at = MODEL_MATRIX[3].xyz;
	if (who.x > -0.5) at.xz += rush_sway(who.x, 1.0);
	vec3 eye = INV_VIEW_MATRIX[3].xyz, to = eye - at;
	float d = length(to);
	vec3 right = normalize(vec3(to.z, 0.0, -to.x) + vec3(1e-5, 0.0, 0.0));
	vec3 up = normalize(cross(to / max(d, 1e-3), right));
	up = normalize(mix(vec3(0.0, 1.0, 0.0), up, 0.35));
	far_k = max(1.0, d * 0.0042 / who.z);                       // never smaller than a few pixels: it is a light to steer by
	vec3 p = at + (right * VERTEX.x + up * VERTEX.y) * who.z * 4.0 * far_k;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p + to / max(d, 1e-3) * min(0.6 * who.z, d * 0.5), 1.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 q = (UV - 0.5) * vec2(8.0, -8.0);                       // in lengths of the flame, its foot at the origin
	float t = mv_wind.w * 1.3 + who.w * 17.0;
	float n = textureLod(look_noise, vec2(q.x * 0.10 + who.w, q.y * 0.075 - t * 0.055), 0.0).r - 0.5;
	float m = textureLod(look_noise, vec2(q.x * 0.24 + who.w * 3.0, q.y * 0.17 - t * 0.13), 0.0).g - 0.5;
	float y = q.y + 0.28;
	float x = q.x + (n * 0.75 + m * 0.35) * smoothstep(0.1, 1.5, y) * 0.62;
	float tall = 1.55 + 0.25 * sin(t * 1.7) + n * 0.5;
	float wide = 0.33 * sqrt(clamp(y / 0.42, 0.0, 1.0)) * (1.0 - smoothstep(0.25, tall, y));
	float body = 1.0 - smoothstep(0.55, 1.0, abs(x) / max(wide, 1e-3));
	body *= step(0.0, y) * step(y, tall);
	float core = 1.0 - smoothstep(0.15, 0.75, abs(x) / max(wide * 0.62, 1e-3));
	core *= step(0.0, y) * (1.0 - smoothstep(0.35, tall * 0.72, y));
	float r = length(q - vec2(0.0, 0.35));
	float halo = exp(-r * 1.55) * 0.42 + exp(-r * 0.62) * 0.11;
	halo *= 1.0 - smoothstep(3.0, 3.9, r);
	float night = clamp(mv_sky.x + 0.5 * mv_sky.y, 0.0, 1.0), pulse = 0.93 + 0.07 * sin(t * 2.3);
	vec3 c = vec3(0.10, 0.50, 0.92) * body * 0.95 + vec3(0.55, 0.95, 1.0) * core * 1.1 + vec3(0.13, 0.46, 0.62) * halo * night;
	if (who.x < -1.5) c = vec3(1.0, 0.40, 0.09) * body * 0.9 + vec3(1.0, 0.80, 0.42) * core * 0.9 + vec3(0.58, 0.31, 0.10) * halo * night;
	MV_ADD(c * who.y * pulse * (0.10 + 1.15 * night))
}
