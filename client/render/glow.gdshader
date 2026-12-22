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
	ALBEDO = mv_surface_out(mix(glass, flame, lit));
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
}
