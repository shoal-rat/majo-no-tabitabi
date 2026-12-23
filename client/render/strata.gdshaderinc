// The coloured beds of the painted downs (docs/systems/regions.md): clay and ash laid down level, one colour over the other,
// a little dipped and waved since. They cross every slope at their own height, so the gullies draw them as contour lines.
// Used by render/terrain.gdshader where a land's row in data/map/lands.json says "strata".
const vec3 MV_BED[8] = vec3[8](
	vec3(0.671, 0.538, 0.356),
	vec3(0.555, 0.259, 0.068),
	vec3(0.442, 0.098, 0.078),
	vec3(0.691, 0.573, 0.422),
	vec3(0.277, 0.365, 0.266),
	vec3(0.578, 0.220, 0.058),
	vec3(0.220, 0.082, 0.135),
	vec3(0.646, 0.407, 0.210));
const float MV_BED_TOP[9] = float[9](0.0, 0.15, 0.25, 0.40, 0.46, 0.62, 0.75, 0.84, 1.0);   // of the whole pile
const float MV_PILE = 44.0;                                                                // m, then it begins again

// warp, grain: slow and fine noise 0..1; stroke: the painter's, about -0.3..0.3; px: metres of height in one pixel
vec3 mv_beds(vec3 p, float px, float warp, float grain, float stroke) {
	float y = (p.y + 0.055 * p.x - 0.035 * p.z + 10.0 * (warp - 0.5) + 0.55 * (grain - 0.5) + 1.6 * stroke) / MV_PILE;
	float pile = floor(y), f = y - pile, wide = clamp(px / MV_PILE, 0.0, 0.2);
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
