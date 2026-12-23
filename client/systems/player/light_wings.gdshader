// Her wings of light (light_wings.gd): feathers on three bones a side, folded, opened and beaten here. In the mesh
// UV = along a feather 0..1, across it -1..1 · UV2.x = where on the arm it grows (bone + way along it), UV2.y = its own
// number 0..1 · CUSTOM0 = its angle open, its angle folded, its length, its half width · COLOR = way out along the wing,
// layer, 1 on the long feathers, side. Angles are radians in the plane of the wing: 0 out, + up.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://render/colour_space.gdshaderinc"

uniform vec4 wing = vec4(0.0, 0.0, 0.3, 1.0);   // open 0..1, phase of the beat, sweep back, fan
uniform vec4 air = vec4(0.0, 0.0, 0.0, 1.0);    // strength of the beat, bank, flutter, light

varying vec3 mark;                              // way out, own number, long feather
varying float shown;

const float L1 = 0.40;
const float L2 = 0.50;
const float L3 = 0.24;

vec2 dir(float a) { return vec2(cos(a), sin(a)); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.7, 289.3))) * 43758.5453); }

void vertex() {
	float side = COLOR.a > 0.5 ? 1.0 : -1.0;
	float o = wing.x;
	float hand = smoothstep(0.12, 1.0, o);       // the hand follows the arm
	float tilt = air.y * side * 0.30;
	vec3 beat = air.x * vec3(sin(wing.y), sin(wing.y - 0.55), sin(wing.y - 1.15));
	float a1 = mix(-1.02, 0.66, o) + tilt + beat.x * 0.34;
	float a2 = mix(1.30, 0.16, o) + tilt + beat.y * 0.46;
	float a3 = mix(-1.42, -0.04, hand) + tilt + beat.z * 0.60;
	vec2 elbow = dir(a1) * L1;
	vec2 wrist = elbow + dir(a2) * L2;
	float at = UV2.x;
	vec2 root = at < 1.0 ? dir(a1) * L1 * at : (at < 2.0 ? elbow + dir(a2) * L2 * (at - 1.0) : wrist + dir(a3) * L3 * (at - 2.0));
	float follow = (at < 1.0 ? beat.x * 0.34 : (at < 2.0 ? beat.y * 0.46 : beat.z * 0.60)) + tilt;
	float open_a = -0.95 + (CUSTOM0.x + 0.95) * wing.w;
	float a = mix(CUSTOM0.y, open_a, at < 2.0 ? o : hand) + follow * 0.85;
	a += sin(TIME * 15.0 + UV2.y * 31.0) * air.z * 0.030 * UV.x;
	vec2 d = dir(a);
	float along = UV.x * CUSTOM0.z * mix(0.55, 1.0, o);
	float across = UV.y * CUSTOM0.w;
	vec2 p = root + d * along + vec2(-d.y, d.x) * across;
	// each feather lies over the next like a tile, and the air bends the tips back
	float bend = UV.x * UV.x * CUSTOM0.z;
	float z = -COLOR.g * 0.030 - UV2.y * 0.030 + UV.y * 0.014 - bend * (0.16 + 0.22 * beat.z * step(0.5, COLOR.b));
	z += sin(TIME * 21.0 + UV2.y * 47.0) * air.z * 0.012 * UV.x;
	float s = wing.z * mix(0.35, 1.0, clamp(p.x, 0.0, 1.0)) * o + (1.0 - o) * 0.20;
	VERTEX = vec3((p.x * cos(s) + z * sin(s)) * side, p.y, -p.x * sin(s) + z * cos(s));
	VERTEX.x += 0.055 * side;
	mark = vec3(COLOR.r, UV2.y, COLOR.b);
	shown = o;
}

void fragment() {
	float along = UV.x;
	float ac = abs(UV.y);
	// the light goes out feather by feather, in flakes
	float flake = hash(floor(vec2(along * 11.0, UV.y * 3.0)) + mark.y * 91.0);
	if (flake > shown * 3.0 - 0.05) discard;
	float out_ = clamp(mark.x * 0.72 + along * 0.42 * mark.z, 0.0, 1.0);
	vec3 col = mix(vec3(1.40, 0.74, 0.20), vec3(1.62, 1.14, 0.50), smoothstep(0.0, 0.42, out_));
	col = mix(col, vec3(1.90, 1.66, 1.16), smoothstep(0.35, 1.0, out_));
	float px = fwidth(UV.y);
	float barb = 1.0 - smoothstep(0.25, 0.9, fwidth(along) * 26.0);
	col *= 1.0 - 0.10 * barb * smoothstep(0.3, 1.0, sin((along * 26.0 - ac * 5.0) * TAU * 0.5) * 0.5 + 0.5) * step(0.12, ac);
	// quill, shaded root under the row above, a gilt hem that keeps every feather readable against the sky
	col = mix(col, vec3(1.95, 1.80, 1.36), 0.75 * (1.0 - smoothstep(0.04, 0.05 + px * 1.5, ac)));
	col *= mix(0.74, 1.0, smoothstep(0.02, 0.34, along));
	float hem = max(smoothstep(0.70 - px, 0.92, ac), smoothstep(0.93, 1.0, along));
	col = mix(col, vec3(1.02, 0.46, 0.10), hem * 0.72);
	ALBEDO = mv_surface_out(col * air.w);
}
