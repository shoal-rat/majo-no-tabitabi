// The coloured beds of the painted downs (docs/systems/regions.md): clay and ash laid down level, one colour over the other,
// a little dipped and waved since. They cross every slope at their own height, so the gullies draw them as contour lines.
// Used by render/terrain.gdshader where a land's row in data/map/lands.json says "strata".
const vec3 MV_BED[8] = vec3[8](
	vec3(0.675, 0.551, 0.374),
	vec3(0.551, 0.296, 0.098),
	vec3(0.427, 0.130, 0.084),
	vec3(0.708, 0.599, 0.453),
	vec3(0.292, 0.370, 0.269),
	vec3(0.563, 0.265, 0.096),
	vec3(0.273, 0.133, 0.202),
	vec3(0.636, 0.432, 0.257));
const float MV_BED_TOP[9] = float[9](0.0, 0.15, 0.25, 0.40, 0.46, 0.62, 0.75, 0.84, 1.0);   // of the whole pile
const float MV_PILE = 44.0;                                                                // m, then it begins again

// warp, grain: slow and fine noise 0..1; stroke: the painter's, about -0.3..0.3; px: metres of height in one pixel
vec3 mv_beds(vec3 p, float px, float warp, float grain, float stroke) {
	float y = (p.y + 0.055 * p.x - 0.035 * p.z + 10.0 * (warp - 0.5) + 0.55 * (grain - 0.5) + 1.6 * stroke) / MV_PILE;
	float pile = floor(y), f = y - pile, wide = clamp(px / MV_PILE, 0.0, 0.2);
	// (they swell in one place and thin out in another)
	f += 0.036 * sin(12.566 * f + p.x * 0.021 + 1.3 * sin(p.z * 0.017)) + 0.011 * sin(31.416 * f - p.x * 0.013 + p.z * 0.027);
	f = clamp(f, 0.0, 0.9999);
	int i = 0;
	for (int k = 1; k < 8; k++) i += f > MV_BED_TOP[k] ? 1 : 0;
	float a = MV_BED_TOP[i], b = MV_BED_TOP[i + 1], q = (f - a) / (b - a), edge = max(0.0035, wide * 0.7);
	vec3 c = MV_BED[i], up = MV_BED[(i + 1) % 8];
	// within a bed thin sheets, some paler, some rusty: their number and place are the bed's own
	float own = fract(sin((float(i) + 8.0 * mod(pile, 5.0)) * 12.9898) * 43758.5), n = 2.0 + floor(own * 4.0);
	float sheet = abs(fract(q * n + own * 3.0) - 0.5) * 2.0, fine = 1.0 - smoothstep(0.10, 0.45, wide / (b - a) * n);
	c *= 1.0 + fine * (0.10 * (smoothstep(0.55, 0.85, sheet) - 0.4));
	c = mix(c, c * vec3(1.05, 0.80, 0.70), fine * 0.45 * smoothstep(0.90, 0.97, sheet) * step(0.45, own));
	c = mix(c, up, smoothstep(b - edge, b + edge, f));
	return c;
}
