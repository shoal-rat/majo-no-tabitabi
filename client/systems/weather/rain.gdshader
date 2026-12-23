// Travelling rain around the camera (web src/elements/weather.js rainVS / rainFS, the 'travelling-rain' mesh): streaks
// in a 15 m disc falling from 13 m above the camera to the ground (or 13 m below it), drifting with the wind, faded at
// the disc edge, at the ends of the fall and near the lens. One quad per drop: x -1..1 across, y 0..1 along the streak;
// CUSTOM0 = the drop (x, z in the unit disc, phase, speed jitter .8..1.2). systems/weather/weather.gd drives it.
// u_snow: in the story's winter the same drops fall as slow, swaying round flakes (systems/look/seasons.gd).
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
uniform float u_snow = 0.0;   // 1: the drops fall as snowflakes (the story's winter, systems/look/seasons.gd)

varying float v_a;
varying float v_x;
varying float v_y;

void vertex() {
	vec4 drop = CUSTOM0;
	float fall_h = max(u_top - u_bottom, 0.5);
	bool snow = u_snow > 0.5;
	// snow: ~1.3 m/s, swaying as it falls, carried less far by the wind
	float speed = snow ? 1.0 + 0.6 * drop.w : 17.0 * drop.w;
	float f = fract(drop.z + u_time * speed / fall_h);
	float y = mix(u_top, u_bottom, f);
	float len = 0.45 + 0.50 * drop.w;
	vec3 c = vec3(u_center.x + drop.x * u_radius, y, u_center.y + drop.y * u_radius);
	c.xz += u_wind * (1.0 - f) * 0.35 * fall_h / speed * (snow ? 0.12 : 1.0);
	vec3 dir = normalize(vec3(-u_wind.x * 0.06, -1.0, -u_wind.y * 0.06));
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 side = normalize(cam_right - dir * dot(cam_right, dir));
	vec3 wp = c + dir * (VERTEX.y * len) + side * (VERTEX.x * 0.0075);
	if (snow) {
		float ph = drop.z * 61.0 + drop.x * 17.0;
		c.xz += vec2(sin(u_time * 1.3 + ph), cos(u_time * 0.9 + ph * 1.7)) * 0.35;
		float s = 0.022 + 0.014 * drop.w;
		wp = c + cam_right * (VERTEX.x * s) + INV_VIEW_MATRIX[1].xyz * ((VERTEX.y * 2.0 - 1.0) * s);
	}
	v_x = VERTEX.x;
	v_y = VERTEX.y * 2.0 - 1.0;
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
	ALBEDO = mv_surface_out(u_color * light);
	ALPHA = v_a * 0.75 * core;
	if (u_snow > 0.5) {
		// a soft round flake, white in the light of the hour
		ALBEDO = mv_surface_out(vec3(0.95, 0.97, 1.0) * clamp(light * 1.25, 0.08, 1.0));
		ALPHA = v_a * 1.4 * (1.0 - smoothstep(0.35, 1.0, length(vec2(v_x, v_y))));
	}
}
