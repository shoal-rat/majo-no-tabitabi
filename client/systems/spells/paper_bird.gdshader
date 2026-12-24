// A bird folded from a page of a notebook (paper_birds.gd). COLOR.r = way along the wing 0..1, COLOR.g = 1 on the wings,
// COLOR.b = 1 at the page's edge, UV = the written page. The wings bend: the tip follows the arm a little later. Facets
// are lit flat, both sides.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

#include "res://systems/life/small_lit.gdshaderinc"
#include "res://render/local.gdshaderinc"

MV_LOCAL vec4 pose = vec4(0.0, 0.5, 0.0, 0.1);   // flap phase, flap amplitude, 1 = wings folded up, own light

varying vec2 page;
varying vec2 part;                               // on a wing, at the edge

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 p = VERTEX;
	if (COLOR.g > 0.5) {
		float side = p.x < 0.0 ? -1.0 : 1.0;
		vec3 hinge = vec3(side * 0.012, 0.055, 0.0);
		float a = mix(pose.y * sin(pose.x - 1.15 * COLOR.r) + 0.1, 1.24, pose.z);
		p = sm_rot_z(p - hinge, side * a) + hinge;
	}
	VERTEX = p;
	page = UV;
	part = COLOR.gb;
	v_col = vec3(0.0);
	v_wp = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	vec3 paper = vec3(1.0, 0.91, 0.70);
	// a running hand between ruled lines: words of loops, gone where a line gets thinner than a pixel
	vec2 q = vec2(page.x * 9.0, page.y * 8.0);
	float row = floor(q.y);
	float y = fract(q.y) - 0.5;
	float near = 1.0 - smoothstep(0.10, 0.34, fwidth(q.y));
	float x = q.x + hash(vec2(row, 7.0)) * 9.0;
	float word = smoothstep(0.16, 0.30, abs(fract(x * 0.62) - 0.5) + 0.22 * hash(vec2(floor(x * 0.62), row)));
	float loops = 0.15 * sin(x * 23.0 + row) + 0.09 * sin(x * 37.0 + row * 2.3);
	float ink = word * smoothstep(0.13, 0.05, abs(y - loops));
	float rule = smoothstep(0.455, 0.49, abs(y));
	paper = mix(paper, vec3(0.10, 0.12, 0.34), 0.66 * ink * near * part.x);
	paper = mix(paper, vec3(0.42, 0.62, 0.86), 0.42 * rule * near * part.x);
	// the notebook has gilt edges
	float gilt = smoothstep(0.84, 0.90, part.y);
	paper = mix(paper, vec3(1.0, 0.62, 0.16), gilt);
	ALBEDO = mv_surface_out(paper);
	EMISSION = mv_surface_out(mix(vec3(1.0, 0.80, 0.46), vec3(1.0, 0.70, 0.22), gilt) * paper * pose.w * (1.0 + gilt));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
