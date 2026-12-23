shader_type spatial;
// Leaves of the Tree Below (systems/regions/silver_tree.gd spray): in the water it stands in full summer (shine 0); once
// every figure is in the sky the tree over the water wears leaves of light at night (shine 1).
// COLOR: r the leaf's own number, g 0 at the stalk .. 1 at the tip, b how far out in its spray. INSTANCE_CUSTOM.x a number of its own.
render_mode cull_disabled, depth_draw_opaque, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform float open = 1.0;                          // 0 buds .. 1 in full leaf
uniform float shine = 0.0;

varying vec3 v_wp;
varying float v_own;
varying float v_out;

void vertex() {
	vec3 heart = MODEL_MATRIX[3].xyz;
	float t = mv_wind.w, own = INSTANCE_CUSTOM.x;
	float grown = smoothstep(own * 0.6, own * 0.6 + 0.4, open);
	VERTEX *= mix(0.02, 1.0, grown);
	float gust = 0.5 + 0.5 * sin(t * 0.9 + dot(heart.xz, vec2(0.061, 0.037)));
	VERTEX += (vec3(sin(t * 2.7 + COLOR.r * 40.0 + own * 9.0), 0.6 * cos(t * 2.1 + COLOR.r * 23.0), sin(t * 2.3 + own * 17.0)) * 0.10 * COLOR.g + vec3(mv_wind.x, 0.0, mv_wind.y) * 0.25 * gust) * mv_wind.z;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_own = fract(COLOR.r + own * 3.7);
	v_out = COLOR.b;
}

void fragment() {
	float dist = length(VERTEX), dark = clamp(mv_sky.x, 0.0, 1.0);
	float high = smoothstep(18.0, 72.0, v_wp.y);
	vec3 c = mix(vec3(0.030, 0.165, 0.060), vec3(0.330, 0.560, 0.085), clamp(0.15 + 0.45 * high + 0.35 * v_out + 0.35 * (v_own - 0.5), 0.0, 1.0));
	c = mix(c, vec3(0.62, 0.66, 0.14), 0.45 * smoothstep(0.72, 1.0, v_own) * v_out);
	c *= mix(0.72, 1.12, COLOR.g);
	vec3 glow = mix(vec3(0.24, 0.72, 1.05), vec3(1.10, 0.86, 0.46), smoothstep(0.35, 0.85, v_own)) * (0.45 + 0.55 * v_out) * (0.55 + 0.75 * COLOR.g);
	float breath = 0.80 + 0.20 * sin(mv_wind.w * 0.8 + v_own * 30.0 + v_wp.y * 0.05);
	ALBEDO = c * (1.0 - shine);
	EMISSION = c * 0.10 * mix(mv_hor, mv_zen, 0.4) * (1.0 - shine) + glow * shine * breath * 0.95;
	if (shine > 0.5 && dark * open < 0.03) discard;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	AO_LIGHT_AFFECT = 0.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
	FOG.a *= 1.0 - 0.6 * shine;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float sun = smoothstep(-0.25, 0.75, ndl) * sh;
		vec3 light = LIGHT_COLOR * sun;
		light += LIGHT_COLOR * vec3(0.55, 0.75, 0.20) * pow(clamp(dot(VIEW, -LIGHT) * 0.5 + 0.5, 0.0, 1.0), 3.0) * 0.8 * sh;      // the sun through the leaves
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		light += mv_ambient_at(nw, sun, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * mix(0.65, 1.1, v_out);
		DIFFUSE_LIGHT += light / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.6 + 0.4, 0.0, 1.0) / PI;
	}
}
