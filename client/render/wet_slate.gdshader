shader_type spatial;
// The smooth side of a slate by the west coast cairn (systems/regions/places/chain_slates.gd): water makes it dark and
// lets it shine, and when moonlight comes its way the moon stands in it. UV: from its lower left corner.
render_mode cull_back, depth_draw_never, shadows_disabled;
uniform float wet = 0.0;
uniform float moon = 0.0;
uniform vec2 size = vec2(1.1, 1.9);       // m
uniform float mid = 1.20;                 // m above its foot: where the moon stands

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 at = UV * size;
	float run = noise(vec2(at.x * 16.0, at.y * 1.1 + TIME * 0.5)) * 0.65 + noise(vec2(at.x * 31.0, at.y * 2.3 + TIME * 0.9)) * 0.35;      // water running down
	float edge = smoothstep(0.0, 0.05, at.x) * smoothstep(size.x, size.x - 0.05, at.x) * smoothstep(0.0, 0.12, at.y) * smoothstep(size.y, size.y - 0.10, at.y);
	float film = clamp(wet * 1.5 - run * 0.5, 0.0, 1.0) * edge;
	vec2 q = at - vec2(size.x * 0.5, mid);
	q += (vec2(noise(at * 9.0 + vec2(0.0, TIME * 0.8)), noise(at * 9.0 + vec2(5.0, TIME * 0.7))) - 0.5) * 0.035;                         // it trembles
	float r = length(q);
	float disc = smoothstep(0.225, 0.205, r);
	float seas = smoothstep(0.42, 0.72, noise(q * 11.0 + 3.0)) * 0.20 + smoothstep(0.5, 0.8, noise(q * 23.0)) * 0.10;
	float halo = exp(-max(0.0, r - 0.20) * 7.5) * 0.40;
	float light = moon * (disc * (1.0 - seas) + halo * (1.0 - disc)) * edge;
	ALBEDO = mix(vec3(0.045, 0.06, 0.085), vec3(0.10, 0.13, 0.17), run);
	ROUGHNESS = 0.10 + 0.22 * run;
	SPECULAR = 0.85;
	EMISSION = mix(vec3(0.60, 0.74, 1.0), vec3(1.0, 0.97, 0.86), disc) * light * 1.5;
	ALPHA = clamp(max(film * (0.50 + 0.18 * run), light), 0.0, 1.0);
}
