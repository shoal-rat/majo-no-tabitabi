shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// render/terrain.gdshader for a tier with indirect light (Look.ground_shader): that goes by the depth pass's normals, so the
// painted ones are written there too.
#define TR_NORMAL
#include "res://render/terrain_body.gdshaderinc"
