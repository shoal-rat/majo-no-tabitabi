// The baked world's camera-facing foliage cards (web src/world/flora/material.js FLORA_BILL) in the look: the bake moved
// every card corner by its offset in the object XY plane and kept the offset in UV2. The corner goes back to the card
// centre and the offset is applied in view space, scaled by the instance scale, so each card faces the camera (as in
// systems/world/flora_card.gdshader). The normals stay the bake's crown-volume normals, and the light is the flora
// leaf light of render/flora.gdshader (wrap, rim, translucency, the web ambient), so a backlit crown reads as a shaded
// mass instead of going black (the environment's own ambient is black: the look carries ambient in light()).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled, skip_vertex_transform;

#include "res://render/look.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform bool use_vertex_color = true;
uniform float alpha_scissor = 0.5;
uniform vec4 look_a = vec4(0.28, 0.0, 0.55, 1.0);
uniform vec4 look_b = vec4(0.75, 24.0, 0.0, 0.0);
uniform float leaf = 1.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;

void vertex() {
	vec2 off = UV2;
	vec3 centre = VERTEX - vec3(off, 0.0);
	float sc = length(MODEL_MATRIX[0].xyz);
	vec4 v = MODELVIEW_MATRIX * vec4(centre, 1.0);
	v.xy += off * sc;
	VERTEX = v.xyz;
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	v_wp = (INV_VIEW_MATRIX * v).xyz;
}

void fragment() {
	vec4 c = albedo * texture(albedo_tex, UV);
	if (use_vertex_color) c.rgb *= COLOR.rgb;   // three vertexColors: rgb only (the bake's instance colours carry alpha 0)
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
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
		DIFFUSE_LIGHT += col * (look_b.x * leaf * (0.25 + bt) * (0.4 + 0.6 * sh) * clamp(0.7 - ndl * 0.5, 0.0, 1.0)) / PI;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		DIFFUSE_LIGHT += mv_ambient(nw, lit, look_a.w) / PI;
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(abs(ndl) * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e, 0.9, 1.6);
	}
}
