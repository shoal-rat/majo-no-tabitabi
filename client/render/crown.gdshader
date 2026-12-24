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
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled, skip_vertex_transform, alpha_to_coverage;

#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/botanical_lod.gdshaderinc"

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 crown_c = vec3(0.0, 4.0, 0.0);
uniform vec3 crown_ir = vec3(0.4);        // 1 / the crown's radii (model)
uniform int tier = 0;                     // 0 the common crown, 1 the close one (inside reach), 2 the far one, 3 the smallest
uniform float reach = 0.0;                // the close crown's distance (m), 0: there is none
uniform vec2 thin = vec2(60.0, 175.0);    // the common crown thins to its far cards between these distances (m)
uniform vec2 few = vec2(315.0, 415.0);    // and the far one gives way to the smallest
uniform vec2 vanish = vec2(740.0, 900.0); // the last stretch: whole trees sink away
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
varying vec3 v_data;       // sky light, height in the crown, the card's number
varying vec3 v_sun;        // sun left at the card, its exit distance (m, world), edge light
varying vec4 v_season;     // winter, autumn, bare, the tree's number
varying flat int v_solid;  // 0 leaf card, 1 fruit, 2 stem

float hash2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

// The sun falls into a wood through wells: columns along its rays, a stride or three across, where no clump of leaves
// throws a shade. Every tree keeps the same ones free, so they reach the ground as pools of light and touch the leaves on
// their way. The large clumps of a tall tree keep off them by their own breadth.
bool sun_well(vec3 wp, float size) {
	vec2 at = wp.xz - mv_fog.xz * (wp.y / max(mv_fog.y, 0.2));
	return textureLod(look_noise, at / 41.0, 0.0).g + 0.45 * (textureLod(look_noise, at / 190.0, 0.0).r - 0.5) > 0.655 - 0.066 * min(size, 2.0);
}

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	bool ortho = PROJECTION_MATRIX[3][3] > 0.5;
	bool gone = dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz) < 1e-5;   // felled
	if (gone) {
		VERTEX = vec3(0.0);
	} else {
		mat3 M = mat3(MODEL_MATRIX);
		float sc = length(M[1]);
		bool fixed_card = dot(UV2, UV2) < 1e-8, axial = CUSTOM1.w > 3.5;
		v_solid = UV.x > -0.5 ? 0 : UV.x > -1.5 ? 1 : 2;
		float number = CUSTOM0.z, rank = CUSTOM0.w, keep = 1.0;
		bool main_view = !ortho && (CAMERA_VISIBLE_LAYERS & MV_MIRROR_LAYERS) != 0u;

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
		if (!ortho && vanish.y > 0.0) keep *= 1.0 - smoothstep(vanish.x, vanish.y, d + (season_kind != 3 ? 60.0 : 20.0) * hash2(org.xz + 1.3));

		v_season = vec4(0.0);
		if (season_kind > 0 && mv_season.x + mv_season.y > 0.001) {
			vec4 sm = mv_season_at(org.xz);
			float th = hash2(org.xz), w = sm.x * mv_season.x;
			// winter: a broadleaf crown is bare once the zone weight passes the tree's own number: half its cards become
			// bare twigs, a few keep dry leaves; shrubs thin a little under the snow
			float bare = season_kind == 2 ? clamp((w - th * 0.35) * 3.0, 0.0, 1.0) : season_kind == 3 ? w : 0.0;
			v_season = vec4(w, sm.x * mv_season.y, bare, th);
			if (v_solid != 2 && number < bare * (season_kind == 2 ? 0.93 : 0.3)) {
				if (v_solid == 1 || season_kind == 3 || fract(number * 13.7) > 0.5) keep = 0.0;
				else UV = (fract(UV * 4.0) + vec2(1.0, 1.0)) * 0.25;
			}
		}

		if (ortho && v_solid == 0 && sun_well((MODEL_MATRIX * vec4(axial ? CUSTOM1.xyz + NORMAL : VERTEX, 1.0)).xyz, sc)) keep = 0.0;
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

		vec3 at = VERTEX, off = vec3(0.0);
		vec3 side = vec3(0.0);
		if (axial) at = mix(CUSTOM1.xyz, VERTEX, min(keep, 1.12));   // a bough grows out of its root
		else if (v_solid == 1) at = mix(CUSTOM1.xyz, VERTEX, step(0.5, keep));
		else if (v_solid == 2) at = VERTEX * smoothstep(0.0, 0.3, keep);
		vec3 wc = (MODEL_MATRIX * vec4(at, 1.0)).xyz;
		if (axial) {
			vec3 f = ortho ? normalize(INV_VIEW_MATRIX[2].xyz) : normalize(CAMERA_POSITION_WORLD - wc);
			side = normalize(cross(M * NORMAL, f) + vec3(1e-5, 0.0, 0.0));
			off = side * UV2.x * keep * sc;
		} else if (!fixed_card) {
			// turned to the eye by position, not by the camera's own heading: a crown never swims when the view turns
			vec3 f = ortho ? normalize(INV_VIEW_MATRIX[2].xyz) : normalize(CAMERA_POSITION_WORLD - wc);
			if (CUSTOM1.w < 0.0) f = normalize(vec3(f.x, 0.0, f.z) + vec3(1e-4, 0.0, 0.0));
			vec3 r = cross(vec3(0.0, 1.0, 0.0), f);
			r = normalize(mix(r, INV_VIEW_MATRIX[0].xyz, smoothstep(0.90, 0.995, abs(f.y))) + vec3(1e-5, 0.0, 0.0));
			vec3 u = cross(f, r);
			float flick = 0.05 * mv_wind.z * sin(mv_wind.w * 2.1 + number * 37.0 + dot(org.xz, vec2(0.7, 0.4)));
			vec2 o = UV2 * (ortho ? keep * 0.88 : keep);   // the shadow keeps gaps between the leaf clumps: light pools under the crowns
			o = vec2(o.x - o.y * flick, o.y + o.x * flick);
			if (CUSTOM1.w < 0.0) {   // a strand swings from its tie
				float low = max(0.0, crown_c.y + 1.0 / crown_ir.y - VERTEX.y);
				wc += (vec3(mv_wind.x, 0.0, mv_wind.y) * 0.9 + r * sin(mv_wind.w * 1.3 + number * 21.0) * 0.5) * mv_wind.z * low * low * 0.012 * sc * float(season_kind == 2);
			}
			off = (r * o.x + u * o.y) * sc;
		}
		vec3 wp = wc + off;
		vec3 m = transpose(M) * (wp - org) / max(sc * sc, 1e-6);   // back in the model's frame
		vec3 rel = (m - crown_c) * crown_ir;
		vec3 nm = NORMAL;
		if (axial) {   // out from the stem and up, rounded over the bough's breadth
			nm = normalize(vec3(m.x, 0.0, m.z) + vec3(0.0, 1e-4, 0.0)) * 0.62 + vec3(0.0, 0.52, 0.0) + normalize(transpose(M) * side) * sign(UV2.x) * 0.42;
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
		v_data = vec3(CUSTOM0.xy, number);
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
		float th = hash2(org.xz + 3.7);
		float turn = (th - 0.5) * 0.10 + (number - 0.5) * 0.10, ct = cos(turn), st = sin(turn);
		vec3 kx = vec3(0.57735);
		tint = max(tint * ct + cross(kx, tint) * st + kx * dot(kx, tint) * (1.0 - ct), vec3(0.0));
		v_tint = tint * (0.93 + 0.14 * fract(th * 7.13)) * (0.95 + 0.10 * number) * INSTANCE_CUSTOM.rgb;
		v_wp = wp;
		VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * (M * nm));
	}
}

