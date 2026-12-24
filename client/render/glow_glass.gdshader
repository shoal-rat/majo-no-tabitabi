// The lit globes and little flames of the bake (world.gd; materials.json rows that glow: unlit, not tone mapped).
shader_type spatial;
render_mode unshaded, shadows_disabled;
#include "res://render/colour_space.gdshaderinc"
#include "res://render/glow_glass.gdshaderinc"

uniform vec3 glow = vec3(0.28, 1.08, 1.34);

void fragment() {
	ALBEDO = mv_surface_out(mv_glow_glass(glow, NORMAL, VIEW));
}
