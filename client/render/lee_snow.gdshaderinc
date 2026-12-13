// The snow line descends into the east ridge's wind channel.
float lee_snow(vec2 p, float grain) {
	vec2 span = vec2(152.0, -128.0);
	vec2 d = p - vec2(214.0, -530.0);
	d -= span * clamp(dot(d, span) / dot(span, span), 0.0, 1.0);
	return 1.0 - smoothstep(28.0, 81.0, length(d) + (grain - 0.5) * 28.0);
}
