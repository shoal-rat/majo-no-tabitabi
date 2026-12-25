// The crowns of trees and shrubs (systems/world/tree_kit.gd, meshes from tools/look/gen-trees.mjs, leaves from
// tools/look/gen-canopy.mjs): cards of small painted leaves over rounded masses.
//
// Light. A crown is shaded as a few soft volumes, never card by card: each corner takes the normal of its own mass
// (CUSTOM1 = the mass' centre) blended with the whole crown's, the sun fades along its path through the crown ellipsoid,
// and the sky light that reaches a card is baked (CUSTOM0.x). The shadow map is read where the sun ray leaves the crown,
// so other trees, walls and hills shade it and its own cards never speckle it.
//
// Vertex data: VERTEX the card's centre, UV2 the corner's offset in the card's plane (0: a fixed bough, stem or fruit),
// CUSTOM0 = sky light, height in the crown, a number per card, rank; CUSTOM1 = the mass' centre, growth (< 0: a hanging
// strand, it turns about the vertical only; >= 4: a conifer's bough, it turns about its own axis, which NORMAL holds, and
// CUSTOM1 is its root). UV.x < 0: -1 a fruit, -2 the far tree's stem.
//
// render/crown.gdshader is all of it. Beyond the reach of the sun's shadow maps a crown wears render/crown_out.gdshader (CROWN_OUT):
// its light is worked out at the cards' corners. There is no shadow to look up any more, and a wood far off is many small cards
// one behind the other, whose every pixel would go through the engine's loops over the lights.

#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/botanical_lod.gdshaderinc"
#include "res://render/crown_place.gdshaderinc"

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 crown_c = vec3(0.0, 4.0, 0.0);
uniform vec3 crown_ir = vec3(0.4);        // 1 / the crown's radii (model)
uniform int tier = 0;                     // 0 the common crown, 1 the close one (inside reach), 2 the far one, 3 the smallest
uniform float reach = 0.0;                // the close crown's distance (m), 0: there is none
uniform vec2 thin = vec2(60.0, 175.0);    // the common crown thins to its far cards between these distances (m)
uniform vec2 few = vec2(315.0, 415.0);    // and the far one gives way to the smallest
uniform vec2 vanish = vec2(740.0, 900.0); // the last stretch: whole trees sink away
uniform vec4 ball = vec4(0.0, 0.0, 0.0, 1e6);      // the middle and radius of the whole body (model): botanical_unseen()
uniform vec3 twig_col = vec3(0.10, 0.075, 0.05);   // where the atlas' tint mask is off
uniform vec3 bark_col = vec3(0.12, 0.08, 0.05);
uniform vec3 fruit_col = vec3(0.55, 0.03, 0.02);
uniform float blossom = 0.0;              // 1: petals (paler, brighter, less hue shift)
uniform float leafy = 0.0;                // the share of a blossoming crown's cards that are young leaves
uniform float bounce = 1.0;               // how much of the engine's bounced light it takes: light() holds the sky's already
uniform float shut = 1.25;                // how fast the sun dies inside the crown (per mean radius)
uniform vec2 cut = vec2(0.10, 0.32);      // alpha scissor and edge: their sum is the atlas' cut-off; the first below it lets
                                          // MSAA soften a leaf's edge, (0.42, 0) without MSAA
uniform int season_kind = 2;
uniform float season_hue = 0.5;

varying vec3 v_wp;
varying vec3 v_tint;
varying vec3 v_data;       // sky light, height in the crown, the card's number (a stem: crown radii over the lowest leaves)
varying vec3 v_sun;        // sun left at the card, its exit distance (m, world), edge light
varying vec4 v_season;     // winter, autumn, bare, the tree's number
varying flat int v_solid;  // 0 leaf card, 1 fruit, 2 stem
#ifdef CROWN_OUT
varying vec3 v_lit;        // the light at the corner
varying vec4 v_air;        // and the air in front of it
#endif

