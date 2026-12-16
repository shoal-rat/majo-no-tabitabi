// The baked world's camera-facing foliage cards (web src/world/flora/material.js FLORA_BILL) in the look: the bake moved
// every card corner by its offset in the object XY plane and kept the offset in UV2. The corner goes back to the card
// centre and the offset is applied in view space, scaled by the instance scale, so each card faces the camera (as in
// systems/world/flora_card.gdshader). The normals stay the bake's crown-volume normals, and the light is the flora
// leaf light of render/flora.gdshader (wrap, rim, translucency, the web ambient), so a backlit crown reads as a shaded
// mass instead of going black (the environment's own ambient is black: the look carries ambient in light()).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled, skip_vertex_transform;

#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/botanical_lod.gdshaderinc"
#include "res://render/cast_gate.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform bool use_vertex_color = true;
uniform float alpha_scissor = 0.5;
uniform vec4 look_a = vec4(0.28, 0.0, 0.55, 1.0);
uniform vec4 look_b = vec4(0.75, 24.0, 0.0, 0.0);
uniform float leaf = 1.0;
// the baked world's instanced parts (Look._world_flora; web flora/material.js): the colour rule of the part and its maps
uniform int inst_kind = 0;              // 1 flora (COLOR = vertex x tint c0, INSTANCE_CUSTOM = land c1), 2 site trees (no c0 / c1;
                                        // INSTANCE_CUSTOM = (leaf tint, 1) where Look.site_tree_tints knows the tree)
uniform vec3 tint_col = vec3(0.159, 0.521, 0.078);   // site trees' default leaf tint (web decor.js procTree 0x6fbf4f, linear)
uniform bool tint_part = true;          // web rule "tint": the instance tint (c0) | "mul": the part's colour x the land (c1)
uniform vec4 base_col = vec4(0.0);      // w 1: a "mul" part's own colour (linear; COLOR carries the species tint)
uniform vec3 col2 = vec3(0.3, 0.45, 0.2);   // web fCol2: where the atlas' tint mask is off (x the land)
uniform int tex_mode = 0;               // render/look.gdshaderinc mv_flora_albedo
uniform bool painted = false;
uniform sampler2D albedo_lin : filter_linear_mipmap, hint_default_white;   // linear data maps (the foliage atlas)
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
// story seasons (systems/look/seasons.gd), from the world's part kind (World._season_of → Look._world_flora): 0 untouched,
// 2 broadleaf crown, 3 bush; season_hue = the species' autumn colour (0 gold: birch, ginkgo … 0.5 copper … 1 red: maple)
uniform int season_kind = 0;
uniform float season_hue = 0.5;
// the crown as one soft volume (web flora/material.js VERT_CROWN, on every leaf card part with a crown): w 1 = on; xyz
// the crown's centre, crown_ir 1 / its radii (model). Each corner takes the crown ellipsoid's normal there and its tone:
// an unpainted crown a lit top, a darker cooler core toward crown_core and every clump its own lit top; a painted one
// (web crownPlane) one flat value per clump by where the clump sits in the crown.
uniform vec4 crown_c = vec4(0.0);
uniform vec3 crown_ir = vec3(1.0);
uniform vec3 crown_core = vec3(0.8, 0.88, 1.05);   // web CORE_LEAF; BLOSSOM_CORE on the cherries
uniform vec3 crown_vc = vec3(0.88);   // the mean of the part's vertex colours (Look._mesh_colours; COLOR has the tint in it)
// the bake kept the leaf clumps (tools/bake/page.js, web procgen.js aLeaf): CUSTOM0 = the clump's centre (model) and
// phase, CUSTOM1.x = the vertex colour's green. Without them (an older bake) the clump terms enter at their mean.
uniform bool has_leaf = false;
uniform float botanical_reach = 0.0;

varying vec3 v_wp;
varying vec3 v_col;    // the part colour (web vColor x vFCol)
varying vec3 v_col2;   // the second colour (web vColor x vFCol2)
varying vec4 v_season;   // winter at the tree, autumn, bare (crowns) / winter, the tree's hash
varying float v_fixed_cut;
varying float v_card;    // the card's hash
varying vec3 v_ctr;      // the card centre (view space): its one shadow value (web VERT_BILL_WP)
varying vec3 v_n0;       // the bake's own card normal (view space): that shadow value's offset (web VERT_BILL_WP)

// web canopyBrush.js crownPlane: a painted crown's clump (its centre in crown units) as one flat value, lighter outside
// and toward the top, the core cooler and darker
vec3 crown_plane(vec3 cl, vec3 core) {
	float outside = smoothstep(0.13, 1.1, length(cl));
	float top = smoothstep(-0.73, 0.78, cl.y + 0.18 * cl.x - 0.12 * cl.z);
	return mix(0.75, 1.0, outside) * mix(0.7, 1.09, top) * mix(core, vec3(1.0), 0.28 + 0.68 * top);
}

