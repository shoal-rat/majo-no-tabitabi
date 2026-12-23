// Root collars and their parent mesh share a world-space grain and
// the same moss front. World axes avoid seams across the buttresses.
vec3 mv_bark(sampler2D field, vec3 point, float origin_y, float dist, vec3 albedo_) {
	float near_bark = 1.0 - smoothstep(18.0, 43.0, dist);
	vec2 axis = vec2(point.x + 0.67 * point.z, point.z - 0.67 * point.x);
	vec3 grooves = texture(field, axis * 0.19 + point.y * vec2(0.014, 0.027)).rgb;
	// Interrupted, vertically stretched flakes, with patches of lichen
	// keyed to height above the instance's own trunk base.
	vec2 bark_uv = vec2(dot(axis, vec2(0.37, 0.56)), point.y * 0.26 + dot(axis, vec2(0.064, 0.18)));
	vec3 fleck = texture(field, bark_uv + grooves.rg * 0.16).rgb;
	float ridge = smoothstep(0.45, 0.58, fleck.r * 0.58 + grooves.b * 0.42);
	float plane = smoothstep(0.39, 0.57, grooves.r + 0.21 * (grooves.g - 0.5));
	float root_h = point.y - origin_y;
	float moss = 1.0 - smoothstep(0.15, 1.5, root_h + 2.1 * (0.51 - grooves.g));
	albedo_ *= mix(vec3(1.0), mix(vec3(0.80, 0.85, 0.97), vec3(1.17, 1.09, 1.01), plane), near_bark);
	albedo_ *= mix(vec3(1.0), mix(vec3(0.77, 0.79, 0.84), vec3(1.21, 1.13, 1.03), ridge), near_bark);
	float lichen = smoothstep(0.56, 0.65, 0.51 * grooves.g + 0.33 * fleck.b + 0.16 * fleck.g);
	albedo_ = mix(albedo_, vec3(0.19, 0.29, 0.17) * (0.54 + 0.76 * fleck.r), near_bark * lichen * (0.55 + 0.26 * moss));
	albedo_ = mix(albedo_, vec3(0.10, 0.18, 0.067) * (0.5 + grooves.b),
		moss * near_bark * smoothstep(0.38, 0.58, grooves.g) * 0.82);
	if (dist < 15.0) {
		// Broken slivers of lifted bark catch a warm edge beside each cleft.
		vec2 grain_uv = axis * 0.63 + vec2(point.y * 0.029, -point.y * 0.062);
		vec3 grain = texture(field, grain_uv + 0.07 * (grooves.gb - 0.5)).rgb;
		float flute = 0.58 * grain.r + 0.42 * fleck.b;
		float nick = smoothstep(0.52, 0.63, flute);
		float edge = smoothstep(0.458, 0.524, flute) * (1.0 - nick);
		float relief = (1.0 - smoothstep(4.0, 15.0, dist)) * smoothstep(0.36, 0.60, fleck.g);
		albedo_ *= 1.0 + relief * (edge * vec3(0.21, 0.17, 0.12) - nick * vec3(0.29, 0.33, 0.28));
		// Unequal, tapered cambium splits. Their widths fade to a single
		// shade with distance so a fast turn does not produce crawling lines.
		vec2 local = vec2(dot(axis, vec2(0.72, 0.43)), point.y);
		float warp = (grooves.r - 0.5) * 1.88 + 0.26 * (grain.b - 0.5);
		vec2 cell = local * vec2(9.8, 1.83) + vec2(warp + 0.4 * local.y, fleck.r * 0.32);
		cell.y += fract(floor(cell.x) * 0.61803);
		vec2 key = fract(floor(cell) * vec2(0.14211, 0.4523));
		float tone = fract((key.x + 0.47) * (key.y + 0.8) * 41.79);
		vec2 q = fract(cell) - 0.5;
		q.x += (tone - 0.5) * 0.56 + q.y * (0.25 - 0.5 * tone);
		float tip = 1.0 - smoothstep(0.13, 0.44, abs(q.y));
		float gap = 1.0 - smoothstep(0.016, 0.063, abs(q.x) - tip * 0.047);
		float lip = 1.0 - smoothstep(0.017, 0.066, abs(q.x + 0.088));
		float at = smoothstep(0.14, 0.73, tone) * tip * (1.0 - smoothstep(1.9, 6.2, dist));
		albedo_ *= 1.0 + at * (lip * vec3(0.36, 0.28, 0.19) - 0.39 * gap);
	}
	return albedo_;
}