// The key light and the sky on a crown at one point. n, to_key, eye: view space, key: the light's colour, open: how much of it no
// other tree, wall, hill or cloud takes; left = v_sun.
vec3 crown_light(vec3 n, vec3 to_key, vec3 eye, vec3 key, float open, vec3 left, float sky, int solid, vec3 wp, mat4 inv_view) {
	float ndl = dot(n, to_key);
	// a wide soft terminator with a hint of three painted planes
	float form = smoothstep(-0.46, 0.66, ndl);
	float plane = 0.20 + 0.36 * smoothstep(-0.10, 0.12, ndl) + 0.44 * smoothstep(0.34, 0.60, ndl);
	float sun = mix(form, plane, 0.38) * mix(0.16, 1.0, left.x) * mix(0.55, 1.0, sky) * open;
	vec3 lit = key * sun;
	// sun through the leaves, seen from the shaded side
	float through = clamp(dot(-eye, to_key), 0.0, 1.0);
	through = (0.07 + 0.62 * through * through * through) * (0.35 + 0.65 * left.x) * left.z * (0.3 + 0.7 * open);
	if (solid == 0) lit += key * vec3(0.95, 1.06, 0.55) * through;
	vec3 nw = normalize((inv_view * vec4(n, 0.0)).xyz);
	return (lit + mv_ambient_at(nw, clamp(sun, 0.0, 1.0), 1.0, wp, inv_view[3].xyz) * mix(0.34, 1.06, sky)) / PI;
}

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	bool ortho = PROJECTION_MATRIX[3][3] > 0.5;
	mat3 M = mat3(MODEL_MATRIX);
	float sc = length(M[1]), rank = CUSTOM0.w, keep = 1.0;
	bool axial = CUSTOM1.w > 3.5, main_view = !ortho && (CAMERA_VISIBLE_LAYERS & MV_MIRROR_LAYERS) != 0u;
	// one continuous level of detail: the close crown's cards shrink away as the common one's grow in, and the
	// common crown sheds cards with distance down to the few that make the far mesh
	float d = ortho ? 0.0 : botanical_distance(CAMERA_POSITION_WORLD - org, M[1], season_kind), ds = d / clamp(sc, 0.75, 2.2);
	if (tier == 1) {
		keep = 1.0 - smoothstep(0.71, 1.0, d / reach);
	} else if (tier == 0) {
		if (reach > 0.0 && main_view) keep = smoothstep(0.57, 0.9, d / reach);
		float l = smoothstep(thin.x, thin.y, ds);
		if (rank < 0.995) keep *= 1.0 - smoothstep(rank * 0.9, rank * 0.9 + 0.1, l);
		else keep *= mix(1.0, axial ? CUSTOM1.w - 4.0 : abs(CUSTOM1.w), l);
	} else if (!ortho) {
		float l = smoothstep(few.x, few.y, ds);   // both bodies stand in the same light: a plain cross growth
		if (season_kind != 3) keep = tier == 2 ? 1.0 - smoothstep(0.55, 1.0, l) : smoothstep(0.0, 0.45, l);
	}
	if (!ortho && vanish.y > 0.0) keep *= 1.0 - smoothstep(vanish.x, vanish.y, d + (season_kind != 3 ? 60.0 : 20.0) * crown_hash(org.xz + 1.3));
	// felled, shed, not this body's turn, or outside the picture: no more work
	if (sc < 0.00316 || keep <= 0.0 || botanical_unseen(MODEL_MATRIX, ball, VIEW_MATRIX, PROJECTION_MATRIX)) {
		VERTEX = vec3(0.0);
	} else {
		bool fixed_card = dot(UV2, UV2) < 1e-8;
		v_solid = UV.x > -0.5 ? 0 : UV.x > -1.5 ? 1 : 2;
		float number = CUSTOM0.z;

		v_season = vec4(0.0);
		if (season_kind > 0 && mv_season.x + mv_season.y > 0.001) {
			vec4 sm = mv_season_at(org.xz);
			float th = crown_hash(org.xz), w = sm.x * mv_season.x;
			float bare = crown_bare(season_kind, w, th);
			v_season = vec4(w, sm.x * mv_season.y, bare, th);
			int winter = crown_winter(season_kind, v_solid, number, bare);
			if (winter == 1) keep = 0.0;
			else if (winter == 2) UV = (fract(UV * 4.0) + vec2(1.0, 1.0)) * 0.25;
		}

		if (ortho && v_solid == 0 && sun_well((MODEL_MATRIX * vec4(axial ? CUSTOM1.xyz + NORMAL : VERTEX, 1.0)).xyz, sc, look_noise)) keep = 0.0;
		// before the lens whole branches give way, never leaf by leaf: those in its face and those between it and the rider
		if (main_view && v_solid == 0) {
			vec3 cam = CAMERA_POSITION_WORLD, mid = (MODEL_MATRIX * vec4(axial ? CUSTOM1.xyz : VERTEX, 1.0)).xyz;
			if (axial) {
				vec3 way = M * NORMAL;
				mid += way * clamp(dot(cam - mid, way) / max(dot(way, way), 1e-4), 0.0, 2.2);
			}
			float room = clamp(sc, 0.8, 1.6);
			keep *= smoothstep(0.9 * room, 2.7 * room, distance(cam, mid)) * (1.0 - mv_leaf_fade((VIEW_MATRIX * vec4(mid, 1.0)).xyz, CAMERA_VISIBLE_LAYERS, 0.35 * room));
		}

		vec3 at, side;
		vec3 wp = crown_corner(VERTEX, NORMAL, UV2, CUSTOM1, number, v_solid, keep, crown_c.y + 1.0 / crown_ir.y, season_kind,
			MODEL_MATRIX, sc, INV_VIEW_MATRIX, CAMERA_POSITION_WORLD, ortho, at, side);
		vec3 m = transpose(M) * (wp - org) / max(sc * sc, 1e-6);   // back in the model's frame
		vec3 rel = (m - crown_c) * crown_ir;
		vec3 nm = NORMAL;
		if (axial) {   // out from the stem and up, rounded over the bough's breadth
			nm = normalize(vec3(m.x, 0.0, m.z) + vec3(0.0, 1e-4, 0.0)) * 0.62 + vec3(0.0, 0.52, 0.0) + normalize(transpose(M) * side) * sign(UV2.x) * abs(fract(UV.x * 4.0) * 2.0 - 1.0) * 0.424;
		} else if (!fixed_card) {
			vec3 own = normalize(m - CUSTOM1.xyz + vec3(0.0, 1e-3, 0.0));
			nm = own * 0.50 + normalize(rel * crown_ir + vec3(0.0, 1e-4, 0.0)) * 0.50 + vec3(0.0, 0.12, 0.0);
		}
		// the sun's way out of the crown
		vec3 l = normalize(transpose(M) * mv_fog.xyz);
		vec3 e = l * crown_ir;
		float A = dot(e, e), B = dot(rel, e), C = dot(rel, rel) - 1.0, H = B * B - A * C;
		float out_d = v_solid == 2 || H <= 0.0 ? 0.0 : max(0.0, (-B + sqrt(H)) / A);
		float mean_ir = (crown_ir.x + crown_ir.y + crown_ir.z) / 3.0;
		v_sun = vec3(exp(-out_d * mean_ir * shut), (out_d + 0.55) * sc * mv_light.y, clamp(1.35 - length(rel) * 0.55, 0.35, 1.0));
		v_data = vec3(CUSTOM0.xy, v_solid == 2 ? 1.0 + (VERTEX.y - crown_c.y) * crown_ir.y : number);
		if (!ortho && v_solid < 2) {
			// what one sees through the crown lies in its dusk: from below, the far side's leaves behind the limbs, while the near
			// ones before them stay in the light. Without it the wood ends in front of one flat green
			vec3 v = normalize(transpose(M) * (CAMERA_POSITION_WORLD - wp)) * crown_ir;
			float a = dot(v, v), b = dot(rel, v), h = b * b - a * C;
			float dusk = h <= 0.0 ? 0.0 : smoothstep(0.35, 1.25, (-b + sqrt(h)) / a * max(crown_ir.x, max(crown_ir.y, crown_ir.z)));
			v_data.x *= 1.0 - 0.70 * dusk;
			v_sun.x *= 1.0 - 0.55 * dusk;
		}

		wp += botanical_sway(org, at.y, sc);
		vec3 tint = number < leafy ? vec3(0.235, 0.420, 0.090) : COLOR.rgb;
		// neighbours differ by a breath: the big drift comes with the instance's tint (tree_kit.leaf)
		float th = crown_hash(org.xz + 3.7);
		float turn = (th - 0.5) * 0.10 + (number - 0.5) * 0.10, ct = cos(turn), st = sin(turn);
		vec3 kx = vec3(0.57735);
		tint = max(tint * ct + cross(kx, tint) * st + kx * dot(kx, tint) * (1.0 - ct), vec3(0.0));
		v_tint = tint * (0.93 + 0.14 * fract(th * 7.13)) * (0.95 + 0.10 * number) * INSTANCE_CUSTOM.rgb;
		v_wp = wp;
		VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * (M * nm));
