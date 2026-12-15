// Loose petals of the flower sea (the broom's wake, the wind whirl; systems/look/flower_sea.gd): a CPUParticles3D draws
// one small curved card per particle (systems/look/flower_sea.gd petal_mesh, 4 cm). The particle colour is the band
// colour and picks the petal (render/flower.gdshaderinc: poppy, cornflower floret, buttercup, daisy ray) from
// render/tex/flower_petals.png. Each petal tumbles about its own random axis (INSTANCE_CUSTOM.x: the particle's angle,
// spun by its angular velocity; .z: a random 0..1, the particle's anim offset) and rocks with a flutter as it falls.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled, alpha_to_coverage;

#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"

uniform sampler2D petal_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 look_a = vec4(0.16, 0.0, 0.45, 1.0);
uniform vec4 look_b = vec4(0.4, 24.0, 0.0, 0.0);
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;
varying flat float v_tile;
varying float v_thin;
varying float v_gloss;

#include "res://render/flower.gdshaderinc"

void vertex() {
	float s = INSTANCE_CUSTOM.z;
	vec3 ax = normalize(vec3(sin(s * 51.3), 0.35 + 0.65 * cos(s * 37.1), sin(s * 23.7 + 1.0)));
	vec3 ax2 = normalize(cross(ax, vec3(0.3, 1.0, 0.1)));
	// flutter: a quick rock about the petal's length, slower in the second half of its life
	float fl = sin(TIME * (6.0 + 5.0 * s) + s * 40.0) * mix(0.9, 0.5, INSTANCE_CUSTOM.y);
	vec3 p = fl_rot(VERTEX, vec3(0.0, 1.0, 0.0), fl);
	vec3 n = fl_rot(NORMAL, vec3(0.0, 1.0, 0.0), fl);
	float a = INSTANCE_CUSTOM.x + s * 6.283;
	p = fl_rot(fl_rot(p, ax, a), ax2, 0.6 * a + s * 3.0);
	n = fl_rot(fl_rot(n, ax, a), ax2, 0.6 * a + s * 3.0);
	VERTEX = p;
	NORMAL = n;
	v_tile = float(fl_species(COLOR.rgb)) * 0.25;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (mv_follow_focus.w < 0.0 && mv_leaf_cut(VERTEX, FRAGCOORD.xy, CAMERA_VISIBLE_LAYERS)) discard;
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.y)) discard;   // the follow camera's near fade (look.gdshaderinc)
	vec2 uv = vec2(v_tile + clamp(UV.x, 0.0, 1.0) * 0.25, UV.y);
	vec4 t = texture(petal_tex, uv);
	ALBEDO = mv_linear_input(t.rgb) * COLOR.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = uv * vec2(512.0, 128.0);
	v_thin = 1.0;
	v_gloss = v_tile > 0.4 && v_tile < 0.6 ? 0.6 : 0.0;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);   // the env fog with the web's near fade (look.gdshaderinc)
	ALBEDO = mv_surface_out(ALBEDO);
}
