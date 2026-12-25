shader_type spatial;
// Three strips share the hand and pickup point. A pair of travelling
// filaments winds around the main line and draws in on a live contact.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://render/additive.gdshaderinc"

uniform float len = 5.0;
uniform float phase = 0.0;
uniform float latch = 0.0;
varying float flank;
varying float light;

void vertex() {
	float t = UV.y;
	float strand = sign(VERTEX.z);
	flank = abs(strand);
	vec3 at = (MODELVIEW_MATRIX * vec4(0.0, VERTEX.y, 0.0, 1.0)).xyz;
	vec3 along = normalize(MODELVIEW_MATRIX[1].xyz);
	vec3 sight = normalize(-at);
	vec3 perp = cross(along, sight);
	vec3 side = dot(perp, perp) > 0.0001 ? normalize(perp) : vec3(1.0, 0.0, 0.0);
	vec3 up = cross(side, along);
	float pulse = 6.283185 * (t * clamp(len * 0.49, 1.3, 5.0) - phase * 0.86);
	float bow = sin(3.141593 * t);
	float radius = bow * min(1.0, len) * (0.068 - 0.028 * latch);
	float width = mix(0.053, 0.019, flank) * clamp(length(at) * 0.116, 0.93, 1.8);
	at += (up * sin(pulse) + side * cos(pulse)) * (radius * strand);
	at += side * (0.013 * bow * sin(t * 6.283185 + phase * 3.2));
	VERTEX = at + side * (UV.x * 2.0 - 1.0) * width;
	light = mix(1.0, 0.61 + 0.29 * strand * sin(pulse), flank);
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float hot = 1.0 - smoothstep(0.075, 0.34 + 0.10 * flank, x);
	float glow = exp(-4.2 * x * x) * (1.0 - x);
	float v = fract(UV.y * len * 0.63 - phase * 1.9 + flank * 0.5) - 0.5;
	float run = exp(-240.0 * v * v);
	vec3 gold = mix(vec3(1.0, 0.48, 0.09), vec3(0.09, 0.79, 0.84), latch);
	vec3 colour = gold * (0.69 * glow + 1.1 * run * glow) + vec3(1.0, 0.88, 0.58) * hot;
	MV_ADD(colour * light * (0.84 + 0.26 * latch))
}
