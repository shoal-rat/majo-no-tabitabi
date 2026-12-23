// A pillar of fire (stock.gd pillar_mat()): an open drum round a candle that has burnt down (guardian_moves.gd 烛阵). Flat bands
// of colour cut out of the air: gold where the fire is thick, orange round it, a dark red edge and inside, torn into tongues that
// climb and twist. `up` 0..1 it shoots out of the ground, `gone` 0..1 it is eaten away from the foot.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://render/local.gdshaderinc"

MV_LOCAL float up = 0.0;
MV_LOCAL float gone = 0.0;
MV_LOCAL float seed = 0.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
varying vec3 away;       // out of the drum, in view space (NORMAL is turned round on the inner side)

void vertex() {
	float h = UV.y;
	float a = UV.x * TAU;
	// a foot, a waist, a crown that closes
	float r = mix(1.20, 0.78, smoothstep(0.0, 0.25, h)) + 0.24 * smoothstep(0.25, 0.60, h);
	r *= 1.0 - 0.75 * smoothstep(0.60, 1.0, h);
	float turn = h * 1.3 + TIME * 2.0;
	r *= 1.0 + 0.12 * sin(a * 3.0 + turn * 2.0 + seed) + 0.05 * sin(a * 5.0 - TIME * 9.0 + h * 7.0);
	vec2 out_ = vec2(sin(a + turn), cos(a + turn));
	VERTEX.xz = out_ * r;
	VERTEX.x += sin(TIME * 7.0 + h * 4.0 + seed) * 0.16 * h;
	NORMAL = vec3(out_.x, 0.0, out_.y);
	away = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	float h = UV.y;
	float bend = 0.05 * sin(UV.x * TAU * 2.0 + h * 5.0 - TIME * 6.0 + seed);
	float big = textureLod(look_noise, vec2(UV.x * 2.0 + seed, h * 0.50 - TIME * 1.05), 0.0).r;       // one level: the drum is wrung, its facets must not show
	float small = textureLod(look_noise, vec2(UV.x * 4.0 + bend - seed, h * 0.95 - TIME * 1.75), 0.0).r;
	float n = big * 0.62 + small * 0.38;
	// how much fire there is: full at the foot, tongues at the top, less where it is eaten away
	float k = n * 0.95 + 0.62 - 1.02 * pow(h, 1.7) - 1.35 * gone * (1.0 - 0.40 * h);
	k -= smoothstep(up * 1.3 - 0.25, up * 1.3, h);
	if (k < 0.5) {
		discard;
	}
	float side = dot(normalize(away), normalize(VIEW));
	float face = abs(side);       // thick through the middle, thin at the silhouette
	float hot = 0.62 * face + 0.95 * n + 0.10 * (1.0 - h) + 0.9 * min(k - 0.5, 0.25) - 0.30 * gone - 0.30 * (1.0 - up) - 0.55 * smoothstep(0.02, -0.06, side);
	vec3 c = mix(vec3(0.34, 0.012, 0.004), vec3(0.94, 0.105, 0.006), smoothstep(0.66, 0.68, hot));
	c = mix(c, vec3(1.12, 0.33, 0.020), smoothstep(1.06, 1.08, hot));
	c = mix(c, vec3(1.25, 0.70, 0.13), smoothstep(1.40, 1.42, hot));
	ALBEDO = c;
}
