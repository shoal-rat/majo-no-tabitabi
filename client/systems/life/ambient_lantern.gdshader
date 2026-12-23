// Floating paper lanterns (systems/life/ambient.gd; web city-ambient.js lanterns()): an unlit glow body
// (web glow(0xffb45c, 2.1)) that bobs 0.45 m and sways 0.25 m. INSTANCE_CUSTOM.x = phase.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
#include "res://render/colour_space.gdshaderinc"
#include "res://render/glow_glass.gdshaderinc"

uniform float u_time = 0.0;
uniform vec3 glow_col = vec3(2.1, 0.96, 0.22);

void vertex() {
	float ph = INSTANCE_CUSTOM.x;
	VERTEX.y += sin(u_time * 0.55 + ph * 6.28) * 0.45;
	VERTEX.x += sin(u_time * 0.31 + ph * 11.0) * 0.25;
}

void fragment() {
	ALBEDO = mv_surface_out(mv_glow_glass(glow_col, NORMAL, VIEW));
}
