// Trees, bushes and plants (also MultiMesh instances): the shared toon light with the web flora knobs (leaves:
// translucency 0.75, rim 0.28, wrap 0.55; trunks: bark rim) and wind sway that grows with height^2 (trunks stay
// stiff, crowns bend) plus leaf flutter. sway_h = the model height in model units; leaf = 1 on crown materials.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"
#include "res://render/bark.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/botanical_lod.gdshaderinc"
#include "res://render/cast_gate.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool use_vertex_color = false;
uniform float alpha_scissor = 0.0;
uniform vec4 look_a = vec4(0.28, 0.0, 0.55, 1.0);
uniform vec4 look_b = vec4(0.75, 24.0, 0.0, 0.0);
uniform float leaf = 1.0;
// a closed part (trunk, limb, rock, wall: Look._world_flora). The web's tube builder winds a trunk inward, so its near
// side draws as a back face and three lights it on the turned normal (DoubleSide; FrontSide shows the far wall, the
// same light): light() does too. But Godot's SSAO reads the normal buffer, where an inward normal buried the trunk
// in its own occlusion (the web's GTAO works from depth alone): the buffer gets the outward normal (round 14)
uniform bool solid = false;
varying float v_plant_cut;
varying float v_back;   // 1: a solid part's back face (its NORMAL turned out again; light() turns it back)
// the baked world's instanced parts (Look._world_flora; web flora/material.js): the colour rule of the part and its maps
uniform int inst_kind = 0;              // 1 flora (COLOR = vertex x tint c0, INSTANCE_CUSTOM = land c1), 2 site trees (no c0 / c1;
                                        // INSTANCE_CUSTOM = (leaf tint, 1) where Look.site_tree_tints knows the tree)
uniform vec3 tint_col = vec3(0.159, 0.521, 0.078);   // site trees' default leaf tint (web decor.js procTree 0x6fbf4f, linear)
uniform bool tint_part = true;          // web rule "tint": the instance tint (c0) | "mul": the part's colour x the land (c1)
uniform vec4 base_col = vec4(0.0);      // w 1: a "mul" part's own colour (linear; COLOR carries the species tint)
uniform sampler2D vcol_tex : filter_nearest;   // has_vcol: that part's own vertex colours by vertex index (Look._mesh_colours)
uniform bool has_vcol = false;
uniform vec3 col2 = vec3(0.3, 0.45, 0.2);   // web fCol2: where the atlas' tint mask is off (x the land)
// r19: the conifers' needle tiers (season_kind 1, painted) take their tint toward a deep teal-green and lighter: the
// species' dark blue tint under the canopy pigment read a near-black navy (R 0 on screen). The pigment's own split
// then gives a teal shade and a yellow-green lit side, as on the broadleaf crowns.
const vec3 CONIFER_HUE = vec3(0.8, 1.1, 0.5);
const float CONIFER_LIFT = 2.8;
uniform int tex_mode = 0;               // render/look.gdshaderinc mv_flora_albedo
uniform bool painted = false;
uniform bool has_leaf = false;          // the bake kept the leaf clumps (CUSTOM0 = clump centre, phase): web per-clump drift
uniform sampler2D albedo_lin : filter_linear_mipmap, hint_default_white;   // linear data maps (the foliage atlas)
uniform sampler2D bark_lin : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;   // tex_mode 2: the birch bark
uniform float sway_h = 7.0;
uniform float sway = 0.035;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
// story seasons (systems/look/seasons.gd), from the world's part kind (World._season_of → Look._world_flora): 0 untouched,
// 1 conifer crown, 4 trunk / bare crown, 5 fern, 6 flowers / reeds / crops, 7 rock / log / wall
uniform int season_kind = 0;
// the web's surface detail on this part (look.gdshaderinc mv_surface; Look._world_flora from the species: bark on the
// trees' trunks and limbs, rock on the boulders): (layer, albedo amp, bump, metres per tile), fine speckle amp
uniform vec4 surf = vec4(-1.0, 0.0, 0.0, 1.0);
uniform float surf_fine = 0.0;
uniform sampler2DArray surf_tex : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 v_wp;
varying float v_det_h;   // the surface pattern's height at the fragment (0.5 flat): shifts the cel band in light()
varying vec3 v_col;    // the part colour (web vColor x vFCol)
varying vec3 v_col2;   // the second colour (web vColor x vFCol2)
varying vec3 v_season;   // winter, autumn at the plant, its hash

