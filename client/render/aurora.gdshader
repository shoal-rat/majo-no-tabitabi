shader_type spatial;
// Northern lights over the Calf Water (systems/regions/places/calf_water.gd): curtains hung in folds over the sea, sharp
// and green at the hem, going out in violet above; rays run along them. Added to the sky, never in front of an overcast.
// UV: x along the curtain in units of its height, y 0 the hem .. 1 the top. COLOR.r: a curtain's share, g its number.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://render/additive.gdshaderinc"
#include "res://render/look.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform float show = 0.0;                    // 0 no aurora tonight .. 1

varying float v_on;

void vertex() {
	float t = TIME;
	float s = UV.x * 1.7 + COLOR.g * 11.0;
	VERTEX.z += (sin(s * 1.3 + t * 0.043) + 0.6 * sin(s * 2.9 - t * 0.061)) * 34.0;
	VERTEX.x += sin(s * 0.9 - t * 0.037) * 26.0;
	VERTEX.y += sin(s * 0.7 + t * 0.050) * 16.0;
	v_on = show * smoothstep(0.55, 0.95, mv_sky.x) * (1.0 - 0.9 * smoothstep(0.30, 0.75, mv_sky.z));
	if (v_on < 0.004)
		VERTEX = vec3(0.0, -4000.0, 0.0);         // by day nothing is drawn at all
}

void fragment() {
	float t = TIME, x = UV.x + COLOR.g * 3.7, y = UV.y;
	float fold = texture(look_noise, vec2(x * 0.110 + t * 0.0016, 0.13 + COLOR.g * 0.31)).r;
	float ray = texture(look_noise, vec2(x * 0.62 - t * 0.0052, 0.40 + t * 0.0011)).g;
	float fine = texture(look_noise, vec2(x * 2.30 + t * 0.0110, 0.71)).b;
	float hem = 0.05 + 0.10 * texture(look_noise, vec2(x * 0.27 + t * 0.003, 0.9)).a;
	float tall = mix(0.38, 1.0, smoothstep(0.30, 0.70, ray)) * mix(0.75, 1.0, fine);
	float up = clamp((y - hem) / max(tall - hem, 0.05), 0.0, 1.0);
	float glow = smoothstep(hem - 0.045, hem + 0.02, y) * pow(1.0 - up, 1.7);
	glow *= mix(0.45, 1.35, smoothstep(0.34, 0.72, ray)) * mix(0.70, 1.15, fine);
	glow *= smoothstep(0.30, 0.56, fold) * COLOR.r;
	float ends = smoothstep(0.0, 0.9, UV.x) * smoothstep(0.0, 0.9, UV2.x);
	vec3 low = vec3(0.10, 0.95, 0.52), mid = vec3(0.08, 0.62, 0.66), high = vec3(0.46, 0.20, 0.72);
	vec3 c = mix(mix(low, mid, smoothstep(0.10, 0.45, up)), high, smoothstep(0.40, 0.95, up));
	c = mix(c, vec3(0.80, 1.0, 0.86), 0.35 * smoothstep(hem + 0.05, hem, y));
	MV_ADD(c * glow * ends * v_on * 0.62)
}
