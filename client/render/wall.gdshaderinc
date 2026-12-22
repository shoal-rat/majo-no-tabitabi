// The hand that paints every wall and roof: render/toon (the bake's houses), render/ornament (the districts') and
// render/facade (the City of Magic's fronts). See docs/systems/look.md "Painted walls".
// All lengths are metres on the face: p = (along the wall, height). fw = metres per pixel.
// wall_tex (render/tex/wall.png, tools/look/gen-wall.py): r tone and g hue strokes of a broad brush, b rain runs,
// a where plaster comes off (a threshold t bares the share 1 - t).
uniform sampler2D wall_tex : filter_linear_mipmap_anisotropic, repeat_enable;

float mv_hash1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float mv_hash2(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

// The lime washes a street's houses were given over the plain cream one.
const vec3 WASH[8] = {vec3(1.18, 1.27, 1.40), vec3(1.26, 1.07, 0.84), vec3(1.24, 1.25, 0.98), vec3(1.27, 0.98, 0.92),
	vec3(1.28, 1.15, 1.04), vec3(1.00, 1.21, 1.52), vec3(1.30, 1.16, 0.68), vec3(1.26, 1.31, 1.36)};
vec3 mv_wash(int k) { return WASH[k & 7]; }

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
	vec4 b = mv_bond(p, vec2(0.66, 0.36), 0.022, 0.8, fw);
	float near_k = 1.0 - smoothstep(0.05, 0.15, fw);
	vec3 s = c * (1.0 + near_k * (0.26 * (b.z - 0.5) + 0.13 * b.y) + 0.26 * (br.r - 0.5));
	s *= mix(vec3(0.93, 0.98, 1.07), vec3(1.05, 1.0, 0.93), clamp(br.g + 0.35 * (b.z - 0.5) * near_k, 0.0, 1.0));
	s *= mix(vec3(0.60, 0.59, 0.60), vec3(1.0), b.x) * mix(0.80, 1.05, smoothstep(0.0, 14.0, above));
	return mv_splash(s * (1.0 - 0.20 * br.b), above, br);
}

// What an eave, a balcony or an awning takes of the sky, by metres under it (big: none).
float mv_eave(float below) { return 0.50 * exp(-max(below, 0.0) / 0.50) + 0.17 * exp(-max(below, 0.0) / 2.4); }
vec4 mv_eave4(vec4 below) { return 0.50 * exp(-max(below, vec4(0.0)) / 0.50) + 0.17 * exp(-max(below, vec4(0.0)) / 2.4); }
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
	float broad = (b9.r - 0.5) * 2.0, small_ = (b3.r - 0.5) * 2.0, hue = (b9.g - 0.5) * 2.0;
	float up = smoothstep(0.0, tall, above);
	// light and dry above, dark, warm and damp below
	c *= mix(vec3(0.90, 0.85, 0.80), vec3(1.07, 1.05, 1.02), up);
	c *= 1.0 + 0.17 * broad + 0.075 * small_;
	c *= mix(vec3(0.915, 0.985, 1.09), vec3(1.075, 1.005, 0.905), clamp(0.5 + 1.1 * hue, 0.0, 1.0));
	// a wash worn thin: the pale undercoat shows where the strokes lift
	float thin = smoothstep(0.22, 0.55, b3.g - 0.5 + 0.55 * (b9.r - 0.5));
	c = mix(c, vec3(mv_lum(c)) * vec3(1.16, 1.12, 1.04), 0.30 * thin);
	// rain runs down from the eave and dries out; splash and green damp at the foot
	float run = b9.b * (0.30 + 0.70 * exp(-max(below, 0.0) / 1.7));
	c *= 1.0 - vec3(0.20, 0.19, 0.16) * run;
	c = mv_splash(c, above, vec4(b9.r, b3.g, b9.ba));
	// plaster off: in a few places, more at the foot and the corners; a pale lip round the hole, shadow under its top
	float share = wear * (0.13 * smoothstep(0.60, 0.86, texture(wall_tex, p / 23.0 + 0.7).g) + 0.16 * exp(-max(above, 0.0) / 0.5));
	float t = 1.0 - share, soft = 0.010 + fw * 0.05;
	bare = share > 0.004 ? smoothstep(t, t + soft, b9.a) : 0.0;
	c *= 1.0 + 0.16 * smoothstep(t - 0.030, t, b9.a) * (1.0 - bare) * step(0.004, share);
	if (bare > 0.0) {
		float over = smoothstep(t, t + soft, texture(wall_tex, (p + vec2(0.015, 0.045)) / 9.0 + 0.13).a);
		c = mix(c, mv_brick(p, vec3(0.46, 0.215, 0.135), fw) * (0.82 + 0.3 * small_) * mix(0.55, 1.0, over), bare);
	}
	return c;
}

