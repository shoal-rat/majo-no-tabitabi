// The glass jar is small and only present briefly. Colour the edge instead
// of fetching the framebuffer. The opaque lip and lid live on separate meshes.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://render/look.gdshaderinc"

void fragment() {
	vec3 n = normalize(NORMAL);
	float rim = pow(1.0 - abs(dot(VIEW, n)), 2.0);
	float flash = smoothstep(0.975, 0.995, abs(dot(n, normalize(vec3(0.34, 0.02, 0.94)))));
	vec3 dye = mix(vec3(0.09, 0.48, 0.61), vec3(0.72, 0.94, 1.0), max(rim, flash));
	dye *= (1.0 - 0.68 * mv_sky.x - 0.32 * mv_sky.w);
	ALBEDO = OUTPUT_IS_SRGB ? pow(dye, vec3(1.0 / 2.2)) : dye;
	ALPHA = 0.095 + 0.48 * max(rim, flash);
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
}
