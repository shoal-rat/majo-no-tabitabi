// Round 20's sea of mist over the Pillar Bay (systems/world/landforms.gd, docs/systems/map-design.md): a few stacked
// translucent layers, banks drifting with the wind, densest round the tower feet (feet: a density map of the bay the
// landforms write at load), torn open between so the turquoise water shows through. Never a sheet: each layer caps
// its opacity, the lower ones are denser, and the mist thins out round the eye so flying through it stays clear.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert;
#include "res://render/depth.gdshaderinc"

#include "res://render/look.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D feet : filter_linear, repeat_disable;
uniform vec4 rect = vec4(0.0, 0.0, 0.001, 0.001);   // the feet map: x0, z0, 1 / width, 1 / depth
uniform float layer = 0.0;                           // 0 lowest .. 1 highest
uniform float strength = 0.3;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 xz = wp.xz;
	float t = mv_look.w;
	vec2 drift = mv_wind.xy * (0.5 + 0.5 * mv_wind.z) * t * 0.9 + vec2(t * 0.3, t * 0.11);
	float n1 = mv_fbm4(look_noise, (xz + drift) / 230.0 + layer * 0.37);
	float n2 = mv_fbm4(look_noise, (xz - drift * 0.7) / 61.0 + layer * 0.71);
	vec2 fu = (xz - rect.xy) * rect.zw;
	float f = texture(feet, fu).r;
	float inside = texture(feet, fu).g;
	// r21: banks with clear water between them (fewer, more distinct), not a veil over the whole bay
	float bank = smoothstep(0.61 - 0.2 * f, 0.74 - 0.14 * f, n1 * 0.72 + n2 * 0.38 + f * 0.16);
	// Long banks run between spires, with breaks where water and
	// footsteps remain visible. The upper threads have the longest drift.
	float thread = mv_fbm4(look_noise, (xz + 1.6 * drift) * vec2(0.004, 0.016) + 0.28 * layer);
	float streamer = smoothstep(0.48, 0.62, thread + 0.12 * f + 0.1 * (n2 - 0.5));
	float dens = max(bank * (0.13 + 0.87 * f), streamer * (0.39 + 0.43 * f)) * inside * strength;
	float dist = length(VERTEX);
	dens *= smoothstep(20.0, 120.0, dist);
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mv_clip_depth(depth), 1.0);
	vp.xyz /= vp.w;
	dens *= clamp((VERTEX.z - vp.z) / 10.0, 0.0, 1.0);
	ALBEDO = mix(vec3(0.53, 0.79, 0.94), vec3(0.9, 0.95, 0.99), n2);   // r21: a cool grey-blue, never paper white
	ALPHA = clamp(dens, 0.0, 0.38);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR * (0.44 + 0.3 * ATTENUATION) / PI;
	}
}
