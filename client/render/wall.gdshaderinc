// The hand that paints every wall and roof: render/toon (the bake's houses), render/ornament (the districts') and
// render/facade (the City of Magic's fronts). See docs/systems/look.md "Painted walls".
// All lengths are metres on the face: p = (along the wall, height). fw = metres per pixel.
// wall_tex (render/tex/wall.png, tools/look/gen-wall.py): r tone and g hue strokes of a broad brush, b rain runs,
// a where plaster comes off (a threshold t bares the share 1 - t).
uniform sampler2D wall_tex : filter_linear_mipmap_anisotropic, repeat_enable;

float mv_hash1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float mv_hash2(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

// The lime washes of a street's houses, by the house's own number k. c = the baked colour, which only says how light.
const vec3 WASH[8] = {vec3(0.913, 0.761, 0.456), vec3(0.791, 0.407, 0.319), vec3(0.896, 0.665, 0.305),
	vec3(0.905, 0.823, 0.651), vec3(0.880, 0.546, 0.323), vec3(0.485, 0.631, 0.730),
	vec3(0.863, 0.552, 0.250), vec3(0.610, 0.694, 0.423)};
// The painted shutters, doors and beams of the City of Magic's houses, by the leaf colour in their recipe.
const vec3 LEAF[8] = {vec3(0.045, 0.235, 0.215), vec3(0.055, 0.125, 0.335), vec3(0.365, 0.055, 0.050), vec3(0.560, 0.300, 0.045),
	vec3(0.165, 0.270, 0.095), vec3(0.235, 0.075, 0.205), vec3(0.155, 0.345, 0.480), vec3(0.265, 0.125, 0.060)};
// Its beams and balconies: n = the house's number in the frame map (64 ..), c = the baked oak.
vec3 mv_beam(vec3 c, int n) {
	int how = (n - 64) >> 3;
	float l = mv_lum(c);
	if (how == 0) return c * vec3(0.80, 0.86, 0.98);
	if (how < 4) return LEAF[n & 7] * clamp(l / 0.075, 0.70, 1.30);
	if (how == 4) return vec3(0.62, 0.52, 0.37) * clamp(l / 0.075, 0.75, 1.15);
	return how == 5 ? l * vec3(2.05, 1.95, 1.75) : c * vec3(0.46, 0.44, 0.50);
}
vec3 mv_wash(vec3 c, int k) { return WASH[k & 7] * clamp(mv_lum(c) / 0.42, 0.80, 1.12); }

// Masonry in running bond, no two stones alike: x cover of the stone (0 in the joint), y its edge light (+ along the
// top, - along the foot), z the stone's own number 0..1, w how far inside the stone (0 edge .. 1 heart).
vec4 mv_bond(vec2 p, vec2 size, float joint, float uneven, float fw) {
	float row = floor(p.y / size.y);
	float r = mv_hash1(row + 3.7);
	p.x += size.x * (0.5 * mod(row, 2.0) + (r - 0.5) * 0.5 * uneven);
	float cell = floor(p.x / size.x);
	// each pair of stones shares its joint off the middle
	float a = (mv_hash2(vec2(cell, row)) - 0.5) * uneven * 0.5, b = (mv_hash2(vec2(cell + 1.0, row)) - 0.5) * uneven * 0.5;
	float x = p.x / size.x - cell;
	float side = step(x, a);           // left of its shifted joint: belongs to the stone before
	float right = step(1.0 + b, x);
	float lo = mix(mix(a, 1.0 + b, right), a - 1.0, side), hi = mix(mix(1.0 + b, 2.0, right), a, side);
	float id = cell + right - side;
	vec2 half_ = vec2((hi - lo) * size.x, size.y) * 0.5;
	vec2 c = vec2((lo + hi) * 0.5 * size.x, size.y * 0.5);
	vec2 q = vec2(x * size.x, p.y - row * size.y) - c;
	float rad = min(size.y * 0.22, 0.06);
	vec2 d = abs(q) - (half_ - joint * 0.5 - rad);
	float sd = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - rad;    // < 0 inside the stone
	float near_k = 1.0 - smoothstep(size.y * 0.16, size.y * 0.55, fw);
	float lip = clamp(q.y / half_.y, -1.0, 1.0);
	lip = lip * lip * lip * smoothstep(-size.y * 0.34, 0.0, sd);
	return vec4(mix(0.93, 1.0 - smoothstep(-fw * 0.6, max(fw * 0.7, 0.006), sd), near_k), lip * near_k,
		mv_hash2(vec2(id, row) + 17.0), clamp(-sd / (size.y * 0.5), 0.0, 1.0));
}

// Bricks behind the plaster or in a brick front: colour, joints and burnt headers.
vec3 mv_brick(vec2 p, vec3 body, float fw) {
	vec4 b = mv_bond(p, vec2(0.27, 0.088), 0.016, 0.25, fw);
	float near_k = 1.0 - smoothstep(0.02, 0.07, fw);
	vec3 c = body * (1.0 + near_k * (0.42 * (b.z - 0.5) + 0.16 * b.y));
	c = mix(c, body * vec3(0.52, 0.50, 0.62), near_k * step(0.90, b.z));
	return mix(mix(body, vec3(0.62, 0.56, 0.48), 0.55), c, b.x);
}

// Mud thrown up by the rain and the green damp that follows it, at the foot of any wall. n = four brush values.
vec3 mv_splash(vec3 c, float above, vec4 n) {
	float wet = 1.0 - smoothstep(0.10, 0.45 + 0.95 * n.x, above);
	c *= 1.0 - vec3(0.18, 0.20, 0.24) * wet;
	return mix(c, mv_lum(c) * vec3(0.74, 0.98, 0.38), 0.45 * wet * smoothstep(0.46, 0.68, n.y));
}

// Dressed stone in uneven blocks. br = wall_tex at 5.3 m per tile.
vec3 mv_ashlar(vec3 c, vec2 p, float above, vec4 br, float fw) {
	float hand = 1.0 - smoothstep(0.004, 0.016, fw);                // within a few steps: chipped arrises, pits, the mason's strokes
	vec4 chip = texture(wall_tex, p / 1.45 + 0.19);
	vec4 b = mv_bond(p + (chip.rg - 0.5) * 0.045 * hand, vec2(0.66, 0.36), 0.022, 0.8, fw);
	float near_k = 1.0 - smoothstep(0.05, 0.15, fw);
	c = mix(c, mv_lum(c) * vec3(1.08, 0.99, 0.92), 0.42);           // a quarry's grey under the ochre
	vec3 s = c * (1.0 + near_k * (0.26 * (b.z - 0.5) + 0.13 * b.y) + 0.26 * (br.r - 0.5));
	s *= mix(vec3(0.93, 0.98, 1.07), vec3(1.05, 1.0, 0.93), clamp(br.g + 0.35 * (b.z - 0.5) * near_k, 0.0, 1.0));
	float way = b.z < 0.5 ? 0.9 : -0.7;
	float stroke = texture(wall_tex, vec2(p.x + way * p.y, p.y - way * p.x) * vec2(0.36, 1.9) + b.z * 7.0).r - 0.5;
	s *= 1.0 + hand * (0.30 * stroke + 0.34 * (chip.r - 0.5) - 0.30 * smoothstep(0.62, 0.80, chip.b) + 0.16 * smoothstep(0.16, 0.0, b.w) * step(0.0, b.y));
	s *= mix(vec3(0.60, 0.59, 0.60), vec3(1.0), b.x) * mix(0.80, 1.05, smoothstep(0.0, 14.0, above));
	return mv_splash(s * (1.0 - 0.20 * br.b), above, br);
}

// What an eave, a balcony or an awning takes of the sky, by metres under it (big: none). Just over a slab the wall stands
// in the slab's corner: the shade runs out upward instead of stopping on a line.
float mv_eave(float below) {
	return smoothstep(-0.45, 0.0, below) * (0.50 * exp(-max(below, 0.0) / 0.50) + 0.17 * exp(-max(below, 0.0) / 2.4));
}
vec4 mv_eave4(vec4 below) {
	vec4 b = max(below, vec4(0.0));
	return smoothstep(vec4(-0.45), vec4(0.0), below) * (0.50 * exp(-b / 0.50) + 0.17 * exp(-b / 2.4));
}
// How much sky light (x) and sun (y) is left on a wall: above = metres over the ground, e = mv_eave.
vec2 mv_shade(float above, float e) {
	float f = 0.40 * exp(-max(above, 0.0) / 0.55) + 0.12 * exp(-max(above, 0.0) / 2.6);
	return vec2((1.0 - e) * (1.0 - f), 1.0 - 0.34 * e - 0.30 * f);
}
vec2 mv_wall_light(float above, float below) { return mv_shade(above, mv_eave(below)); }

// Lime plaster laid on by hand. wear 0..1.5 how much of it has come off (raise it at a corner). tall = height at which
// the wall is out of the street's dirt. bare = share of the masonry showing at this point.
vec3 mv_plaster(vec3 c, vec2 p, float above, float below, float tall, float wear, float fw, out float bare) {
	vec4 b9 = texture(wall_tex, p / 9.0 + 0.13), b3 = texture(wall_tex, p.yx * vec2(0.31, 0.33) + 0.57);
	float broad = (b9.r - 0.5) * 2.0, small_ = (b3.r - 0.5) * 2.0;
	// light and dry above, warm and damp below
	c *= mix(vec3(0.93, 0.86, 0.79), vec3(1.05, 1.04, 1.02), smoothstep(0.0, tall, above));
	c *= 1.0 + 0.16 * broad + 0.07 * small_;
	// lime never dries to one colour: butter where the sun baked it, shell and a breath of lilac where it stayed cool
	c *= mix(vec3(0.92, 0.965, 1.10), vec3(1.07, 1.0, 0.86), clamp(0.5 + 2.2 * (b9.g - 0.5), 0.0, 1.0));
	// a second coat of another year ends in strokes
	c = mix(c, c * 1.10 + vec3(0.050, 0.046, 0.040), smoothstep(0.20, 0.50, b3.g - 0.5 + 0.55 * (b9.r - 0.5)));
	// rain runs down from the eave and dries out; splash and green damp at the foot
	float run = b9.b * (0.30 + 0.70 * exp(-max(below, 0.0) / 1.7));
	c *= 1.0 - vec3(0.16, 0.18, 0.20) * run;
	c = mv_splash(c, above, vec4(b9.r, b3.g, b9.ba));
	// plaster off: in a few places, more at the foot and the corners. The finish breaks back further than the rough coat
	// under it, and the masonry lies a hand deeper: shadow under the upper edge, light on the lower one
	float share = wear * (0.13 * smoothstep(0.60, 0.86, texture(wall_tex, p / 23.0 + 0.7).g) + 0.16 * exp(-max(above, 0.0) / 0.5));
	float t = 1.0 - share, soft = 0.006 + fw * 0.05;
	bare = 0.0;
	if (share > 0.004 && b9.a > t - 0.12) {
		float over = smoothstep(t, t + soft, texture(wall_tex, (p + vec2(0.015, 0.045)) / 9.0 + 0.13).a);
		float coat = smoothstep(t - 0.045, t - 0.045 + soft, b9.a);
		bare = smoothstep(t, t + soft, b9.a);
		c = mix(c, c * vec3(0.74, 0.65, 0.55) * (0.94 + 0.20 * small_), coat);
		c *= 1.0 + 0.24 * over * (1.0 - bare);
		c = mix(c, mv_brick(p, vec3(0.46, 0.215, 0.135), fw) * (0.82 + 0.3 * small_) * mix(0.55, 1.0, over), bare);
	}
	return c;
}

// Boards, posts and barn doors that stood out in the weather: still honey under the eave, silver where rain and sun reach
// them, black-brown and green at the foot, no two boards alike.
vec3 mv_boards(vec3 c, vec2 p, float above, float below, float fw) {
	float near_k = 1.0 - smoothstep(0.05, 0.18, fw), n = floor(p.x / 0.235);
	float r = mv_hash1(n) - 0.5, r2 = mv_hash1(n + 31.0) - 0.5, l = mv_lum(c);
	vec4 b = texture(wall_tex, p / 7.9 + 0.23);
	float grain = texture(wall_tex, vec2(p.y * 0.19 + r * 5.0, p.x * 1.6)).r - 0.5;
	c *= 1.0 + near_k * (0.42 * r + 0.30 * grain) + 0.30 * (b.r - 0.5);
	c *= mix(vec3(0.92, 0.96, 1.08), vec3(1.14, 1.0, 0.80), clamp(0.55 + 1.4 * (b.g - 0.5) + 0.6 * r2 * near_k, 0.0, 1.0));
	float rain = smoothstep(0.4, 2.8, below) * smoothstep(0.2, 1.5, above);
	c = mix(c, l * vec3(1.85, 1.72, 1.56) * (1.0 + 0.5 * grain * near_k), rain * clamp(0.34 + 1.1 * (b.g - 0.5) + 0.5 * r2 * near_k, 0.0, 0.72));
	return mv_splash(c * (1.0 - 0.18 * b.b), above, vec4(b.r, b.g, b.b, b.a));
}

// Street paving in uneven slabs: pale and polished where people walk, dark, damp and mossy along the houses.
// edge = metres to the next wall (4 = none near).
vec3 mv_paving(vec3 c, vec2 p, float edge, float fw) {
	vec4 b = mv_bond(p, vec2(0.92, 0.50), 0.022, 0.9, fw), br = texture(wall_tex, p / 7.3 + 0.21);
	float near_k = 1.0 - smoothstep(0.05, 0.20, fw), stroke = br.r - 0.5;
	float walk = smoothstep(0.7, 3.4, edge + 1.6 * stroke);
	c *= 1.0 + near_k * (0.26 * (b.z - 0.5) + 0.05 * b.y) + 0.26 * stroke;
	c *= mix(vec3(0.90, 0.97, 1.11), vec3(1.09, 1.0, 0.88), clamp(br.g + 0.45 * (fract(b.z * 7.0) - 0.5) * near_k, 0.0, 1.0));
	c *= mix(vec3(0.66, 0.66, 0.70), vec3(1.07, 1.03, 0.97), walk);
	// the gutter keeps its water, moss drinks from it and follows the joints out into the street
	float gutter = 1.0 - smoothstep(0.14, 0.50, edge + 0.3 * stroke);
	c *= 1.0 - vec3(0.42, 0.36, 0.30) * gutter;
	vec3 moss = mix(vec3(0.030, 0.062, 0.016), vec3(0.120, 0.185, 0.048), clamp(0.5 + 1.6 * stroke, 0.0, 1.0));
	float damp = (1.0 - smoothstep(0.3, 2.3, edge + 1.1 * (br.g - 0.5))) * smoothstep(0.34, 0.60, br.g);
	c = mix(c, moss, 0.80 * damp * smoothstep(0.62, 0.30, b.w + 0.9 * (1.0 - gutter)) * near_k);
	return mix(mix(c * mix(vec3(0.50, 0.47, 0.46), vec3(0.78, 0.74, 0.70), walk), moss, 0.9 * damp), c, b.x);
}

// What a roof is covered with, by its own number id 0..1: slate where the bake had slate, else clay from one of the
// kilns; in the City of Magic also glazed green, blue slate and plum shingles.
const vec3 KILN[8] = {vec3(0.610, 0.144, 0.050), vec3(0.539, 0.175, 0.107), vec3(0.631, 0.254, 0.072),
	vec3(0.392, 0.074, 0.040), vec3(0.694, 0.181, 0.068), vec3(0.078, 0.223, 0.191),
	vec3(0.147, 0.227, 0.332), vec3(0.262, 0.144, 0.168)};
vec3 mv_kiln(vec3 c, float id, bool city) {
	if (c.r < c.b * 1.3) return c * mix(vec3(0.84, 0.98, 1.10), vec3(1.16, 1.03, 1.06), fract(id * 7.0));
	return KILN[int(id * (city ? 7.99 : 4.99))] * clamp(mv_lum(c) / 0.21, 0.85, 1.15);
}

// Tiles or slates in rows from the eave up. p = (along the eave, up the slope), t = 0 eave .. 1 ridge, damp = metres to
// where a wall rises over the roof, id = the roof's own number 0..1, relief 1 paints the round of the tiles where the
// roof is a flat sheet, steep 1 = a spire that sheds its rain. Gold leaf (c) keeps its shine and grows nothing.
vec3 mv_tiles(vec3 c, vec2 p, float t, float damp, float id, float relief, float steep, float fw) {
	float slate = step(c.r, c.b * 1.3), gilt = step(0.5 * c.r, c.g) * step(c.b, 0.2 * c.r), near_k = 1.0 - smoothstep(0.09, 0.30, fw);
	vec2 g = vec2(p.x / 0.50 + 0.5 * slate * mod(floor(p.y / 0.40), 2.0), p.y / 0.40);
	g.y += 0.05 * (1.0 - slate) * cos(TAU * g.x);                // the lips hang round
	vec2 f = fract(g);
	float r = mv_hash2(floor(g) + floor(id * 97.0)), r2 = mv_hash2(floor(g).yx + 11.0 + floor(id * 53.0)), own = near_k * (1.0 - 0.6 * gilt);
	vec4 b = texture(wall_tex, p / 8.7 + id * 3.7), b2 = texture(wall_tex, p.yx / 3.3 + id * 1.9);
	// every tile had its own place in the kiln; a few are new, a few nearly black
	vec3 tile = (1.0 + 0.36 * (r - 0.5)) * mix(vec3(0.94, 0.97, 1.10), vec3(1.07, 1.03, 0.86), r2);
	tile = mix(tile, vec3(1.26, 1.20, 1.08), step(0.95, r));
	tile = mix(tile, vec3(0.60, 0.62, 0.70), step(r, 0.06));
	c *= mix(vec3(1.0), tile, own) * (1.0 + 0.36 * (b.r - 0.5)) * mix(vec3(0.93, 0.96, 1.08), vec3(1.07, 1.04, 0.89), b.g);
	// the sun has bleached the rows under the ridge, rain and soot run down from it, the eave stays wet
	float high = smoothstep(0.35, 1.05, t + 0.55 * (b.r - 0.5));
	c = mix(c, mix(c, mv_lum(c) * vec3(1.55, 1.32, 1.06), 0.34) * 1.22, 0.75 * high * (1.0 - 0.5 * slate) * (1.0 - gilt));
	c *= (1.0 - 0.24 * b.b) * mix(0.76, 1.0, smoothstep(0.0, 0.15, t + 0.08 * (b2.r - 0.5)));
	// each row lies in the shade of the next one's lip and catches the light on its own
	c *= 1.0 + own * (0.13 * smoothstep(0.34, 0.04, f.y) - 0.34 * smoothstep(0.76, 1.0, f.y));
	c *= 1.0 + relief * own * (0.20 * cos(TAU * f.x) * (1.0 - slate) - 0.42 * slate * smoothstep(0.44, 0.49, abs(f.x - 0.5)));
	// moss where rain gathers: along walls that rise from the roof and, on the old roofs, over the eave. It starts in the
	// joints and closes to cushions
	float old = smoothstep(0.45, 0.95, fract(id * 13.7));
	float wet = max(1.0 - smoothstep(0.1, 1.6, damp), (0.30 + 0.70 * old) * (1.0 - smoothstep(0.0, 0.10 + 0.30 * old, t)));
	float joint = max(smoothstep(0.26, 0.48, abs(f.x - 0.5)), smoothstep(0.62, 0.95, f.y));
	float grow = wet + 1.1 * (b2.g - 0.5) + 0.5 * (b.g - 0.5) - 0.52 - 0.30 * (1.0 - joint) * near_k;
	vec3 moss = mix(vec3(0.028, 0.060, 0.018), vec3(0.135, 0.205, 0.052), smoothstep(0.0, 0.55, grow + 0.8 * (b2.r - 0.5)));
	return mix(c, moss, 0.88 * smoothstep(0.0, 0.10, grow) * (1.0 - steep) * (1.0 - gilt));
}

// Reed thatch: bundles laid in courses, their cut ends in shadow, honey where it is new, silver with age, green where it
// stays wet. p, t, damp as for the tiles.
vec3 mv_thatch(vec3 c, vec2 p, float t, float damp, float fw) {
	vec4 b = texture(wall_tex, p / 6.1 + 0.37), reed = texture(wall_tex, vec2(p.y * 0.42, p.x * 2.1));
	float near_k = 1.0 - smoothstep(0.05, 0.22, fw), f = fract(p.y / 0.62 + 0.55 * (texture(wall_tex, vec2(0.31, p.x * 0.45)).r - 0.5));
	c *= mix(vec3(0.72, 0.74, 0.80), vec3(1.12, 1.02, 0.84), clamp(0.5 + 1.5 * (b.g - 0.5) + 0.35 * (t - 0.4), 0.0, 1.0)) * (1.0 + 0.34 * (b.r - 0.5));
	c *= 1.0 + near_k * (0.75 * (reed.r - 0.5) + 0.12 * smoothstep(0.5, 0.05, f) - 0.38 * smoothstep(0.80, 1.0, f));
	c *= mix(0.70, 1.0, smoothstep(0.0, 0.12, t));
	float grow = max(1.0 - smoothstep(0.1, 1.8, damp), 0.8 * (1.0 - smoothstep(0.0, 0.42, t))) + 1.1 * (b.g - 0.5) - 0.62;
	return mix(c, mix(vec3(0.045, 0.080, 0.022), vec3(0.150, 0.205, 0.060), smoothstep(0.3, 0.7, reed.r)), 0.75 * smoothstep(0.0, 0.25, grow));
}
