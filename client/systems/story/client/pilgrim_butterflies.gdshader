shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Geometry is built flat. UV.x selects thorax, rim, wing or eyespot.
// Custom x carries the wing beat in simulation time, y the colour morph.
// Both renderers see the same coloured cells, including in forest shade.
varying vec3 tint;

void vertex() {
	float beat = INSTANCE_CUSTOM.x * 2.0 - 1.0;
	if (UV.x > 0.5) {
		float x = VERTEX.x;
		float span = min(1.0, abs(x) * 8.26);
		// The root initiates the stroke. The softer outer fan bends
		// through it, and the hindwing opens a little later.
		float angle = 0.32 + (0.98 - 0.18 * span) * beat;
		angle -= 0.17 * smoothstep(-0.02, 0.06, VERTEX.z);
		float bow = 0.0065 * sin(3.14159 * span);
		VERTEX.y += abs(x) * sin(angle) + bow * cos(angle);
		VERTEX.x = x * cos(angle) - sign(x) * bow * sin(angle);
	}
	float dist = length(MODELVIEW_MATRIX[3].xyz);
	float away = smoothstep(6.0, 19.0, dist);
	VERTEX *= mix(1.0, 1.68, away);
	vec3 dyed = INSTANCE_CUSTOM.y > 0.75 ? vec3(1.0, 0.40, 0.13) :
			(INSTANCE_CUSTOM.y > 0.25 ? vec3(1.0, 0.76, 0.07) : vec3(0.20, 0.81, 1.0));
	tint = COLOR.rgb;
	if (UV.x > 1.5 && UV.x < 2.5) {
		tint = dyed * mix(0.53, 1.24, UV.y) + mix(vec3(0.01), vec3(0.21), UV.y * UV.y);
		// Pearl flash comes and goes as the two scales change angle.
		float pearl = pow(max(0.0, 1.0 - abs(beat - 0.14)), 3.0);
		tint += vec3(0.22, 0.31, 0.33) * pearl * UV.y;
	} else if (UV.x > 0.5 && UV.x < 1.5) {
		// A sub-pixel black border used to erase most of the colour.
		tint = mix(tint, dyed * 0.77 + vec3(0.095), away);
	}
	if (UV.x > 2.5) {
		tint *= 1.0 + 0.5 * INSTANCE_CUSTOM.z;
	}
	tint *= (1.0 + 0.08 * beat + 0.1 * INSTANCE_CUSTOM.z);
}

void fragment() {
	ALBEDO = OUTPUT_IS_SRGB ? pow(tint, vec3(1.0 / 2.2)) : tint;
}
