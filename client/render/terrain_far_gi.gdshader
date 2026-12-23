shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// render/terrain_far.gdshader for a tier with indirect light (render/terrain_gi.gdshader).
#define TR_FAR
#define TR_NORMAL
#include "res://render/terrain_body.gdshaderinc"
