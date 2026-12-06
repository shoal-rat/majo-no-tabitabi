shader_type spatial;
// 溯光 tick ring (web rewind.js tickRing): pale silver-blue ticks and dashes, additive, no depth write.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 blue : source_color = vec3(0.749, 0.902, 1.0);
uniform float glow = 0.0;

void fragment() {
	ALBEDO = blue * glow * 1.25;
}
