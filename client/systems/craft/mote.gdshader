shader_type spatial;
// A small soft sparkle facing the camera (rewind motes, gathering light, fallback bursts). Instance colour = tint
// × brightness; alpha = fade.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://render/additive.gdshaderinc"

varying vec4 tint;

void vertex() {
	tint = COLOR;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX[0] *= length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX[1] *= length(MODEL_MATRIX[1].xyz);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float cross = exp(-abs(p.x) * 14.0) * exp(-abs(p.y) * 2.2) + exp(-abs(p.y) * 14.0) * exp(-abs(p.x) * 2.2);
	float core = exp(-r * r * 12.0);
	float halo = exp(-r * r * 3.0) * 0.3;
	MV_ADD(tint.rgb * (core * 1.4 + cross * 0.6 + halo) * tint.a)
}
