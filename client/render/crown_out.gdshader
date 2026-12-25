// The crowns beyond the reach of the sun's shadow maps (render/crown_body.gdshaderinc, systems/world/grove.gd).
shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, alpha_to_coverage;

#define CROWN_OUT
#include "res://render/crown_body.gdshaderinc"
