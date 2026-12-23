// The Calf Water's shore (docs/systems/regions.md): black sand with snow blown over it in tongues, and the back of the
// glacier. Used by render/terrain.gdshader north of the Frostwatch where a land's row says "strata".
// p: where, n: the ground's normal, ice: 1 on the glacier, 0 on the sand, px: metres in a pixel; bend: what to add to the normal
vec3 mv_cold(sampler2D noise, vec3 p, vec3 n, float ice, float px, float stroke, out vec3 bend) {
	const vec2 go = vec2(0.8645, 0.5026);
	vec2 q = vec2(dot(p.xz, go), dot(p.xz, vec2(-go.y, go.x)));
	vec4 a = texture(noise, q / vec2(23.0, 7.7)), b = texture(noise, q / vec2(97.0, 61.0) + 0.2), g = texture(noise, p.xz / 1.37), e = texture(noise, q / vec2(5.2, 2.3) + 0.6);
	float near_ = 1.0 - smoothstep(0.03, 0.12, px), mid_ = 1.0 - smoothstep(0.16, 0.7, px);
	// the sand: ground lava, damp, with a grey stone here and there
	vec3 c = vec3(0.050, 0.053, 0.062) * (0.80 + 0.44 * b.g) * (1.0 + 0.55 * (g.a - 0.5) * near_ + 0.30 * (e.g - 0.5) * mid_);
	c = mix(c, vec3(0.165, 0.175, 0.195), smoothstep(0.70, 0.80, g.b) * near_ * 0.55);
	c *= 1.0 + 0.5 * stroke;
	c = mix(c, c * vec3(0.60, 0.68, 0.82), smoothstep(1.15, 0.35, p.y + 0.5 * (e.b - 0.5)));
	// the snow: the upper beach lies under it, towards the water it thins out into a veil and long feathers down the wind;
	// near the water the sand is black
	float up = smoothstep(1.9, 5.2, p.y + 2.6 * (b.r - 0.5)), lie = 0.60 * b.g + 0.24 * a.r + 0.10 * e.r + 0.06 * a.b;
	lie += 0.27 * up - 0.16 - 0.45 * smoothstep(0.30, 0.55, 1.0 - n.y) - 0.30 * smoothstep(1.9, 0.9, p.y);
	float full = smoothstep(0.46, 0.56 + 0.2 * px, lie + 0.05 * (e.g - 0.5) * mid_);
	float veil = smoothstep(0.34, 0.50, lie) * (0.30 + 0.34 * smoothstep(0.42, 0.62, 0.6 * a.g + 0.4 * e.r)) * (0.8 + 0.4 * (g.r - 0.5) * near_);
	float snow = max(full, veil), deep = smoothstep(0.50, 0.66, lie);
	vec3 white = mix(vec3(0.64, 0.74, 0.88), vec3(0.83, 0.89, 0.95), deep) * (0.95 + 0.10 * a.g);
	c = mix(c, white, snow * 0.95);
	bend = vec3(go.x, 0.0, go.y) * (a.g - e.r) * 0.30 * full * mid_;
	if (ice > 0.0) {
		// firn, thawed and frozen again: white where it lies level, bare blue ice where it breaks; dust in bows across the flow
		vec2 to = p.xz - vec2(20.0, -1105.0);
		float r = length(to * vec2(0.60, 1.0)), turn = atan(to.x, -to.y);
		vec4 bow = texture(noise, vec2(r / 71.0 + 0.10 * (b.g - 0.5), turn * 0.35));
		float dust = smoothstep(0.55, 0.74, bow.g) * smoothstep(0.35, 0.60, 0.5 * a.g + 0.5 * e.g);
		float bare = clamp(smoothstep(0.10, 0.30, 1.0 - n.y) + 0.75 * smoothstep(0.52, 0.66, 0.6 * b.b + 0.4 * a.b), 0.0, 1.0);
		vec3 i = mix(vec3(0.78, 0.86, 0.94), mix(vec3(0.24, 0.58, 0.80), vec3(0.10, 0.36, 0.64), smoothstep(0.30, 0.70, a.r)), bare * 0.72);
		i = mix(i, vec3(0.30, 0.35, 0.42), 0.42 * dust);
		// thin cracks that run round the bows
		float crack = abs(texture(noise, vec2(r / 23.0 + 0.4 * a.g, turn * 1.7)).r - 0.5);
		i = mix(i, vec3(0.045, 0.235, 0.500), (1.0 - smoothstep(0.004 + 0.02 * px, 0.016 + 0.07 * px, crack)) * mid_ * 0.9);
		i *= 1.0 + 0.10 * (g.a - 0.5) * near_ + 0.3 * stroke;
		c = mix(c, i, ice);
		bend = mix(bend, (vec3(e.r, 0.5, e.g) - 0.5) * 0.36 * mid_, ice);
	}
	return c;
}