// Street paving in uneven slabs: pale and polished where people walk, dark, damp and mossy along the houses.
// edge = metres to the next wall (4 = none near).
vec3 mv_paving(vec3 c, vec2 p, float edge, float fw) {
	vec4 b = mv_bond(p, vec2(0.92, 0.50), 0.022, 0.9, fw), br = texture(wall_tex, p / 7.3 + 0.21);
	float near_k = 1.0 - smoothstep(0.05, 0.20, fw);
	float walk = smoothstep(0.7, 3.4, edge + 1.6 * (br.r - 0.5));
	c *= 1.0 + near_k * (0.24 * (b.z - 0.5) + 0.05 * b.y) + 0.24 * (br.r - 0.5);
	c *= mix(vec3(0.93, 0.98, 1.08), vec3(1.07, 1.01, 0.91), clamp(br.g + 0.30 * (b.z - 0.5) * near_k, 0.0, 1.0));
	c *= mix(vec3(0.66, 0.67, 0.71), vec3(1.05, 1.03, 0.99), walk);
	float gutter = 1.0 - smoothstep(0.16, 0.55, edge + 0.3 * (br.r - 0.5));
	c *= 1.0 - 0.34 * gutter;
	vec3 moss = mv_lum(c) * vec3(0.62, 0.95, 0.26);
	float damp = (1.0 - walk) * smoothstep(0.38, 0.66, br.g);
	c = mix(c, moss, 0.40 * damp * gutter);
	return mix(mix(c * vec3(0.52, 0.50, 0.50), moss * 0.85, damp), c, b.x);
}

// Roof tiles or slates in rows from the eave up. p = (along the eave, up the slope), t = 0 eave .. 1 ridge, damp = metres
// to where a wall rises over the roof, id = the roof's own number 0..1, relief 1 paints the round of the tiles where the
// roof is a flat sheet, steep 1 = a spire that sheds its rain.
const vec3 KILN[8] = {vec3(1.00, 1.02, 1.00), vec3(0.74, 0.86, 1.02), vec3(1.10, 1.52, 1.25), vec3(0.94, 1.24, 1.55),
	vec3(1.06, 1.26, 0.96), vec3(0.62, 0.84, 1.18), vec3(1.02, 1.72, 1.95), vec3(0.88, 0.94, 1.06)};
vec3 mv_tiles(vec3 c, vec2 p, float t, float damp, float id, float relief, float steep, float fw) {
	float slate = step(c.r, c.b * 1.3), near_k = 1.0 - smoothstep(0.09, 0.30, fw);
	c *= slate > 0.5 ? mix(vec3(0.84, 0.98, 1.06), vec3(1.16, 1.06, 0.98), fract(id * 7.0)) : KILN[int(id * 7.99)];
	vec2 g = vec2(p.x / 0.50 + 0.5 * slate * mod(floor(p.y / 0.40), 2.0), p.y / 0.40), f = fract(g);
	float r = mv_hash2(floor(g) + floor(id * 97.0)), r2 = mv_hash2(floor(g).yx + 11.0 + floor(id * 53.0));
	vec4 b = texture(wall_tex, p / 8.7 + id * 3.7), b2 = texture(wall_tex, p.yx / 3.3 + id * 1.9);
	// every tile had its own place in the kiln; a few are new, a few nearly black
	vec3 tile = (1.0 + 0.44 * (r - 0.5)) * mix(vec3(0.93, 0.98, 1.09), vec3(1.07, 1.03, 0.87), r2);
	tile = mix(tile, vec3(1.32, 1.24, 1.10), step(0.94, r));
	tile = mix(tile, vec3(0.56, 0.60, 0.70), step(r, 0.08));
	c *= mix(vec3(1.0), tile, near_k) * (1.0 + 0.34 * (b.r - 0.5)) * mix(vec3(0.94, 0.97, 1.06), vec3(1.06, 1.04, 0.91), b.g);
	// the sun has bleached the rows under the ridge, rain and soot run down from it, the eave stays wet
	float high = smoothstep(0.35, 1.05, t + 0.55 * (b.r - 0.5));
	c = mix(c, mix(c, mv_lum(c) * vec3(1.62, 1.30, 1.02), 0.36) * 1.22, 0.75 * high * (1.0 - 0.5 * slate));
	c *= (1.0 - 0.24 * b.b) * mix(0.76, 1.0, smoothstep(0.0, 0.15, t + 0.08 * (b2.r - 0.5)));
	// moss where rain gathers: along the walls that rise from the roof and in the lowest rows
	float wet = max(1.0 - smoothstep(0.1, 1.9, damp), 0.55 * (1.0 - smoothstep(0.02, 0.30, t)));
	float moss = smoothstep(0.55, 0.68, 0.50 * b2.g + 0.26 * b.g + 0.08 * r + 0.40 * wet);
	c = mix(c, mix(vec3(0.050, 0.088, 0.022), vec3(0.165, 0.205, 0.050), smoothstep(0.3, 0.7, b2.r)), 0.82 * moss * (1.0 - steep));
	// each row lies in the shade of the next one's lip
	c *= 1.0 - near_k * 0.30 * smoothstep(0.76, 1.0, f.y);
	return c * (1.0 + relief * near_k * (0.20 * cos(TAU * f.x) * (1.0 - slate) - 0.42 * slate * smoothstep(0.44, 0.49, abs(f.x - 0.5))));
}
