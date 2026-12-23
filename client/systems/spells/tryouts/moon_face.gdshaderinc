// The face of the moon for the two small ones of the tarn's scene: p = place on the disc (radius 1). Dark seas as soft
// round patches that run into each other, one young crater with its rays. Returns sea 0..1, bright 0..1.
float moon_patch(vec2 p, vec2 c, float r) { return smoothstep(r, r * 0.45, length((p - c) * vec2(1.0, 1.12))); }

vec2 moon_face(vec2 p) {
	p += 0.05 * vec2(sin(p.y * 7.0 + 1.3), sin(p.x * 6.0 + 0.4));
	float open = 1.0;
	open *= 1.0 - 0.85 * moon_patch(p, vec2(-0.34, 0.36), 0.40);
	open *= 1.0 - 0.75 * moon_patch(p, vec2(0.10, 0.44), 0.30);
	open *= 1.0 - 0.80 * moon_patch(p, vec2(0.40, 0.22), 0.28);
	open *= 1.0 - 0.60 * moon_patch(p, vec2(0.56, -0.08), 0.22);
	open *= 1.0 - 0.80 * moon_patch(p, vec2(-0.54, -0.02), 0.34);
	open *= 1.0 - 0.65 * moon_patch(p, vec2(-0.24, -0.30), 0.26);
	vec2 q = p - vec2(0.12, -0.60);
	float a = atan(q.y, q.x), r = length(q);
	float ray = smoothstep(0.075, 0.04, r) + 0.45 * pow(abs(cos(a * 3.5 + 0.6)), 24.0) * smoothstep(0.55, 0.05, r);
	return vec2(1.0 - open, clamp(ray, 0.0, 1.0));
}
