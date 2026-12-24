// A tree's shade farther off: figures as large as its leaves, without a look at the picture. A shadow map draws what drops no
// pixels at a fraction of the price, and through its soft edge nobody can tell the two apart from there.
shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform;

#include "res://render/crown_shade.gdshaderinc"
