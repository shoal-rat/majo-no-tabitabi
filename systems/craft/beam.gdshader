shader_type spatial;
// The star thread 「牵星线」: a fine gold line with a soft glow and small sparkles running along it toward the part.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 gold : source_color = vec3(1.0, 0.886, 0.627);
uniform float intensity = 0.9;
uniform float len = 5.0;

void fragment() {
	// UV.x around the tube, UV.y along it (0 = hand, 1 = part)
	float across = abs(dot(NORMAL, VIEW));
	float core = pow(across, 3.0);
	float run = fract(UV.y * len * 0.8 - TIME * 2.2);
	float spark = smoothstep(0.92, 1.0, run) * 0.8;
	ALBEDO = gold * intensity * (0.25 + 1.4 * core + spark);
}
