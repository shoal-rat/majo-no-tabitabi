// The boles and limbs of the kit's trees (systems/world/tree_kit.gd): painted bark (tools/look/gen-bark.mjs) under the
// crowns' own soft light. UV = turns of the bark round the stem, metres / 1.6 along it; UV2.x = the sky light that
// reaches the point under its crown, UV2.y = how deep in the crown it stands (both baked).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_back, skip_vertex_transform;

#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/botanical_lod.gdshaderinc"

uniform sampler2DArray bark : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform float layer = 0.0;                      // 0 furrowed, 1 birch, 2 pine plates, 3 smooth, 4 strips
uniform vec3 bark_col = vec3(0.12, 0.08, 0.05);
uniform vec3 mark_col = vec3(0.045, 0.034, 0.034);   // crevices and dark marks
uniform float moss = 1.0;
uniform float climbs = 2.3;                     // m: how far up the stem the moss of the roots goes
uniform bool close = false;                     // the detailed body, inside reach; else the light one, outside it
uniform float reach = 0.0;                      // 0: this body shows at every distance
uniform float size = 1.0;                       // how much more than a common tree (tree_kit.gd stature)
uniform vec4 ball = vec4(0.0, 0.0, 0.0, 1e6);   // the middle and radius of the whole body (model): botanical_unseen()
uniform vec2 thin = vec2(1e5, 2e5);             // m: where the crown sheds its leaves (render/crown_body.gdshaderinc)
uniform bool evergreen = false;
// A fir's plain stem has too few rings to hold the dusk of its crown: m up the stem where it begins, 1/m in which it closes
uniform vec2 crown_in = vec2(0.0);              // 0: as baked

varying vec3 v_wp;
varying vec4 v_misc;   // sky light, height over the foot (m), the tree's number, winter
varying float v_deep;   // the crown's dusk round the wood, 0..1 once clamped
varying float v_roof;   // the share of the sun the crown keeps off the wood in the midst of it
varying vec4 v_leaf;    // the shade of the tree's own leaves, and how far it has closed over the wood

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	mat3 M = mat3(MODEL_MATRIX);
	float sc = length(M[1]);
	bool main_view = PROJECTION_MATRIX[3][3] < 0.5 && (CAMERA_VISIBLE_LAYERS & MV_MIRROR_LAYERS) != 0u;
	bool gone = sc < 1e-3;
	if (reach > 0.0 && (main_view || close)) {   // one body gives way to the other at one distance, tree by tree
		bool inside = botanical_distance(CAMERA_POSITION_WORLD - org, M[1], 4) < reach * 0.86;
		gone = gone || inside != close;
	}
	if (gone || botanical_unseen(MODEL_MATRIX, ball, VIEW_MATRIX, PROJECTION_MATRIX)) {
		VERTEX = vec3(0.0);
		NORMAL = vec3(0.0, 1.0, 0.0);
	} else {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + botanical_sway(org, VERTEX.y, sc);
		v_wp = wp;
		float th = fract(sin(dot(org.xz, vec2(12.9898, 78.233))) * 43758.5453);
		v_misc = vec4(UV2.x, VERTEX.y * sc, th, mv_season.x > 0.001 ? mv_season_at(org.xz).x * mv_season.x : 0.0);
		v_deep = (crown_in.y > 0.0 ? (VERTEX.y - crown_in.x) * crown_in.y : UV2.y) * (evergreen ? 1.0 : 1.0 - v_misc.w);
		// near by the shadow map does the most of it; further off no crown throws a shade on its own stem, which would glow
		v_roof = mix(0.6, 0.94, smoothstep(reach, reach + 45.0, distance(CAMERA_POSITION_WORLD, org)));
		// far off the crown has shed the leaves that hid the wood inside it: there the wood wears their shade instead
		float shed = smoothstep(thin.x, mix(thin.x, thin.y, 0.8), botanical_distance(CAMERA_POSITION_WORLD - org, M[1], 4) / clamp(sc, 0.75, 2.2));
		v_leaf = vec4(COLOR.rgb * INSTANCE_CUSTOM.rgb * vec3(0.24, 0.44, 0.52), shed);
		VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * (M * NORMAL));
	}
}

