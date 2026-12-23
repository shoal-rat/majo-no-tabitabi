// Lamp glass: the panes of the lanterns and the globes of the City of Magic's witch lights. By day milky glass with sky
// and street on it and a wick's worth of its own light; from dusk on it burns in its full colour, whitest at the heart.
// Look.world_material gives it to the bake's shared glow rows; systems/world/lamps.gd casts their light on the street.
shader_type spatial;
render_mode unshaded;

#include "res://render/look.gdshaderinc"

uniform vec3 glow = vec3(1.9, 1.3, 0.48);      // linear, over 1 = brighter than white paper

varying vec3 v_wp;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.z)) discard;
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), v = normalize(INV_VIEW_MATRIX[3].xyz - v_wp);
	float face = clamp(dot(n, v), 0.0, 1.0), rim = (1.0 - face) * (1.0 - face);
	float lit = smoothstep(0.06, 0.62, max(mv_sky.x, 0.8 * mv_sky.w) + 0.45 * mv_sky.y + 0.10 * mv_sky.z);
	vec3 hue = glow / max(glow.r, max(glow.g, glow.b));
	vec3 r = reflect(-v, n);
	vec3 around = mix(mv_hemi_gnd * 0.55, mix(mv_hor, mv_zen, smoothstep(0.0, 0.8, r.y)), smoothstep(-0.12, 0.10, r.y));
	vec3 glass = mix(hue, vec3(0.80), 0.42) * (0.16 + 0.34 * mv_hemi_sky) * (0.72 + 0.28 * n.y) + hue * 0.30 * face * face;
	glass = mix(glass, around, 0.10 + 0.55 * rim) + mv_sun_col * 0.22 * pow(max(dot(r, mv_sun_dir), 0.0), 90.0);
	vec3 flame = glow * mix(1.06, 0.62, rim) + vec3(0.22, 0.18, 0.12) * pow(face, 5.0);
	if (glow.b > glow.r) {
		// a witch light: a ball of glass with a wisp turning in it. q = the ball as she sees it, -1 .. 1
		vec3 right = normalize(vec3(v.z, 0.0, -v.x));
		vec2 q = vec2(dot(n, right), dot(n, cross(v, right)));
		float r2 = length(q), turn = atan(q.y, q.x) + 3.4 * r2 - 0.32 * mv_wind.w + 0.4 * (v_wp.x + v_wp.z);
		float arms = 0.5 + 0.5 * cos(2.0 * turn), arms2 = 0.5 + 0.5 * cos(3.0 * turn + 1.7 * r2 + 0.21 * mv_wind.w);
		float wisp = smoothstep(0.30, 0.95, (0.62 * arms + 0.38 * arms2) * smoothstep(1.0, 0.45, r2) + 0.55 * exp(-6.0 * r2 * r2));
		// by day the light of the street gathers in the lower half, the sky stands in a window at the upper left
		float pool = smoothstep(0.35, 0.92, r2) * smoothstep(0.25, -0.75, q.y + 0.25 * q.x);
		glass = mix(hue * vec3(0.20, 0.17, 0.22), hue * vec3(0.55, 0.60, 0.66), 0.55 * wisp + 0.45 * pool) * (0.35 + 0.95 * mv_hemi_sky);
		glass = mix(glass, around, 0.12 + 0.60 * rim) + mv_sun_col * hue * 0.07 * pool;
		vec2 w = (q - vec2(-0.40, 0.46)) * mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
		float pane = smoothstep(0.17, 0.12, abs(w.x) + 0.35 * w.y * w.y) * smoothstep(0.25, 0.20, abs(w.y));
		glass = mix(glass, 0.5 * (mv_hor + mv_zen) + 0.35, 0.75 * pane);
		flame = glow * mix(0.66, 1.10, wisp) * mix(1.0, 0.55, rim) + vec3(0.40, 0.30, 0.26) * wisp * wisp;
	}
	ALBEDO = mv_surface_out(mix(glass, flame, lit));
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
}
