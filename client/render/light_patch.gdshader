shader_type spatial;
// Coloured light on the ground (the panes of the west cove). Vertex colour = its colour, UV across one pane: soft at the
// edges, softer the further it has travelled (UV2.x, metres). It lives by the sun: gone behind clouds and after dusk.
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://render/additive.gdshaderinc"
#include "res://render/look.gdshaderinc"

void fragment() {
	float soft = clamp(0.05 + UV2.x * 0.022, 0.05, 0.42);
	float e = smoothstep(0.0, soft, UV.x) * smoothstep(0.0, soft, 1.0 - UV.x) * smoothstep(0.0, soft, UV.y) * smoothstep(0.0, soft, 1.0 - UV.y);
	float ripple = 0.92 + 0.08 * sin(mv_wind.w * 1.7 + UV.x * 9.0) * sin(mv_wind.w * 1.1 + UV.y * 7.0);
	MV_ADD(COLOR.rgb * mv_sun_col * mv_light.y * e * ripple * COLOR.a)
}
