shader_type spatial;
render_mode unshaded;
// The ground past the end of the sun's shadow maps (systems/world/ground_skin.gd): the far ground, which works its light out
// itself. No shadow is to be looked up there, and the engine's loops over the lights cost it a third of its time.
#define TR_FAR
#define TR_OUT
#include "res://render/terrain_body.gdshaderinc"
