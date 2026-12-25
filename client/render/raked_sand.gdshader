shader_type spatial;
// Black sand raked like a dry garden (systems/regions/places/ink_cove.gd): furrows a hand apart run along the shore and
// close in rings round what stands or lies in it. Vertex alpha = how much of it lies there; at its rim it thins out grain
// by grain. Splinters of glass in it catch the light as one walks by.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform vec4 thing[6];                      // x, z, half its side if it is square, its radius (m)
uniform float rings[6];                     // how far the rings round it go (m)
uniform int things = 0;
uniform vec4 field = vec4(0.0, 0.0, 8.0, 0.16);   // the middle (x, z), how far it is raked, a furrow's width (m)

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
	vec2 xz = world_pos.xz;
	float dist = length(VERTEX), close = 1.0 - smoothstep(6.0, 26.0, dist);
	float broad = speck(xz * 2.3) * 0.6 + speck(xz * 7.0 + 31.0) * 0.4, fine = speck(xz * 61.0);

	// the rake's way: along the shore, but round a thing in its rings
	float u = xz.y + 0.55 * sin(xz.x * 0.31), best = 1.0, on = 1.0;
	vec2 way = normalize(vec2(0.17 * cos(xz.x * 0.31), 1.0));
	for (int i = 0; i < things; i++) {
		vec2 q = xz - thing[i].xy, o = max(abs(q) - thing[i].z, 0.0);
		float d = length(o) - thing[i].w, share = d / rings[i];
		if (share < best) {
			best = share;
			u = d;
			way = sign(q) * o / max(length(o), 1e-3);
			on = step(0.0, d);
		}
	}
	float furrow = field.w, px = (length(dFdx(xz)) + length(dFdy(xz))) * 0.5 / furrow;
	float raked = on * (1.0 - smoothstep(field.z * 0.72, field.z, length(xz - field.xy) + (broad - 0.5) * 1.6)) * (1.0 - smoothstep(0.22, 0.6, px));
	float turn = TAU * (u / furrow + (speck(xz * 3.1) - 0.5) * 0.10);
	vec3 wn = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	wn = normalize(wn + vec3(way.x, 0.0, way.y) * sin(turn) * 0.62 * raked);
	NORMAL = normalize(mat3(VIEW_MATRIX) * wn);

	float a = COLOR.a;
	ALPHA = smoothstep(0.10, 0.62, a + (broad - 0.5) * 0.55 * (1.0 - a) + (fine - 0.5) * 0.35 * close * (1.0 - a));
	vec3 c = COLOR.rgb * (0.90 + 0.16 * broad + 0.22 * (fine - 0.5) * close);
	c *= 1.0 + raked * 0.42 * cos(turn);                    // the ridges dry pale
	vec2 cell = floor(xz * 74.0);
	float h = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 eye = normalize(world_pos - INV_VIEW_MATRIX[3].xyz);
	float glint = step(0.988, h) * pow(max(0.0, sin(dot(eye, vec3(19.0, 31.0, 23.0)) * 2.2 + h * 900.0)), 14.0) * (1.0 - smoothstep(2.0, 12.0, dist));
	ALBEDO = c;
	EMISSION = mv_sun_col * glint * 0.55 * mv_light.y + mv_hemi_sky * glint * 0.12;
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
