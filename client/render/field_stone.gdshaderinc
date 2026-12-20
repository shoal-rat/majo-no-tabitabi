// The site model has two skins. A thin cushion enters the slate at
// uneven angles. Continue the same lichen across their shared edge.
// Oblique projections stay continuous over the cut faces and bevels.
vec3 field_stone(vec3 p, vec3 n, float dist, vec3 base, bool cap) {
	vec2 st = p.xz * mat2(vec2(0.82, -0.57), vec2(0.57, 0.82));
	// Blend three orthogonal readings over the bevel. There is no
	// preferred stretch direction, even on a vertical split.
	vec3 q = vec3(st, p.y);
	vec3 nr = vec3(n.xz * mat2(vec2(0.82, -0.57), vec2(0.57, 0.82)), n.y);
	vec3 weights = nr * nr;
	weights *= weights;
	weights /= max(0.001, dot(weights, vec3(1.0)));
	vec4 mass = texture(look_noise, q.xy * 0.183) * weights.z
		+ texture(look_noise, q.zy * 0.183) * weights.x
		+ texture(look_noise, q.xz * 0.183) * weights.y;
	vec4 grain = texture(look_noise, q.yx * 0.685) * weights.z
		+ texture(look_noise, q.yz * 0.685) * weights.x
		+ texture(look_noise, q.zx * 0.685) * weights.y;
	vec4 chips = texture(look_noise, (st + vec2(0.88, 0.63) * p.y) * 2.35);
	float d = smoothstep(0.0, 0.6, n.y);
	float near_k = 1.0 - smoothstep(19.0, 72.0, dist);
	float fine = 1.0 - smoothstep(4.0, 18.0, dist);
	float pool = dot(mass - 0.5, vec4(0.77, 0.39, 0.23, 0.22));
	float edge = dot(grain - 0.5, vec4(0.59, 0.43, 0.29, 0.24));
	float tip = dot(chips - 0.5, vec4(0.89, 0.62, 0.41, 0.25));
	float damp = pool + 0.61 * edge + 0.16 * tip;
	float cover = smoothstep(-0.09, 0.27, damp + 0.2 * d);
	vec3 moss = mix(vec3(0.059, 0.132, 0.079), vec3(0.254, 0.365, 0.084), cover);
	float light = smoothstep(0.09, 0.35, tip + 0.34 * edge);
	moss *= 0.97 + 0.51 * edge + (0.32 * tip + 0.42 * light) * fine;
	float bloom = smoothstep(0.17, 0.33, edge + 0.58 * tip) * near_k;
	float ledge = smoothstep(0.255, 0.407, damp + 0.207 * d);
	if (cap) {
		// Darken where the cushion turns under. Pick out the taller
		// tips in pale green, with a few ochre fruiting patches.
		float rim = smoothstep(0.117, 0.225, base.g + 0.092 * edge);
		vec3 bed = mix(vec3(0.106, 0.17, 0.131), base, rim);
		vec3 plant = mix(bed, moss, 0.33 + 0.47 * near_k);
		plant = mix(plant, vec3(0.46, 0.54, 0.122), bloom * (0.18 + 0.47 * rim));
		return plant * (0.8 + 0.21 * rim);
	}
	float fold = 0.138 * st.x + 0.082 * st.y + 0.13 * pool + 0.039 * edge;
	float beds = (p.y + fold) * 1.51;
	float band = abs(fract(beds + 0.5) - 0.5);
	float width = max(0.015, fwidth(beds));
	float inner = (1.0 - smoothstep(0.012, 0.027 + width, band)) * min(1.0, 0.055 / width);
	float brow = 1.0 - smoothstep(0.013, 0.070, abs(band - 0.061));
	float joint = smoothstep(0.03, 0.32, mass.r - 0.33 + 0.48 * edge);
	// A displaced, broken vein of quartz crosses the bedding planes.
	float shear = st.y * 0.72 - st.x * 0.29 + p.y * 0.43 + 0.225 * pool + 0.041 * edge;
	float seam = abs(fract(shear + 0.5) - 0.5);
	float filter_w = max(0.009, fwidth(shear));
	float line = (1.0 - smoothstep(0.003, 0.009 + filter_w, seam)) * min(1.0, 0.02 / filter_w);
	float quartz = smoothstep(0.41, 0.65, mass.g + 0.32 * edge) * line;
	float scaled = clamp(0.15 + 0.82 * d + 0.67 * pool, 0.0, 1.0);
	vec3 stone = base * mix(vec3(0.81, 0.861, 0.95), vec3(1.0, 0.964, 0.88), scaled);
	stone *= 1.0 + 0.35 * pool + near_k * (0.29 * edge + 0.18 * tip * fine);
	stone *= 1.0 + joint * near_k * (0.12 * brow - 0.31 * inner);
	stone = mix(stone, vec3(0.78, 0.741, 0.604), 0.32 * quartz * fine);
	float fleck = smoothstep(0.262, 0.412, 0.62 * pool + edge + 0.21 * tip);
	vec3 lichen = mix(vec3(0.201, 0.302, 0.233), vec3(0.464, 0.473, 0.302), mass.a);
	stone = mix(stone, lichen, fleck * near_k * (0.48 + 0.33 * bloom));
	return mix(stone, moss, ledge * (0.26 + 0.65 * near_k) * (0.16 + 0.76 * d));
}
