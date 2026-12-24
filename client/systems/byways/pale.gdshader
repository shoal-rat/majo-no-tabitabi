shader_type spatial;
// the pale rider (rider.gd): one thin colour, denser where the surface turns away; only the nearest surface is seen
render_mode unshaded, blend_mix, depth_prepass_alpha, cull_back, shadows_disabled;

uniform vec4 tone : source_color = vec4(0.80, 0.90, 1.0, 1.0);

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
	ALBEDO = mix(tone.rgb, vec3(1.0), edge * 0.5);
	ALPHA = 0.20 + 0.55 * edge;
}
