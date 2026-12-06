// fx segments: every lightning bolt and trail ribbon in one MultiMesh draw (web src/fx/bolts.js + ribbons.js). Each
// instance is one capsule, animated in the shader from its birth and duration; dead ones fold to nothing.
// Instance transform: origin A, basis.x = B - A, basis.y = (half width, birth s, duration s),
// basis.z = (intensity, kind 0 bolt | 1 trail | 2 ground fork, seed). Instance colour: rgb (linear), a = core whiteness.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, skip_vertex_transform;
#include "res://systems/fx/fx_ribbon.gdshaderinc"

uniform float now = 0.0;
varying vec4 v_col;
varying vec3 v_prm;   // half width, kind, envelope

// smoothstep that also takes reversed edges (GLSL leaves edge0 >= edge1 undefined; Metal returns garbage)
float sst(float e0, float e1, float x) {
	return e0 < e1 ? smoothstep(e0, e1, x) : 1.0 - smoothstep(e1, e0, x);
}

void vertex() {
	vec3 A = MODEL_MATRIX[3].xyz;
	vec3 B = A + MODEL_MATRIX[0].xyz;
	vec3 P = MODEL_MATRIX[1].xyz;
	vec3 Q = MODEL_MATRIX[2].xyz;
	float age = now - P.y;
	float t = age / max(P.z, 1e-3);
	float env = 0.0;
	float w = P.x;
	if (Q.y < 0.5) { // bolt: strike, flicker, afterglow
		float fl = 0.62 + 0.38 * step(0.5, fract(Q.z * 7.13 + age * 26.0));
		env = pow(max(0.0, 1.0 - t), 1.25) * fl * (t < 0.12 ? 1.35 : 1.0);
		w *= 1.0 - 0.35 * t;
	} else if (Q.y < 1.5) { // trail
		env = pow(max(0.0, 1.0 - t), 1.6);
		w *= 1.0 - 0.75 * t;
	} else { // ground fork
		env = pow(max(0.0, 1.0 - t), 1.1) * (0.7 + 0.3 * step(0.5, fract(Q.z * 3.7 + age * 19.0)));
	}
	if (age < 0.0 || t >= 1.0 || w <= 0.0) {
		VERTEX = vec3(0.0, 0.0, 10.0);
	} else {
		vec3 loc;
		VERTEX = fx_span(A, B, w, VERTEX, VIEW_MATRIX, loc);
		v_loc = loc;
	}
	v_col = COLOR;
	v_prm = vec3(w, Q.y, env * Q.x);
}

void fragment() {
	float d = fx_capsule(v_loc, v_prm.x);
	float core = exp(-d * d * 26.0);
	float halo = exp(-d * d * 4.0) * (1.0 - sst(0.75, 1.0, d));
	vec3 c = v_col.rgb * halo + vec3(1.0, 0.97, 1.0) * core * v_col.a;
	ALBEDO = c * v_prm.z;
}
