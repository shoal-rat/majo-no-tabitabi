// Mist skirt at the foot of the City of Magic (systems/life/ambient.gd; web src/world/city-mist.js): wide soft
// camera-facing puffs that drift slowly, lit by the camera's fog colour lifted toward warm white by day, thinner at
// night and in rain (u_day, u_alpha), faded near the camera and far away. INSTANCE_CUSTOM = (size, phase, speed, -).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;

global uniform vec3 mv_fog_col;

uniform float u_time = 0.0;
uniform float u_day = 1.0;
uniform float u_alpha = 0.6;

varying vec2 v_uv;
varying float v_seed;
varying float v_fade;

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	float seed = INSTANCE_CUSTOM.y;
	v_uv = VERTEX.xy + 0.5;
	v_seed = seed;
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = u_time * INSTANCE_CUSTOM.z;
	c.x += sin(t + seed * 6.28) * 9.0;
	c.z += cos(t * 0.8 + seed * 4.1) * 7.0;
	c.y += sin(t * 0.6 + seed) * 1.5;
	vec4 mv = VIEW_MATRIX * vec4(c, 1.0);
	float size = INSTANCE_CUSTOM.x * (0.92 + 0.08 * sin(t * 1.3 + seed * 9.0));
	mv.xy += VERTEX.xy * size * vec2(1.6, 0.75);   // wide, low puffs
	float d = -mv.z;
	v_fade = smoothstep(18.0, 70.0, d) * (1.0 - smoothstep(1600.0, 2300.0, d));   // never a wall of white in her face
	VERTEX = mv.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 q = v_uv - 0.5;
	float r = length(q * vec2(1.0, 1.25)) * 2.0;
	vec2 p = v_uv * 3.0 + v_seed * 17.0;
	float cloud = n(p) * 0.55 + n(p * 2.1) * 0.3 + n(p * 4.3) * 0.15;
	float a = smoothstep(1.0, 0.25, r + (0.5 - cloud) * 0.55);
	a *= smoothstep(0.0, 0.35, v_uv.y + cloud * 0.2);   // feathered underside where it meets the slope
	if (a < 0.004) discard;
	vec3 shade = mv_fog_col * (0.85 + 0.25 * u_day);
	vec3 lit = mix(mv_fog_col, vec3(1.0, 0.97, 0.92), 0.65 * u_day) * (0.6 + 0.5 * u_day);
	ALBEDO = mix(shade, lit, smoothstep(0.15, 0.85, v_uv.y + (cloud - 0.5) * 0.4));
	ALPHA = a * u_alpha * v_fade;
}
