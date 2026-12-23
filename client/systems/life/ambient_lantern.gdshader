// Floating paper lanterns (systems/life/ambient.gd; web city-ambient.js lanterns()): oiled paper over bamboo hoops, a gilt
// cap above and below, a flame inside. By day the paper takes the light of the sky and lets some of the sun through; from
// dusk on it glows (web glow(0xffb45c, 2.1)), most of all low in the belly. It bobs 0.45 m and sways 0.25 m.
// INSTANCE_CUSTOM.x = phase.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
#include "res://render/look.gdshaderinc"

uniform float u_time = 0.0;
uniform vec3 glow_col = vec3(2.1, 0.96, 0.22);

varying vec3 v_paper;      // the point on the lantern, metres, 0.3 either way from its middle
varying float v_tint;

void vertex() {
	float ph = INSTANCE_CUSTOM.x;
	v_paper = VERTEX;
	v_tint = fract(ph * 7.31);
	VERTEX.y += sin(u_time * 0.55 + ph * 6.28) * 0.45;
	VERTEX.x += sin(u_time * 0.31 + ph * 11.0) * 0.25;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0), px = max(fwidth(v_paper.y), 1e-4);
	float lit = smoothstep(0.06, 0.62, max(mv_sky.x, 0.8 * mv_sky.w) + 0.45 * mv_sky.y + 0.10 * mv_sky.z);
	// between two hoops the paper hangs in: a shade under each, gone where a hoop is smaller than a dot
	float bay = fract(v_paper.y / 0.085 + 0.5), near_k = 1.0 - smoothstep(0.010, 0.040, px);
	float hoop = near_k * (1.0 - smoothstep(0.0, 0.16, abs(bay - 0.5))), fold = near_k * (bay - 0.5);
	float cap = smoothstep(0.262 - px, 0.262 + px, abs(v_paper.y));
	vec3 paper = mix(vec3(0.86, 0.66, 0.40), vec3(0.88, 0.56, 0.42), v_tint);
	vec3 day = paper * (mix(mv_hemi_gnd, mv_hemi_sky, 0.5 + 0.5 * n.y) * 0.62
		+ mv_sun_col * (0.12 + 0.16 * max(dot(n, mv_sun_dir), 0.0))) * (1.0 + 0.30 * fold);
	float belly = exp(-22.0 * (v_paper.y + 0.07) * (v_paper.y + 0.07));
	vec3 night = glow_col * mix(vec3(1.0), vec3(1.0, 0.82, 0.86), v_tint) * mix(0.42, 1.12, belly) * mix(0.62, 1.0, face * face)
		+ vec3(0.30, 0.26, 0.16) * belly * face * face * face;
	vec3 c = mix(day, night, lit) * (1.0 - 0.34 * hoop);
	ALBEDO = mv_surface_out(mix(c, vec3(0.30, 0.17, 0.05) * mix(mv_hemi_sky * 0.9 + mv_sun_col * 0.12, vec3(1.1), lit), cap));
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
}
