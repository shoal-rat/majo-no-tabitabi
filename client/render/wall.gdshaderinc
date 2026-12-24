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
	vec3(0.165, 0.270, 0.095), vec3(0.230, 0.080, 0.165), vec3(0.155, 0.345, 0.480), vec3(0.265, 0.125, 0.060)};
// Its beams and balconies: n = the house's number in the frame map (64 ..), c = the baked oak.
vec3 mv_beam(vec3 c, int n) {
	int how = (n - 64) >> 3;
	float l = mv_lum(c);
	if (how == 0) return c * vec3(0.80, 0.86, 0.98);
	if (how < 4) return mix(vec3(mv_lum(LEAF[n & 7])), LEAF[n & 7], 0.70) * clamp(l / 0.075, 0.65, 1.15);      // more faded than the shutters
	if (how == 4) return vec3(0.62, 0.52, 0.37) * clamp(l / 0.075, 0.75, 1.15);
	return how == 5 ? l * vec3(2.05, 1.95, 1.75) : c * vec3(0.46, 0.44, 0.50);
}
vec3 mv_wash(vec3 c, int k) { return WASH[k & 7] * clamp(0.55 + 0.45 * mv_lum(c) / 0.42, 0.88, 1.08); }

// Masonry in running bond, no two stones alike: x cover of the stone (0 in the joint), y its edge light (+ along the
// top, - along the foot), z the stone's own number 0..1, w how far inside the stone (0 edge .. 1 heart). mid: its middle.
vec4 mv_bond_at(vec2 p, vec2 size, float joint, float uneven, float fw, out vec2 mid) {
	float row = floor(p.y / size.y);
	float r = mv_hash1(row + 3.7), shift = size.x * (0.5 * mod(row, 2.0) + (r - 0.5) * 0.5 * uneven);
	p.x += shift;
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
	mid = c + vec2(cell * size.x - shift, row * size.y);
	float rad = min(size.y * 0.22, 0.06);
	vec2 d = abs(q) - (half_ - joint * 0.5 - rad);
	float sd = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - rad;    // < 0 inside the stone
	float near_k = 1.0 - smoothstep(size.y * 0.16, size.y * 0.55, fw);
	float lip = clamp(q.y / half_.y, -1.0, 1.0);
	lip = lip * lip * lip * smoothstep(-size.y * 0.34, 0.0, sd);
	float w = max(fw, 0.006), seam = smoothstep(-w, w, sd) * min(1.0, joint * 1.7 / w);      // under a pixel wide it pales, else it breaks up into dots
	return vec4(mix(0.93, 1.0 - seam, near_k), lip * near_k,
		mv_hash2(vec2(id, row) + 17.0), clamp(-sd / (size.y * 0.5), 0.0, 1.0));
}
vec4 mv_bond(vec2 p, vec2 size, float joint, float uneven, float fw) { vec2 mid; return mv_bond_at(p, size, joint, uneven, fw, mid); }

// Bricks behind the plaster or in a brick front: colour, joints and burnt headers.
vec3 mv_brick(vec2 p, vec3 body, float fw) {
	vec4 b = mv_bond(p, vec2(0.27, 0.088), 0.016, 0.25, fw);
	float near_k = 1.0 - smoothstep(0.02, 0.07, fw);
	vec3 c = body * (1.0 + near_k * (0.42 * (b.z - 0.5) + 0.16 * b.y));
	c = mix(c, body * vec3(0.52, 0.50, 0.62), near_k * step(0.90, b.z));
	c *= 1.0 + 0.30 * (mv_hash2(floor(p / vec2(0.81, 0.264) + vec2(0.5 * floor(p.y / 0.264), 0.0))) - 0.5) * (1.0 - near_k) * (1.0 - smoothstep(0.07, 0.20, fw));      // from across the street: courses by the batch
	return mix(mix(body, vec3(0.62, 0.56, 0.48), 0.55), c, b.x);
}

