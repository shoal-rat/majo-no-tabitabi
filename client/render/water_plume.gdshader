// The skimming broom's spray plume (systems/water/plume.gd; web src/world/water/wake-spray.js): camera-facing sprites
// drawn out along their flight relative to the camera. The small ones are beads with a tapering tail, the larger ones
// scraps of a torn sheet: a handful of drops flying together in a little mist. All take the hour's light, burn through
// when the sun stands behind them, and here and there a bead catches it. Per instance: origin = position, the basis' diagonal =
// (size m, alpha, seed), custom = (velocity, stretch s).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://render/colour_space.gdshaderinc"
#include "res://render/water_light.gdshaderinc"

uniform vec3 cam_vel = vec3(0.0);                       // the camera's own velocity (m/s)
uniform vec3 top_col = vec3(1.00, 1.03, 1.04);           // linear: the lit upper side, the thin lower one
uniform vec3 low_col = vec3(0.80, 0.90, 0.94);

varying vec2 v_uv;
varying float v_alpha;
varying float v_seed;
varying float v_sheet;                                   // 0 a bead .. 1 a scrap of the sheet
varying vec3 v_light;                                    // the light on it
varying float v_spark;                                   // this instant's glint
varying float v_solid;                                   // 1 drops can be told apart .. 0 mist

void vertex() {
	float size = MODEL_MATRIX[0].x;
	v_sheet = smoothstep(0.045, 0.075, size);
	v_solid = 1.0 - smoothstep(0.32, 0.42, size);
	v_seed = MODEL_MATRIX[2].z;
	vec4 mv = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	// a bead finer than a pixel is drawn a pixel wide and fainter, or a far plume flickers
	float least = -mv.z * 1.5 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y), thin = min(1.0, size / max(least, 1e-4));
	size = max(size, least);
	// beads in a thrown sheet are drawn out along their flight as the eye sees it
	vec2 sv = (VIEW_MATRIX * vec4(INSTANCE_CUSTOM.xyz - cam_vel, 0.0)).xy;
	float sl = length(sv);
	vec2 dir = sl > 1e-3 ? sv / sl : vec2(0.0, 1.0);
	mv.xy += (vec2(dir.y, -dir.x) * VERTEX.x + dir * VERTEX.y * (1.0 + INSTANCE_CUSTOM.w * sl)) * size;
	// the plume streams right past the lens: thin it out there instead of filling the frame
	v_alpha = MODEL_MATRIX[1].y * smoothstep(1.2, mix(3.6, 8.0, v_sheet), -mv.z) * thin;
	v_uv = VERTEX.xy;
	vec3 eye = normalize(MODEL_MATRIX[3].xyz - INV_VIEW_MATRIX[3].xyz);
	v_light = mv_drop_light(eye);
	v_spark = mv_drop_spark(eye, v_seed) * (1.0 - smoothstep(0.05, 0.10, size));
	POSITION = PROJECTION_MATRIX * mv;
}

// The drops of a scrap: two nets of cells laid across each other, a drop in every second cell, most of them small,
// thinning out toward the rim. Finer than a pixel they are only the share of it they cover.
float w_scrap(vec2 uv, float r) {
	float sum = 0.0, turn = v_seed * 6.283, step_px = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * uv * (2.3 + 1.7 * float(i)) + v_seed * vec2(17.0, 31.0), c = floor(q);
		vec3 h = fract(vec3(c.xyx) * vec3(0.1031, 0.1030, 0.0973) + v_seed + 0.37 * float(i));
		h += dot(h, h.yzx + 33.33);
		h = fract((h.xxy + h.yzz) * h.zyx);
		float rad = mix(0.07, 0.25, h.z * h.z * h.z);
		step_px = fwidth(q.x) + fwidth(q.y);
		sum = max(sum, (1.0 - smoothstep(rad * 0.5, rad + step_px * 0.3, length(q - c - 0.25 - 0.5 * h.xy))) * step(0.35 + 0.65 * r * r, fract(h.x * 7.3 + h.y * 3.1)));
		turn += 0.9;
	}
	return mix(sum, 0.10 * (1.0 - r), smoothstep(0.5, 1.4, step_px));
}

void fragment() {
	float r = length(v_uv);
	if (r > 1.0) discard;
	// a bead: round at the head, drawn out behind
	float bead = 1.0 - smoothstep(0.45, 1.0, length(vec2(v_uv.x / mix(0.30, 1.0, smoothstep(-1.0, 0.7, v_uv.y)), v_uv.y)));
	float veil = (1.0 - r) * (1.0 - r);
	float al = mix(bead, max(w_scrap(v_uv, r) * v_solid, veil * mix(0.85, 0.22, v_solid)), v_sheet) * v_alpha;
	if (al < 0.008) discard;
	vec3 c = mix(low_col, top_col, 0.5 + 0.5 * v_uv.y) * v_light + mv_sun_col * v_spark * (1.0 - smoothstep(0.0, 0.55, r));
	ALBEDO = mv_surface_out(c);
	ALPHA = clamp(al * (1.0 + v_spark), 0.0, 1.0);
}
