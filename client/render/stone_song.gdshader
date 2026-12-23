shader_type spatial;
// The inlaid notes of a singing stone (systems/regions/places/hum_stone.gd): each lights up as it is sung.
// UV.y: which note it is.
render_mode unshaded, shadows_disabled;
#include "res://render/look.gdshaderinc"

uniform float starts[9];           // s: when each note begins, then when the line is over
uniform float song = -1.0;         // s since the line began, below 0: silent
uniform float woken = 0.0;         // 1 once it has been sung for her
uniform float choir = 0.0;         // 1 while another stone's line is sung here
varying flat float note;
varying vec3 nrm;

void vertex() {
	note = UV.y;
	nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	int i = clamp(int(note + 0.5), 0, 7);
	float on = 0.0;
	if (song >= starts[i] && song >= 0.0) {
		float s = song - starts[i];
		on = smoothstep(0.0, 0.07, s) * mix(exp(-s * 0.55), exp(-max(s - (starts[i + 1] - starts[i]), 0.0) * 2.2), 0.6);
	}
	on = mix(on, 0.42 + 0.20 * sin(song * 3.0 + note), choir * step(0.0, song));
	float day = clamp(mv_lum(mv_sun_col) * 0.32, 0.0, 1.0) * mv_light.y;
	vec3 lit = COLOR.rgb * (mv_hemi_sky * (0.30 + 0.20 * nrm.y) + mv_sun_col * max(dot(nrm, mv_sun_dir), 0.0) * 0.30 * mv_light.y);
	float rest = woken * (0.10 + 0.45 * mv_sky.x + 0.12 * mv_sky.y);
	vec3 glow = mix(vec3(0.55, 0.92, 1.0), vec3(1.0, 0.88, 0.62), 0.35 + 0.35 * sin(note * 1.7));
	ALBEDO = mv_surface_out(lit + glow * (rest + on * (1.2 + 1.3 * day)));
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = mix(ALBEDO, mv_surface_out(FOG.rgb), FOG.a);
	FOG = vec4(0.0);
#endif
}