// web material.js (tint parts): every leaf clump drifts in hue (±14 deg about the grey axis) and value by its phase and
// the plant's (web aFx.z; here a hash of the instance origin). Keep in step with render/flora_card.gdshader.
vec3 leaf_drift(vec3 c, float phase, vec3 org) {
	float ip = fract(sin(dot(org.xz, vec2(27.17, 91.31))) * 13758.5453);
	float th = (fract(phase * 7.31 + ip * 3.7) - 0.5) * 0.5, ct = cos(th), st = sin(th);
	vec3 kx = vec3(0.57735);
	return max(c * ct + cross(kx, c) * st + kx * dot(kx, c) * (1.0 - ct), vec3(0.0)) * (0.92 + 0.16 * fract(phase * 13.7 + ip * 5.1));
}

uniform float botanical_reach = 0.0;

void vertex() {
	if (mv_cast_skip(MODEL_MATRIX, PROJECTION_MATRIX)) {   // a shadow pass this instance casts nothing in (cast_gate)
		VERTEX = vec3(0.0);
	} else {
		vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float h = clamp(VERTEX.y / sway_h, 0.0, 1.5);
		vec2 wd = mv_wind.xy;
		float t = TIME;
		float along = dot(base.xz, wd);
		float gust = 0.5 + 0.5 * sin(along / 140.0 * TAU - t * 0.9);
		float bend = (0.4 + 0.6 * gust + 0.25 * sin(t * 0.8 + base.x * 0.13)) * mv_wind.z * sway * h * h * sway_h;
		vec3 off_world = vec3(wd.x, 0.0, wd.y) * bend;
		if (season_kind == 4 || season_kind == 1) {
			off_world = botanical_sway(base, VERTEX.y, length(MODEL_MATRIX[1].xyz));
		}
		vec3 lw = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float fl = leaf * mv_wind.z * 0.03 * h * (sin(t * 4.1 + dot(lw, vec3(1.7, 1.1, 2.3))) + sin(t * 6.3 + dot(lw, vec3(-2.1, 1.9, 0.7))) * 0.5);
		off_world += vec3(fl, fl * 0.6, -fl);
		mat3 m = mat3(MODEL_MATRIX);
		float s2 = max(dot(m[0], m[0]), 1e-8);
		VERTEX += transpose(m) * off_world / s2;
		v_season = vec3(0.0);
		if (season_kind > 0 && mv_season.x + mv_season.y > 0.001) {
			vec4 sm = mv_season_at(base.xz);
			float ih = fract(sin(dot(base.xz, vec2(12.9898, 78.233))) * 43758.5453);
			v_season = vec3(sm.x * mv_season.x, sm.x * mv_season.y, ih);
			// under the snow: every flower, reed and crop, most ferns; in autumn most flowers are over
			float gone = season_kind == 6 ? step(ih, v_season.x * 0.97) + step(ih, v_season.y * 0.6)
				: season_kind == 5 ? step(ih, v_season.x * 0.85) : 0.0;
			if (gone > 0.0) VERTEX = vec3(0.0);
		}
		v_plant_cut = 0.0;
		if (botanical_reach > 0.0 && PROJECTION_MATRIX[3][3] < 0.5 && (CAMERA_VISIBLE_LAYERS & MV_MIRROR_LAYERS) != 0u) {
			float d = botanical_distance(CAMERA_POSITION_WORLD - base, m[1], season_kind);
			// Keep the crown in place during the transition. Scaling an
			// entire pine towards the ground exposed an empty trunk.
			v_plant_cut = 1.0 - smoothstep(0.58, 0.84, d / botanical_reach);
			if (v_plant_cut >= 1.0) VERTEX = vec3(0.0);
		}
		v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		v_col = COLOR.rgb;
		v_col2 = vec3(0.82) * col2;
		if (inst_kind > 0) {
			vec3 land = inst_kind == 1 ? INSTANCE_CUSTOM.rgb : vec3(1.0);
			if (!tint_part) v_col = (base_col.w > 0.5 ? (has_vcol ? texelFetch(vcol_tex, ivec2(VERTEX_ID, 0), 0).rgb : base_col.rgb) : COLOR.rgb) * land;
			else if (inst_kind == 2) v_col = COLOR.rgb * (INSTANCE_CUSTOM.a > 0.5 ? INSTANCE_CUSTOM.rgb : tint_col);   // Look.site_tree_tints
			v_col2 = (tint_part ? vec3(0.82) : v_col / max(land, vec3(1e-3))) * col2 * land;
		}
		if (has_leaf && tint_part) v_col = leaf_drift(v_col, CUSTOM0.w, base);
	}
}

