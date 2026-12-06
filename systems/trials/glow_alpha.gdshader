shader_type spatial;
// web glowDynamic with transparent: true (flames, page halo, the arena posts): colour × glow, alpha.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform vec4 color : source_color = vec4(1.0);
uniform float glow = 1.0;
uniform float alpha = 1.0;
uniform float use_vc = 0.0;
instance uniform float strength = 1.0;

void fragment() {
	vec3 c = color.rgb * mix(vec3(1.0), COLOR.rgb, use_vc);
	ALBEDO = c * glow * strength;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
