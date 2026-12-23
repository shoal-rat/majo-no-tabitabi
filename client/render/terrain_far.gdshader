shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// The ground from the distance on where its fine detail has faded away (systems/world/ground_skin.gd): the same body without it.
#define TR_FAR
#include "res://render/terrain_body.gdshaderinc"
