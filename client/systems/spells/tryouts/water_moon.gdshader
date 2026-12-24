// The moon in the tarn. calm 1 = a still disc with its seas; 0 = slivers rocking on the ripples. It lies just over the
// water, so it draws itself over the pond's own shading.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://render/local.gdshaderinc"
#include "res://render/colour_space.gdshaderinc"
#include "res://systems/spells/tryouts/moon_face.gdshaderinc"
MV_LOCAL vec4 moon = vec4(1.0, 0.0, 0.0, 0.0);   // strength, calm

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float calm = moon.y;
	float rough = 1.0 - calm;
	// ripples slide the picture sideways, line by line
	float w = sin(q.y * 23.0 + TIME * 3.1) * 0.6 + sin(q.y * 41.0 - TIME * 4.3 + q.x * 3.0) * 0.4;
	vec2 p = q + vec2(w * (0.012 + 0.20 * rough), sin(q.x * 9.0 + TIME * 2.0) * 0.05 * rough);
	float r = length(p);
	float disc = 1.0 - smoothstep(0.60, 0.625, r);
	float cut = smoothstep(rough * 0.95 - 0.35, rough * 0.95 - 0.05, noise(vec2(q.x * 2.0, q.y * 9.0 + TIME * 0.8)));
	disc *= mix(1.0, cut, smoothstep(0.05, 0.35, rough));
	vec2 m = moon_face(p / 0.61);
	vec3 c = mix(mix(vec3(0.72, 0.60, 0.33), vec3(0.20, 0.27, 0.50), m.x * 0.85), vec3(1.0, 0.92, 0.66), m.y * 0.8);
	c *= 1.0 - 0.22 * smoothstep(0.35, 0.62, r);
	float halo = pow(max(0.0, 1.0 - length(q)), 2.4) * (0.22 + 0.30 * calm);
	float wave = fract(TIME * 0.22);
	float ring = smoothstep(0.02, 0.0, abs(length(q) - wave * 0.98)) * (1.0 - wave) * 0.25 * (0.4 + rough);
	ALBEDO = mv_surface_out(mix(vec3(0.50, 0.62, 0.95), c, disc));
	ALPHA = clamp(disc * 0.96 + halo * (1.0 - disc) + ring, 0.0, 1.0) * moon.x;
}
