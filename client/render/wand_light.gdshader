// Gold and aquamarine filaments, followed by a few turning flecks.
// Hand-local geometry, driven only by the actual reveal, including reversals.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"
#include "res://render/local.gdshaderinc"
MV_LOCAL float unfold = 0.0;
varying vec4 tint;

void vertex() {
	float phase = sin(PI * unfold);
	float a = unfold * 5.1;
	vec3 p = VERTEX;
	if (COLOR.r < 0.5) {
		float u = UV.x;
		float t = u * 5.6 + a + COLOR.g * PI;
		float bell = sin(PI * u);
		float r = 0.007 + (0.018 + 0.016 * (1.0 - unfold)) * bell;
		vec3 radial = vec3(cos(t), 0.0, sin(t));
		p = radial * (r + (UV.y - 0.5) * 0.008 * bell);
		p.y = (u - 0.70) * (0.112 + phase * 0.052) + (UV.y - 0.5) * 0.004 * bell;
		tint = vec4(mix(vec3(3.1, 1.57, 0.44), vec3(0.62, 2.1, 2.4), COLOR.g), phase * bell);
	} else {
		float s = COLOR.g;
		float t = s * 39.8 + a * (0.5 + s);
		float k = 0.5 + 0.5 * sin(s * 83.0 - 8.5 * unfold);
		float r = s < 0.01 ? 0.0 : (0.018 + 0.067 * s) * phase;
		p *= (s < 0.01 ? 0.020 : 0.004 + 0.008 * k) * phase;
		p += vec3(r * cos(t), r * sin(t * 2.1), r * sin(t));
		tint = vec4(mix(vec3(3.8, 2.8, 1.1), vec3(1.05, 2.8, 3.3), step(0.6, s)), phase * (0.46 + 0.54 * k));
	}
	VERTEX = p;
}

void fragment() {
	if (mv_cast_cut(VERTEX, FRAGCOORD.xy, NODE_POSITION_WORLD, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS, PROJECTION_MATRIX[3][3], true)) discard;
	ALBEDO = mv_surface_out(tint.rgb);
	ALPHA = tint.a;
}
