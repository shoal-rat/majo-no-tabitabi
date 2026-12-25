// A cloud one can walk up to: light goes in at the sun's side and comes out softly all round, a bright edge when the sun
// stands behind it, the sky's own colour underneath. It breathes a little.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform float breath = 0.018;
varying vec3 world_pos;
varying vec3 pigment;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * breath * sin(mv_wind.w * 1.4 + VERTEX.x * 4.0 + VERTEX.z * 3.0);
	world_pos = p;
	pigment = COLOR.rgb;
}

void fragment() {
	ALBEDO = mv_surface_out(pigment);
	ROUGHNESS = 1.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, vec3(0.0));
	FOG = vec4(0.0);
#endif
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float in_wool = clamp(dot(NORMAL, LIGHT) * 0.62 + 0.38, 0.0, 1.0);
		float band = mix(in_wool, smoothstep(0.22, 0.70, in_wool), 0.55);
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0) * clamp(dot(-VIEW, LIGHT), 0.0, 1.0);
		float sun = mix(0.35, 1.0, ATTENUATION);
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		DIFFUSE_LIGHT += (mv_ambient_at(n, band * ATTENUATION, 0.75, world_pos, INV_VIEW_MATRIX[3].xyz) * 1.12 + LIGHT_COLOR * (band + 0.8 * rim) * sun) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * clamp(dot(NORMAL, LIGHT) * 0.6 + 0.4, 0.0, 1.0) / PI;
	}
}
