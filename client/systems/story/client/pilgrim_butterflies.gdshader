shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Geometry is built flat. UV.x selects thorax, rim, wing or eyespot.
// Custom x carries the wing beat in simulation time, y the colour morph.
// Both renderers see the same coloured cells, including in forest shade.
varying vec3 tint;

void vertex() {
	float beat = INSTANCE_CUSTOM.x * 2.0 - 1.0;
	if (UV.x > 0.5) {
		float angle = 0.34 + 0.94 * beat;
		float x = VERTEX.x;
		// A slight delay in the hindwings, a bowed leading edge.
		angle -= 0.12 * smoothstep(0.0, 0.06, VERTEX.z);
		VERTEX.y += abs(x) * sin(angle) + 1.5 * x * x;
		VERTEX.x = x * cos(angle);
	}
	float dist = length(MODELVIEW_MATRIX[3].xyz);
	VERTEX *= mix(1.0, 1.55, smoothstep(6.0, 22.0, dist));
	vec3 dyed = INSTANCE_CUSTOM.y > 0.75 ? vec3(1.0, 0.40, 0.13) :
			(INSTANCE_CUSTOM.y > 0.25 ? vec3(1.0, 0.76, 0.07) : vec3(0.20, 0.81, 1.0));
	tint = COLOR.rgb;
	if (UV.x > 1.5 && UV.x < 2.5) {
		tint = dyed * mix(0.58, 1.16, UV.y) + mix(vec3(0.01), vec3(0.18), UV.y * UV.y);
	}
	if (UV.x > 2.5) {
		tint *= 1.0 + 0.5 * INSTANCE_CUSTOM.z;
	}
	tint *= (1.0 + 0.08 * beat + 0.1 * INSTANCE_CUSTOM.z);
}

void fragment() {
	ALBEDO = OUTPUT_IS_SRGB ? pow(tint, vec3(1.0 / 2.2)) : tint;
}
