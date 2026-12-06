// The moor circle's rune bands (web wilds-puzzles.js circle: an additive MeshBasicMaterial, colour per instance):
// dark slate until a thunder strike charges the stone, then a pale blue-white that fades over 3.2 s.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

void fragment() {
	// a carved band: brighter in the middle, soft at the edges, a few glyph notches along it
	float edge = smoothstep(0.0, 0.18, UV.x) * smoothstep(0.0, 0.18, 1.0 - UV.x);
	float notch = 0.75 + 0.25 * step(0.5, fract(UV.y * 5.0 + 0.25 * step(0.5, UV.x)));
	ALBEDO = COLOR.rgb * edge * notch;
	ALPHA = 0.95;
}
