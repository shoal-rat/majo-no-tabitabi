// The rays round her small sun, as a woodcut has them: eight broad tongues that lean and sixteen needles between them,
// two wreaths that turn against each other on a thin air of gold. One square that always faces the lens; the ball
// itself (small_sun.gdshader) stands in its middle and hides where they begin.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://render/colour_space.gdshaderinc"

const float R = 0.335;        // the ball's edge in the square

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s, 1.0)).xyz;
}

// n tongues from the ball out to `tip`, each a little shorter or longer by turns: x = inside it, y = 0 spine .. 1 hem
vec2 wreath(float r, float a, float px, float n, float turn, float lean, float tip, float wide) {
	float s = max((r - R * 0.92) / (tip - R * 0.92), 0.0);   // runs on past 1: some of them reach further
	float k = (a + turn + lean * s * s) * n / TAU;
	s /= 1.0 + 0.16 * sin(floor(k) * 2.4 + TIME * 2.2);
	float x = abs(fract(k) - 0.5);
	float w = wide * pow(max(0.0, 1.0 - s), 0.85);
	float soft = px * n / (TAU * max(r, 0.05));
	return vec2((1.0 - smoothstep(w - soft, w + soft, x)) * step(s, 0.995), clamp(x / max(w, 0.001), 0.0, 1.0));
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float a = atan(q.y, q.x) + PI;
	float px = fwidth(r);
	vec2 broad = wreath(r, a, px, 8.0, TIME * 0.22, 0.42, 0.72, 0.36);
	vec2 thin = wreath(r, a, px, 16.0, -TIME * 0.31, 0.0, 0.92, 0.10);
	float air = pow(max(0.0, 1.0 - r), 2.3) * 0.50;
	vec3 gold = vec3(1.42, 0.84, 0.16);
	vec3 col = mix(vec3(1.20, 0.46, 0.05), vec3(1.40, 0.78, 0.16), smoothstep(0.75, 0.30, r));
	col = mix(col, mix(gold, vec3(1.18, 0.46, 0.035), thin.y), thin.x);
	col = mix(col, mix(vec3(1.45, 0.86, 0.15), vec3(0.98, 0.24, 0.012), smoothstep(0.40, 0.92, broad.y)), broad.x);
	ALBEDO = mv_surface_out(col);
	ALPHA = clamp(max(max(broad.x, thin.x * 0.9) * smoothstep(1.0, 0.7, r), air), 0.0, 1.0);
}