#ifdef CROWN_OUT
		v_lit = crown_light(NORMAL, mat3(VIEW_MATRIX) * mv_fog.xyz, -normalize(VERTEX), mv_sun_col, mv_cloud_shadow(look_noise, wp),
			v_sun, v_data.x, v_solid, wp, INV_VIEW_MATRIX);
		v_air = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#endif
	}
}

void fragment() {
#ifndef CROWN_OUT
	if (v_solid == 1 && mv_leaf_cut(VERTEX, FRAGCOORD.xy, CAMERA_VISIBLE_LAYERS)) discard;
	if (v_solid > 0 && mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.y)) discard;
#endif
	vec4 tx = texture(atlas, UV);
	float sky = v_data.x, h = clamp(v_data.y, 0.0, 1.0), alpha = tx.a;
	vec3 c;
	if (v_solid > 0) {
		// inside the crown a far tree's stem lies in the shade of leaves that are no longer drawn (render/wood.gdshader)
		c = v_solid == 1 ? fruit_col : mix(bark_col, v_tint * vec3(0.24, 0.44, 0.52), smoothstep(0.0, 0.4, v_data.z) * (season_kind == 1 ? 1.0 : 1.0 - v_season.z));
		alpha = 1.0;
	} else {
		// one ramp for the whole crown: cool and deep where little sky reaches, yellow-green where it is open
		float p = clamp(sky * 0.62 + h * 0.36 + (tx.r - 0.58) * 0.42, 0.0, 1.0);
		float petal = blossom * step(leafy, v_data.z);
		float turned = clamp((v_tint.r - v_tint.g * 0.85) / max(v_tint.r, 0.02) * 2.2, 0.0, 1.0) * (1.0 - petal);   // gold and red leaves
		float gold = smoothstep(0.42, 0.62, v_tint.g / max(v_tint.r, 0.02));   // a yellow crown deepens to amber, a red one to wine
		vec3 cool = mix(mix(season_kind == 1 ? vec3(0.50, 0.86, 1.10) : vec3(0.44, 0.84, 1.90), mix(vec3(0.86, 0.58, 0.90), vec3(0.86, 0.73, 0.76), gold), turned), vec3(0.90, 0.83, 0.98), petal);
		vec3 warm = mix(mix(vec3(1.14, 1.08, 0.78), mix(vec3(1.14, 1.20, 0.86), vec3(1.08, 1.16, 0.80), gold), turned), vec3(1.06, 1.04, 0.97), petal);
		c = mix(twig_col, v_tint, tx.g) * mix(cool, warm, smoothstep(0.16, 0.92, p));
		c *= (0.52 + 0.80 * tx.r) * (0.93 + 0.14 * tx.b);
	}
	if (v_season.x + v_season.y > 0.001 && v_solid < 2) {
		float lum = mv_lum(c), up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
		if (v_season.y > 0.001 && season_kind != 1) {
			// autumn by tree: the species' hue moved by the tree's own number, a little per card; the core turns last
			float q = clamp(season_hue * 0.6 + (v_season.w - 0.5) * 0.7 + (v_data.z - 0.5) * 0.18 + 0.2, 0.0, 1.0);
			vec3 pal = q < 0.25 ? mix(vec3(0.52, 0.55, 0.08), vec3(0.85, 0.62, 0.05), q * 4.0)
				: q < 0.5 ? mix(vec3(0.85, 0.62, 0.05), vec3(0.88, 0.36, 0.04), q * 4.0 - 1.0)
				: q < 0.75 ? mix(vec3(0.88, 0.36, 0.04), vec3(0.62, 0.12, 0.04), q * 4.0 - 2.0)
				: mix(vec3(0.62, 0.12, 0.04), vec3(0.42, 0.16, 0.06), q * 4.0 - 3.0);
			float k = v_season.y * mix(0.62, 1.0, smoothstep(0.2, 0.7, sky)) * (season_kind == 3 ? step(v_season.w, 0.5) : 1.0);
			c = mix(c, pal * (lum / mv_lum(pal)) * 1.15, k);
		}
		if (v_season.x > 0.001) {
			if (season_kind == 2) c = mix(c, vec3(0.3, 0.16, 0.06) * clamp(lum / 0.29, 0.6, 1.2), v_season.z);
			else c *= mix(1.0, 0.78, v_season.x);
			float nz = mv_fbm4(look_noise, v_wp.xz / 1.3 + v_wp.y * 0.4) - 0.5, hold = season_kind == 2 ? 1.0 - 0.75 * v_season.z : 1.0;
			vec2 lh = season_kind == 1 ? vec2(0.05, 0.42) : vec2(0.15, 0.55);
			c = mix(c, MV_SNOW, smoothstep(lh.x, lh.y, up + nz * 0.6 + (tx.r - 0.6) * 0.4) * smoothstep(0.1, 0.55, v_season.x) * hold);
		}
	}
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = PROJECTION_MATRIX[3][3] > 0.5 ? cut.x + cut.y : cut.x;
	ALPHA_ANTIALIASING_EDGE = cut.y;
#ifdef CROWN_OUT
	ALBEDO = mix(c * v_lit, v_air.rgb, v_air.a);
	FOG = vec4(0.0);
#else
	ALBEDO = c;
	LIGHT_VERTEX = VERTEX + mat3(VIEW_MATRIX) * mv_fog.xyz * v_sun.y;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	AO = bounce;
	AO_LIGHT_AFFECT = bounce < 1.0 ? 0.0 : 0.25 * (1.0 - smoothstep(30.0, 90.0, length(VERTEX)));
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, vec3(0.0));
	FOG = vec4(0.0);
#endif
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

#ifndef CROWN_OUT
void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += crown_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * mv_cloud_shadow(look_noise, v_wp), v_sun, v_data.x, v_solid, v_wp, INV_VIEW_MATRIX);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * (abs(dot(NORMAL, LIGHT)) * 0.6 + 0.4) * mix(0.5, 1.0, v_data.x) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
#endif