void fragment() {
	if (leaf > 0.5 && mv_leaf_cut(VERTEX, FRAGCOORD.xy, CAMERA_VISIBLE_LAYERS)) discard;
	if (v_plant_cut > 0.0 && fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584)))) < v_plant_cut) discard;
	v_back = solid && !FRONT_FACING ? 1.0 : 0.0;
	if (v_back > 0.5) NORMAL = -NORMAL;
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.y) || mv_drowned(v_wp.y, CAMERA_VISIBLE_LAYERS)) discard;   // the follow camera's near fade (look.gdshaderinc)
	vec4 c = mv_colour_sample(albedo);
	if (tex_mode > 0) {
		// the birch bark (tex_mode 2: web specimenTrees.js barkPart, mat.tex) is a FLORA_TEX read like the atlas (R shade,
		// G tint mask = 1: the part's colour x (0.25 + R)), from its own repeating map
		vec4 tx = tex_mode == 2 ? texture(bark_lin, UV) : texture(albedo_lin, UV);
		vec3 vc = use_vertex_color ? v_col : vec3(1.0);
		if (season_kind == 1 && painted) vc = mix(vc, vec3(mv_lum(vc)) * CONIFER_HUE, 0.85) * CONIFER_LIFT;
		c.rgb *= mv_flora_albedo(1, tx, vc, use_vertex_color ? v_col2 : col2, painted);
		c.a *= tx.a;
	} else {
		c *= mv_colour_sample(texture(albedo_tex, UV));
		if (use_vertex_color) c.rgb *= v_col;   // three vertexColors: rgb only (the bake's instance colours carry alpha 0)
	}
	v_det_h = 0.5;
	if (surf.y > 0.0) {
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 cc = c.rgb;
		v_det_h = mv_surface(surf_tex, look_noise, v_wp, length(VERTEX), surf, surf_fine, cc, wn);
		c.rgb = cc;
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}
	// A few broad, irregular ridges on close trunks and an upward wash of moss near
	// the roots. Sample in world space so neighbouring bark triangles stay continuous.
	if ((season_kind == 4 || surf.x == 11.0 || tex_mode == 2) && length(VERTEX) < 43.0) {
		c.rgb = mv_bark(look_noise, v_wp, MODEL_MATRIX[3].y, length(VERTEX), c.rgb);
	}
	if (v_season.x + v_season.y > 0.001) {
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
		float nz = mv_fbm4(look_noise, v_wp.xz / 1.7 + v_wp.y * 0.3) - 0.5;
		if (season_kind == 5 || season_kind == 6) {
			// autumn bracken turns copper and the last flowers go to seed; what is left in winter is dead and brown
			vec3 dead = (season_kind == 5 ? vec3(0.5, 0.2, 0.05) : vec3(0.42, 0.3, 0.12)) * (0.8 + 0.4 * v_season.z);
			float k = max(v_season.y * (season_kind == 5 ? 0.9 : 0.55), v_season.x);
			c.rgb = mix(c.rgb, dead * (mv_lum(c.rgb) / mv_lum(dead)) * 1.1, k);
		}
		if (v_season.x > 0.001) {
			// snow on what faces the sky: thick on the needle tiers, a cap on stones, stems and the dead fronds
			vec2 lh = season_kind == 1 ? vec2(-0.05, 0.3) : season_kind == 7 || season_kind == 4 ? vec2(0.45, 0.75) : vec2(0.3, 0.6);
			if (season_kind == 1) c.rgb *= mix(1.0, 0.78, v_season.x);
			// winter bark: the green cast of the summer trunks goes grey-brown
			if (season_kind == 4) c.rgb = mix(c.rgb, vec3(mv_lum(c.rgb)) * vec3(1.02, 0.94, 0.86), 0.75 * v_season.x);
			float cov = smoothstep(lh.x, lh.y, up + nz * 0.5) * smoothstep(0.1, 0.5, v_season.x);
			c.rgb = mix(c.rgb, MV_SNOW, cov);
		}
	}
	ALBEDO = c.rgb;
	if (alpha_scissor > 0.0) { ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = alpha_scissor; }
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

void light() {
	vec3 N = v_back > 0.5 ? -NORMAL : NORMAL, L = LIGHT, V = VIEW;
	float ndl = dot(N, L);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float lit = smoothstep(-0.03, 0.09, ndl + (v_det_h - 0.5) * 0.5 * surf.z) * sh;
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
		if (season_kind == 4) {
			float wash = (1.0 - lit) * (0.35 + 0.65 * max(0.0, nw.y + 0.18));
			SPECULAR_LIGHT += mv_hemi_sky * vec3(0.12, 0.16, 0.21) * wash / PI;
		}
		DIFFUSE_LIGHT += mv_ambient_at(nw, lit, look_a.w, v_wp, INV_VIEW_MATRIX[3].xyz) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(abs(ndl) * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
