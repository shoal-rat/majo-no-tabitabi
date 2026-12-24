// The moss on Mossback's shoulders (stock.gd moss()): soft cushions, a few flowers. Its crowns light up when it mends him;
// burnt or frozen it falls in and turns the colour of straw.
shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;

#include "res://systems/life/small_lit.gdshaderinc"
#include "res://render/local.gdshaderinc"

MV_LOCAL float pulse = 0.0;               // 1 as it mends .. 0
MV_LOCAL float dry = 0.0;                 // 0 green .. 1 dead

varying vec3 tone;
varying float crown;
varying float bloom;
varying vec3 lp;

void vertex() {
	tone = COLOR.rgb;
	crown = UV.x;
	bloom = UV.y;
	VERTEX += NORMAL * (0.05 * pulse * crown - 0.09 * dry * crown);
	lp = VERTEX;
	v_col = vec3(0.0);
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	if (bloom > 0.5 && dry > 0.25) {
		discard;
	}
	float tuft = texture(look_noise, lp.xz * 1.9 + lp.y * vec2(1.3, 0.9)).r;
	float fine = texture(look_noise, lp.zx * 7.3 + lp.y * vec2(4.1, 3.3)).r;
	vec3 c = tone * mix(0.70 + 0.62 * tuft * (0.55 + 0.75 * fine), 1.0, bloom);
	vec3 straw = vec3(dot(c, vec3(0.35, 0.55, 0.10))) * vec3(1.05, 0.84, 0.52) + vec3(0.025, 0.015, 0.0);
	ALBEDO = mv_surface_out(mix(c, straw, dry));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	EMISSION = mv_surface_out(vec3(0.42, 1.0, 0.30) * pulse * (0.18 + 1.15 * crown * crown) * (1.0 - dry));
}
