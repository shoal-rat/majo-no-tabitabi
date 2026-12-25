shader_type spatial;
// The light of the moss while it flies (systems/regions/places/hollow_cedars.gd): a small round spark with a soft halo,
// green at its edge and golden in the middle. A quad that faces the eye.
// INSTANCE_CUSTOM: x how bright, y its size (m), z its own phase.
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://render/additive.gdshaderinc"
#include "res://render/look.gdshaderinc"

varying flat vec3 who;

void vertex() {
	who = INSTANCE_CUSTOM.xyz;
	vec3 at = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float far_k = max(1.0, -at.z * 0.0036 / max(who.y, 1e-3));      // never less than a few pixels: it is there to be followed
	VERTEX = who.x > 0.003 ? at + vec3(VERTEX.xy * who.y * 9.0 * far_k, min(0.25, -at.z * 0.4)) : vec3(0.0, 0.0, 9.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float r = length(UV - 0.5) * 9.0, night = clamp(mv_sky.x + 0.5 * mv_sky.y, 0.0, 1.0);
	float blink = 0.72 + 0.28 * sin(mv_wind.w * 3.1 + who.z * 6.283);
	float core = 1.0 - smoothstep(0.18, 0.62, r), halo = exp(-r * 1.25) * (1.0 - smoothstep(3.2, 4.4, r));
	MV_ADD((vec3(1.0, 0.97, 0.62) * core * 1.25 + vec3(0.42, 0.85, 0.20) * halo * mix(0.30, 0.62, night)) * who.x * blink * mix(0.80, 1.0, night))
}
