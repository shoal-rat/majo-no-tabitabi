// A loose book page that gives off its own light: cream, ruled, two paragraphs of a hand nobody can read from here.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://render/colour_space.gdshaderinc"

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	VERTEX.z += 0.030 * sin(UV.x * 3.1 + TIME * 2.0) + 0.018 * UV.y;
}

void fragment() {
	vec2 q = UV * vec2(9.0, 15.0);
	float row = floor(q.y);
	float frame = step(0.09, UV.x) * step(UV.x, 0.91 - 0.25 * hash(vec2(row, 7.0))) * step(0.10, UV.y) * step(UV.y, 0.90);
	float word = step(0.22, hash(vec2(floor(q.x * 1.6 + hash(vec2(row, 2.0)) * 4.0), row)));
	float ink = frame * word * smoothstep(0.30, 0.16, abs(fract(q.y) - 0.5) + 0.06 * sin(q.x * 9.0 + row));
	ink *= step(0.5, mod(row, 7.0));
	vec3 paper = mix(vec3(1.0, 0.94, 0.78), vec3(1.0, 0.80, 0.46), smoothstep(0.35, 0.52, max(abs(UV.x - 0.5), abs(UV.y - 0.5))));
	ALBEDO = mv_surface_out(mix(paper, vec3(0.32, 0.18, 0.22), ink * 0.8));
}
