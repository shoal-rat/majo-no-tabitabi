// A spot of light on stone: a bright heart, a soft edge that trembles a little, thin rays. Added over what it falls on.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://render/local.gdshaderinc"
uniform vec4 color : source_color = vec4(1.0, 0.80, 0.42, 1.0);
MV_LOCAL vec4 spot = vec4(1.0, 0.0, 0.0, 0.0);   // strength, 1 = on the star

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float a = atan(q.y, q.x);
	float edge = 0.62 + 0.03 * sin(a * 5.0 + TIME * 2.1) + 0.02 * sin(a * 9.0 - TIME * 3.3);
	float heart = 1.0 - smoothstep(edge - 0.16, edge + 0.04, r);
	float halo = pow(max(0.0, 1.0 - r), 2.2);
	float rays = pow(abs(cos(a * 4.0 + TIME * 0.25)), 26.0) * max(0.0, 1.0 - r) * spot.y;
	ALBEDO = mix(color.rgb, vec3(1.0, 0.95, 0.80), heart * 0.55) * (heart * 0.95 + halo * 0.55 + rays * 0.9) * spot.x;
}