// Where moss may start: the hue strokes too far away to show their edges, eaten into by the field of chips.
float mv_damp(vec2 uv, float chips) { return textureLod(wall_tex, uv, 4.3).g + 0.42 * (chips - 0.52); }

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
	c *= max(1.0, 0.35 + 0.21 / max(mv_lum(c), 0.05));              // the bake's own dirt is dark enough for a cellar
	c = mix(c, mv_lum(c) * vec3(1.12, 0.99, 0.87), 0.42);           // a quarry's grey under the ochre
	vec3 s = c * (1.0 + near_k * (0.26 * (b.z - 0.5) + 0.13 * b.y) + 0.26 * (br.r - 0.5));
	s *= mix(vec3(0.95, 0.98, 1.05), vec3(1.07, 1.0, 0.91), clamp(br.g + 0.35 * (b.z - 0.5) * near_k, 0.0, 1.0));
	float way = b.z < 0.5 ? 0.9 : -0.7;
	float stroke = texture(wall_tex, vec2(p.x + way * p.y, p.y - way * p.x) * vec2(0.55, 1.35) + b.z * 7.0).r - 0.5;
	s *= 1.0 + hand * (0.19 * stroke + 0.34 * (chip.r - 0.5) - 0.09 * smoothstep(0.88, 0.95, chip.a) + 0.16 * smoothstep(0.16, 0.0, b.w) * step(0.0, b.y));
	// a tall wall in large washes: honey where the sun baked it, slate where it stays cool, grey runs under the battlements
	vec4 wash = texture(wall_tex, p / 23.0 + 0.37), run = texture(wall_tex, vec2(p.x / 6.5, p.y / 17.0) + 0.71);
	float tall = smoothstep(2.5, 11.0, above);
	s *= mix(vec3(0.86, 0.92, 1.06), vec3(1.17, 1.05, 0.86), smoothstep(0.30, 0.70, wash.g + 0.10 * tall)) * (1.0 + 0.34 * (wash.r - 0.5));
	s *= mix(vec3(0.60, 0.59, 0.60), vec3(1.0), b.x) * mix(0.86, 1.14, tall) * (1.0 - 0.26 * run.b * tall);
	return mv_splash(s * (1.0 - 0.20 * br.b), above, vec4(br.r, mv_damp(p / 5.3 + 0.41, chip.a), br.ba));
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
	float f = 0.27 * exp(-max(above, 0.0) / 0.50) + 0.12 * exp(-max(above, 0.0) / 2.6);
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
	c = mv_splash(c, above, vec4(b9.r, mv_damp(p.yx * vec2(0.31, 0.33) + 0.57, b3.a), b9.ba));
	// within a few steps: the trowel's slanting strokes and, where the wall settled, hairline cracks
	float hand = 1.0 - smoothstep(0.004, 0.013, fw);
	if (hand > 0.0) {
		c *= 1.0 + hand * 0.20 * (texture(wall_tex, vec2(p.x * 0.55 + p.y * 0.50, p.y * 1.25 - p.x * 0.60)).r - 0.5);
		// (read from a coarse level: a fine one closes them into little rings)
		float split = textureLod(wall_tex, p.yx / 14.0 + 0.41, 2.6).a - 0.55, thin = 1.0 - smoothstep(0.0022, 0.0060, fw);
		c *= 1.0 - 0.30 * thin * smoothstep(1.3, 0.3, abs(split) / max(fwidth(split), 1e-4)) * smoothstep(0.62, 0.70, b3.r + 0.12 * wear);
	}
	// plaster off: in a few places, more at the foot and the corners. The finish breaks back further than the sandy coat
	// under it, and the masonry lies a hand deeper: shadow under each upper edge, light on the lower lip
	float share = wear * (0.13 * smoothstep(0.60, 0.86, texture(wall_tex, p / 23.0 + 0.7).g) + 0.16 * exp(-max(above, 0.0) / 0.5));
	float t = 1.0 - share + 0.06 * (1.0 - smoothstep(0.004, 0.030, share)), soft = 0.006 + fw * 0.30;      // a spot grows from nothing, it is not cut off where the wear ends
	bare = 0.0;
	if (share > 0.004 && b9.a > t - 0.16) {
		// where it breaks the edge is ragged, and small pieces hold on longer than their neighbours; none comes off alone
		vec2 off = p + vec2(0.012, 0.036);
		float rim = t - 0.010 - 0.030 * smoothstep(0.35, 0.75, b3.g), up = texture(wall_tex, off / 9.0 + 0.13).a;
		vec2 rag = 0.085 * (vec2(texture(wall_tex, p / 1.63 + 0.29).a, texture(wall_tex, off / 1.63 + 0.29).a) - 0.55);
		rag = min(rag, max(rag, vec2(0.0)) * smoothstep(vec2(rim), vec2(rim + 0.05), vec2(b9.a, up)));
		b9.a += rag.x;
		up += rag.y;
		float coat = smoothstep(rim, rim + soft, b9.a), lip = coat - smoothstep(rim, rim + soft, up);
		vec3 sand = mix(c, vec3(0.600, 0.465, 0.315) * clamp(mv_lum(c) * 1.95, 0.55, 1.0), 0.74) * (1.0 + 0.18 * small_);
		bare = smoothstep(t, t + soft, b9.a);
		float over = smoothstep(t, t + soft, up);
		c = mix(c, sand, coat) * (1.0 - 0.34 * max(lip, 0.0) + 0.16 * max(-lip, 0.0));
		c *= 1.0 + 0.20 * over * (1.0 - bare);
		c = mix(c, mv_brick(p, vec3(0.46, 0.215, 0.135), fw) * (0.82 + 0.3 * small_) * mix(0.55, 1.0, over), bare);
	}
	return c;
}

