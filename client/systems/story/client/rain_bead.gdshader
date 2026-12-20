// Droplets are tapered solids, not camera cards. A second mesh handles
// hail and bounces. In both cases the moving sun catches the far edge.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://render/look.gdshaderinc"
uniform bool frozen = false;
varying float side;
void vertex() {
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	side = clamp(0.4*dot(n,mv_sun_dir)+0.35*n.y+0.5, 0.0, 1.0);
}
void fragment() {
	vec3 base = mix(vec3(0.19,0.45,0.75),vec3(0.96,1.0,1.0),side);
	if (frozen) base = mix(base,vec3(0.91,0.99,1.0),0.66);
	base *= 1.0 - 0.54*mv_sky.x - 0.23*mv_sky.w;
	ALBEDO = OUTPUT_IS_SRGB ? pow(base,vec3(1.0/2.2)) : base;
	FOG = mv_air(VERTEX,INV_VIEW_MATRIX,CAMERA_VISIBLE_LAYERS);
}
