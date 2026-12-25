shader_type spatial;
// The canvas of the sand sledges of the White Combs, and the ribbons on the poles of their courses
// (systems/regions/sand_sail.gd, systems/regions/places/white_combs.gd). The sun shines through both.
// The sail: UV x from the mast (0) to the leech (1), y from the foot to the head; the instance's fill says how full it
// stands and to which side (-1..1). A ribbon: UV x from 2 (tied) to 3 (its free end), y across; INSTANCE_CUSTOM x a phase
// of its own, y its length (m); COLOR its colour. It lies on the wind.
render_mode world_vertex_coords, cull_disabled, depth_draw_opaque, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 canvas = vec3(0.875, 0.800, 0.655);
uniform vec3 band = vec3(0.700, 0.115, 0.075);
uniform vec3 band_b = vec3(0.035, 0.235, 0.430);
instance uniform float fill = 0.6;

varying vec3 v_wp;
varying float v_fold;

void vertex() {
	float t = mv_wind.w;
	vec3 n = NORMAL;
	v_fold = 0.0;
	if (UV.x > 1.5) {
		float u = UV.x - 2.0, ph = INSTANCE_CUSTOM.x * 6.2832, at = u * INSTANCE_CUSTOM.y;
		vec3 o = MODEL_MATRIX[3].xyz, w3 = vec3(mv_wind.x, 0.0, mv_wind.y);
		vec3 f = normalize(w3 * (0.35 + 1.1 * mv_wind.z) + vec3(0.0, -0.42, 0.0)), s = normalize(cross(f, vec3(0.0, 1.0, 0.0)));
		float wave = sin(at * 3.1 - t * 6.0 + ph) * 0.13 + sin(at * 6.3 - t * 9.4 + ph * 2.0) * 0.045, k = u * (1.4 - 0.4 * u);
		VERTEX = o + f * at + s * wave * k + vec3(0.0, sin(at * 2.2 - t * 4.7 + ph * 3.0) * 0.10 * k, 0.0)
			+ normalize(vec3(0.0, 1.0, 0.0) + s * 0.5 * sin(at * 2.6 - t * 5.0 + ph)) * (UV.y - 0.5) * 0.15 * (1.0 - 0.35 * u);
		n = normalize(s + f * cos(at * 3.1 - t * 6.0 + ph) * 0.35);
		v_fold = wave * 0.5;
	} else {
		float u = UV.x, v = UV.y, full = abs(fill), side = fill < 0.0 ? -1.0 : 1.0;
		float belly = sin(PI * pow(u, 0.78)) * pow(max(sin(PI * clamp(0.06 + 0.9 * v, 0.0, 1.0)), 0.0), 0.6);
		float slack = 1.0 - full;
		float shake = (0.018 + 0.10 * slack) * u * u * sin(t * (9.0 + 8.0 * slack) + v * 9.0 - u * 5.0);
		vec3 out_ = normalize(MODEL_MATRIX[0].xyz);
		VERTEX += out_ * side * (belly * (0.10 + 0.42 * full) + shake);
		n = normalize(NORMAL + normalize(MODEL_MATRIX[2].xyz) * side * cos(PI * pow(max(u, 0.02), 0.78)) * 0.75 * full - normalize(MODEL_MATRIX[1].xyz) * side * cos(PI * v) * 0.25 * full);
		v_fold = shake;
	}
	NORMAL = n;
	v_wp = VERTEX;
}

void fragment() {
	vec3 c = COLOR.rgb;
	float dist = length(VERTEX);
	vec4 nz = texture(look_noise, vec2(UV.x * 0.8, UV.y * 1.1) + v_wp.xz * 0.0);
	if (UV.x > 1.5) {
		c *= 0.92 + 0.16 * nz.g;
	} else {
		// cloths sewn side by side, a broad band of madder and a narrow one of blue across them, patches at the corners
		float aa = fwidth(UV.y) + 1e-4, seam = abs(fract(UV.y * 7.0 + 0.12 * UV.x) - 0.5), wide = fwidth(UV.y * 7.0) + 1e-4;
		float slope = UV.y + 0.10 * UV.x;
		c = canvas * (0.93 + 0.14 * nz.g);
		c = mix(c, band * (0.90 + 0.25 * nz.b), smoothstep(0.40 - aa, 0.40 + aa, slope) * smoothstep(0.62 + aa, 0.62 - aa, slope));
		c = mix(c, band_b * (0.90 + 0.25 * nz.b), smoothstep(0.66 - aa, 0.66 + aa, slope) * smoothstep(0.71 + aa, 0.71 - aa, slope));
		c *= 1.0 - 0.20 * smoothstep(0.47 - wide, 0.49, seam) * (1.0 - smoothstep(0.2, 0.6, wide));
		float corner = min(min(length(UV * vec2(1.0, 2.0)), length((UV - vec2(0.0, 1.0)) * vec2(1.0, 2.0))), length((UV - vec2(1.0, 0.0)) * vec2(1.0, 2.0)));
		c *= 1.0 - 0.12 * smoothstep(0.24, 0.23, corner);
		c *= 1.0 - 0.10 * smoothstep(0.975, 0.985, max(UV.x, 1.0 - UV.x));
		c *= mix(1.0, 0.95 + 0.10 * step(0.5, fract(UV.y * 150.0)), 1.0 - smoothstep(1.5, 4.5, dist));
	}
	c *= 1.0 + 1.2 * v_fold;
	ALBEDO = c;
	ROUGHNESS = 1.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, vec3(0.0));
	FOG = vec4(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float front = smoothstep(-0.05, 0.7, ndl), through = smoothstep(0.0, 0.8, -ndl);
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		vec3 lit = LIGHT_COLOR * sh * (front + through * (0.32 + 0.95 * ALBEDO));
		vec3 glow = mv_ambient_at(n, front, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * mix(vec3(1.0), vec3(1.4, 1.24, 1.04), (1.0 - front) * mv_light.y);
		DIFFUSE_LIGHT += (lit + glow) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * (0.35 + 0.65 * abs(ndl)) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