void fragment() {
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.y) || mv_drowned(v_wp.y, CAMERA_VISIBLE_LAYERS)) discard;
	float dist = length(VERTEX), near = 1.0 - smoothstep(14.0 * size, 34.0 * size, dist);
	vec2 at = UV + vec2(v_misc.z * 3.0, v_misc.z);
	vec3 b = texture(bark, vec3(at, layer)).rgb;
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (near > 0.01) {   // the bark's relief: the height map's own slope along the stem's two directions
		const float DX = 2.5 / 512.0;
		vec2 slope = vec2(texture(bark, vec3(at + vec2(DX, 0.0), layer)).g, texture(bark, vec3(at + vec2(0.0, DX), layer)).g) - b.g;
		vec3 px = dFdx(VERTEX), py = dFdy(VERTEX), a = cross(py, NORMAL), c2 = cross(NORMAL, px);
		vec2 ux = dFdx(UV), uy = dFdy(UV);
		vec3 T = a * ux.x + c2 * uy.x, B = a * ux.y + c2 * uy.y;
		float k = inversesqrt(max(max(dot(T, T), dot(B, B)), 1e-12));
		NORMAL = normalize(NORMAL - (T * slope.x + B * slope.y) * k * near * 2.4);
	}
	// broad drifts of warm and cool over the stem, then the plates, then the dark of the clefts
	vec3 p = v_wp * vec3(0.31, 0.13, 0.31);
	float drift = texture(look_noise, p.xz + p.y * vec2(0.31, 0.77)).r, fleck = texture(look_noise, UV * vec2(0.41, 0.52) + v_misc.zz * vec2(5.3, 2.9)).g;
	vec3 c = bark_col * (0.88 + 0.24 * v_misc.z) * mix(vec3(0.84, 0.90, 1.06), vec3(1.16, 1.05, 0.92), smoothstep(0.36, 0.64, drift));
	c *= mix(vec3(0.46, 0.44, 0.52), vec3(1.26, 1.18, 1.08), smoothstep(0.26, 0.98, b.r));
	c = mix(mark_col, c, smoothstep(0.0, 0.9, b.b));
	// moss: up from the roots, on what faces the sky, and more on the shaded side
	float up = nw.y, low = 1.0 - smoothstep(0.1, climbs, v_misc.y), north = clamp(-nw.z * 0.5 + 0.5, 0.0, 1.0);
	float grain = texture(look_noise, UV * vec2(2.3, 2.9) + v_misc.zz).b;   // it creeps along the ridges, so its edge follows the bark
	float m = smoothstep(0.56, 0.78, fleck * 0.44 + grain * 0.20 + (b.g - 0.5) * 0.20 + drift * 0.36 + low * 0.24 + up * 0.20 + north * 0.12 - 0.12);
	vec3 green = vec3(0.075, 0.150, 0.030);
	if (size > 1.5) {   // on a giant it is a coat: whole round the roots, thin up the shaded side, running out in streaks along the strips
		vec2 fall = vec2(UV.x * 0.42, UV.y * 0.050) + v_misc.zz * vec2(5.3, 2.9);
		float streak = texture(look_noise, fall).g * 0.62 + texture(look_noise, fall * vec2(2.7, 2.1)).b * 0.38;
		m = smoothstep(0.02, 0.80, low * 1.02 + north * 0.40 + up * 0.55 - 0.55 + (streak - 0.5) * 1.15 + (b.g - 0.5) * 0.42);
		c *= 0.80 + 0.40 * smoothstep(0.30, 0.70, texture(look_noise, fall * vec2(1.6, 0.9) + 0.37).r);
		green = vec3(0.068, 0.118, 0.027);
	}
	m *= moss * (1.0 - v_misc.w);
	c = mix(c, green * (0.45 + 0.85 * b.r) * (0.75 + 0.6 * fleck), m * 0.80);
	if (v_misc.w > 0.001) {
		c = mix(c, vec3(mv_lum(c)) * vec3(1.02, 0.94, 0.86), 0.6 * v_misc.w);
		c = mix(c, MV_SNOW, smoothstep(0.42, 0.72, up + (drift - 0.5) * 0.6) * smoothstep(0.1, 0.5, v_misc.w));
	}
	float deep = clamp(v_deep, 0.0, 1.0);
	ALBEDO = mix(c * mix(vec3(1.0), vec3(0.36, 0.40, 0.42), deep), v_leaf.rgb, v_leaf.a * smoothstep(0.10, 0.55, deep));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	AO_LIGHT_AFFECT = mv_ao_affect(ALBEDO, dist);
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
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp) * (1.0 - clamp(v_deep, 0.0, 1.0) * v_roof);
		float form = smoothstep(-0.10, 0.82, ndl), plane = 0.62 * smoothstep(0.02, 0.16, ndl) + 0.38 * smoothstep(0.42, 0.64, ndl);
		float sun = mix(form, plane, 0.42) * sh;
		vec3 lit = LIGHT_COLOR * sun;
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0) * clamp(ndl * 0.7 + 0.45, 0.0, 1.0);
		lit += LIGHT_COLOR * rim * 0.30 * sh;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		lit += mv_ambient_at(nw, sun, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * mix(0.52, 1.06, v_misc.x);
		DIFFUSE_LIGHT += lit / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
