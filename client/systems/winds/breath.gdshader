shader_type spatial;
// A breath of wind over the land (systems/winds/signs.gd _breaths): where a slope turns the breeze up, or a valley leads it.
// Each breath is a bundle of three thin brush strokes, most of which turn over once on their way, and a few seeds and leaves
// that go with them, over a curve through three points: from below, over the edge, into the open. One MultiMesh, one draw; a
// copy's breath follows from its number, the points are written once when it begins.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix, fog_disabled, skip_vertex_transform;
#include "res://render/look.gdshaderinc"

const float LONG = 0.27;               // of the way a stroke covers

uniform int breath_each = 12;                 // copies a breath: three strokes, then flecks
uniform float breath_now = 0.0;
uniform vec4 breath_from[8];                  // xyz where it begins, w when
uniform vec4 breath_over[8];                  // xyz the point it goes through in its middle, w how long it lives
uniform vec4 breath_into[8];                  // xyz where it ends, w a number of its own
varying flat vec3 v_col;
varying flat float v_kind;             // 0 a stroke, 1 a seed, 2 a leaf
varying vec2 v_q;
varying float v_a;

float hash(float n) { return fract(sin(n * 12.9898 + 4.1) * 43758.5453); }

vec3 curve(int i, float k) {
	vec3 a = breath_from[i].xyz, c = breath_into[i].xyz, b = 2.0 * breath_over[i].xyz - 0.5 * (a + c);
	return mix(mix(a, b, k), mix(b, c, k), k);
}

// the same curve a little to the side, winding loosely round itself: air has no straight lines
vec3 strand(int i, float k, float side, float high, float own) {
	vec3 way = normalize(breath_into[i].xyz - breath_from[i].xyz), out_ = normalize(vec3(way.z, 0.0, -way.x) + vec3(1e-4, 0.0, 0.0));
	float a = k * 9.0 + own;
	return curve(i, k) + out_ * (side + 1.9 * cos(a) + 0.45 * cos(k * 23.0 + own * 2.0)) + vec3(0.0, high + 1.2 * sin(a) + 0.6 * sin(k * 29.0 + own * 3.0), 0.0);
}

// and with its curl: x where on the way, y how large
vec3 stroke(int i, float k, float side, float high, float own, vec2 curl) {
	vec3 way = normalize(breath_into[i].xyz - breath_from[i].xyz);
	float ph = 6.2832 * smoothstep(curl.x - 0.07, curl.x + 0.07, k);
	return strand(i, k, side, high, own) + curl.y * (way * sin(ph) + vec3(0.0, 1.0 - cos(ph), 0.0));
}

void vertex() {
	int i = INSTANCE_ID / breath_each, n = INSTANCE_ID % breath_each;
	float id = float(INSTANCE_ID) + breath_into[i].w * 17.0;
	float k = (breath_now - breath_from[i].w) / max(breath_over[i].w, 0.01), own = hash(id) * 6.2832;
	vec3 eye = CAMERA_POSITION_WORLD, p;
	float at;
	v_q = UV * 2.0 - 1.0;
	if (n < 3) {
		float x = UV.x, lag = hash(id + 1.7) * 0.16;
		at = (k - lag) / (1.0 - 0.16) * (1.0 + LONG) - LONG + x * LONG;
		float side = (float(n) - 1.0) * 2.6 + (hash(id + 2.3) - 0.5) * 2.0, high = (hash(id + 3.1) - 0.5) * 3.0, q = clamp(at, 0.0, 1.0);
		vec2 curl = vec2(0.34 + 0.30 * hash(id + 9.2), step(0.34, hash(id + 5.9)) * (1.3 + 0.9 * hash(id + 6.6)));
		p = stroke(i, q, side, high, own, curl);
		vec3 on = stroke(i, q + 0.004, side, high, own, curl) - p, to = p - eye;
		float d = length(to);
		float wide = max(0.03, d * 0.0038) * (0.25 + 3.0 * x * (1.0 - x) * (0.45 + 0.55 * x)) * (0.8 + 0.5 * hash(id + 4.4));
		p += normalize(cross(on, to) + vec3(0.0, 1e-4, 0.0)) * v_q.y * wide;
		v_a = smoothstep(0.0, 0.2, at) * (1.0 - smoothstep(0.72, 1.0, at)) * smoothstep(0.0, 0.5, x) * (1.0 - smoothstep(0.72, 1.0, x));
		v_a *= mix(0.44, 0.86, smoothstep(20.0, 90.0, d)) * smoothstep(9.0, 24.0, d) * (1.0 - smoothstep(180.0, 260.0, d));
		v_kind = 0.0;
		v_col = mix(vec3(1.0), mv_hor, 0.20);
	} else {
		at = k * 1.2 - 0.2 * hash(id + 1.1);
		p = strand(i, clamp(at, 0.0, 1.0), (hash(id + 2.3) - 0.5) * 9.0, (hash(id + 3.1) - 0.5) * 5.0 - 1.0, own);
		float d = distance(p, eye), spin = breath_now * (2.0 + 3.0 * hash(id + 5.2)) + own;
		v_kind = 1.0 + step(0.6, hash(id + 6.1));
		vec2 c = vec2(step(0.5, UV.x) * 2.0 - 1.0, v_q.y);        // the strip folded up into one square
		v_q = c;
		vec2 q = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * vec2(c.x, c.y * (v_kind < 1.5 ? 1.0 : 0.35 + 0.65 * abs(sin(spin * 1.3))));
		p += (INV_VIEW_MATRIX * vec4(q * max(0.12, d * (0.0032 + 0.0020 * hash(id + 7.7))), 0.0, 0.0)).xyz;
		v_a = smoothstep(0.0, 0.12, at) * (1.0 - smoothstep(0.8, 1.0, at)) * smoothstep(1.5, 5.0, d) * (1.0 - smoothstep(180.0, 260.0, d));
		v_col = v_kind < 1.5 ? vec3(1.0, 0.98, 0.90) : mix(vec3(0.72, 0.34, 0.09), vec3(0.42, 0.52, 0.12), step(0.5, hash(id + 8.3)));
	}
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	float lit = 0.34 + 0.80 * mv_light.y * clamp(mv_lum(mv_sun_col) * 0.32, 0.0, 1.0) + 0.14 * mv_sky.y;
	v_col = mix(v_col * lit, mv_hor, 1.0 - exp(-length(VERTEX) * 0.0007));
	NORMAL = vec3(0.0, 0.0, 1.0);
	if (k < 0.0 || k > 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	}
}

void fragment() {
	float a = v_a;
	if (v_kind < 0.5) {
		a *= pow(1.0 - v_q.y * v_q.y, 1.2);
	} else if (v_kind < 1.5) {
		a *= 1.0 - smoothstep(0.30, 0.95, length(v_q));
	} else {
		a *= 1.0 - smoothstep(0.80, 0.98, max(abs(v_q.x) * 0.62 + abs(v_q.y) * 1.25, length(v_q) * 0.8) * 1.12);
	}
	ALBEDO = mv_surface_out(v_col);
	ALPHA = clamp(a, 0.0, 1.0);
}
