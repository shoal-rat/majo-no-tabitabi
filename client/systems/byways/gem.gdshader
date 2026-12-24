// A cut stone on the jeweller's tray: every facet has a light of its own and lets one from behind come through, the painted
// sky lies on the crown. What the elements leave on it: heat, wet, frost, dust, spark; gleam when it proves true, crack
// when it was glass.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.37, 0.52, 0.86);
uniform float heat = 0.0;
uniform float wet = 0.0;
uniform float frost = 0.0;
uniform float dust = 0.0;
uniform float spark = 0.0;
uniform float gleam = 0.0;
uniform float crack = 0.0;
varying vec3 at;
varying vec3 world_pos;

float grain(vec3 p) { return fract(sin(dot(p, vec3(12.9, 78.2, 37.7))) * 43758.5); }

void vertex() {
	at = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 v = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	float own = grain(floor(n * 5.0 + 0.5));
	float through = smoothstep(0.62, 1.0, fract(dot(at, vec3(21.0, 13.0, 25.0)) + 1.7 * n.x + 2.0 * dot(v, n)));
	vec3 c = tint * (0.45 + 0.60 * own) + tint * 0.60 * through;
	c = mix(c, vec3(0.90, 0.95, 1.0), frost * (0.45 + 0.45 * grain(floor(at * 130.0))));
	c = mix(c, vec3(0.42, 0.33, 0.24), dust * (0.62 + 0.25 * grain(floor(at * 170.0))));
	float vein = 0.0;
	for (int i = 0; i < 6; i++) {
		float a = 6.283 * grain(vec3(float(i), 1.0, 2.0));
		vec2 q = at.xz - 0.030 * vec2(grain(vec3(float(i), 3.0, 0.0)) - 0.5, grain(vec3(float(i), 0.0, 5.0)) - 0.5);
		vein += smoothstep(0.0030, 0.0008, abs(dot(q, vec2(cos(a), sin(a))) + 0.004 * sin(dot(q, vec2(-sin(a), cos(a))) * 190.0 + float(i))));
	}
	c = mix(c, mix(vec3(dot(c, vec3(0.33))) * 0.7, vec3(0.95), min(vein, 1.0)), crack);
	float dull = clamp(max(dust, max(0.6 * frost, 0.7 * crack)), 0.0, 1.0);
	vec3 r = reflect(-v, n);
	float f = (0.10 + 0.55 * pow(1.0 - max(0.0, dot(v, n)), 3.0)) * (1.0 + 0.8 * wet) * (1.0 - 0.85 * dull);
	ALBEDO = mv_surface_out(c * (1.0 - 0.22 * wet)) * (1.0 - f);
	EMISSION = mix(mv_hor, mv_zen, smoothstep(0.03, 0.62, r.y)) * f
		+ mv_sun_col * pow(max(0.0, dot(r, mv_sun_dir)), 60.0) * 0.35 * (1.0 - dull)
		+ vec3(1.0, 0.26, 0.05) * heat * (0.55 + 0.75 * own)
		+ vec3(0.60, 0.80, 1.0) * spark * (0.35 + 1.5 * through)
		+ tint * gleam * (1.0 - crack) * (0.35 + 1.5 * through);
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
		float front = clamp(dot(NORMAL, LIGHT) * 0.7 + 0.3, 0.0, 1.0);
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		DIFFUSE_LIGHT += (mv_ambient_at(n, front * ATTENUATION, 0.95, world_pos, INV_VIEW_MATRIX[3].xyz) + LIGHT_COLOR * front * ATTENUATION) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0, dot(NORMAL, LIGHT)) / PI;
	}
}
