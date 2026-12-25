shader_type spatial;
// Panes of old bottle glass (systems/regions/places/west_cove.gd): matt from the sea, coloured through and through. Against
// the light they burn; from the lit side they are only a cool gloss. Vertex colour = the glass, alpha = its thickness.
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_disabled, diffuse_lambert;
#include "res://render/look.gdshaderinc"

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - world_pos);
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	float against = pow(clamp(dot(-to_eye, mv_sun_dir) * 0.5 + 0.5, 0.0, 1.0), 5.0) * mv_light.y;
	float through = clamp(dot(n, mv_sun_dir) * -1.0 * sign(dot(n, -to_eye)) * 0.5 + 0.5, 0.0, 1.0);
	float rim = pow(1.0 - abs(dot(n, to_eye)), 3.0);
	vec2 q = world_pos.xy * 23.0 + world_pos.z * 19.0;
	float bubbles = smoothstep(0.93, 1.0, sin(q.x) * sin(q.y * 1.31 + 1.7));
	float edge = smoothstep(0.0, 0.16, min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y)));
	vec3 glass = COLOR.rgb;
	ALBEDO = glass * mix(0.55, 0.9, edge);
	EMISSION = glass * (0.10 + 0.9 * through * mv_light.y * 0.45 + 1.9 * against) * mix(0.6, 1.0, edge) * (1.0 - 0.8 * mv_sky.x)
		+ mv_hor * rim * 0.22 + glass * bubbles * 0.18;
	ALPHA = clamp(COLOR.a + rim * 0.2 + (1.0 - edge) * 0.12, 0.0, 0.96);
}
