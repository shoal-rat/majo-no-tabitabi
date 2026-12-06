shader_type spatial;
// web glowDynamic: unshaded emissive colour × glow (opaque). Variants: glow_alpha (blend), glow_add (additive).
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec4 color : source_color = vec4(1.0);
uniform float glow = 1.0;
uniform float use_vc = 0.0;
instance uniform float strength = 1.0;

void fragment() {
	vec3 c = color.rgb * mix(vec3(1.0), COLOR.rgb, use_vc);
	ALBEDO = c * glow * strength;
}
