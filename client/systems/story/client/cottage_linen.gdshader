// Cloth pinned at the top. The dry hem lifts in gusts, the saturated
// portions hang heavy. In the yard the loose sheet only stirs at the fold.
shader_type spatial;
render_mode cull_disabled, unshaded;
#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"
uniform float soak = 0.0;
uniform float gust = 0.0;
uniform vec3 walker = vec3(50.0);
uniform bool fallen = false;
varying vec3 tint;
varying float overlap;

void vertex() {
	vec3 v = VERTEX;
	float edge = UV.y;
	float t = TIME * 2.56 + v.x * 2.1;
	float wave = sin(t) * 0.54 + 0.19 * sin(1.7 * t + v.y) + 0.27 * sin(t * 0.38 + v.z);
	float weight = 1.0 - soak * 0.78;
	overlap = 0.0;
	if (fallen) {
		v.y += edge * (0.014 + 0.036 * (0.5 + wave) + 0.15 * gust);
	} else {
		// Gather under the pins instead of passing through her head. The
		// same distance field applies to every row, including the border.
		vec2 delta = vec2(v.x - walker.x, walker.z);
		float lift = (1.0 - smoothstep(0.30, 0.87, length(delta)))
			* smoothstep(-1.6, -0.5, walker.y) * (1.0 - smoothstep(2.42, 3.04, walker.y));
		float k = edge * edge;
		float arc = (wave * (0.16 + 0.13 * mv_wind.z) + 0.21 * mv_wind.x + gust * 0.83) * weight;
		v.z += (arc + 0.17 * sin(11.0 * v.x + t * 0.8) * lift) * k;
		v.y += 0.40 * arc * arc * k + max(0.0, 2.25 - v.y) * lift;
		overlap = lift * smoothstep(0.35, 0.85, walker.y);
	}
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float shade = 0.67 + 0.22 * abs(dot(n, mv_sun_dir)) + 0.09 * n.y;
	float ink = smoothstep(0.0, 0.35, soak - 0.36 * (1.0 - edge));
	tint = COLOR.rgb * mix(vec3(0.96, 1.01, 1.05), vec3(0.43, 0.60, 0.76), ink * 0.63 + soak * 0.37);
	tint *= shade * (1.0 - 0.55 * mv_sky.x - 0.25 * mv_sky.w);
	VERTEX = v;
}

void fragment() {
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.z)) discard;
	if (overlap > 0.02 && overlap > fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.005838))))) discard;
	if (!fallen && mv_leaf_cut(VERTEX, FRAGCOORD.xy, CAMERA_VISIBLE_LAYERS)) discard;
	ALBEDO = OUTPUT_IS_SRGB ? pow(tint, vec3(1.0 / 2.2)) : tint;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
}
