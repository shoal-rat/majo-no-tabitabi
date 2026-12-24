// The panes of the baked houses: villages, farms, inns and the City's shop floors (systems/world/window_rooms.gd). Each lies a few
// millimetres before the bake's flat blue one, behind its glazing bars, and shows the room, curtains and sky of
// rooms.gdshaderinc. UV = metres on the window (right of its middle, over the floor of the room), UV2 = half its width, its
// head over that floor, COLOR = the window's own four numbers.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/wall.gdshaderinc"
#include "res://render/rooms.gdshaderinc"

const float SILL = 0.95;            // tools/world/window_rooms.py

varying vec3 v_wp;
varying flat vec2 v_win;
varying flat vec4 v_r;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_win = UV2;
	v_r = COLOR;
}

void fragment() {
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.z)) discard;
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), run = normalize(vec3(n.z, 0.0, -n.x));
	vec3 to_eye = normalize(INV_VIEW_MATRIX[3].xyz - v_wp);
	vec3 v = vec3(dot(to_eye, run), to_eye.y, max(dot(to_eye, n), 0.16));
	vec4 w = vec4(v_win.x, SILL, v_win.y, 0.0);
	float burns = mv_lamp_lit(v_r.x, v_r.y), fres;
	vec3 back = mv_behind_glass(UV, v, w, v_r, burns, fwidth(UV), false, -1.0);
	vec3 mirror = mv_mirror(to_eye, n, UV, v_r, texture(wall_tex, UV / 1.7 + v_r.xy).r, fres);
	float rim = min(w.x - abs(UV.x), min(UV.y - w.y, w.z - UV.y));       // the frame's own shade on the glass
	ALBEDO = vec3(0.010, 0.011, 0.013);
	EMISSION = (back * (1.0 - 0.6 * fres) + mirror) * (1.0 - 0.42 * (1.0 - 0.7 * burns) * exp(-max(rim, 0.0) / 0.045));
	ROUGHNESS = 1.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += (LIGHT_COLOR * ndl * ATTENUATION + mv_ambient_at(normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), ndl, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz)) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndl / PI;
	}
}
