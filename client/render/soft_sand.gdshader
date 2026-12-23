shader_type spatial;
// Loose coloured sand lying on the beach (systems/regions/places/downs_cove.gd): lit as the painted things are, its edge
// thinning out over the ground grain by grain. Vertex alpha = how much of it lies there.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

varying vec3 world_pos;

float speck(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(52.9829 * fract(vec4(i.x, i.x + 1.0, i.x, i.x + 1.0) * 0.06711 + vec4(i.y, i.y, i.y + 1.0, i.y + 1.0) * 0.00584));
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float close = 1.0 - smoothstep(6.0, 26.0, length(VERTEX));
	float broad = speck(world_pos.xz * 2.3) * 0.6 + speck(world_pos.xz * 7.0 + 31.0) * 0.4;
	float fine = speck(world_pos.xz * 61.0);
	float a = COLOR.a;
	ALPHA = smoothstep(0.10, 0.62, a + (broad - 0.5) * 0.55 * (1.0 - a) + (fine - 0.5) * 0.35 * close * (1.0 - a));
	ALBEDO = COLOR.rgb * (0.95 + 0.10 * broad + 0.10 * (fine - 0.5) * close);
	ROUGHNESS = 0.95;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float front = dot(NORMAL, LIGHT);
		float key = smoothstep(-0.15, 0.18, front);
		float band = 0.09 + 0.42 * key + 0.49 * smoothstep(0.36, 0.95, front);
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		DIFFUSE_LIGHT += (mv_ambient_at(n, key * ATTENUATION, 0.95, world_pos, INV_VIEW_MATRIX[3].xyz) + LIGHT_COLOR * band * ATTENUATION) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0, dot(NORMAL, LIGHT)) / PI;
	}
}
