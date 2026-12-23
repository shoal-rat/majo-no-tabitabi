// A wall of loose pages (paper_wall.gd): one MultiMesh, everything that moves is here. INSTANCE_CUSTOM: x phase,
// y place along the wall 0-1, z height 0-1, w the order in which the leaf unfolds.
shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;

#include "res://systems/life/small_lit.gdshaderinc"

uniform sampler2D page : source_color, filter_linear_mipmap_anisotropic;
uniform vec2 span = vec2(5.0, 3.0);       // width and height of the wall (m)
uniform float open = 0.0;                 // 0 folded at the feet .. 1 hung
uniform float lean = 0.0;                 // 0..1 the leaves bow forward before the wall moves
uniform float burnt = -1.0;               // how far the fire ate round `seat` (m), below 0: no fire
uniform vec2 seat = vec2(0.5);
uniform float torn = 0.0;                 // 0..1 carried off by a gust
uniform float side = 1.0;                 // which way the gust blows (along the wall's normal)

varying float ember;
varying float gone;
varying flat float tone;

void vertex() {
	float ph = INSTANCE_CUSTOM.x * 6.2831;
	float k = smoothstep(INSTANCE_CUSTOM.w * 0.55, INSTANCE_CUSTOM.w * 0.55 + 0.45, open);
	float t = TIME * 4.6 + ph;
	// a leaf hangs by its upper edge: the lower one waves
	float loose = UV.y;
	vec3 p = VERTEX;
	p.z += (sin(t + p.x * 3.0) * 0.10 + sin(t * 2.3 + p.x * 5.0) * 0.035) * loose;
	p.z += lean * (0.26 + 0.22 * loose);
	// a slow swell runs along the whole wall
	p.z += sin(INSTANCE_CUSTOM.y * 9.0 - TIME * 2.6) * 0.16;
	p.y += sin(INSTANCE_CUSTOM.y * 7.0 + TIME * 1.9 + ph) * 0.06;
	p.y -= lean * 0.10 * loose;
	p *= k;
	// folded, every leaf lies near the ground and swings up from there
	p.y -= (1.0 - k) * (INSTANCE_CUSTOM.z * span.y);
	p.x += sin(ph + k * 7.0) * (1.0 - k) * 0.9;
	p.z += cos(ph * 1.7 + k * 6.0) * (1.0 - k) * 0.9;
	// the fire eats outwards from where it caught
	vec2 at = (vec2(INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.z) - seat) * span;
	float d = length(at) + 0.35 * sin(ph * 3.0);
	ember = burnt < 0.0 ? 0.0 : clamp(1.0 - abs(burnt - d) * 1.5, 0.0, 1.0);
	gone = burnt < 0.0 ? 0.0 : smoothstep(d + 0.25, d + 1.1, burnt);
	p *= 1.0 - 0.75 * gone;
	p.y += gone * (0.5 + 0.6 * INSTANCE_CUSTOM.x);
	// a gust carries the leaves off, tumbling
	float w = smoothstep(INSTANCE_CUSTOM.x * 0.35, 1.0, torn);
	float a = w * (4.0 + 5.0 * INSTANCE_CUSTOM.x);
	p.yz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p.yz;
	p.z += side * w * (3.0 + 4.0 * INSTANCE_CUSTOM.x);
	p.y += sin(w * 3.1) * (0.8 + INSTANCE_CUSTOM.x) - w * w * 1.2;
	VERTEX = p;
	tone = fract(INSTANCE_CUSTOM.x * 13.7);
	v_col = vec3(0.0);
	v_wp = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	vec3 paper = texture(page, tone < 0.5 ? UV : vec2(UV.x, 1.0 - UV.y)).rgb * mix(vec3(1.06, 1.03, 0.96), vec3(1.0, 0.89, 0.68), tone * tone);
	vec3 ash = vec3(0.09, 0.065, 0.06);
	ALBEDO = mv_surface_out(mix(paper, ash, clamp(ember * 0.75 + gone, 0.0, 1.0)));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	// daylight and a little of the spell come through the sheet; a burning leaf glows at its rim
	float rim = max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0;
	EMISSION = mv_surface_out(paper * vec3(1.0, 0.90, 0.70) * (0.16 + 0.10 * tone) + vec3(1.0, 0.36, 0.07) * ember * (0.8 + 2.4 * smoothstep(0.35, 1.0, rim)));
	if (torn > 0.72 && fract(sin(dot(floor(UV * 26.0), vec2(12.98, 78.23))) * 43758.5) < (torn - 0.72) * 3.8) {
		discard;
	}
	if (gone > 0.55 && fract(sin(dot(floor(UV * 26.0), vec2(12.98, 78.23))) * 43758.5) < (gone - 0.55) * 2.3) {
		discard;
	}
}