void fragment() {
	if (v_solid == 1 && mv_leaf_cut(VERTEX, FRAGCOORD.xy, CAMERA_VISIBLE_LAYERS)) discard;
	if (v_solid > 0 && mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.y)) discard;
	vec4 tx = texture(atlas, UV);
	float sky = v_data.x, h = clamp(v_data.y, 0.0, 1.0), alpha = tx.a;
	vec3 c;
	if (v_solid > 0) {
		c = v_solid == 1 ? fruit_col : bark_col;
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
	ALBEDO = c;
	LIGHT_VERTEX = VERTEX + mat3(VIEW_MATRIX) * mv_fog.xyz * v_sun.y;
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = PROJECTION_MATRIX[3][3] > 0.5 ? cut.x + cut.y : cut.x;
	ALPHA_ANTIALIASING_EDGE = cut.y;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	AO = bounce;
	AO_LIGHT_AFFECT = bounce < 1.0 ? 0.0 : 0.25 * (1.0 - smoothstep(30.0, 90.0, length(VERTEX)));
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
		// a wide soft terminator with a hint of three painted planes
		float form = smoothstep(-0.46, 0.66, ndl);
		float plane = 0.20 + 0.36 * smoothstep(-0.10, 0.12, ndl) + 0.44 * smoothstep(0.34, 0.60, ndl);
		float sun = mix(form, plane, 0.38) * mix(0.16, 1.0, v_sun.x) * mix(0.55, 1.0, v_data.x) * sh;
		vec3 lit = LIGHT_COLOR * sun;
		// sun through the leaves, seen from the shaded side
		float through = clamp(dot(-VIEW, LIGHT), 0.0, 1.0);
		through = (0.07 + 0.62 * through * through * through) * (0.35 + 0.65 * v_sun.x) * v_sun.z * (0.3 + 0.7 * sh);
		if (v_solid == 0) lit += LIGHT_COLOR * vec3(0.95, 1.06, 0.55) * through;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		lit += mv_ambient_at(nw, clamp(sun, 0.0, 1.0), 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * mix(0.34, 1.06, v_data.x);
		DIFFUSE_LIGHT += lit / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * (abs(ndl) * 0.6 + 0.4) * mix(0.5, 1.0, v_data.x) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
