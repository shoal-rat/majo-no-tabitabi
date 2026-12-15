shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://render/look.gdshaderinc"

uniform float clock;
uniform float above_grass;
uniform bool quiet = false;
varying vec3 tint;

void vertex() {
	float t = clock + mod(MODEL_MATRIX[3].x * 0.91, 4.7);
	float dist = length(MODELVIEW_MATRIX[3].xyz);
	tint = COLOR.rgb;
	if (UV.x > 3.5) {
		// The little moth makes a low pass over the gecko, then climbs.
		// It is depth tested and can never show through the house.
		VERTEX.y += UV.y * 0.0017;
		float beta = 0.43 + 0.85 * sin(27.5 * t);
		VERTEX.y += abs(VERTEX.x) * sin(beta);
		VERTEX.x *= cos(beta);
		VERTEX *= 1.0 + 1.45 * smoothstep(3.0, 14.0, dist);
		VERTEX += vec3((0.21 + 0.22 * smoothstep(2.5, 6.0, dist)) * sin(2.8 * t), above_grass + 0.235 + 0.124 * sin(2.1 * t), 0.322 + 0.05 * cos(1.33 * t));
		tint *= 1.42 + 0.59 * sin(4.0 * t);
		if (quiet) VERTEX = vec3(0.0);
	} else {
		// Flex only behind the hips. Hands and pads stay planted.
		float tip = smoothstep(0.086, 0.224, -VERTEX.z);
		VERTEX.x += tip * 0.049 * sin(3.0 * t + VERTEX.z * 12.0);
		VERTEX.y *= 1.0 + 0.036 * sin(4.3 * t);
		vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
		float light = smoothstep(-0.15, 0.10, dot(n, mv_sun_dir));
		vec3 warm = mix(vec3(0.66, 0.80, 0.91), vec3(1.10, 1.12, 1.02), light);
		tint *= warm * (1.0 - 0.47 * mv_sky.x - 0.26 * mv_sky.w);
	}
}

void fragment() {
	ALBEDO = OUTPUT_IS_SRGB ? pow(tint, vec3(1.0 / 2.2)) : tint;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
}
