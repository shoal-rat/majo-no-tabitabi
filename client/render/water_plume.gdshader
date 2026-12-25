// The skimming broom's spray plume (systems/water/plume.gd; web src/world/water/wake-spray.js): camera-facing sprites
// drawn out along their flight relative to the camera. The small ones are beads with a tapering tail, the larger ones
// scraps of a torn sheet, streaked along their flight, that open and break up as they age, the largest the mist. All
// take the hour's light, burn through when the sun stands behind them, and here and there a bead catches it. Per instance:
// origin = position, the basis' diagonal = (size m, alpha, seed), beside it age 0..1 and the water's height under it,
// custom = (velocity, stretch s; 0 = mist).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://render/colour_space.gdshaderinc"
#include "res://render/water_light.gdshaderinc"

uniform vec3 cam_vel = vec3(0.0);                       // the camera's own velocity (m/s)
uniform vec3 top_col = vec3(1.14, 1.20, 1.22);           // linear: the lit upper side, the thin lower one
uniform vec3 low_col = vec3(0.70, 0.94, 1.02);

varying vec2 v_uv;
varying float v_alpha;
varying float v_seed;
varying float v_sheet;                                   // 0 a bead .. 1 a scrap of the sheet
varying vec3 v_light;                                    // the light on it
varying float v_spark;                                   // this instant's glint
varying float v_solid;                                   // 1 water, 0 mist
varying float v_high;                                    // m above the water
varying float v_age;                                     // 0 thrown .. 1 gone
varying vec2 v_up;                                       // the way up in the sprite's own frame

void vertex() {
	float size = MODEL_MATRIX[0].x;
	v_sheet = smoothstep(0.045, 0.075, size);
	v_solid = step(0.001, INSTANCE_CUSTOM.w);
	v_seed = MODEL_MATRIX[2].z;
	v_age = MODEL_MATRIX[1].x;
	vec4 mv = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	// a bead finer than a pixel is drawn a pixel wide and fainter, or a far plume flickers
	float least = -mv.z * 1.5 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y), thin = min(1.0, size / max(least, 1e-4));
	size = max(size, least);
	// beads in a thrown sheet are drawn out along their flight as the eye sees it
	vec2 sv = (VIEW_MATRIX * vec4(INSTANCE_CUSTOM.xyz - cam_vel, 0.0)).xy;
	float sl = length(sv);
	vec2 dir = sl > 1e-3 ? sv / sl : vec2(0.0, 1.0);
	v_up = vec2(-dir.x, dir.y);
	vec2 off = (vec2(dir.y, -dir.x) * VERTEX.x + dir * VERTEX.y * (1.0 + INSTANCE_CUSTOM.w * sl)) * size;
	mv.xy += off;
	v_high = MODEL_MATRIX[3].y - MODEL_MATRIX[2].x + (INV_VIEW_MATRIX * vec4(off, 0.0, 0.0)).y;
	// the plume streams right past the lens: thin it out there instead of filling the frame
	v_alpha = MODEL_MATRIX[1].y * smoothstep(1.2, mix(3.6, 8.0, v_sheet), -mv.z) * thin;
	v_uv = VERTEX.xy;
	vec3 eye = normalize(MODEL_MATRIX[3].xyz - INV_VIEW_MATRIX[3].xyz);
	v_light = mv_drop_light(eye);
	v_spark = mv_drop_spark(eye, v_seed) * (1.0 - smoothstep(0.05, 0.10, size));
	POSITION = PROJECTION_MATRIX * mv;
}

float w_noise(vec2 p) {
	vec2 c = floor(p), f = p - c;
	f = f * f * (3.0 - 2.0 * f);
	vec4 x = fract(vec4(c.x, c.x + 1.0, c.x, c.x + 1.0) * 0.1031), y = fract(vec4(c.yy, c.yy + 1.0) * 0.1030);
	vec4 d = x * (y + 33.33) + y * (x + 33.33);
	vec4 h = fract((x + y + d * 2.0) * (x * 1.7 + d));
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

// A scrap of a torn sheet: how thick the water stands, 0 at its edge. Streaks drawn along its flight (+y) and bent a
// little, thinnest at the rim; with age the thin parts open and it breaks up.
float w_scrap(vec2 uv) {
	float x = uv.x + (fract(v_seed * 9.7) - 0.5) * 1.2 * uv.y * uv.y;
	float n = w_noise(vec2(x * 5.0, uv.y * 1.3) + v_seed * vec2(137.0, 91.0)) * 0.55 + w_noise(vec2(x * 13.0, uv.y * 3.6) + v_seed * vec2(71.0, 213.0)) * 0.45;
	return n + (1.0 - x * x * 3.3 - uv.y * uv.y) * 0.6 - 0.72 - 0.4 * v_age;
}

// The drops that fly along with it.
float w_drops(vec2 uv) {
	float s = 0.0;
	for (int i = 0; i < 6; i++) {
		vec3 h = fract(vec3(v_seed * 7.13 + float(i) * 0.618034, v_seed * 13.7 + float(i) * 0.754878, v_seed * 29.3 + float(i) * 0.569840));
		vec2 d = uv - (h.xy - 0.5) * vec2(1.0 + 0.5 * v_age, 1.6);
		float rad = mix(0.03, 0.10, h.z * h.z);
		s = max(s, 1.0 - smoothstep(rad * 0.5, rad, length(d * vec2(1.0, 0.7))));
	}
	return s;
}

void fragment() {
	float r = length(v_uv);
	if (r > 1.0) discard;
	// a bead: round at the head, drawn out behind
	float bead = 1.0 - smoothstep(0.45, 1.0, length(vec2(v_uv.x / mix(0.30, 1.0, smoothstep(-1.0, 0.7, v_uv.y)), v_uv.y)));
	float al = bead, core = 0.0;
	if (v_sheet > 0.01) {
		// drawn in too few pixels to be told apart it is only the share of them it covers
		float f = w_scrap(v_uv), wide = fwidth(v_uv.x) + fwidth(v_uv.y);
		core = smoothstep(0.05, 0.45, f);
		float water = max(smoothstep(0.0, 0.04 + 0.7 * wide, f) * mix(0.68, 0.97, core), 0.9 * w_drops(v_uv));
		water = mix(water, 0.45 * (1.0 - r * r), smoothstep(0.25, 0.6, wide));
		al = mix(bead, mix(0.85 * (1.0 - r) * (1.0 - r), water, v_solid), v_sheet);
	}
	al *= v_alpha * mix(1.0, smoothstep(-0.02, 0.16, v_high), v_sheet);       // it rises out of the water, it is not cut off by it
	if (al < 0.008) discard;
	vec3 c = mix(low_col, top_col, clamp(0.4 + 0.5 * dot(v_uv, v_up) + 0.45 * core, 0.0, 1.0)) * v_light + mv_sun_col * v_spark * (1.0 - smoothstep(0.0, 0.55, r));
	ALBEDO = mv_surface_out(c);
	ALPHA = clamp(al * (1.0 + v_spark), 0.0, 1.0);
}
