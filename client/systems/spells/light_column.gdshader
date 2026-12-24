// The pillar of light of the crown: a column of lit air. It is as deep as the light's way through it, so it has no
// edge, and threads of light climb in it. Unit cylinder: y 0 at the ground, 1 at the top. shape = (how deep, how wide
// the threads are drawn, how far down it has come 0..1, its height in metres).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://render/colour_space.gdshaderinc"

uniform vec4 heart : source_color = vec4(1.0, 0.93, 0.70, 1.0);
uniform vec4 rim : source_color = vec4(1.0, 0.66, 0.16, 1.0);
uniform vec4 shape = vec4(1.0, 0.5, 1.0, 60.0);
uniform float thread = 0.075;           // half a thread, as a part of the space between two
uniform float foot = 0.75;              // how much wider it stands on the ground
uniform float alpha = 1.0;
varying vec3 v_p;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	float h = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	h *= h;                                                             // more rings near the ground, for the foot
	VERTEX.y = h;
	VERTEX.xz *= 1.0 + foot * exp(-h * shape.w / 1.1) + 0.10 * h;
	v_p = VERTEX;
}

void fragment() {
	vec3 out_w = normalize(mat3(MODEL_MATRIX) * vec3(v_p.x, 0.0, v_p.z));
	vec3 see = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	float deep = abs(dot(out_w.xz, normalize(see.xz + vec2(1e-5))));    // half the way through a round column, 0..1
	float a = atan(v_p.x, v_p.z) / TAU + 0.5;
	float y = v_p.y * shape.w;
	float line = 0.0;
	for (int i = 0; i < 2; i++) {
		float n = i == 0 ? 13.0 : 29.0;
		float u = a * n;
		float id = floor(u) + float(i) * 57.0;
		float x = fract(u) - 0.3 - 0.4 * hash(id) + 0.04 * sin(y * 0.9 + TIME * 2.3 + id);
		float run = fract(y * mix(0.020, 0.045, hash(id + 3.0)) - TIME * mix(0.45, 1.05, hash(id + 9.0)) + hash(id + 5.0));
		line += smoothstep(thread, 0.0, abs(x)) * smoothstep(0.0, 0.75, run) * smoothstep(1.0, 0.94, run);
	}
	line *= shape.y * smoothstep(3.0, 10.0, length(VERTEX));            // none across the lens
	float body = 1.0 - exp(-shape.x * deep * deep * 1.6);
	float air = (0.86 + 0.14 * sin(y * 0.55 - TIME * 5.0 + a * TAU)) * body;
	float fade = smoothstep(0.0, 2.2, y) * (1.0 - smoothstep(0.30, 1.0, v_p.y));
	fade *= smoothstep(1.0 - shape.z, 1.0 - shape.z + 0.06, v_p.y + step(1.0, shape.z));
	float hot = clamp(deep * deep * body + line, 0.0, 1.0);
	ALBEDO = mv_surface_out(mix(mv_linear_input(rim.rgb) * 1.75, mv_linear_input(heart.rgb) * 2.35, hot * hot));
	ALPHA = clamp(air + line, 0.0, 1.0) * fade * alpha;
}