// Boards, posts and barn doors that stood out in the weather: still honey under the eave, silver where rain and sun reach
// them, black-brown and green at the foot, no two boards alike.
vec3 mv_boards(vec3 c, vec2 p, float above, float below, float fw) {
	float near_k = 1.0 - smoothstep(0.05, 0.18, fw), n = floor(p.x / 0.235);
	c *= max(1.0, 0.42 + 0.036 / max(mv_lum(c), 0.012));             // no door so black that its boards are lost
	float r = mv_hash1(n) - 0.5, r2 = mv_hash1(n + 31.0) - 0.5, l = mv_lum(c);
	vec4 b = texture(wall_tex, p / 7.9 + 0.23);
	float grain = texture(wall_tex, vec2(p.y * 0.19 + r * 5.0, p.x * 1.6)).r - 0.5;
	c *= 1.0 + near_k * (0.48 * r + 0.30 * grain) + 0.30 * (b.r - 0.5);
	c *= mix(1.0, r2 > 0.43 ? 1.42 : r2 < -0.44 ? 0.66 : 1.0, near_k);              // one mended since, one gone black
	c *= mix(vec3(0.92, 0.96, 1.08), vec3(1.14, 1.0, 0.80), clamp(0.55 + 1.4 * (b.g - 0.5) + 0.6 * r2 * near_k, 0.0, 1.0));
	float rain = smoothstep(0.4, 2.8, below) * smoothstep(0.2, 1.5, above);
	c = mix(c, l * vec3(1.85, 1.72, 1.56) * (1.0 + 0.5 * grain * near_k), rain * clamp(0.34 + 1.1 * (b.g - 0.5) + 0.5 * r2 * near_k, 0.0, 0.72));
	return mv_splash(c * (1.0 - 0.18 * b.b), above, vec4(b.r, mv_damp(p / 7.9 + 0.23, b.a), b.ba));
}

