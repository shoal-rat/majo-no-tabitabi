shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// The ground close by: the whole of render/terrain_body.gdshaderinc. What lies farther off wears render/terrain_far.gdshader.
#include "res://render/terrain_body.gdshaderinc"
