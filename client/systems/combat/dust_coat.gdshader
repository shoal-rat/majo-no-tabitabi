// The shimmer on a foe dusted with moth scales (stock.gd scales(), tricks.gd 洒粉): four-pointed glints that sit on it, turn
// round it slowly and blink one after another. UV = corner of the glint, UV2 = (its moment, its size). `on` 0..1 lays it on.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://render/local.gdshaderinc"

MV_LOCAL float on = 0.0;
varying float glint;
varying float hue;

void vertex() {
	float t = TIME * (0.55 + 0.3 * UV2.x) + UV2.x * 17.0;
	float turn = TIME * 0.35;
	vec3 at = VERTEX;
	at.xz = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * at.xz;
	at.y -= 0.06 * fract(t);                                // each sinks a little while it shines
	glint = pow(sin(fract(t) * PI), 2.0) * on;
	hue = fract(UV2.x * 5.0);
	vec4 eye = MODELVIEW_MATRIX * vec4(at, 1.0);
	eye.xy += (UV * 2.0 - 1.0) * UV2.y * (0.45 + 0.55 * glint);
	eye.z += 0.12;
	POSITION = PROJECTION_MATRIX * eye;
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float star = 1.0 - (sqrt(p.x) + sqrt(p.y));
	float body = smoothstep(0.0, 0.10, star);
	vec3 c = mix(vec3(0.95, 0.44, 1.0), vec3(1.0, 0.78, 0.45), step(0.6, hue));
	c = mix(c, vec3(1.0, 0.96, 1.0), smoothstep(0.12, 0.45, star));
	ALBEDO = c * body * glint * 1.5;
	ALPHA = body * glint * 0.9;
}
