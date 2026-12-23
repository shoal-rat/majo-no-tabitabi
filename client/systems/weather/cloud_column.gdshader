// The survey of the clouds' shadows: for each texel of a square around the
// camera's sun foot, how much of the sun comes through the clouds, marched along the light (the Moon's by night) through
// the same solid the sky draws. r = the broad survey (span), g = the camera's neighbourhood at four times the linear
// resolution (the centre quarter), b / a = the rim of a clear opening in each: where the transmittance changes fast
// across the ground (per metre), the vapour bordering a gap scatters most. Drawn into a SubViewport by
// systems/weather/weather.gd only when the clouds, the light or the camera's cell move on.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#define MV_NO_CLOUD_SUN   // this pass draws the map the land reads
#include "res://render/look.gdshaderinc"
#define CLOUD_SURVEY
#include "res://systems/weather/cloud_density.gdshaderinc"

uniform vec4 box = vec4(0.0, 0.0, 0.0002, 0.0);   // the survey's corner x, z (m), 1 / span (1/m), on
uniform vec2 cell_m = vec2(13.3, 3.33);           // metres per texel: broad, near
uniform int steps = 9;

// The smooth body is enough for a shadow. The steps crowd toward the foot, where every cloud, however low, stands; how much
// of a step lies inside is read off the depth in its middle, so few steps leave neither dashes nor holes.
float survey_column(vec2 xz) {
	vec3 sun = mv_sun_dir.y >= 0.025 ? mv_sun_dir : mv_moon.xyz;   // by night the Moon's shadows
	vec3 p = vec3(xz.x, mv_cloud.y, xz.y), g;
	float way = mv_cloud_depth / max(0.055, sun.y), depth = 0.0, a = 0.0, h, q;
	for (int i = 0; i < 16; i++) {
		if (i >= steps) break;
		float b = float(i + 1) / float(steps);
		b *= b;
		float go = (b - a) * way;
		depth += go * clamp(0.5 + cloud_mass(p + sun * (0.5 * (a + b) * way), 1.0, g, h, q) / max(0.8 * go, 26.0), 0.0, 1.0);
		a = b;
	}
	return exp(-min(12.0, depth * cloud_shape.z * 0.016));
}

void fragment() {
	vec2 centre = box.xy + 0.5 / box.z;
	vec2 offset = (UV - 0.5) / box.z;
	vec2 tr = vec2(survey_column(centre + offset), survey_column(centre + offset * 0.25));
	vec2 dx = dFdx(tr) / cell_m, dy = dFdy(tr) / cell_m;
	vec2 rim = smoothstep(vec2(0.010), vec2(0.048), sqrt(dx * dx + dy * dy));
	COLOR = vec4(tr, rim);
}
