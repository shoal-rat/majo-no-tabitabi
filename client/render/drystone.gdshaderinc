// Dry-stone walls (docs/systems/regions.md): flat stones of uneven size fitted by eye, for the paddies' walls
// (render/paddy.gdshader) and for finish 21 of render/ornament.gdshader.

#ifndef MV_DRYSTONE
#define MV_DRYSTONE
float mv_stone_hash(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

// q in metres on the wall's face. x distance to the joint (m), y the stone's own number, zw where on its face.
vec4 mv_stones(vec2 q) {
	q += vec2(0.10 * sin(q.y * 3.1), 0.09 * sin(q.x * 1.3) + 0.05 * sin(q.x * 3.7));
	vec2 p = q / vec2(0.66, 0.34);
	p.x += 0.5 * mod(floor(p.y), 2.0);
	vec2 base = floor(p), f = fract(p), at = vec2(0.0);
	float best = 9.0, next = 9.0, id = 0.0;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 c = vec2(float(i), float(j)), k = base + c;
		if (j != 0) c.x += 0.5 * (mod(base.y, 2.0) - mod(k.y, 2.0));
		vec2 d = c + 0.5 + 0.34 * (vec2(mv_stone_hash(k + 3.0), mv_stone_hash(k.yx + 17.0)) - 0.5) * 2.0 - f;
		float m = max(abs(d.x) * 0.92, abs(d.y)) * 0.6 + length(d) * 0.4;      // stones are squarish
		if (m < best) { next = best; best = m; id = mv_stone_hash(k + 41.0); at = -d; }
		else next = min(next, m);
	}
	return vec4((next - best) * 0.21, id, at);
}

// The face of a free-standing piece at p (world) in the colour tint; n is bent to the stones' rounding. px: metres a pixel.
vec3 mv_drystone(vec3 p, inout vec3 n, vec3 tint, float px) {
	bool level = n.y > 0.72;
	float along = abs(n.x) > abs(n.z) ? p.z * sign(n.x) : -p.x * sign(n.z);
	vec4 s = mv_stones(level ? p.xz * vec2(0.52, 0.40) : vec2(along, p.y));
	float show = 1.0 - smoothstep(0.05, 0.24, px), joint = 1.0 - smoothstep(0.004, 0.030 + px, s.x);
	vec3 c = tint * mix(vec3(0.86, 0.95, 1.07), vec3(1.16, 1.03, 0.86), s.y) * mix(1.0, 0.80 + 0.40 * fract(s.y * 7.3), show);
	c *= 1.0 - 0.50 * joint * show;
	vec2 a = level ? p.xz : vec2(along, p.y);
	float damp = 0.5 + 0.27 * sin(a.x * 0.53 + a.y * 0.91) + 0.23 * sin(a.x * 1.27 - a.y * 0.63 + 2.1) + 0.12 * joint * show;
	c = mix(c, vec3(0.170, 0.250, 0.070), 0.50 * smoothstep(0.62, 0.95, damp) * (level ? 0.6 : 1.0));
	vec3 side = level ? vec3(1.0, 0.0, 0.0) : normalize(vec3(-n.z, 0.0, n.x) + vec3(1e-4, 0.0, 0.0));
	vec3 up = level ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	n = normalize(n + (side * s.z + up * s.w) * (level ? 0.14 : 0.40) * show);
	return c;
}
#endif
