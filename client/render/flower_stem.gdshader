// The flower sea's stems (chapter three; systems/look/flower_sea.gd builds the mesh and the material). Every baked
// instance of world source "flowerSea:stems" (its transform: the foot on the ground, its height along +y, the bake's
// 3–4 cm width along x and z; its colour: white, tinted olive by the grey return) is drawn as a real stem: a 5 → 3 mm
// strip turned to the camera about its own length with a slight bow (its top stays on the head), and two narrow leaves
// low on it, curving out and down. The bake's width is ignored: widths are in metres.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled, alpha_to_coverage;

#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"

uniform vec3 stem_col : source_color = vec3(0.373, 0.541, 0.235);
uniform vec3 leaf_col : source_color = vec3(0.30, 0.47, 0.20);
uniform vec2 width = vec2(0.005, 0.003);      // m at the foot, at the top
uniform vec2 lod = vec2(10.0, 30.0);          // m: the leaves (low in the grass) to x, the stem (sub-pixel) to y
uniform vec4 look_a = vec4(0.12, 0.0, 0.5, 1.0);
uniform vec4 look_b = vec4(0.5, 24.0, 0.0, 0.0);
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;
varying flat float v_leaf;
varying float v_thin;
varying float v_gloss;

#include "res://render/flower.gdshaderinc"

void vertex() {
	vec3 s_o = MODEL_MATRIX[3].xyz;
	mat3 s_m = mat3(MODEL_MATRIX);
	vec3 s_ax = s_m[1];                                   // foot → top (world, its length = the stem's height)
	float s_j = fract(sin(dot(s_o.xz, vec2(41.31, 17.77))) * 9631.7);
	float s_a = s_j * 6.283 + 1.3;
	vec3 s_bow = vec3(cos(s_a), 0.0, sin(s_a));
	int leaf = int(UV2.x + 0.5);
	vec3 p;
	vec3 n;
	if (leaf == 0) {
		float y = UV.y;
		p = s_ax * y + s_bow * (0.035 * length(s_ax) * sin(3.1416 * y));
		vec3 tang = normalize(s_ax + s_bow * (0.11 * length(s_ax) * cos(3.1416 * y)));
		vec3 view = CAMERA_POSITION_WORLD - (s_o + p);
		vec3 sd = normalize(cross(tang, view) + vec3(1e-5, 0.0, 0.0));
		p += sd * UV.x * 0.5 * mix(width.x, width.y, y);
		n = normalize(cross(sd, tang));
		n = normalize(n * sign(dot(n, view)) + 0.6 * sd * UV.x);
	} else {
		// a leaf: from its node on the stem out and up, then bending down; UV.x across (-1..1), UV.y base .. tip
		float k = float(leaf);
		float a = s_a + 2.4 * k + 0.7 * s_j;
		vec3 out_d = vec3(cos(a), 0.0, sin(a));
		vec3 side = vec3(-out_d.z, 0.0, out_d.x);
		float len = 0.09 + 0.05 * fract(s_j * 5.0 + k * 0.3);
		float t = UV.y;
		vec3 base = normalize(s_ax) * (0.07 + 0.13 * k + 0.05 * s_j);
		float rise = 0.75 - 0.55 * k * 0.5;
		p = base + out_d * (t * len) + vec3(0.0, 1.0, 0.0) * (t * len * rise - t * t * len * 0.55);
		p += side * UV.x * 0.014 * (0.8 + 0.4 * s_j);
		vec3 tang = normalize(out_d + vec3(0.0, rise - 1.1 * t, 0.0));
		n = normalize(cross(tang, side));
		n = normalize(n + vec3(0.0, 0.5, 0.0));
	}
	VERTEX = inverse(s_m) * p;
	float s_d = distance(CAMERA_POSITION_WORLD, s_o);
	if (s_d > (leaf == 0 ? lod.y : lod.x)) {
		VERTEX = vec3(0.0);   // one point: no raster cost
	}
	NORMAL = normalize(transpose(s_m) * n);
	v_leaf = float(leaf);
	v_wp = s_o + p;
}

void fragment() {
	if (mv_follow_focus.w < 0.0 && mv_leaf_cut(VERTEX, FRAGCOORD.xy, CAMERA_VISIBLE_LAYERS)) discard;
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.y)) discard;   // the follow camera's near fade (look.gdshaderinc)
	vec3 c;
	float a = 1.0;
	if (v_leaf < 0.5) {
		c = mv_linear_input(stem_col) * (0.72 + 0.28 * (1.0 - UV.x * UV.x)) * mix(0.8, 1.05, UV.y);
		v_thin = 0.3;
	} else {
		// a lance: widest a third of the way, a midrib, darker toward the stem
		float t = UV.y;
		float w = pow(sin(3.1416 * pow(t, 0.75)), 0.7) * (1.0 - 0.15 * t);
		a = smoothstep(w + 0.04, w - 0.04, abs(UV.x));
		float rib = 1.0 - smoothstep(0.0, 0.12, abs(UV.x));
		c = mv_linear_input(leaf_col) * mix(0.75, 1.05, t) * (1.0 + 0.18 * rib);
		v_thin = 0.8;
	}
	c *= COLOR.rgb;
	float wash = mv_fbm4(look_noise, v_wp.xz / 37.0) - 0.5;
	c *= vec3(1.0 + 0.05 * wash, 1.0, 1.0 - 0.05 * wash);
	v_gloss = 0.0;
	ALBEDO = c;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(32.0, 128.0);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);   // the env fog with the web's near fade (look.gdshaderinc)
	ALBEDO = mv_surface_out(ALBEDO);
}