// Street paving in uneven slabs: pale and polished where people walk, dark, damp and mossy along the houses.
// edge = metres to the next wall (4 = none near).
vec3 mv_paving(vec3 c, vec2 p, float edge, float fw) {
	c *= max(1.0, 0.45 + 0.17 / max(mv_lum(c), 0.02));              // no step so grimy that it reads as a hole
	// here and there some slabs were taken up and small setts laid in their stead: slab by slab, so the patch ends where they do
	vec2 mid;
	vec4 b = mv_bond_at(p, vec2(0.92, 0.50), 0.022, 0.9, fw, mid), br = texture(wall_tex, p / 7.3 + 0.21);
	vec2 lot = mid / vec2(3.7, 2.7) + 0.37;
	if (mv_hash2(floor(lot) * 7.0 + 3.0) < 0.14 && length(fract(lot) - 0.5) < 0.26 + 0.26 * b.z) {
		b = mv_bond(p, vec2(0.235, 0.25), 0.022, 0.5, fw);
		c *= vec3(0.93, 0.945, 0.97);
	}
	float near_k = 1.0 - smoothstep(0.05, 0.20, fw), stroke = br.r - 0.5 + 0.55 * (texture(wall_tex, p / 26.0 + 0.47).r - 0.5);
	float walk = smoothstep(0.7, 3.4, edge + 1.6 * stroke);
	c *= 1.0 + near_k * (0.26 * (b.z - 0.5) + 0.05 * b.y) + 0.26 * stroke;
	c *= mix(vec3(0.90, 0.97, 1.11), vec3(1.09, 1.0, 0.88), clamp(br.g + 0.45 * (fract(b.z * 7.0) - 0.5) * near_k, 0.0, 1.0));
	c *= mix(vec3(0.76, 0.75, 0.78), vec3(1.15, 1.10, 1.02), walk);
	// the gutter keeps its water, moss drinks from it and follows the joints out into the street
	float gutter = 1.0 - smoothstep(0.14, 0.50, edge + 0.3 * stroke);
	c *= 1.0 - vec3(0.36, 0.31, 0.26) * gutter;
	vec3 moss = mix(vec3(0.030, 0.062, 0.016), vec3(0.120, 0.185, 0.048), clamp(0.5 + 1.6 * stroke, 0.0, 1.0));
	float damp = (1.0 - smoothstep(0.3, 2.3, edge + 1.1 * (br.g - 0.5))) * smoothstep(0.34, 0.60, br.g);
	c = mix(c, moss, 0.80 * damp * smoothstep(0.62, 0.30, b.w + 0.9 * (1.0 - gutter)) * near_k);
	damp = max(damp, 0.75 * smoothstep(0.60, 0.72, br.g + 0.25 * stroke) * near_k);       // and here and there out in the open
	return mix(mix(c * mix(vec3(0.46, 0.43, 0.42), vec3(0.62, 0.58, 0.55), walk), moss, 0.9 * damp), c, b.x);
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
	// the sun has bleached the rows under the ridge of a roof of some size (a dormer's stay as red as the tiles round it), rain
	// and soot run down from it, the eave stays wet
	float high = smoothstep(0.35, 1.05, t + 0.55 * (b.r - 0.5)) * smoothstep(1.3, 2.7, p.y / max(t, 0.05));
	c = mix(c, mix(c, mv_lum(c) * vec3(1.55, 1.32, 1.06), 0.34) * 1.22, 0.75 * high * (1.0 - 0.5 * slate) * (1.0 - gilt));
	c *= (1.0 - 0.24 * b.b) * mix(0.76, 1.0, smoothstep(0.0, 0.15, t + 0.08 * (b2.r - 0.5)));
	// each row lies in the shade of the next one's lip and catches the light on its own
	c *= 1.0 + own * (0.13 * smoothstep(0.34, 0.04, f.y) - 0.34 * smoothstep(0.76, 1.0, f.y));
	c *= 1.0 + relief * own * (0.20 * cos(TAU * f.x) * (1.0 - slate) - 0.42 * slate * smoothstep(0.44, 0.49, abs(f.x - 0.5)));
	// moss where rain gathers: along walls that rise from the roof and, on the old roofs, over the eave. It starts in the
	// joints and closes to cushions
	float old = smoothstep(0.45, 0.95, fract(id * 13.7));
	float wet = max(1.0 - smoothstep(0.1, 1.6, damp), (0.30 + 0.70 * old) * (1.0 - smoothstep(0.0, 0.10 + 0.30 * old, t)));
	float joint = max(smoothstep(0.30, 0.48, abs(f.x - 0.5)), max(smoothstep(0.60, 0.92, f.y), 0.55 * smoothstep(0.22, 0.02, f.y)));
	float grow = wet + 1.0 * (b2.g - 0.5) + 0.7 * (b.g - 0.5) - 0.58 - 0.62 * (1.0 - joint) * near_k;
	vec3 moss = mix(vec3(0.020, 0.044, 0.014), vec3(0.150, 0.215, 0.050), smoothstep(-0.05, 0.50, grow + 1.1 * (b2.r - 0.5) + 0.25 * (r - 0.5)));
	c *= 1.0 - 0.35 * smoothstep(-0.12, 0.0, grow) * (1.0 - steep) * (1.0 - gilt);         // damp tiles round the cushion
	return mix(c, moss, 0.90 * smoothstep(0.0, 0.16, grow) * (1.0 - steep) * (1.0 - gilt));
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

// Hay in a stack: tufts hanging one over the other, loose stalks lying every way, greener where it was cut late. p = (round
// the stack, height).
vec3 mv_hay(vec3 c, vec2 p, float above, float fw) {
	float near_k = 1.0 - smoothstep(0.008, 0.045, fw), mid_k = 1.0 - smoothstep(0.05, 0.25, fw);
	vec4 b = texture(wall_tex, p / 2.7 + 0.21), hang = texture(wall_tex, vec2(p.y * 0.30, p.x * 1.25));
	float row = p.y / 0.36 + 1.5 * (texture(wall_tex, vec2(0.17, p.x * 0.62)).r - 0.5) + 0.8 * (b.a - 0.5), f = fract(row);
	c = mix(c, mv_lum(c) * vec3(1.42, 1.02, 0.40), 0.4);
	c *= mix(vec3(0.76, 0.88, 0.62), vec3(1.20, 1.06, 0.90), clamp(0.5 + 1.7 * (b.g - 0.5) + 0.16 * (above - 1.0), 0.0, 1.0)) * (1.0 + 0.44 * (b.r - 0.5));
	c *= 1.0 + mid_k * (0.80 * (hang.r - 0.5) + 0.20 * smoothstep(0.45, 0.0, f) - 0.46 * smoothstep(0.66, 1.0, f) * (0.6 + 0.8 * hang.g));
	for (int k = 0; k < 3; k++) {
		float turn = float(k) * 0.62 - 0.74, wide = 0.036 + 0.010 * float(k);
		vec2 q = vec2(p.x * cos(turn) + p.y * sin(turn), p.y * cos(turn) - p.x * sin(turn));
		float lane = floor(q.x / wide), at = q.y / 0.46 + 5.0 * mv_hash1(lane + 40.0 * float(k)), r = mv_hash2(vec2(lane, floor(at)) + 9.0 * float(k));
		float stalk = smoothstep(0.5, 0.18, abs(fract(q.x / wide) - 0.5)) * smoothstep(0.5, 0.40, abs(fract(at) - 0.5)) * step(0.62, r);
		c = mix(c, r > 0.86 ? c * 0.52 : c * vec3(1.62, 1.55, 1.25), 0.62 * stalk * near_k);
	}
	return c * mix(0.62, 1.0, smoothstep(0.0, 0.55, above));
}

// Leaves on the wall: m = how deep inside the plant's mass (> 0), kind 0 ivy, 1 creeper turning red, 2 wisteria,
// 3 climbing rose. nz = brush and noise values here, rich: leaf by leaf near by. Returns the leaf colour and its cover.
vec4 mv_leaves(vec2 q, float m, int kind, float px, vec4 nz, bool rich_) {
	float near_k = rich_ ? 1.0 - smoothstep(0.022, 0.070, px) : 0.0;
	vec3 dark = vec3(0.014, 0.052, 0.030), body = vec3(0.045, 0.142, 0.038), high = vec3(0.170, 0.300, 0.070);
	if (kind == 1) { float t = smoothstep(0.40, 0.66, nz.g); body = mix(body, vec3(0.300, 0.062, 0.036), t); high = mix(high, vec3(0.560, 0.170, 0.055), t); }
	float clump = smoothstep(0.30, 0.72, 0.65 * nz.b + 0.35 * nz.a + 0.12 * m);        // the plant hangs in lit bunches
	vec3 far_c = mix(dark, mix(body, high, smoothstep(0.55, 0.95, clump + 0.35 * (nz.r - 0.5))), 0.25 + 0.75 * clump);
	float a = smoothstep(0.02, 0.18, m);
	vec3 c = mix(dark, body, 0.25 * clump);
	if (near_k > 0.0) {
		float cov = smoothstep(0.10, 0.26, m);
		for (int k = 0; k < 3; k++) {
			float t0 = float(k) * 1.1 + 0.4, size = 0.150 + 0.045 * float(k);
			vec2 g = mat2(vec2(cos(t0), sin(t0)), vec2(-sin(t0), cos(t0))) * q / size + float(k) * 7.3;
			vec2 id = floor(g);
			float r = mv_hash2(id + float(k) * 31.0), r2 = mv_hash2(id.yx + 9.0 + float(k) * 13.0);
			vec2 p = fract(g) - 0.5 - 0.34 * (vec2(r, r2) - 0.5);
			float t = -t0 + (r2 - 0.5) * 1.7;             // back upright, then its own tilt
			p = vec2(p.x * cos(t) - p.y * sin(t), p.x * sin(t) + p.y * cos(t)) * (0.95 + 0.7 * r);
			float lf = length(vec2(p.x * 1.10, p.y * 0.90 - 0.45 * abs(p.x) + 0.07)) - 0.36;      // a heart, tip down
			float on = smoothstep(0.03 + px * 3.0, -0.03, lf) * step(0.30 * r2 + 0.07 * float(k) - 0.02, m);
			float light_ = clump * 0.75 + 0.70 * p.y + 0.55 * (r - 0.5) + 0.14 * float(k) - 0.02;
			vec3 lc = mix(dark, body, smoothstep(0.0, 0.42, light_));
			lc = mix(lc, high, smoothstep(0.45, 0.95, light_)) * (1.0 - 0.20 * smoothstep(0.05, 0.0, abs(p.x)));
			c = mix(c, lc, on);
			cov = max(cov, on);
		}
		c = mix(far_c, c, near_k);
		a = mix(a, cov, near_k);
	} else {
		c = far_c;
	}
	if (kind == 2) {           // racemes hang from the plant's lower edge
		vec2 g = vec2(q.x / 0.21 + 0.35 * sin(floor(q.y / 0.61) * 2.4), 0.0);
		float lane = floor(g.x), r = mv_hash1(lane + floor(q.y / 0.61) * 5.0), len = 0.30 + 0.30 * r;
		vec2 f = vec2(fract(g.x) - 0.5 + 0.25 * (r - 0.5), fract(q.y / 0.61 + r) * 0.61 / len);
		float drop = smoothstep(0.03, -0.05, abs(f.x) - 0.36 * smoothstep(0.0, 0.70, f.y) * smoothstep(1.0, 0.80, f.y));
		drop *= step(0.46, mv_hash1(lane * 3.1 + floor(q.y / 0.61 + r))) * smoothstep(0.02, 0.12, m) * smoothstep(1.0, 0.45, m);
		float dots = 0.75 + 0.5 * mv_hash2(floor(q / 0.035));
		vec3 bloom = mix(vec3(0.24, 0.12, 0.46), vec3(0.62, 0.47, 0.82), clamp(f.y * 0.7 + 0.3 * nz.a, 0.0, 1.0)) * mix(1.0, dots, near_k);
		c = mix(c, bloom, drop);
		a = max(a, drop);
	} else if (kind == 3) {
		vec2 g = q / 0.23;
		float r = mv_hash2(floor(g) + 7.0);
		vec2 f = fract(g) - 0.5 - 0.40 * (vec2(r, fract(r * 7.0)) - 0.5);
		float b = smoothstep(0.27, 0.21, length(f)) * step(0.62, r + 0.25 * (clump - 0.5)) * smoothstep(0.05, 0.20, m);
		vec3 petal = mix(vec3(0.62, 0.075, 0.13), vec3(0.92, 0.55, 0.53), smoothstep(0.24, 0.02, length(f + vec2(0.05, -0.06))));
		c = mix(c, petal, b);
	}
	return vec4(c, a);
}

// Round things in a heap, q in heaped cells: at = from here to the nearest one's middle, id = which it is; returns how far
// its rim is (0 where two touch).
float mv_heap(vec2 q, float loose, out vec2 at, out vec2 id) {
	vec2 i = floor(q), f = fract(q);
	float a = 9.0, b = 9.0;
	at = vec2(0.0);
	id = i;
	for (int k = 0; k < 9; k++) {
		vec2 c = vec2(float(k % 3), float(k / 3)) - 1.0;
		vec2 d = c + 0.5 + loose * (vec2(mv_hash2(i + c + 5.0), mv_hash2((i + c).yx + 23.0)) - 0.5) - f;
		float l = dot(d, d);
		if (l < a) { b = a; a = l; at = d; id = i + c; } else if (l < b) { b = l; }
	}
	return sqrt(b) - sqrt(a);
}

// Split firewood stacked against a wall: pale faces with their rings, some still in their bark, the dark between them.
vec3 mv_logs(vec2 q, float fw) {
	vec2 at, id;
	float edge = mv_heap(q / vec2(0.165, 0.150), 0.62, at, id);
	float h = mv_hash2(id + 41.0), h2 = mv_hash2(id.yx + 3.0), near_k = 1.0 - smoothstep(0.010, 0.045, fw);
	vec2 heart = at + 0.55 * (vec2(h2, fract(h * 9.0)) - 0.5) * step(0.35, h);      // split ones show their heart at a corner
	float r = length(heart);
	vec3 c = mix(vec3(0.50, 0.265, 0.110), vec3(0.76, 0.52, 0.27), h) * (1.0 - 0.32 * smoothstep(0.28, 0.0, r));
	c *= 1.0 + near_k * (0.13 * sin(r * 46.0 + 3.0 * h2) - 0.45 * smoothstep(0.035, 0.0, abs(heart.x * h2 - heart.y * (1.0 - h2))) * step(0.55, h2));
	c = mix(c, vec3(0.120, 0.070, 0.042), smoothstep(0.21, 0.12, edge) * step(h, 0.42));
	c *= 1.0 - 0.55 * at.y;                                                          // lit from over the pile
	float whole = smoothstep(0.02, 0.09 + fw * 3.0, edge) * smoothstep(0.62, 0.55 - fw * 2.0, length(at));      // round: gaps where three meet
	return mix(vec3(0.028, 0.017, 0.012), c, mix(0.80, whole, near_k));
}

// Field stones in lime, as the plough turned them up: no two of one size or colour, the joints drawn back and mossy at the
// foot. above = metres over the ground.
vec3 mv_rubble(vec2 q, float above, float fw) {
	vec4 br = texture(wall_tex, q / 2.9 + 0.33), fine = texture(wall_tex, q / 0.83 + 0.7);
	vec2 at, id;
	float edge = mv_heap((q + 0.05 * (br.rg - 0.5)) / vec2(0.40, 0.255) + vec2(0.0, 0.31), 0.70, at, id);
	float h = mv_hash2(id + 13.0), h2 = mv_hash2(id.yx + 29.0), near_k = 1.0 - smoothstep(0.02, 0.09, fw);
	vec3 c = mix(mix(vec3(0.42, 0.345, 0.255), vec3(0.310, 0.295, 0.285), smoothstep(0.45, 0.55, h)), vec3(0.44, 0.300, 0.225), step(0.80, h));
	c *= (0.78 + 0.50 * h2) * (1.0 + 0.40 * (br.r - 0.5) + near_k * 0.55 * (fine.r - 0.5));
	c *= 1.0 - near_k * (0.75 * at.y + 0.18 * at.x);                                 // round, lit from above
	vec3 lime = mix(vec3(0.150, 0.120, 0.088), vec3(0.075, 0.110, 0.030), smoothstep(0.42, 0.62, br.g + 0.25 * exp(-max(above, 0.0) / 0.18)));
	return mv_splash(mix(lime, c, mix(0.86, smoothstep(0.05, 0.17 + 3.0 * fw, edge), near_k)), above, vec4(br.r, fine.g, br.ba));
}
