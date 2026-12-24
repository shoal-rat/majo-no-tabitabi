// A seal of wet ink hanging in the air: a brushed ring that never quite closes, three strokes and a dot of vermilion.
// seal.x = how much of it is there (it soaks in from the middle), seal.y = its own number, seal.z = a shiver.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://render/local.gdshaderinc"
#include "res://render/colour_space.gdshaderinc"
MV_LOCAL vec4 seal = vec4(1.0, 0.0, 0.0, 0.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
vec2 turn(vec2 p, float a) { float c = cos(a), s = sin(a); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }

// a stroke from a to b, thick where the brush came down and thin where it left
float stroke(vec2 p, vec2 a, vec2 b, float w0, float w1, float seed) {
	vec2 d = b - a;
	float u = clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0);
	float w = mix(w0, w1, u) * (0.82 + 0.36 * noise(vec2(u * 6.0, seed)));
	return length(p - a - d * u) - w;
}

void fragment() {
	vec2 q = (UV * 2.0 - 1.0) * vec2(1.0, -1.0);
	float n = seal.y;
	q += (vec2(noise(q * 3.0 + TIME * 0.5 + n), noise(q * 3.0 - TIME * 0.4 + n + 9.0)) - 0.5) * (0.045 + 0.25 * seal.z);
	float a = atan(q.y, q.x) + n * 0.9;
	float sweep = fract(a / TAU);                                  // where along the ring the brush was
	float ring = abs(length(q) - 0.70) - mix(0.105, 0.030, sweep) * (0.8 + 0.4 * noise(vec2(sweep * 14.0, n)));
	ring = max(ring, (sweep - 0.94) * 2.0);
	vec2 p = turn(q, n * 1.7);
	float d = min(ring, stroke(p, vec2(-0.30, 0.26), vec2(0.34, 0.20), 0.075, 0.035, n));
	d = min(d, stroke(p, vec2(0.02, 0.42), vec2(-0.06, -0.40), 0.070, 0.028, n + 3.0));
	d = min(d, stroke(p, vec2(0.05, -0.02), vec2(0.36, -0.34), 0.055, 0.020, n + 5.0));
	float dry = smoothstep(0.30, 0.62, noise(vec2(a * 9.0, length(q) * 30.0)));     // bristles where the ink ran out
	float ink = smoothstep(0.012, -0.012, d) * mix(1.0, dry, smoothstep(0.55, 0.95, sweep) * step(ring, d + 0.001));
	float there = seal.x * 1.5 - noise(q * 4.0 + n) * 0.5;
	ink *= smoothstep(0.0, 0.25, there - length(q) * 0.35);
	float dot_ = smoothstep(0.075, 0.06, length(q - turn(vec2(0.44, -0.46), n * 0.7))) * smoothstep(0.55, 0.9, seal.x);
	float bloom = pow(max(0.0, 1.0 - length(q)), 2.0) * 0.10 * seal.x;
	ALBEDO = mv_surface_out(mix(vec3(0.045, 0.040, 0.085), vec3(0.72, 0.10, 0.07), dot_));
	ALPHA = clamp(max(ink, dot_) + bloom, 0.0, 1.0);
}
