// The trees in the sun's shadow maps (systems/world/grove.gd, the two shade tiers): only where a card stands. The meshes and
// their figures: systems/world/tree_kit.gd, _cut_cards().

#include "res://render/look.gdshaderinc"
#include "res://render/botanical_lod.gdshaderinc"
#include "res://render/crown_place.gdshaderinc"

uniform float crown_top = 8.0;            // the crown's upper edge (model)
uniform vec4 ball = vec4(0.0, 0.0, 0.0, 1e6);      // the middle and radius of the whole body (model): botanical_unseen()
uniform int season_kind = 2;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	if (dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz) < 1e-5 || botanical_unseen(MODEL_MATRIX, ball, VIEW_MATRIX, PROJECTION_MATRIX)) {   // felled, or not in this map
		VERTEX = vec3(0.0);
	} else {
		float sc = length(MODEL_MATRIX[1].xyz), number = CUSTOM0.z, keep = 1.0;
		int solid = UV.x > -0.5 ? 0 : UV.x > -1.5 ? 1 : 2;
		if (season_kind > 1 && mv_season.x > 0.001) {
			int winter = crown_winter(season_kind, solid, number, crown_bare(season_kind, mv_season_at(org.xz).x * mv_season.x, crown_hash(org.xz)));
			if (winter == 1) keep = 0.0;
#ifdef LEAVES
			else if (winter == 2) UV = (fract(UV * 4.0) + vec2(1.0, 1.0)) * 0.25;
#else
			else if (winter == 2) keep = 0.45;   // twigs cover a fifth of what leaves do
#endif
		}
		if (solid == 0 && sun_well((MODEL_MATRIX * vec4(CUSTOM1.w > 3.5 ? CUSTOM1.xyz + NORMAL : VERTEX, 1.0)).xyz, sc, look_noise)) keep = 0.0;
		vec3 at, side;
		vec3 wp = crown_corner(VERTEX, NORMAL, UV2, CUSTOM1, number, solid, keep, crown_top, season_kind,
			MODEL_MATRIX, sc, INV_VIEW_MATRIX, CAMERA_POSITION_WORLD, true, at, side);
		VERTEX = (VIEW_MATRIX * vec4(wp + botanical_sway(org, at.y, sc), 1.0)).xyz;
	}
}
