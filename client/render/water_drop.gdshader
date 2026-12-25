// A bead of water in the air (systems/water drops and splash): clear in its middle, the sky round its rim, the light
// behind it gathered into a spark. Low-poly spheres, so the rim comes from the facing, not from the shape.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
#include "res://render/colour_space.gdshaderinc"
#include "res://render/water_light.gdshaderinc"

varying vec3 v_light;
varying float v_spark;

void vertex() {
	vec3 eye = normalize(MODEL_MATRIX[3].xyz - INV_VIEW_MATRIX[3].xyz);
	v_light = mv_drop_light(eye);
	v_spark = mv_drop_spark(eye, fract(float(INSTANCE_ID) * 0.618034));
}

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim = 1.0 - face;
	vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 c = v_light * mix(vec3(0.72, 0.86, 0.92), vec3(1.02, 1.05, 1.06), clamp(up.y * 0.5 + 0.5, 0.0, 1.0));
	ALBEDO = mv_surface_out(c + mv_sun_col * v_spark * face * face * 1.2);
	ALPHA = clamp(0.50 + 0.42 * rim + v_spark, 0.0, 0.96);
}
