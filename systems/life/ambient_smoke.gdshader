// City of Magic chimney smoke (systems/life/ambient.gd; web city-ambient.js smoke()): camera-facing puffs that rise,
// drift downwind, grow and fade over ~12 s. INSTANCE_CUSTOM.x = phase; u_light = the daylight (grey at night).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;

uniform float u_time = 0.0;
uniform float u_light = 1.0;

varying float v_t;
varying vec2 v_uv;

void vertex() {
	float ph = INSTANCE_CUSTOM.x;
	float t = fract(u_time * 0.085 + ph);
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sway = sin(u_time * 0.7 + ph * 40.0) * 0.35 * t;
	o += vec3(1.6 * t + sway, 5.5 * t, 0.9 * t - sway * 0.5);
	float sz = mix(0.45, 1.9, t);
	vec4 mv = VIEW_MATRIX * vec4(o, 1.0);
	mv.xy += VERTEX.xy * sz;
	v_t = t;
	v_uv = VERTEX.xy + 0.5;
	VERTEX = mv.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float r = length(v_uv - 0.5) * 2.0;
	float a = (1.0 - smoothstep(0.35, 1.0, r)) * smoothstep(0.0, 0.12, v_t) * (1.0 - v_t) * 0.42;
	if (a < 0.01) discard;
	ALBEDO = mix(vec3(0.55, 0.55, 0.6), vec3(0.93, 0.92, 0.9), u_light) * (0.92 + 0.08 * (1.0 - r));
	ALPHA = a;
}
