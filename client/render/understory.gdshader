shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/lands.gdshaderinc"
#include "res://render/sightline.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

#include "res://render/meadow.gdshaderinc"

// Small plants (systems/world/understory.gd, meshes field_plants.gd). UV.x says what a vertex is: BRASS stone, BLOOM a
// petal, which carries only its shading and takes one of the land's two flower colours here, anything else leaf and stalk,
// drawn a little toward the tips of the land's grass. UV.y: how much of its own normal a leaf keeps (a bush's round form).
uniform float reach = 76.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
varying vec3 pigment;
varying float leaf;
varying float form;
const float STONE = 4.0;
const float BLOOM = 7.0;

void vertex() {
	vec3 anchor = MODEL_MATRIX[3].xyz;
	float camera_d = length(CAMERA_POSITION_WORLD - anchor);
	float keep = 1.0 - smoothstep(reach * 0.66, reach, camera_d);
	float tone = fract(dot(anchor.xz, vec2(0.7583, 0.6241)));
	float h = max(VERTEX.y, 0.0);
	leaf = step(0.5, abs(UV.x - STONE));
	form = UV.y;
	pigment = COLOR.rgb;
	if (keep > 0.0) {
		vec2 lu = (anchor.xz + 2560.0) / 5120.0;
		if (UV.x > BLOOM - 0.5) {
			vec3 petal = textureLod(mv_land, vec3(lu, fract(tone * 7.3) < 0.7 ? 6.0 : 7.0), 0.0).rgb;
			pigment *= petal * petal * 1.25;
		} else if (leaf > 0.5) {
			vec3 tip = textureLod(mv_land, vec3(lu, 4.0), 0.0).rgb;
			tip *= tip;
			pigment *= mix(vec3(1.0), tip / max(0.05, mv_lum(tip)), 0.35);
		} else {                                // a stone is a piece of the land's own rock
			vec3 rock = textureLod(mv_land, vec3(lu, 3.0), 0.0).rgb;
			rock *= rock;
			pigment = mix(pigment, rock * clamp(mv_lum(pigment) / 0.30, 0.55, 1.25), 0.8);
		}
	}
	pigment *= 0.82 + 0.36 * tone;
	if (keep > 0.0) {
		float wave = sin(mv_wind.w * 2.4 + dot(anchor.xz, vec2(0.65, 0.84)));
		vec2 gust = mv_wind.xy * mv_wind.z * (0.48 + 0.37 * wave);
		if (leaf > 0.5) {
			vec3 trail = meadow_contact(anchor.xz, anchor.y);
			vec2 dx = gust * (h * 0.125) + trail.xy * 0.73;
			vec3 sway = vec3(dx.x, -0.42 * trail.z, dx.y) * h * min(1.0, h * 2.0);
			VERTEX += transpose(mat3(MODEL_MATRIX)) * sway / max(0.001, length(MODEL_MATRIX[1].xyz));
		}
		pigment *= mix(mix(mix(vec3(0.72, 0.74, 0.80), vec3(0.47, 0.62, 0.84), leaf), vec3(1.16, 1.13, 1.03), smoothstep(-0.04, 0.62, h / mix(0.16, 1.0, leaf))),
			vec3(1.08, 1.06, 1.02), form);   // (the round forms carry their own shade)
		if (mv_season.x + mv_season.y > 0.001) {
			vec4 season = mv_season_at(anchor.xz);
			pigment *= mix(vec3(1.0), vec3(1.68, 0.71, 0.42), leaf * season.x * mv_season.y);
			pigment = mix(pigment, MV_SNOW, season.x * mv_season.x * smoothstep(0.0, 0.22, h));
		}
	}
	VERTEX *= keep;
}

void fragment() {
	if (leaf > 0.5 && mv_leaf_cut(VERTEX, FRAGCOORD.xy, CAMERA_VISIBLE_LAYERS)) discard;
	ALBEDO = pigment;
	float far = length(VERTEX);
	if (leaf < 0.5 && far < 24.0) {       // a stone close by: rain streaks and worn brows, crusts of lichen on its back, moss from the turf up
		vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		vec2 at = abs(n.y) > 0.62 ? p.xz : abs(n.x) > abs(n.z) ? p.zy : p.xy;
		float k = 1.0 - smoothstep(13.0, 24.0, far), lod = log2(max(far * 0.35, 1.0));
		vec4 a = textureLod(look_noise, at / 1.7, lod), b = textureLod(look_noise, at / 0.43 + 0.3, lod + 2.0);
		float wear = smoothstep(0.38, 0.62, 0.55 * a.g + 0.45 * b.r);
		ALBEDO *= mix(vec3(1.0), mix(vec3(0.76, 0.80, 0.89), vec3(1.15, 1.11, 1.02), wear), k);
		ALBEDO *= 1.0 - 0.30 * k * smoothstep(0.030, 0.012, abs(a.r - 0.5)) * smoothstep(0.42, 0.55, b.b);       // (a crack)
		float crust = smoothstep(0.575, 0.60, 0.6 * b.g + 0.4 * a.b) * smoothstep(-0.1, 0.5, n.y);
		ALBEDO = mix(ALBEDO, mv_lum(ALBEDO) * vec3(1.24, 1.30, 0.72), 0.62 * k * crust);
	}
	ROUGHNESS = 0.89;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, vec3(0.0));
	FOG = vec4(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		n = normalize(mix(n, vec3(0, 1, 0), leaf * (0.69 - 0.27 * form)));
		float lit = dot(n, normalize(mat3(INV_VIEW_MATRIX) * LIGHT));
		float key = smoothstep(-0.17, 0.14, lit);
		float band = 0.16 + 0.46 * key + 0.38 * smoothstep(0.34, 0.81, lit);
		DIFFUSE_LIGHT += (mv_ambient(n, key * ATTENUATION, 1.0) + LIGHT_COLOR * band * ATTENUATION) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0, dot(NORMAL, LIGHT)) / PI;
	}
}
