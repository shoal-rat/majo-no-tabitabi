shader_type spatial;
// Leaves of the Tree Below (systems/regions/silver_tree.gd spray): in the water it stands in full summer, half of it in
// blossom (shine 0); once every figure is in the sky the tree over the water wears leaves of light at night (shine 1).
// Painted clumps on cards that turn to the eye, like the island's crowns (render/crown.gdshader).
// VERTEX the card's middle, UV2 its corner from there (m), UV the clump in the atlas. COLOR: r a number of its own, g 1 blossom,
// b how far out in its tuft. INSTANCE_CUSTOM.x the tuft's own number.
render_mode cull_disabled, depth_draw_opaque, diffuse_lambert, specular_disabled, skip_vertex_transform;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 heart = vec3(0.0, 42.0, 0.0);         // the crown's middle (world)
uniform float open = 1.0;                          // 0 buds .. 1 in full leaf
uniform float shine = 0.0;

const vec3 DOME = vec3(35.0, 31.0, 35.0);          // the crown's radii (m)

varying vec3 v_wp;
varying vec4 v_data;                               // open to the sky, a number of its own, blossom, how far out

void vertex() {
	float t = mv_wind.w, own = INSTANCE_CUSTOM.x, number = fract(COLOR.r + own * 3.7);
	float grown = smoothstep(own * 0.6, own * 0.6 + 0.4, open) * (1.0 - shine * step(0.60, number));
	vec3 tie = MODEL_MATRIX[3].xyz, at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = 0.5 + 0.5 * sin(t * 0.9 + dot(tie.xz, vec2(0.061, 0.037)));
	at += (vec3(mv_wind.x, 0.0, mv_wind.y) * 0.35 * gust + vec3(sin(t * 1.7 + number * 40.0), 0.6 * cos(t * 1.3 + number * 23.0), sin(t * 1.5 + own * 17.0)) * 0.10) * mv_wind.z;
	vec3 f = normalize(CAMERA_POSITION_WORLD - at), r = cross(vec3(0.0, 1.0, 0.0), f);
	r = normalize(mix(r, INV_VIEW_MATRIX[0].xyz, smoothstep(0.90, 0.995, abs(f.y))) + vec3(1e-5, 0.0, 0.0));
	vec3 u = cross(f, r);
	float flick = 0.06 * mv_wind.z * sin(t * 2.1 + number * 37.0);
	vec2 o = vec2(UV2.x - UV2.y * flick, UV2.y + UV2.x * flick) * grown;
	v_wp = at + r * o.x + u * o.y;
	vec3 rel = (v_wp - heart) / DOME;
	v_data = vec4(clamp(0.30 + 0.34 * rel.y + 0.42 * length(rel), 0.0, 1.0), number, COLOR.g, COLOR.b);
	NORMAL = normalize(mat3(VIEW_MATRIX) * (normalize(v_wp - tie + vec3(0.0, 1e-3, 0.0)) * 0.42 + normalize(rel + vec3(0.0, 1e-3, 0.0)) * 0.58 + vec3(0.0, 0.14, 0.0)));
	VERTEX = (VIEW_MATRIX * vec4(v_wp, 1.0)).xyz;
}

void fragment() {
	vec4 tx = texture(atlas, UV);
	float night = clamp(mv_sky.x, 0.0, 1.0);
	float p = clamp(v_data.x * 0.78 + (tx.r - 0.55) * 0.55, 0.0, 1.0);
	vec3 c = mix(vec3(0.050, 0.200, 0.140), vec3(0.440, 0.660, 0.330), smoothstep(0.12, 0.88, p));      // (a silver tree's leaves: cool, their backs nearly white)
	c = mix(c, vec3(0.760, 0.860, 0.700), 0.45 * smoothstep(0.72, 1.0, v_data.y));
	vec3 petal = mix(vec3(0.62, 0.50, 0.70), vec3(1.02, 0.93, 0.90), smoothstep(0.15, 0.75, p));
	c = mix(c, mix(vec3(0.70, 0.46, 0.12), petal, tx.g), v_data.z);
	c *= 0.60 + 0.78 * tx.r;
	vec3 glow = mix(vec3(0.24, 0.72, 1.05), vec3(1.10, 0.86, 0.46), smoothstep(0.20, 0.52, v_data.y));
	glow *= (0.20 + 1.15 * tx.r * tx.r) * (0.80 + 0.20 * sin(mv_wind.w * 0.8 + v_data.y * 30.0 + v_wp.y * 0.05));
	ALBEDO = c * (1.0 - shine);
	EMISSION = c * 0.12 * mix(mv_hor, mv_zen, 0.4) * (1.0 - shine) + glow * shine;
	ALPHA = shine > 0.5 && night * open < 0.03 ? 0.0 : tx.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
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
		float sun = smoothstep(-0.40, 0.66, ndl) * mix(0.45, 1.0, v_data.x) * sh;
		vec3 light = LIGHT_COLOR * sun;
		float through = clamp(dot(-VIEW, LIGHT) * 0.5 + 0.5, 0.0, 1.0);
		light += LIGHT_COLOR * mix(vec3(0.85, 1.00, 0.42), vec3(0.90, 0.78, 0.74), v_data.z) * (0.16 + 0.62 * through * through * through) * sh;      // the sun through the leaves
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		light += mv_ambient_at(nw, sun, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * mix(0.62, 1.12, v_data.x);
		DIFFUSE_LIGHT += light / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.6 + 0.4, 0.0, 1.0) / PI;
	}
}
