shader_type spatial;
// Additive glow (the ring gates' gold halo, web MeshBasicMaterial AdditiveBlending, vertex colours): colour × vertex
// colour × glow × the per-instance strength (web STR × (active ? 1 : 0.15) + pulse × 2).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://render/additive.gdshaderinc"
uniform vec4 color : source_color = vec4(1.0);
uniform float glow = 1.0;
uniform float alpha = 1.0;
uniform float use_vc = 1.0;
#include "res://render/local.gdshaderinc"
MV_LOCAL float strength = 1.0;

void fragment() {
	vec3 c = color.rgb * mix(vec3(1.0), COLOR.rgb, use_vc);
	MV_ADD(c * glow * strength * alpha)
}
