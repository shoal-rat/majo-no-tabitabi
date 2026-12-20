// The same front crosses all twelve tiles, including the skirts.
// Only the short valley shot sets a non-negative radius. The usual
// camera and loaded saves take the dry or flooded geometry verbatim.
uniform vec3 lake_front = vec3(0., 0., -1.);

float mv_lake_bank(vec2 xz, vec2 bank) {
	if (lake_front.z < 0. || bank.y < 1.5) return 0.;
	vec2 r = (xz - lake_front.xy) * vec2(.94, 1.11);
	float d = length(r);
	// Little chop near the strike. A noisy crest with a gradient
	// greater than the radial slope folds into straight shelves.
	float surf = 3.6*sin(.086*r.x + .053*r.y) + 2.4*sin(-.109*r.y + .061*r.x);
	float crest = d + surf * smoothstep(7., 88., d);
	float dry = smoothstep(-12., 23., crest - lake_front.z);
	// Wet tiles move up to meet the old bank. Dry tiles still
	// waiting for a worker move down by the complementary amount.
	return bank.x * (dry - step(2.5, bank.y));
}
