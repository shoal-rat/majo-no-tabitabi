// Water in small amounts that lies still: the hollow that kept a rain, a bed that drank too much, earth that is only
// damp. `tone` is its colour (a: how much it hides), `mirror` how much of the painted sky lies on it.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, depth_draw_never;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform vec4 tone : source_color = vec4(0.13, 0.36, 0.42, 0.9);
uniform float mirror = 1.0;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = mv_wind.w;
	vec2 ring = vec2(sin(world_pos.x * 4.3 + 0.9 * t + sin(world_pos.z * 3.1 + t * 0.7)), cos(world_pos.z * 4.9 - 0.8 * t + sin(world_pos.x * 2.7 - t * 0.5)));
	vec3 n = normalize(vec3(ring.x * 0.028, 1.0, ring.y * 0.028));
	vec3 v = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	vec3 r = reflect(-v, n);
	float f = (0.06 + 0.80 * pow(1.0 - max(0.0, dot(v, n)), 2.6)) * mirror;
	vec3 sky = mix(mv_hor, mv_zen, smoothstep(0.03, 0.62, r.y));
	float glint = pow(max(0.0, dot(r, mv_sun_dir)), 420.0) * mirror;
	ALBEDO = mv_surface_out(tone.rgb) * (1.0 - f);
	EMISSION = sky * f + mv_sun_col * glint * 0.6;
	ALPHA = clamp(tone.a + f, 0.0, 1.0);
	ROUGHNESS = 1.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float front = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		DIFFUSE_LIGHT += (mv_ambient_at(n, front * ATTENUATION, 0.95, world_pos, INV_VIEW_MATRIX[3].xyz) + LIGHT_COLOR * front * ATTENUATION) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0, dot(NORMAL, LIGHT)) / PI;
	}
}
