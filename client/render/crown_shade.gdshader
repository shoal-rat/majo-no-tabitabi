// A tree's shade near by: its leaves let the sun through where they are painted open.
shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform;

#define LEAVES
#include "res://render/crown_shade.gdshaderinc"

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable, hint_default_white;

void fragment() {
	ALPHA = UV.x < -0.5 ? 1.0 : texture(atlas, UV).a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;   // crown_body.gdshaderinc, cut.x + cut.y
}
