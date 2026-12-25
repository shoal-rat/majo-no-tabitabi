shader_type spatial;
// Stand-in ground flames (tests and captures while magic is not merged): a flickering tongue facing the camera.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://render/additive.gdshaderinc"

varying vec4 tint;
varying float seed;

void vertex() {
	tint = COLOR;
	seed = MODEL_MATRIX[3].x * 1.7 + MODEL_MATRIX[3].z * 2.3;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], vec4(0.0, 1.0, 0.0, 0.0), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX[0] *= length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX[1] *= length(MODEL_MATRIX[1].xyz);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float t = TIME * 7.0 + seed;
	float sway = sin(p.y * 5.0 - t) * 0.12 * p.y + sin(t * 0.7) * 0.05 * p.y;
	float w = max(0.002, pow(1.0 - p.y, 0.8) * (0.62 + 0.1 * sin(t * 1.3)) * smoothstep(0.0, 0.18, p.y + 0.02));
	float body = smoothstep(w, w * 0.35, abs(p.x - sway)) * smoothstep(0.98, 0.7, p.y);
	float core = smoothstep(w * 0.55, 0.0, abs(p.x - sway)) * smoothstep(0.75, 0.1, p.y);
	vec3 col = mix(vec3(0.95, 0.22, 0.03), vec3(1.0, 0.62, 0.16), core);
	MV_ADD(col * (body * 0.85 + core * 0.75) * tint.rgb * tint.a)
}
