// Depth only. Use the same four lobes and transforms as the distant
// crowns. The thin stem still casts when the winter canopy sheds.
shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/cast_gate.gdshaderinc"

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	if (mv_cast.z < 0.0 || !mv_crown_cast(foot.xz) || mv_cast_skip(MODEL_MATRIX, PROJECTION_MATRIX)) {
		VERTEX = vec3(0.0);
	} else if (UV.x > 0.5) {
		float cover = UV.x > 1.5 ? 0.89 : 0.96;
		if (mv_season.x > 0.001 && UV.x > 1.5) {
			float weight = mv_season_at(foot.xz).x * mv_season.x;
			float th = fract(sin(dot(foot.xz, vec2(12.9898, 78.233))) * 43758.5453);
			cover *= 1.0 - 0.85 * clamp((weight - th * 0.35) * 3.0, 0.0, 1.0);
		}
		VERTEX.xz *= cover;
	}
}
