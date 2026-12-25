shader_type spatial;
// Wisps of mist that drift along a valley (static wisps() in systems/regions/steam.gd). A wisp is an upright card that turns
// to the eye about the vertical, so it is never seen as a sheet from its edge. VERTEX = its middle, NORMAL = the way it
// drifts, UV = its corner -1..1, UV2 = half its width and height (m), COLOR.r how thick, g its own number.
// It has the colour of the far air at every hour. Thickest before sunrise and after rain, almost gone at noon.
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://render/look.gdshaderinc"
#include "res://render/depth.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float thick = 1.0;
uniform float noon = 0.30;                      // what is left of it under a high sun
uniform float roam = 16.0;                      // m: how far one drifts before it has thinned out and a new one stands behind
uniform float ends = 700.0;                     // m: how far off they are seen

varying vec3 v_wp;
varying float v_k;

void vertex() {
	vec3 mid = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float u = fract(mv_wind.w * 0.35 / roam + COLOR.g);
	mid += NORMAL * (u - 0.5) * roam;
	vec3 eye = mid - CAMERA_POSITION_WORLD;
	float far = length(eye);
	vec3 side = normalize(vec3(-eye.z, 0.0, eye.x) + vec3(1e-4, 0.0, 0.0));
	v_wp = mid + side * UV.x * UV2.x + vec3(0.0, UV.y * UV2.y, 0.0);
	v_k = COLOR.r * thick * sin(PI * u) * mix(1.0, noon, smoothstep(0.10, 0.62, mv_sun_dir.y) * (1.0 - 0.6 * mv_sky.z)) * smoothstep(3.0, 14.0, far) * (1.0 - smoothstep(ends * 0.6, ends, far));
	VERTEX = v_k < 0.004 ? vec3(0.0) : (VIEW_MATRIX * vec4(v_wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float t = mv_wind.w * 0.012;
	vec2 at = UV * UV2 / vec2(26.0, 11.0) + COLOR.g * vec2(7.3, 3.1);
	float n = texture(look_noise, at + vec2(t, 0.3 * t)).r * 0.62 + texture(look_noise, at * 2.3 - vec2(0.7 * t, t)).g * 0.38;
	vec2 q = 1.0 - UV * UV;
	float body = q.x * q.x * q.y * sqrt(q.y);
	float d = body * smoothstep(0.26, 0.78, n + 0.22 * body);
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mv_clip_depth(textureLod(depth_tex, SCREEN_UV, 0.0).r), 1.0);
	d *= smoothstep(0.0, 3.2, VERTEX.z - p.z / p.w);
	vec3 way = normalize(v_wp - CAMERA_POSITION_WORLD);
	float into = pow(max(0.0, dot(way, mv_sun_dir)), 7.0) * mv_light.y;      // the low sun stands in it
	ALBEDO = mix(mv_fog_col, mv_hemi_sky * 0.62, 0.30) * (0.94 + 0.16 * n) + mv_sun_col * into * 0.16;
	ALPHA = clamp(d * v_k, 0.0, 0.55);
}
