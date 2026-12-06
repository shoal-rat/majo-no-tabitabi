shader_type spatial;
// Combat's own small effects (systems/combat/cfx.gd): one shader, per-instance uniforms, pooled quads / cylinders.
//   kind 0 warn sigil  — a ground circle that fills over its life, rim + rotating ticks (web attacks.js warnAt)
//   kind 1 ring pulse  — an expanding, fading ring (web fx.ring, shockwaves)
//   kind 2 glow ball   — a soft camera-facing glow (bursts, charge_done, hits)
//   kind 3 starburst   — a four-point star flash (web fx.starburst)
//   kind 4 beam        — a lit cylinder core (beams, lightning, bolt trails)
//   kind 5 shell       — a ward shell: rim + drifting facets (web wards.js SHELL_FS)
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

instance uniform vec4 col : source_color = vec4(1.0);
instance uniform float life = 0.0;
instance uniform float kind = 0.0;
instance uniform float alpha = 1.0;
instance uniform float spin = 1.0;
instance uniform float thick = 0.06;
instance uniform float fill = 1.0;
instance uniform float hit = 0.0;
instance uniform float crack = 0.0;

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
	if (kind < 0.5) {
		float rim = smoothstep(0.9, 0.93, r) * (1.0 - smoothstep(0.97, 1.0, r));
		float ang = atan(c.y, c.x) + TIME * spin;
		float ticks = step(0.55, fract(ang * 12.0 / 6.2831853)) * smoothstep(0.72, 0.74, r) * (1.0 - smoothstep(0.8, 0.82, r));
		float inner = smoothstep(0.5, 0.52, r) * (1.0 - smoothstep(0.54, 0.56, r));
		float f = life * 0.93;
		float disc = (1.0 - smoothstep(f - 0.02, f, r)) * 0.28;
		float edge = smoothstep(f - 0.05, f, r) * (1.0 - smoothstep(f, f + 0.01, r)) * 0.8;
		a = rim * 0.95 + ticks * 0.6 + inner * 0.45 + disc + edge;
		a *= smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.97, 1.0, life));
	} else if (kind < 1.5) {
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
		float rim = pow(f, 2.2);
		vec3 q = lp * 5.0 + vec3(0.0, TIME * 0.6, 0.0);
		vec3 cc = floor(q);
		float cell = hash(cc);
		vec3 fq = abs(fract(q) - 0.5);
		float edge = smoothstep(0.42, 0.5, max(fq.x, max(fq.y, fq.z)));
		float band = step(lp.y * 0.5 + 0.5, fill + 0.02);
		a = (rim * 0.75 + edge * 0.22 * (0.6 + 0.4 * sin(TIME * 3.0 + cell * 6.28)) + hit * 0.55) * band;
		a *= 1.0 - crack * step(0.55, cell);
		rgb = col.rgb * (1.1 + hit * 1.6);
		a = clamp(a, 0.0, 0.9);
	}
	ALBEDO = rgb;
	ALPHA = clamp(a * alpha * col.a, 0.0, 1.0);
}
