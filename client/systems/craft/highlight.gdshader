shader_type spatial;
// The aimed-part glow (web prop highlight): a soft gold rim laid over the part's own material.
render_mode unshaded, blend_add, depth_draw_never, cull_back;
#include "res://render/additive.gdshaderinc"

uniform vec3 glow : source_color = vec3(1.0, 0.886, 0.627);
uniform float strength = 0.85;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float pulse = 0.75 + 0.25 * sin(TIME * 5.0);
	MV_ADD(glow * (0.12 + rim) * strength * pulse)
}
