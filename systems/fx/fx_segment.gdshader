// fx segments: every lightning bolt and trail ribbon in one MultiMesh draw (web src/fx/bolts.js + ribbons.js). Each
// instance is one capsule, animated in the shader from its birth and duration; dead ones fold to nothing.
// Instance transform: origin A, basis.x = B - A, basis.y = (half width, birth s, duration s),
// basis.z = (intensity, kind 0 bolt | 1 trail | 2 ground fork | 3 comet | 4 impact trail, seed; a comet's tail colour as
// 0xRRGGBB; an impact trail's drop in cm + its lag share, with basis.x its launch x reach).
// Instance colour: rgb (linear), a = core whiteness.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, skip_vertex_transform;
#include "res://systems/fx/fx_ribbon.gdshaderinc"

uniform float now = 0.0;
varying vec4 v_col;
varying vec3 v_prm;   // half width, kind, envelope
varying vec2 v_age;   // age / life, comet bead phase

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
	} else if (Q.y < 2.5) { // ground fork
		env = pow(max(0.0, 1.0 - t), 1.1) * (0.7 + 0.3 * step(0.5, fract(Q.z * 3.7 + age * 19.0)));
	} else if (Q.y < 3.5) { // comet (web ribbons style 3): fades and tapers toward the tail, head colour to tail colour
		env = pow(max(0.0, 1.0 - t), 1.05);
		w *= 1.0 - 0.7 * t;
		vec3 c1 = vec3(floor(Q.z / 65536.0), mod(floor(Q.z / 256.0), 256.0), mod(Q.z, 256.0)) / 255.0;
		c1 = pow(c1, vec3(2.2));
		COLOR.rgb = mix(COLOR.rgb, c1, smoothstep(0.0, 0.55, t));
	} else { // ballistic impact trail (web fireVolumes.js kind 10): basis.x = launch x reach, Q.z = drop cm + lag share;
		// every point of the streak sits on the same arc a little earlier than its head, the tail lagging behind
		float r1 = floor(Q.z) / 100.0;
		float lag = 0.12 + 0.16 * fract(Q.z);
		float mh = clamp(t, 0.0, 1.0);
		float mt = max(0.0, mh - lag);
		vec3 L = MODEL_MATRIX[0].xyz;
		B = A + L * mh * (1.0 - 0.27 * mh) - vec3(0.0, r1 * mh * mh, 0.0);
		A = A + L * mt * (1.0 - 0.27 * mt) - vec3(0.0, r1 * mt * mt, 0.0);
		env = 1.0 - t;
		w *= 1.0 - t * t;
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
	v_age = vec2(t, t * 38.0 - now * 26.0);
}

void fragment() {
	float d = fx_capsule(v_loc, v_prm.x);
	if (v_prm.y > 3.5) {   // impact trail: spindle-thin at both ends, hot toward the head (web 0xffefd1)
		float v = clamp(v_loc.x / max(v_loc.z, 1e-4), 0.0, 1.0);
		float prof = max(sin(3.14159 * pow(v, 1.65)), 0.05);
		float dd = d / prof;
		vec3 col = mix(v_col.rgb, vec3(1.0, 0.86, 0.64), smoothstep(0.32, 0.94, v));
		ALBEDO = col * 1.4 * pow(v, 0.62) * exp(-dd * dd * 2.5) * (1.0 - smoothstep(0.8, 1.0, dd)) * v_prm.z;
	} else if (v_prm.y > 2.5) {   // comet: a wide soft halo with beads of light running down it, a hot thin core
		float beads = 0.72 + 0.28 * sin(v_age.y);
		float core_l = exp(-d * d * 46.0) * (1.0 - smoothstep(0.7, 1.0, v_age.x));
		ALBEDO = (v_col.rgb * exp(-d * d * 3.0) * 0.62 * beads + mix(v_col.rgb, vec3(1.0), 0.65) * core_l * 1.35) * v_prm.z;
	} else {
		float core = exp(-d * d * 26.0);
		float halo = exp(-d * d * 4.0) * (1.0 - sst(0.75, 1.0, d));
		vec3 c = v_col.rgb * halo + vec3(1.0, 0.97, 1.0) * core * v_col.a;
		ALBEDO = c * v_prm.z;
	}
}
