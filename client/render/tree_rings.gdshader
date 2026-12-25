shader_type spatial;
// A slice through an old trunk, polished by sleeves (systems/regions/places/thousand_ring.gd). UV: the place on it, its rim
// at length 1. Every ring is a pale summer and a dark winter line; they stand closer the older the tree was. The rings light
// up from the heart outwards when it is given its light (lit), one of them stands out when it is read (pick).
render_mode diffuse_lambert, specular_disabled, cull_back;
#include "res://render/look.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform float lit = 0.0;                                    // 0..1: how far out
uniform vec2 pick = vec2(-1.0, 0.0);                        // which ring (0..1), how strongly
const float RINGS = 46.0;

varying vec3 v_wp;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(UV), a = atan(UV.y, UV.x);
	vec2 round_ = UV / max(r, 1e-4);
	float wob = texture(look_noise, round_ * 0.11 + r * 0.05).r - 0.5, slow = texture(look_noise, round_ * 0.04 + r * 0.21 + 0.4).g - 0.5;
	float year = pow(clamp(r, 0.0, 1.0), 0.86) * RINGS + wob * 1.9 + slow * 3.0 * r, px = fwidth(year);
	float f = fract(year), n = floor(year), h = fract(sin(n * 12.9898) * 43758.5453);
	float late = smoothstep(0.45, 0.93, f) * (1.0 - smoothstep(0.95, 1.0, f)) * (1.0 - smoothstep(0.35, 0.9, px));
	float grain = texture(look_noise, vec2(a * 9.0, r * 1.3)).b;
	vec3 c = mix(vec3(0.245, 0.092, 0.038), vec3(0.330, 0.140, 0.058), 0.6 * h + 0.4 * grain);
	c = mix(c, vec3(0.560, 0.330, 0.150), smoothstep(0.80, 0.86, r + wob * 0.05));      // the living wood under the bark is pale
	c = mix(c, c * vec3(0.36, 0.30, 0.28), late * (0.55 + 0.45 * h));
	float crack = 1.0;
	for (int i = 0; i < 4; i++) {                             // it split as it dried
		float at = float(i) * 1.71 + 0.4, d = abs(atan(sin(a - at), cos(a - at))) * r;
		crack = min(crack, smoothstep(0.0, 0.010 + 1.5 * fwidth(r), d - 0.012 * smoothstep(0.12 + 0.1 * float(i), 0.95, r) + 0.004 * (grain - 0.5)));
	}
	c *= mix(0.16, 1.0, crack);
	ALBEDO = c;
	vec3 eye = normalize(v_wp - INV_VIEW_MATRIX[3].xyz), back = reflect(eye, vec3(0.0, 1.0, 0.0));
	float wax = 0.03 + 0.55 * pow(1.0 - clamp(-eye.y, 0.0, 1.0), 4.0);
	float glow = smoothstep(r - 0.02, r + 0.04, lit) * (0.35 + 0.65 * late);
	float front = exp(-pow((r - lit) * 22.0, 2.0)) * step(0.001, lit) * step(lit, 1.05);
	float one = exp(-pow((r - pick.x) * 60.0, 2.0)) * pick.y;
	EMISSION = mix(mv_hor, mv_zen, clamp(back.y, 0.0, 1.0)) * wax * 0.10 + vec3(1.0, 0.72, 0.26) * (glow * 0.20 + front * 0.9 + one * 0.85) * crack;
	ROUGHNESS = 0.5;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		float key = smoothstep(-0.05, 0.55, dot(NORMAL, LIGHT));
		DIFFUSE_LIGHT += (mv_ambient(n, key * ATTENUATION, 0.9) * 0.55 + LIGHT_COLOR * key * ATTENUATION) / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0, dot(NORMAL, LIGHT)) / PI;
	}
}
