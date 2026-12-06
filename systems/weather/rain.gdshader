// Travelling rain around the camera (web src/elements/weather.js rainVS / rainFS, the 'travelling-rain' mesh): streaks
// in a 15 m disc falling from 13 m above the camera to the ground (or 13 m below it), drifting with the wind, faded at
// the disc edge, at the ends of the fall and near the lens. One quad per drop: x -1..1 across, y 0..1 along the streak;
// CUSTOM0 = the drop (x, z in the unit disc, phase, speed jitter .8..1.2). systems/weather/weather.gd drives it.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;

#include "res://render/look.gdshaderinc"

uniform float u_time = 0.0;
uniform float u_top = 13.0;
uniform float u_bottom = -13.0;
uniform float u_radius = 15.0;
uniform float u_fade = 0.0;
uniform vec2 u_center = vec2(0.0);
uniform vec2 u_wind = vec2(0.0);
uniform vec3 u_color = vec3(0.578, 0.687, 0.823);   // web 0xc8d8ea (linear)

varying float v_a;
varying float v_x;

void vertex() {
	vec4 drop = CUSTOM0;
	float fall_h = max(u_top - u_bottom, 0.5);
	float speed = 17.0 * drop.w;
	float f = fract(drop.z + u_time * speed / fall_h);
	float y = mix(u_top, u_bottom, f);
	float len = 0.32 + 0.24 * drop.w;
	vec3 c = vec3(u_center.x + drop.x * u_radius, y, u_center.y + drop.y * u_radius);
	c.xz += u_wind * (1.0 - f) * 0.35 * fall_h / speed;
	vec3 dir = normalize(vec3(-u_wind.x * 0.06, -1.0, -u_wind.y * 0.06));
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 side = normalize(cam_right - dir * dot(cam_right, dir));
	vec3 wp = c + dir * (VERTEX.y * len) + side * (VERTEX.x * 0.018);
	v_x = VERTEX.x;
	vec4 mv = VIEW_MATRIX * vec4(wp, 1.0);
	VERTEX = mv.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	float edge = 1.0 - smoothstep(0.75, 1.0, length(drop.xy));
	v_a = u_fade * edge * smoothstep(0.0, 0.06, f) * (1.0 - smoothstep(0.92, 1.0, f));
	v_a *= smoothstep(1.8, 5.8, -mv.z);   // no wide white rods across the lens
}

void fragment() {
	float core = 1.0 - abs(v_x);
	// the streaks catch the light of the hour (unlit on the web, where the tone map dims them at night)
	float light = clamp(mv_lum(mv_hemi_sky) * 0.9 + mv_lum(mv_sun_col) / 3.45 * 0.3, 0.06, 1.0);
	ALBEDO = u_color * light;
	ALPHA = v_a * 0.75 * core;
}
