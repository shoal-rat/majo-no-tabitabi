shader_type spatial;
// The giant rushes of the Lampwick Fen (systems/regions/places/lampwick_fen.gd): leafless stems, waxy, finely ribbed, a
// brown sheath at the foot, near the top the rind split and the white pith bare. A lit one burns with a cold flame at its
// tip, and the light runs down inside the pith and shows through the rind.
// COLOR.rgb its own colour. UV.x which rush, UV.y how far up its stem (0 foot, 1 tip). UV2.x round the stem 0..1,
// UV2.y 0 rind, 1 pith, 2 seed lantern.
render_mode depth_draw_opaque, cull_disabled, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/rush_sway.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform float lit[11];
varying vec3 world_pos;
varying float burn;

void vertex() {
	int i = int(UV.x + 0.5);
	burn = lit[i];
	VERTEX.xz += rush_sway(UV.x, UV.y);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float dist = length(VERTEX), t = UV.y;
	float pith = step(0.5, UV2.y) * step(UV2.y, 1.5), husk = step(1.5, UV2.y);
	float rib = UV2.x * 34.0, wr = fwidth(rib), ribs = 1.0 - smoothstep(0.25, 0.7, wr);
	float groove = abs(fract(rib) - 0.5) * 2.0;                                   // 1 on the ridge between two grooves
	float long_ = texture(look_noise, vec2(UV2.x * 0.6 + UV.x * 0.31, t * 1.7)).r;
	vec3 col = COLOR.rgb;
	col *= mix(1.0, 0.80 + 0.30 * groove, ribs * (1.0 - husk) * (1.0 - 0.5 * pith)) * (0.88 + 0.26 * long_);
	// the light in the pith: bright at the tip, faint half way down, slow waves going down in it
	float night = clamp(mv_sky.x + 0.55 * mv_sky.y, 0.0, 1.0);
	float wave = 0.84 + 0.16 * sin(t * 24.0 + mv_wind.w * 1.1 + UV.x * 1.9);
	float inside = burn * exp(-(1.0 - t) * 4.2) * wave;
	vec3 cold = mix(vec3(0.16, 0.62, 0.86), vec3(0.62, 0.98, 1.0), smoothstep(0.72, 1.0, t));
	EMISSION = cold * inside * (pith * (0.35 + 2.6 * night) + (1.0 - pith) * (0.04 + 0.62 * night) * mix(1.0, 0.45 + 0.75 * (1.0 - groove), ribs));
	EMISSION += husk * burn * vec3(0.60, 0.95, 0.88) * (0.05 + 0.85 * night) * (0.7 + 0.3 * sin(mv_wind.w * 0.9 + UV2.x * 40.0));
	ALBEDO = col;
	ROUGHNESS = 0.7;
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
		float key = smoothstep(-0.05, 0.14, front);
		float band = 0.05 + 0.45 * key + 0.50 * smoothstep(0.34, 0.86, front);
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		// wax: one narrow light along the stem, and some sun that comes through from behind
		float shine = smoothstep(0.955, 0.985, dot(NORMAL, normalize(LIGHT + VIEW))) * 0.30;
		float through = max(0.0, -front) * 0.22;
		DIFFUSE_LIGHT += (mv_ambient_at(n, key * ATTENUATION, 0.95, world_pos, INV_VIEW_MATRIX[3].xyz) + LIGHT_COLOR * (band + shine + through) * ATTENUATION) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0, dot(NORMAL, LIGHT)) / PI;
	}
}
