shader_type spatial;
// The Thousand-Ring (systems/regions/places/thousand_ring.gd): a living hollow tree a house could stand in. The bark is the
// wood's own (tools/look/gen-bark.mjs), so it stands among its kin; its openings are cut here, so their rims are round;
// moss lies on what looks up. When the light of the moss has been brought to it, light climbs in the furrows between its
// ribs and small lamps wake in the moss, by night brighter than by day.
// UV: tiles of the bark. UV2.x: 0 a limb or a root, 1 the outside of the bole, 2 the wall of the room. COLOR: r moss, g how
// much of the sky a point sees, b how deep it lies between two ribs, a height over the floor / 80 m.
render_mode diffuse_lambert, specular_disabled, cull_back;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform sampler2DArray bark : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform float layer = 4.0;
uniform vec3 bark_col = vec3(0.150, 0.066, 0.036);
uniform vec3 heart_col = vec3(0.300, 0.168, 0.088);         // the wood inside
uniform vec3 axis = vec3(0.0);                              // its middle, the floor's height
uniform vec4 hole[3];                                       // which way it looks (rad), its middle over the floor, half its width, half its height (m)
uniform vec2 lit = vec2(0.0);                               // how high the light has climbed (0..1.2), how strong it is

varying vec3 v_wp;
varying vec3 v_n;
varying float v_sky;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_sky = COLOR.g;
}

