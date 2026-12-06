// Sparkles in the spell shops' windows (systems/life/ambient.gd; web city-ambient.js glints()): small additive stars
// that rise 0.5 m while they swell and fade (~2.9 s). INSTANCE_CUSTOM.x = phase. No fog (web ShaderMaterial).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;

uniform float u_time = 0.0;

varying vec2 v_uv;
varying float v_a;

void vertex() {
	float t = fract(u_time * 0.35 + INSTANCE_CUSTOM.x);
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	o.y += t * 0.5;
	vec4 mv = VIEW_MATRIX * vec4(o, 1.0);
	mv.xy += VERTEX.xy * 0.18 * sin(t * 3.14159);
	v_uv = VERTEX.xy + 0.5;
	v_a = sin(t * 3.14159);
	VERTEX = mv.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 d = abs(v_uv - 0.5) * 2.0;
	float star = max(1.0 - smoothstep(0.0, 0.12, d.x), 0.0) * (1.0 - d.y) + max(1.0 - smoothstep(0.0, 0.12, d.y), 0.0) * (1.0 - d.x);
	float a = clamp(star, 0.0, 1.0) * v_a;
	if (a < 0.02) discard;
	ALBEDO = vec3(1.0, 0.92, 0.65) * 2.2 * a;
	ALPHA = a;
}
