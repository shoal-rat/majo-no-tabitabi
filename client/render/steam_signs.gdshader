shader_type spatial;
// The breath in the mouth of the west dolmen (systems/regions/places/chain_dolmen.gd): a slow veil of steam and in it three
// signs side by side, each a flash of lightning over as many strokes as the stone it means has rings.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 origin;          // the veil's lower left corner
uniform vec3 across;          // its lower edge, m
uniform float tall = 1.5;     // m
uniform vec3 order = vec3(3.0, 1.0, 2.0);
uniform float k = 0.0;        // how much of it is there
uniform float lit = 0.0;      // signs that have come true
varying vec3 at;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float stroke(vec2 p, vec2 a, vec2 b, float w) {
	vec2 d = b - a;
	return 1.0 - smoothstep(w * 0.55, w, length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0)));
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = vec2(dot(at - origin, across) / dot(across, across), (at.y - origin.y) / tall);
	float drift = noise(vec2(uv.x * 4.0 + TIME * 0.11, uv.y * 3.2 - TIME * 0.42)) * 0.6 + noise(vec2(uv.x * 9.0 - TIME * 0.17, uv.y * 7.0 - TIME * 0.8)) * 0.4;
	float edge = smoothstep(0.0, 0.16, uv.x) * smoothstep(1.0, 0.84, uv.x) * smoothstep(1.0, 0.72, uv.y) * smoothstep(-0.02, 0.1, uv.y);
	float veil = edge * (0.22 + 0.55 * drift);
	float col = floor(uv.x * 3.0);
	float n = col < 0.5 ? order.x : (col < 1.5 ? order.y : order.z);
	vec2 p = vec2((fract(uv.x * 3.0) - 0.5), uv.y);
	p += (vec2(noise(uv * 7.0 + TIME * 0.35), noise(uv * 7.0 + 9.0 - TIME * 0.3)) - 0.5) * 0.028;
	float s = stroke(p, vec2(0.07, 0.84), vec2(-0.08, 0.665), 0.05);
	s = max(s, stroke(p, vec2(-0.08, 0.665), vec2(0.07, 0.655), 0.05));
	s = max(s, stroke(p, vec2(0.07, 0.655), vec2(-0.05, 0.48), 0.05));
	for (float j = 0.0; j < n; j += 1.0) {
		float y = 0.36 - 0.105 * j;
		s = max(s, stroke(p, vec2(-0.21, y), vec2(0.21, y), 0.045));
	}
	s *= step(0.0, uv.x) * step(uv.x, 1.0);
	float done = step(col + 0.5, lit);
	vec3 ink = mix(vec3(0.62, 0.86, 1.0), vec3(1.0, 0.82, 0.42), done);
	ALBEDO = mix(vec3(0.80, 0.86, 0.90) * 0.8, ink * 1.9, s);
	ALPHA = clamp(k * max(veil, s * (0.72 + 0.28 * drift)), 0.0, 1.0);
}