void fragment() {
	bool room = UV2.x > 1.5;
	if (UV2.x > 0.5) {
		vec2 o = v_wp.xz - axis.xz;
		float r = length(o), a = atan(o.y, o.x);
		for (int i = 0; i < 3; i++) {
			float d = a - hole[i].x;
			d -= TAU * round(d / TAU);
			vec2 q = vec2(d * r / hole[i].z, (v_wp.y - axis.y - hole[i].y) / hole[i].w);
			if (dot(q, q) < 1.0) discard;
		}
	}
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.y) || mv_drowned(v_wp.y, CAMERA_VISIBLE_LAYERS)) discard;
	float dist = length(VERTEX), near = 1.0 - smoothstep(20.0, 55.0, dist);
	vec3 b = texture(bark, vec3(UV, layer)).rgb;
	if (near > 0.01) {
		const float DX = 2.5 / 512.0;
		vec2 slope = vec2(texture(bark, vec3(UV + vec2(DX, 0.0), layer)).g, texture(bark, vec3(UV + vec2(0.0, DX), layer)).g) - b.g;
		vec3 px = dFdx(VERTEX), py = dFdy(VERTEX), s = cross(py, NORMAL), t = cross(NORMAL, px);
		vec2 ux = dFdx(UV), uy = dFdy(UV);
		vec3 T = s * ux.x + t * uy.x, B = s * ux.y + t * uy.y;
		float k = inversesqrt(max(max(dot(T, T), dot(B, B)), 1e-12));
		NORMAL = normalize(NORMAL - (T * slope.x + B * slope.y) * k * near * (room ? 1.5 : 2.8));
	}
	vec3 p = v_wp * vec3(0.21, 0.09, 0.21);
	float drift = texture(look_noise, p.xz + p.y * vec2(0.31, 0.77)).r, fleck = texture(look_noise, UV * vec2(0.41, 0.52)).g, grain = texture(look_noise, UV * vec2(2.3, 2.9)).b;
	vec3 base = room ? heart_col : bark_col;
	vec3 c = base * mix(vec3(0.82, 0.90, 1.08), vec3(1.18, 1.05, 0.90), smoothstep(0.36, 0.64, drift));
	vec2 fall = UV * (room ? vec2(1.3, 0.055) : vec2(1.7, 0.17));
	float streak = texture(look_noise, fall).g * 0.62 + texture(look_noise, fall * vec2(2.7, 2.1)).b * 0.38;
	if (room) {   // the grain of the heart: broad bands, fine fibres between them, a dark check here and there
		float fibre = texture(look_noise, UV * vec2(5.3, 0.075)).r, check = texture(look_noise, UV * vec2(2.9, 0.062) + 0.31).b;
		c *= mix(vec3(0.80, 0.76, 0.73), vec3(1.17, 1.15, 1.12), smoothstep(0.30, 0.70, streak));
		c *= 0.89 + 0.22 * smoothstep(0.30, 0.72, fibre);
		c *= 1.0 - 0.34 * (1.0 - smoothstep(0.25, 0.36, check));
		b = vec3(0.86, 0.5, 1.0);
	}
	c *= mix(vec3(0.46, 0.44, 0.52), vec3(1.26, 1.18, 1.08), smoothstep(0.26, 0.98, b.r));
	c = mix(base * 0.22, c, smoothstep(0.0, 0.9, b.b)) * (1.0 - 0.45 * COLOR.b);
	c = mix(c, vec3(mv_lum(c)) * vec3(1.05, 1.02, 0.98), (room ? 0.0 : 0.30) * smoothstep(0.2, 0.7, COLOR.a));   // weathered higher up
	// moss: in cushions, deep in their folds and light on their crowns; it leaves the furrows dark and the ribs' backs bare
	float cushion = smoothstep(0.34, 0.66, 0.62 * texture(look_noise, UV * vec2(1.15, 0.80)).r + 0.38 * fleck);
	float m = smoothstep(0.44, 0.80, COLOR.r * 0.80 + (streak - 0.5) * 0.85 + (fleck - 0.5) * 0.30 + (cushion - 0.5) * 0.30 + (drift - 0.5) * 0.50 + v_n.y * 0.24 + 0.06);
	vec3 green = mix(vec3(0.026, 0.074, 0.026), vec3(0.106, 0.176, 0.040), clamp(0.12 + 0.62 * cushion + 0.34 * v_n.y + 0.5 * (grain - 0.5), 0.0, 1.0));
	green *= (0.80 + 0.30 * b.r) * mix(0.40, 1.0, smoothstep(0.10, 0.75, b.b));
	c = mix(c, green, m * 0.88);
	ALBEDO = c;

	// the light of the moss
	float night = clamp(mv_sky.x + 0.5 * mv_sky.y, 0.0, 1.0), high = COLOR.a * 80.0 / 74.0;
	float up_to = smoothstep(high - 0.05, high + 0.02, lit.x);
	float flow = 0.55 + 0.45 * sin(v_wp.y * 0.55 - mv_wind.w * 1.3 + drift * 9.0);
	vec2 cell = floor(UV * vec2(17.0, 23.0));
	vec2 h = fract(sin(vec2(dot(cell, vec2(12.9898, 78.233)), dot(cell, vec2(39.346, 11.135)))) * 43758.5453);
	float star = (1.0 - smoothstep(0.05, 0.30, length(fract(UV * vec2(17.0, 23.0)) - 0.25 - 0.5 * h))) * step(0.80, h.x) * (0.6 + 0.4 * sin(mv_wind.w * 2.0 + h.y * 40.0));
	float seam = smoothstep(0.35, 0.95, COLOR.b) * smoothstep(0.75, 0.15, b.b) * flow;
	EMISSION = (vec3(0.62, 1.0, 0.36) * star * m * 1.5 + vec3(1.0, 0.82, 0.34) * seam * 0.75) * up_to * lit.y * mix(0.30, 1.15, night);
	EMISSION += vec3(1.0, 0.9, 0.5) * exp(-pow((high - lit.x) * 26.0, 2.0)) * step(0.001, lit.x) * step(lit.x, 1.15) * 0.8 * lit.y;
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
		float form = smoothstep(-0.10, 0.82, ndl), plane = 0.62 * smoothstep(0.02, 0.16, ndl) + 0.38 * smoothstep(0.42, 0.64, ndl);
		float sun = mix(form, plane, 0.42) * sh;
		vec3 light = LIGHT_COLOR * sun;
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0) * clamp(ndl * 0.7 + 0.45, 0.0, 1.0);
		light += LIGHT_COLOR * rim * 0.30 * sh;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		light += mv_ambient_at(nw, sun, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * mix(0.24, 1.06, v_sky);
		DIFFUSE_LIGHT += light / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
