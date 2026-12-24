// The shadow of a tiled roof (systems/world/still_shadow.gd): the tiles where toon.gdshader draws them, and no paint.
shader_type spatial;
render_mode unshaded;
#include "res://render/old_roof.gdshaderinc"

void vertex() {
	VERTEX.y += mv_sag((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}
