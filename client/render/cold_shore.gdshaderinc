// The Calf Water's shore (docs/systems/regions.md): black sand with snow blown over it in tongues, and the back of the
// glacier. Used by render/terrain.gdshader north of the Frostwatch where a land's row says "strata".
// p: where, n: the ground's normal, ice: 1 on the glacier, 0 on the sand, px: metres in a pixel; bend: what to add to the
// normal, lain: how much of it is snow
vec3 mv_cold(sampler2D noise, vec3 p, vec3 n, float ice, float px, float stroke, out vec3 bend, out float lain) {
	const vec2 go = vec2(0.8645, 0.5026);
	vec2 q = vec2(dot(p.xz, go), dot(p.xz, vec2(-go.y, go.x)));
	vec4 a = texture(noise, q / vec2(23.0, 7.7)), b = texture(noise, q / vec2(97.0, 61.0) + 0.2), g = texture(noise, p.xz / 1.37), e = texture(noise, q / vec2(5.2, 2.3) + 0.6);
	float near_ = 1.0 - smoothstep(0.03, 0.12, px), mid_ = 1.0 - smoothstep(0.16, 0.7, px);
	// the sand: ground lava, damp, with a grey stone here and there
	vec3 c = vec3(0.050, 0.053, 0.062) * (0.80 + 0.44 * b.g) * (1.0 + 0.55 * (g.a - 0.5) * near_ + 0.30 * (e.g - 0.5) * mid_);
	c = mix(c, vec3(0.165, 0.175, 0.195), smoothstep(0.70, 0.80, g.b) * near_ * 0.55);
	c *= 1.0 + 0.5 * stroke;
	c = mix(c, c * vec3(0.60, 0.68, 0.82), smoothstep(1.15, 0.35, p.y + 0.5 * (e.b - 0.5)));
	// the snow: one sheet over the upper beach, its lower edge blown out into tongues and feathers; a scoured hollow here
	// and there; near the water the sand is black
	float high = p.y + 2.3 * (b.r - 0.5) + 1.3 * (a.r - 0.5) + 0.6 * (e.r - 0.5) * mid_ * smoothstep(5.0, 3.0, p.y);
	high += 2.9 * (texture(noise, p.xz / 173.0 + 0.41).r - 0.47);      // (it comes down to the wash here, and leaves a broad black beach there)
	high -= 3.4 * smoothstep(0.30, 0.55, 1.0 - n.y) + 2.0 * smoothstep(0.64, 0.80, b.b);
	// (close by its rim is torn into feathers that point down the wind, never a soft shade)
	high += 1.1 * (0.6 * texture(noise, q / vec2(3.1, 0.93) + 0.3).r + 0.4 * e.g - 0.5) * near_;
	float full = smoothstep(2.3 + 0.24 * near_, 2.9 + 1.5 * px - 0.28 * near_, high);
	float veil = smoothstep(1.3, 2.5, high) * (0.24 + 0.42 * smoothstep(0.42, 0.62, 0.6 * a.g + 0.4 * e.r)) * (0.8 + 0.4 * (g.r - 0.5) * near_);
	veil = mix(veil, 0.8 * smoothstep(0.40, 0.47, veil), near_);
	float snow = max(full, veil), deep = smoothstep(2.6, 4.4, high);
	lain = max(snow, ice);
	// (long swales: blue where it lies hollow, the day's own white on their backs)
	vec3 white = mix(vec3(0.66, 0.76, 0.89), vec3(0.84, 0.90, 0.95), deep) * mix(vec3(0.80, 0.88, 0.98), vec3(1.07, 1.05, 1.03), smoothstep(0.36, 0.64, 0.7 * a.g + 0.3 * b.r));
	c = mix(c, white, snow * 0.96);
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
		// thin cracks that run round the bows, in the bare ice, gone before they are a pixel wide
		float crack = abs(texture(noise, vec2(r / 23.0 + 0.4 * a.g, turn * 1.7)).r - 0.5);
		i = mix(i, vec3(0.045, 0.235, 0.500), (1.0 - smoothstep(0.004 + 0.02 * px, 0.022 + 0.10 * px, crack)) * near_ * smoothstep(0.3, 0.8, bare) * 0.7);
		i *= 1.0 + 0.10 * (g.a - 0.5) * near_ + 0.3 * stroke;
		c = mix(c, i, ice);
		bend = mix(bend, (vec3(e.r, 0.5, e.g) - 0.5) * 0.36 * mid_, ice);
	}
	return c;
}