// web material.js (tint parts): every leaf clump drifts in hue (±14 deg about the grey axis) and value by its phase and
// the plant's (web aFx.z; here a hash of the instance origin), so a crown is a range of neighbouring colours. Keep in
// step with render/flora.gdshader.
vec3 leaf_drift(vec3 c, float phase, vec3 org) {
	float ip = fract(sin(dot(org.xz, vec2(27.17, 91.31))) * 13758.5453);
	float th = (fract(phase * 7.31 + ip * 3.7) - 0.5) * 0.5, ct = cos(th), st = sin(th);
	vec3 kx = vec3(0.57735);
	return max(c * ct + cross(kx, c) * st + kx * dot(kx, c) * (1.0 - ct), vec3(0.0)) * (0.92 + 0.16 * fract(phase * 13.7 + ip * 5.1));
}

void vertex() {
	if (mv_cast_skip(MODEL_MATRIX, PROJECTION_MATRIX)) {   // a shadow pass this instance casts nothing in (cast_gate)
		VERTEX = vec3(0.0);
	} else {
		v_fixed_cut = 0.0;
		vec2 off = UV2;
		vec3 centre = VERTEX - vec3(off, 0.0);
		v_season = vec4(0.0);
		v_card = 0.0;
		if (season_kind > 0 && mv_season.x + mv_season.y > 0.001) {
			vec3 org = MODEL_MATRIX[3].xyz;
			vec4 sm = mv_season_at(org.xz);
			float th = fract(sin(dot(org.xz, vec2(12.9898, 78.233))) * 43758.5453);
			v_card = fract(sin(dot(centre.xz * 7.13 + centre.y * 3.7, vec2(39.3468, 11.135))) * 24634.6345);
			float w = sm.x * mv_season.x;
			// winter: a crown is bare once the zone weight passes the tree's own hash (the zone's edge mixes bare and
			// green trees), a few dry leaves cling on (beech, oak); bushes thin a little under the snow
			float bare = season_kind == 2 ? clamp((w - th * 0.35) * 3.0, 0.0, 1.0) : w;
			v_season = vec4(w, sm.x * mv_season.y, bare, th);
			if (v_card < bare * (season_kind == 2 ? 0.93 : 0.3)) off = vec2(0.0);
		}
		v_col = COLOR.rgb;
		v_col2 = vec3(0.82) * col2;
		if (inst_kind > 0) {
			vec3 land = inst_kind == 1 ? INSTANCE_CUSTOM.rgb : vec3(1.0);
			if (!tint_part) v_col = (base_col.w > 0.5 ? base_col.rgb : COLOR.rgb) * land;
			else if (inst_kind == 2) v_col = COLOR.rgb * (INSTANCE_CUSTOM.a > 0.5 ? INSTANCE_CUSTOM.rgb : tint_col);   // Look.site_tree_tints
			v_col2 = (tint_part ? vec3(0.82) : v_col / max(land, vec3(1e-3))) * col2 * land;
		}
		if (has_leaf && tint_part) v_col = leaf_drift(v_col, CUSTOM0.w, MODEL_MATRIX[3].xyz);
		float sc = length(MODEL_MATRIX[0].xyz);
		vec3 nm = NORMAL;
		if (crown_c.w > 0.5 && PROJECTION_MATRIX[3][3] < 0.5) {
			// web VERT_CROWN: the corner in the model's frame (its view offset turned back), relative to the crown
			vec3 oi = transpose(mat3(MODEL_MATRIX)) * (mat3(INV_VIEW_MATRIX) * vec3(off * sc, 0.0)) / max(sc * sc, 1e-6);
			vec3 rel = (centre + oi - crown_c.xyz) * crown_ir;
			float rl = length(rel);
			nm = normalize(normalize(rel * crown_ir + vec3(0.0, 1e-4, 0.0)) * 0.86 + normalize(NORMAL + vec3(0.0, 1e-4, 0.0)) * 0.14
				+ vec3(0.0, 0.1, 0.0));
			if (tint_part && (!painted || has_leaf)) {
				// the vertex colour's hue only (web hueC = vColor / vColor.g): v_col is the vertex colour x the tint, so
				// / its green leaves hueC x the tint (the part's mean green on an older bake). Unpainted: shaded by depth
				// in the crown and height (a lit top, a shaded underside, a darker and cooler core) and by the corner's
				// place in its own clump (0.875, that term's mean, without the clumps). Painted: crownPlane by the clump.
				vec3 k;
				if (painted) {
					k = crown_plane((CUSTOM0.xyz - crown_c.xyz) * crown_ir, crown_core);
				} else {
					float outc = smoothstep(0.25, 1.05, rl);
					float ups = smoothstep(0.18, 0.82, clamp(rel.y / max(rl, 1e-3) * 0.5 + 0.5, 0.0, 1.0));
					float upk = 0.875;
					if (has_leaf) {
						vec3 rk = centre + oi - CUSTOM0.xyz;
						upk = 0.6 + 0.55 * smoothstep(0.3, 0.74, clamp(rk.y / max(length(rk), 1e-3) * 0.5 + 0.5, 0.0, 1.0));
					}
					k = (mix(0.6, 1.0, outc) * (0.7 + 0.34 * ups) * upk) * mix(crown_core, vec3(1.0), outc * (0.55 + 0.45 * ups));
				}
				v_col *= k / max(has_leaf ? CUSTOM1.x : crown_vc.g, 1e-3);
				// v_col2 = 0.82 (the vertex colour's stand-in) x col2 x land: the part's mean hue instead
				v_col2 *= crown_vc / max(crown_vc.g, 1e-3) * k / 0.82;
			}
		}
		vec4 v = MODELVIEW_MATRIX * vec4(centre, 1.0);
		v_ctr = v.xyz;
		if (botanical_reach > 0.0 && PROJECTION_MATRIX[3][3] < 0.5 && (CAMERA_VISIBLE_LAYERS & MV_MIRROR_LAYERS) != 0u) {
			// The nearby leaf blades supply the contour. Turn the remaining
			// shaded core onto a stable branch plane, never a camera sprite.
			float d = botanical_distance(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz, MODEL_MATRIX[1].xyz, season_kind);
			float keep = 1.0 - smoothstep(0.57, 0.92, d / botanical_reach);
			// Fixed sails have zero UV2. Scaling a zero offset never removes them.
			if (dot(UV2, UV2) < 0.000001) {
				v_fixed_cut = keep;
				if (keep >= 1.0) v.xyz = MODELVIEW_MATRIX[3].xyz;
			}
			float t = dot(centre, vec3(7.3, 2.1, -5.3));
			vec3 u = vec3(cos(t), 0.0, sin(t));
			float tilt = sin(t * 1.64) * 1.33;
			vec3 w = vec3(-u.z * cos(tilt), sin(tilt), u.x * cos(tilt));
			vec3 inner = mat3(MODELVIEW_MATRIX) * (u * off.x + w * off.y);
			// Cant each spray along its own branch. Lift the two opposing
			// corners on a diagonal so the middle distance has a folded edge.
			float middle = 1.0 - smoothstep(59.0, 132.0, d);
			float twist = off.x * off.y / max(length(off), 0.001);
			inner += mat3(MODELVIEW_MATRIX) * cross(u, w) * twist * 0.58;
			vec3 far_off = mix(vec3(off * sc, 0.0), inner * 1.13, middle);
			v.xyz += far_off * (1.0 - keep);
			vec3 motion = botanical_sway(MODEL_MATRIX[3].xyz, centre.y, length(MODEL_MATRIX[1].xyz));
			motion += vec3(mv_wind.x, 0.0, mv_wind.y) * middle * mv_wind.z * sc * 0.017 * sin(t + mv_wind.w * 2.22);
			v.xyz += mat3(VIEW_MATRIX) * motion;
		} else {
			v.xy += off * sc;
		}
		VERTEX = v.xyz;
		v_n0 = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
		NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * nm);
		v_wp = (INV_VIEW_MATRIX * v).xyz;
	}
}

