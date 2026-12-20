shader_type spatial;
// Combat's own small effects (systems/combat/cfx.gd): one shader, per-instance uniforms, pooled quads / cylinders.
//   kind 1 ring pulse  — an expanding, fading ring (web fx.ring, shockwaves)
//   kind 2 glow ball   — a soft camera-facing glow (bursts, charge_done, hits)
//   kind 3 starburst   — a four-point star flash (web fx.starburst)
//   kind 4 beam        — a lit cylinder core (beams, lightning, bolt trails)
//   kind 5 shell       — a ward shell: rim + drifting facets (web wards.js SHELL_FS)
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://render/local.gdshaderinc"
MV_LOCAL vec4 col : source_color = vec4(1.0);
MV_LOCAL float life = 0.0;
MV_LOCAL float kind = 0.0;
MV_LOCAL float alpha = 1.0;
MV_LOCAL float spin = 1.0;
MV_LOCAL float thick = 0.06;
MV_LOCAL float fill = 1.0;
MV_LOCAL float hit = 0.0;
MV_LOCAL float crack = 0.0;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
	if (kind > 1.5 && kind < 3.5) {
		// camera-facing billboard keeping the node's scale
		vec3 sx = vec3(length(MODEL_MATRIX[0].xyz));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sx.x, INV_VIEW_MATRIX[1] * sx.x, INV_VIEW_MATRIX[2] * sx.x, MODEL_MATRIX[3]);
	}
}

float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 45.164))) * 43758.5453); }

void fragment() {
	vec2 c = (UV - 0.5) * 2.0;
	float r = length(c);
	float a = 0.0;
	vec3 rgb = col.rgb;
	if (kind < 1.5) {
		float w = thick;
		a = smoothstep(1.0 - w * 2.0, 1.0 - w, r) * (1.0 - smoothstep(1.0 - w * 0.3, 1.0, r));
		a *= 1.0 - life;
	} else if (kind < 2.5) {
		a = exp(-r * r * 4.0) * (1.0 - life) * 1.4;
		rgb = mix(col.rgb, vec3(1.0), exp(-r * r * 18.0) * 0.7);
	} else if (kind < 3.5) {
		float ax = abs(c.x), ay = abs(c.y);
		float s = 0.018 / (ax * ay + 0.012) * (1.0 - r);
		a = clamp(s, 0.0, 1.0) * (1.0 - smoothstep(0.4, 1.0, life)) + exp(-r * r * 30.0) * (1.0 - life);
		rgb = mix(col.rgb, vec3(1.0), exp(-r * r * 12.0));
	} else if (kind < 4.5) {
		float f = abs(dot(NORMAL, VIEW));
		a = pow(f, 2.5) * 1.2 + pow(f, 12.0);
		rgb = mix(col.rgb, vec3(1.0), pow(f, 10.0) * 0.8);
		a *= 1.0 - life * life;
	} else {
		float f = 1.0 - abs(dot(NORMAL, VIEW));
		// A thin glass shell with two intersecting families of meridians.
		// The far hemisphere stays faint, leaving the creature readable.
		vec3 n = normalize(lp + vec3(1e-6));
		float az = atan(n.z, n.x) / TAU;
		float y = asin(clamp(n.y, -1.0, 1.0)) / PI;
		vec2 p = vec2(az * 9.0 + y * 5.0, az * 9.0 - y * 5.0);
		vec2 q = abs(fract(p) - 0.5);
		float cell = hash(vec3(floor(p), 1.0));
		float line = 1.0 - smoothstep(0.012, 0.037, min(q.x, q.y));
		float pin = 1.0 - smoothstep(0.008, 0.097, length(q));
		float seam = 1.0 - smoothstep(0.006, 0.016, abs(abs(y) - 0.196));
		float fill_edge = n.y * 0.5 + 0.5;
		float band = 1.0 - smoothstep(fill, fill + 0.04, fill_edge);
		float snow = 0.5 + 0.5 * cos(22.0 * y - spin * 3.0 + cell);
		float fissure = smoothstep(0.19, 0.82, crack) * step(0.41, cell);
		a = 0.016 + pow(f, 2.5) * 0.52 + line * (0.086 + fissure * 0.50) + pin * 0.56 + seam * 0.14;
		a = (a + hit * (0.13 + 0.56 * line)) * band * (FRONT_FACING ? 1.0 : 0.28);
		a *= 1.0 - crack * step(0.74, cell);
		rgb = mix(col.rgb * col.rgb, col.rgb, snow * 0.58) * (1.04 + hit * 1.32) + pin * 0.28;
		a = clamp(a, 0.0, 0.83);
	}
	ALBEDO = rgb;
	ALPHA = clamp(a * alpha * col.a, 0.0, 1.0);
}
