// Instanced skinned bodies (herds, City of Magic folk): vat.gdshaderinc skinning + the look's toon light (the same
// sun term and ambient block as render/toon.gdshader). Albedo = baked vertex colour × the instance tint.
// Knobs as the web herd material (userData.look rim .5, wrap .5, shadowTint .8): look_a = (rim, spec, wrap, shadowTint).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"
#include "res://systems/life/vat.gdshaderinc"

uniform vec4 look_a = vec4(0.5, 0.0, 0.5, 0.8);
uniform float band_off = 0.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;
varying vec3 v_col;

void vertex() {
	mat4 sk = vat_skin(CUSTOM0, CUSTOM1, INSTANCE_CUSTOM.xyz);
	VERTEX = (sk * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mat3(sk) * NORMAL);
	v_col = COLOR.rgb * vat_tint(INSTANCE_CUSTOM.w);
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = v_col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
	float ndl = dot(N, L);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float band = smoothstep(-0.03, 0.09, ndl + band_off);
		float lit = band * sh;
		float wrap = look_a.z;
		float soft = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
		float inc = clamp(ndl, 0.0, 1.0);
		float planes = 0.27 + 0.32 * smoothstep(0.16, 0.35, inc) + 0.41 * smoothstep(0.57, 0.79, inc);
		vec3 col = LIGHT_COLOR;
		DIFFUSE_LIGHT += col * (lit * mix(0.17 + 0.83 * inc, planes, 0.62) + (1.0 - lit) * soft * 0.075 * sh) / PI;
		float ndv = clamp(dot(N, V), 0.0, 1.0);
		float fres = (1.0 - ndv) * (1.0 - ndv); fres *= fres;
		float back = 0.4 + 0.6 * clamp(dot(-V, L), 0.0, 1.0);
		float toL = clamp(ndl * 0.6 + 0.55, 0.0, 1.0);
		SPECULAR_LIGHT += col * mix(ALBEDO, vec3(1.0), 0.35) * (1.7 * look_a.x * fres * toL * back * sh * mv_light.z) / PI;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		DIFFUSE_LIGHT += mv_ambient(nw, lit, look_a.w) / PI;
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e, 0.9, 1.6);
	}
}
