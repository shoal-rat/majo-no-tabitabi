shader_type spatial;
// A floe of ice on the water (systems/elements/floes.gd): clear and dark in the middle, crazed with white cracks, frost
// grown in from its rim, and the blue of old ice in its sides. UV.x: 0 in the middle, 1 at the rim and all the way down.
// It takes the light as the land does (key_light), and where it is clear and smooth the sky stands in it.
render_mode blend_mix, depth_draw_always, cull_back, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
varying vec3 q;               // m, in the floe's own frame
varying vec3 world_pos;
varying vec3 world_n;
varying float seed;

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i).x, hash2(i + vec2(1.0, 0.0)).x, f.x), mix(hash2(i + vec2(0.0, 1.0)).x, hash2(i + vec2(1.0, 1.0)).x, f.x), f.y);
}
// how far it is to the border between two cells
float border(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	float a = 8.0, b = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = vec2(float(x), float(y));
			float d = length(c + hash2(i + c) - f);
			if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
		}
	}
	return b - a;
}

void vertex() {
	q = VERTEX;
	seed = UV.y * 37.0;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 at = q.xz + seed;
	float rim = UV.x;
	vec3 n = normalize(world_n);
	float top = smoothstep(0.5, 0.85, n.y);
	float cloud = noise(at * 1.3) * 0.6 + noise(at * 3.7) * 0.4;
	float wide = fwidth(at.x) + fwidth(at.y);
	float crack = 1.0 - smoothstep(0.012, 0.03 + wide * 1.6, border(at * 0.95 + cloud * 0.35));
	crack *= 0.35 + 0.65 * cloud;
	float frost = smoothstep(0.50, 0.95, rim + (noise(at * 6.0) - 0.5) * 0.34 + (cloud - 0.5) * 0.22);
	frost = max(frost, 0.62 * smoothstep(0.50, 0.68, noise(at * 0.75 + 5.0) + (noise(at * 7.0) - 0.5) * 0.22));      // blown over it
	float white = clamp(max(crack * 0.75, frost), 0.0, 1.0) * top;
	vec3 ice = mix(vec3(0.20, 0.50, 0.66), vec3(0.55, 0.80, 0.90), cloud);
	vec3 flank = mix(vec3(0.12, 0.42, 0.62), vec3(0.60, 0.86, 0.95), smoothstep(-0.35, 0.28, q.y));
	ALBEDO = mix(mix(flank, ice, top), vec3(0.95, 0.98, 1.0), white);
	vec3 v = normalize(world_pos - INV_VIEW_MATRIX[3].xyz);
	vec3 skin = normalize(n + vec3(noise(at * 2.3) - 0.5, 0.0, noise(at * 2.3 + 9.0) - 0.5) * 0.09);
	vec3 up = reflect(v, skin);
	up.y = abs(up.y);
	float shine = 0.05 + 0.95 * pow(1.0 - clamp(dot(-v, skin), 0.0, 1.0), 4.0);
	EMISSION = mv_dome(normalize(up)) * shine * (1.0 - 0.8 * white) * 0.8;
	ALBEDO *= 1.0 - 0.7 * shine * (1.0 - white);
	ROUGHNESS = 0.6;
	ALPHA = mix(0.93, 0.99, max(white, 1.0 - top));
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
		float key = smoothstep(-0.10, 0.30, front);          // light goes some way into it
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		DIFFUSE_LIGHT += (mv_ambient_at(n, key * ATTENUATION, 0.8, world_pos, INV_VIEW_MATRIX[3].xyz) + LIGHT_COLOR * (0.15 + 0.85 * key) * ATTENUATION) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0, dot(NORMAL, LIGHT) * 0.7 + 0.3) / PI;
	}
}