void fragment() {
	if (leaf > 0.5 && mv_leaf_cut(VERTEX, FRAGCOORD.xy, CAMERA_VISIBLE_LAYERS)) discard;
	if (v_fixed_cut > 0.0 && fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584)))) < v_fixed_cut) discard;
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.y)) discard;   // the follow camera's near fade (look.gdshaderinc)
	vec4 c = mv_colour_sample(albedo);
	if (tex_mode > 0) {
		vec4 tx = texture(albedo_lin, UV);
		c.rgb *= mv_flora_albedo(tex_mode, tx, use_vertex_color ? v_col : vec3(1.0), use_vertex_color ? v_col2 : col2, painted);
		c.a *= tx.a;
	} else {
		c *= mv_colour_sample(texture(albedo_tex, UV));
		if (use_vertex_color) c.rgb *= v_col;   // three vertexColors: rgb only (the bake's instance colours carry alpha 0)
	}
	if (v_season.x + v_season.y > 0.001) {
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;   // the bake's crown-volume normal
		float lum = mv_lum(c.rgb);
		if (v_season.y > 0.001) {
			// autumn by tree: the species' hue shifted by the tree's own hash (gold, orange, red, russet, a few still
			// yellow-green), a little per card; the inside of the crown turns last. Bushes: half go russet.
			float p = clamp(season_hue * 0.6 + (v_season.w - 0.5) * 0.7 + (v_card - 0.5) * 0.18 + 0.2, 0.0, 1.0);
			vec3 pal = p < 0.25 ? mix(vec3(0.52, 0.55, 0.08), vec3(0.85, 0.62, 0.05), p * 4.0)
				: p < 0.5 ? mix(vec3(0.85, 0.62, 0.05), vec3(0.88, 0.36, 0.04), p * 4.0 - 1.0)
				: p < 0.75 ? mix(vec3(0.88, 0.36, 0.04), vec3(0.62, 0.12, 0.04), p * 4.0 - 2.0)
				: mix(vec3(0.62, 0.12, 0.04), vec3(0.42, 0.16, 0.06), p * 4.0 - 3.0);
			if (season_kind == 3) pal = mix(vec3(0.5, 0.16, 0.05), vec3(0.7, 0.5, 0.1), v_card);
			float turn = v_season.y * mix(0.62, 1.0, smoothstep(-0.5, 0.3, up)) * (season_kind == 3 ? step(v_season.w, 0.5) : 1.0);
			c.rgb = mix(c.rgb, pal * (lum / mv_lum(pal)) * 1.15, turn);
		}
		if (v_season.x > 0.001) {
			// winter: the leaves left on a bare crown are dry brown; bushes go dark; snow on what faces the sky
			if (season_kind == 2) c.rgb = mix(c.rgb, vec3(0.3, 0.16, 0.06) * clamp(lum / 0.29, 0.6, 1.2), v_season.z);
			else c.rgb *= mix(1.0, 0.75, v_season.x);
			float nz = mv_fbm4(look_noise, v_wp.xz / 1.3 + v_wp.y * 0.4) - 0.5;
			float hold = season_kind == 2 ? 1.0 - 0.75 * v_season.z : 1.0;   // dry leaves shed the snow
			c.rgb = mix(c.rgb, MV_SNOW, smoothstep(0.15, 0.55, up + nz * 0.6) * smoothstep(0.2, 0.6, v_season.x) * hold);
		}
	}
	ALBEDO = c.rgb;
	// a card takes its light and shadow at its centre, 0.45 m out of the crown along its crown-volume normal (web flora
	// VERT_BILL_WP): one soft value per card, painted dapples instead of shadow-map edges running across the cards
	LIGHT_VERTEX = v_ctr + (FRONT_FACING ? v_n0 : -v_n0) * 0.45;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = 1.0;
	AO_LIGHT_AFFECT = mv_ao_affect(ALBEDO, length(VERTEX));   // web post.js GTAO share (look.gdshaderinc)
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);   // the env fog with the web's near fade (look.gdshaderinc)
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, vec3(0.0));
	FOG = vec4(0.0);
