shader_type spatial;
// The Tree Below's wood (systems/regions/silver_tree.gd): silver, smooth as a beech, its bark drawn out along the limbs in
// long pale folds; a cold sheen where it turns away from the eye, the water's moving light under its boughs, and at night a
// breath of light in the folds.
// COLOR: r how open to the sky, g how thick (1 the trunk), b the limb's own number.
render_mode depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform float awake = 0.0;                         // 1: its leaves have come back, the folds shine at night

varying vec3 v_wp;
varying vec3 v_n;
varying float v_open;
varying float v_play;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_open = COLOR.r;
}

vec4 on_wall(vec3 p, float side, vec2 m, float seed) {
	return mix(texture(look_noise, p.xy / m + seed), texture(look_noise, p.zy / m + seed + 0.31), side);
}

void fragment() {
	vec3 n = normalize(v_n);
	float dist = length(VERTEX), px = max(length(dFdx(v_wp)), length(dFdy(v_wp)));
	float side = smoothstep(0.36, 0.64, abs(n.x) / (abs(n.x) + abs(n.z) + 1e-4));
	float near_ = 1.0 - smoothstep(0.02, 0.10, px), mid_ = 1.0 - smoothstep(0.10, 0.5, px);
	vec4 fold = on_wall(v_wp, side, vec2(3.4, 21.0), COLOR.b), broad = on_wall(v_wp, side, vec2(13.0, 27.0), 0.4), fine = on_wall(v_wp, side, vec2(0.62, 1.9), 0.7);
	float deep = smoothstep(0.52, 0.34, fold.g) * smoothstep(0.02, 0.35, COLOR.g);
	vec3 c = mix(vec3(0.46, 0.53, 0.64), vec3(0.80, 0.84, 0.88), smoothstep(0.28, 0.72, 0.6 * broad.g + 0.4 * fold.r));
	c = mix(c, vec3(0.86, 0.80, 0.80), 0.30 * smoothstep(0.55, 0.75, broad.b));                       // a rosy patch where old bark came off
	c = mix(c, vec3(0.20, 0.24, 0.36), 0.62 * deep * mid_);
	c *= 1.0 + 0.16 * (fine.g - 0.5) * near_;
	c = mix(c, c * vec3(0.52, 0.56, 0.60), smoothstep(1.5, 0.1, v_wp.y + 0.9 * (broad.r - 0.5)));         // the tide's mark
	n = normalize(n + (fold.rgb - 0.5) * vec3(1.0, 0.15, 1.0) * 0.75 * mid_ * smoothstep(0.02, 0.30, COLOR.g) + (fine.rgb - 0.5) * 0.18 * near_);
	c *= mix(0.80, 1.0, COLOR.r);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_wp);
	float rim = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0), dark = clamp(mv_sky.x, 0.0, 1.0);
	EMISSION = mix(mv_hor, mv_zen, 0.5) * rim * 0.22 * mix(0.5, 1.0, COLOR.r);
	EMISSION += vec3(0.20, 0.52, 0.86) * dark * awake * (0.05 + 0.55 * deep) * (0.4 + 0.6 * broad.a);
	EMISSION += vec3(0.05, 0.09, 0.16) * dark * (0.25 + 0.5 * rim);
	float t = mv_wind.w;
	vec2 q = mix(v_wp.xy, v_wp.zy, side) * vec2(1.0, 0.62);
	float net = abs(texture(look_noise, q / 7.3 + vec2(t * 0.013, -t * 0.021)).r - texture(look_noise, q / 5.9 - vec2(t * 0.017, t * 0.012) + 0.5).g);
	v_play = mix(0.34, 0.75 * smoothstep(0.24, 0.0, net) + 0.10, near_ * 0.6 + mid_ * 0.4) * exp(-max(v_wp.y - 0.6, 0.0) / 15.0);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	AO_LIGHT_AFFECT = mv_ao_affect(ALBEDO, dist);
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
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
		float sun = mix(smoothstep(-0.10, 0.80, ndl), smoothstep(0.02, 0.22, ndl), 0.40) * sh;
		vec3 light = LIGHT_COLOR * sun;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		light += mv_ambient_at(nw, sun, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * mix(0.70, 1.10, v_open);
		light += LIGHT_COLOR * vec3(0.50, 0.58, 0.62) * v_play * (1.0 - 0.75 * sun) * mv_light.y;
		// silver: a soft streak along every limb
		float shine = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), 22.0);
		SPECULAR_LIGHT += LIGHT_COLOR * shine * 0.16 * sh * step(0.0, ndl);
		DIFFUSE_LIGHT += light / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
