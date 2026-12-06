// Trees, bushes and plants (also MultiMesh instances): the shared toon light with the web flora knobs (leaves:
// translucency 0.75, rim 0.28, wrap 0.55; trunks: bark rim) and wind sway that grows with height^2 (trunks stay
// stiff, crowns bend) plus leaf flutter. sway_h = the model height in model units; leaf = 1 on crown materials.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

#include "res://render/look.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool use_vertex_color = false;
uniform float alpha_scissor = 0.0;
uniform vec4 look_a = vec4(0.28, 0.0, 0.55, 1.0);
uniform vec4 look_b = vec4(0.75, 24.0, 0.0, 0.0);
uniform float leaf = 1.0;
uniform float sway_h = 7.0;
uniform float sway = 0.035;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;

void vertex() {
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = clamp(VERTEX.y / sway_h, 0.0, 1.5);
	vec2 wd = mv_wind.xy;
	float t = TIME;
	float along = dot(base.xz, wd);
	float gust = 0.5 + 0.5 * sin(along / 140.0 * TAU - t * 0.9);
	float bend = (0.4 + 0.6 * gust + 0.25 * sin(t * 0.8 + base.x * 0.13)) * mv_wind.z * sway * h * h * sway_h;
	vec3 off_world = vec3(wd.x, 0.0, wd.y) * bend;
	vec3 lw = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float fl = leaf * mv_wind.z * 0.03 * h * (sin(t * 4.1 + dot(lw, vec3(1.7, 1.1, 2.3))) + sin(t * 6.3 + dot(lw, vec3(-2.1, 1.9, 0.7))) * 0.5);
	off_world += vec3(fl, fl * 0.6, -fl);
	mat3 m = mat3(MODEL_MATRIX);
	float s2 = max(dot(m[0], m[0]), 1e-8);
	VERTEX += transpose(m) * off_world / s2;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 c = albedo * texture(albedo_tex, UV);
	if (use_vertex_color) c.rgb *= COLOR.rgb;   // three vertexColors: rgb only (the bake's instance colours carry alpha 0)
	ALBEDO = c.rgb;
	if (alpha_scissor > 0.0) { ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = alpha_scissor; }
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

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
		DIFFUSE_LIGHT += col * (look_b.x * leaf * (0.25 + bt) * (0.4 + 0.6 * sh) * clamp(0.7 - ndl * 0.5, 0.0, 1.0)) / PI;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		DIFFUSE_LIGHT += mv_ambient(nw, lit, look_a.w) / PI;
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(abs(ndl) * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e, 0.9, 1.6);
	}
}
