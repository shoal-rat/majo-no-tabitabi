// Shared by the lit small-life bodies (small_bird / small_insect / small_frog): the look's toon light (the sun term and
// ambient block of render/toon.gdshader; the environment's own ambient is black) and the instance-data helpers.
// Knobs as the web life material (userData.look rim .55, wrap .55, shadowTint .8; insects trans .5).
#include "res://render/look.gdshaderinc"

uniform vec4 look_a = vec4(0.55, 0.0, 0.55, 0.8);   // rim, spec, wrap, shadowTint
uniform float look_trans = 0.0;                      // back-lit translucency (insect wings)
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;
varying vec3 v_col;

// a colour packed by small.gd as 8-bit sRGB channels r + g·256 + b·65536 (exact in a float) → linear
vec3 sm_rgb(float packed) {
	uint p = uint(max(packed, 0.0) + 0.5);
	vec3 s = vec3(float(p & 255u), float((p >> 8u) & 255u), float((p >> 16u) & 255u)) / 255.0;
	return pow(s, vec3(2.2));
}

vec3 sm_rot_z(vec3 p, float a) { float c = cos(a), s = sin(a); return vec3(c * p.x - s * p.y, s * p.x + c * p.y, p.z); }
vec3 sm_rot_x(vec3 p, float a) { float c = cos(a), s = sin(a); return vec3(p.x, c * p.y - s * p.z, s * p.y + c * p.z); }

void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
	float ndl = dot(N, L);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float band = smoothstep(-0.03, 0.09, ndl);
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
		if (look_trans > 0.0) {
			float bt = clamp(dot(-V, L), 0.0, 1.0); bt *= bt * bt;
			DIFFUSE_LIGHT += col * (look_trans * (0.25 + bt) * (0.4 + 0.6 * sh) * clamp(0.7 - ndl * 0.5, 0.0, 1.0)) / PI;
		}
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		DIFFUSE_LIGHT += mv_ambient(nw, lit, look_a.w) / PI;
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e, 0.9, 1.6);
	}
}
