shader_type spatial;
// x brightness, y approaching contact, z seconds since the last tie.
// A contracting blue clasp denotes a possible joint. A gold ring opens
// on release and leaves a much smaller glint on the actual knot.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://render/additive.gdshaderinc"

varying vec3 cue;

void vertex() {
	cue = INSTANCE_CUSTOM.xyz;
	float burst = 1.0 - smoothstep(0.1, 0.60, cue.z);
	float factor = 1.0 + 1.0 * cue.y + 1.4 * burst;
	VERTEX.xy *= factor * clamp(length(MODELVIEW_MATRIX[3].xyz) * 0.10, 0.83, 1.65);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001);
	float c4 = pow(abs(cos(a * 2.0)), 13.0);
	float edge = 0.139 + 0.80 * c4 + 0.21 * pow(abs(cos(a * 4.0)), 8.0) * (1.0 - c4);
	float star = 1.0 - smoothstep(edge * 0.42, edge, r);
	float haze = exp(-r * r * 9.0);
	float alive = 1.0 - smoothstep(0.05, 0.57, cue.z);
	float radius = mix(0.94 - 0.63 * alive, 0.52 - 0.14 * cue.x, cue.y);
	float ring = 1.0 - smoothstep(0.007, 0.078, abs(r - radius));
	float cuts = smoothstep(0.17, 0.54, abs(sin(a * 2.0)));
	vec3 hue = mix(vec3(1.0, 0.52, 0.11), vec3(0.11, 0.91, 0.95), cue.y);
	MV_ADD(vec3(1.0, 0.95, 0.73) * star * cue.x + hue * (haze * 0.6 * cue.x + ring * (0.90 * alive + 0.92 * cuts * cue.y)))
}