#endif
	METALLIC = 0.0;
	ALBEDO = mv_surface_out(ALBEDO);
}

// the flora light (render/flora.gdshader): keep the two in step
void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
	float ndl = dot(N, L);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float lit = smoothstep(-0.03, 0.09, ndl) * sh;
		float soft = clamp((ndl + look_a.z) / (1.0 + look_a.z), 0.0, 1.0);
		float inc = clamp(ndl, 0.0, 1.0);
		float planes = 0.27 + 0.32 * smoothstep(0.16, 0.35, inc) + 0.41 * smoothstep(0.57, 0.79, inc);
		vec3 col = LIGHT_COLOR;
		DIFFUSE_LIGHT += col * (lit * mix(0.17 + 0.83 * inc, planes, 0.62) + (1.0 - lit) * soft * 0.075 * sh) / PI;
		float ndv = clamp(dot(N, V), 0.0, 1.0);
		float fres = (1.0 - ndv) * (1.0 - ndv); fres *= fres;
		float back = 0.4 + 0.6 * clamp(dot(-V, L), 0.0, 1.0);
		SPECULAR_LIGHT += col * mix(ALBEDO, vec3(1.0), 0.35) * (1.7 * look_a.x * fres * clamp(ndl * 0.6 + 0.55, 0.0, 1.0) * back * sh) / PI;
		float bt = clamp(dot(-V, L), 0.0, 1.0); bt *= bt * bt;
		DIFFUSE_LIGHT += col * (look_b.x * (0.25 + bt) * (0.4 + 0.6 * sh) * clamp(0.7 - ndl * 0.5, 0.0, 1.0)) / PI;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		DIFFUSE_LIGHT += mv_ambient_at(nw, lit, look_a.w, v_wp, INV_VIEW_MATRIX[3].xyz) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(abs(ndl) * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
