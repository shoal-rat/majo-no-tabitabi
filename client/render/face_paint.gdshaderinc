// The drawn face (render/cel.gdshader, surfaces with face_part > 0): lashes and brows as inked shapes, a painted iris,
// a soft skin with the few lines an illustration keeps. Everything sits in the head's own mapping, so it stays on the
// lids and lips they move. Colours arrive linear. Persons: actors/faces.gd. The line map: tools/look/face_map.py.

// Where a point of the line surface belongs, from its place in the atlas: x 0 at the skin .. 1 at the free edge,
// y 0 upper lashes, 1 outer lower lid, 2 brow, 3 the two loose lower lashes
vec2 face_ink_part(vec3 p, vec2 uv) {
	if (uv.y > 0.67) return vec2(uv.y < 0.8 ? 1.0 : 0.0, 2.0);
	if (uv.y > 0.33) return vec2(uv.y < 0.5 ? 0.0 : 1.0, 1.0);
	bool loose = abs(abs(p.x) - (0.0145 + 0.039 * (1.14 * uv.x - 0.025))) > 0.0045;
	return vec2(uv.y < 0.16 ? 1.0 : 0.0, loose ? 3.0 : 0.0);
}

// How thick the line of the upper lashes is (mm), at: place along the lid 0 inner .. 1 outer corner. A painted eye carries
// its weight over the iris' outer half and in the corner.
float face_lash_line(float at, float weight) {
	return weight * (0.45 + 1.65 * smoothstep(0.02, 0.40, at) + 0.95 * smoothstep(0.45, 0.84, at)) * (1.0 - smoothstep(0.90, 1.0, at)) - 0.2 * smoothstep(0.96, 1.0, at);
}

// (a brow: the height over its middle)
//   lash_k  weight, length of the single lashes, outer wing, lower lid
//   brow_k  weight, arch (1 as built, 0 straight), inner end up (m), whole brow up (m)
// drawn: what face_lash paints with, x how far the lashes stand out (1 open eye .. 0.3 closed), y the height over the lid (mm)
vec3 face_ink_shape(vec3 p, vec2 uv, vec2 ink, vec4 f_lash, vec4 f_brow, out vec2 drawn) {
	float u = uv.x;
	vec2 o = vec2(0.0);
	float z = 0.0;
	drawn = vec2(1.0, 0.0);
	if (ink.y < 0.5) {
		float s = 1.14 * u - 0.025;
		float th = 0.65 + 2.8 * smoothstep(0.02, 0.45, s) + 1.45 * smoothstep(0.5, 0.9, s) - 0.6 * smoothstep(0.9, 1.0, s);   // the ribbon as built, mm
		th *= 1.0 - smoothstep(1.0, 1.115, s);
		// a closed eye keeps one firm line: the lashes follow how far this place stands over the lower lid
		vec2 lid = face_lids(s);
		float up = s > 0.93 || s < 0.06 ? 1.0 : clamp((p.y - lid.y) / (lid.x - lid.y), 0.0, 1.0);
		drawn.x = mix(0.30, 1.0, up);
		z = 0.0014 * (1.0 - up);   // and lies on the lid, not in it
		if (ink.x > 0.5) {
			// room for the single lashes: the free edge leans in at the inner corner, up and out toward the outer one
			float room = f_lash.y * drawn.x * (0.9 * (1.0 - smoothstep(0.10, 0.34, u)) + 5.0 * smoothstep(0.42, 0.84, u)) * smoothstep(0.0, 0.07, u) * smoothstep(1.0, 0.95, u);
			float lean = mix(2.2, mix(1.40, 0.42, smoothstep(0.50, 0.98, u)), smoothstep(0.10, 0.40, u));
			room += max(face_lash_line(u, f_lash.x) * drawn.x + 0.25 - th, 0.0) * smoothstep(0.0, 0.07, u) * smoothstep(1.0, 0.95, u);   // and for a heavy line
			o += room * 0.001 * vec2(cos(lean), sin(lean));
			drawn.y = th + room;
		}
		else o.y -= 0.0007 * (1.0 - up);
		o += f_lash.z * vec2(0.0034, 0.0021) * step(0.99, u);
	} else if (ink.y < 1.5) {
		// one point down along the outer edge of the eye, thinning out under the iris
		float w = smoothstep(0.35, 1.0, u), gone = 1.0 - smoothstep(0.16, 0.46, u);
		if (ink.x > 0.5) o += f_lash.w * vec2(0.0012 * w, -0.0016 * w * (1.0 - 0.35 * smoothstep(0.85, 1.0, u)));
		else o.y += 0.0002 * (1.0 - gone);
		o.y += (ink.x > 0.5 ? 1.0 : -1.0) * gone * (0.00005 + 0.00028 * u + 0.00027 * u * u);
		z = -0.004 * (1.0 - smoothstep(0.08, 0.30, u));
	} else if (ink.y < 2.5) {
		// room for the stroke that face_brow paints on it
		float half_w = u < 0.04 ? 0.0001 : 0.0003 + 0.00082 * smoothstep(0.04, 0.30, u) - 0.00062 * smoothstep(0.4, 1.0, u), side = ink.x > 0.5 ? 1.0 : -1.0;
		float want = 0.00120 * f_brow.x;
		o.y += side * (want - half_w);
		drawn.y = side * want * 1000.0;
		o.y += f_brow.w + f_brow.z * (1.0 - u) - (1.0 - f_brow.y) * 0.0052 * (4.0 * u * (1.0 - u));
	} else {
		z = -0.014;   // two dashes the painted eye does without
	}
	return p + vec3(p.x < 0.0 ? -o.x : o.x, o.y, z);
}

// Lashes: near black at the lid, warmer where the light comes through their points; brows in the hair's shade.
vec3 face_ink(float line, float high, vec3 lash, vec3 brow) {
	if (line > 1.5) return brow;
	return mix(lash, lash * 1.6 + vec3(0.012, 0.005, 0.007), smoothstep(2.0, 5.0, high));
}

// One lash (mm): it leaves the line at foot.x, bends by foot.y on its way and thins out to a point at height tall
float face_hair(vec2 q, vec2 foot, float tall, float wide) {
	float t = clamp(q.y / max(tall, 0.1), 0.0, 1.0);
	return max(abs(q.x - foot.x - foot.y * t * t) - wide * pow(1.0 - t, 0.8), q.y - tall);
}

// The upper lash, painted on its ribbon: a line that swells toward the outer corner and runs out into a point, and three
// lashes that leave it there, broad at the foot and bent outward. at: place along the lid 0..1; drawn: from face_ink_shape.
// Distance in mm, < 0 ink.
float face_lash(float at, vec2 drawn, vec4 f_lash) {
	float l = f_lash.y * drawn.x, line = face_lash_line(at, f_lash.x);
	float d = drawn.y - line;
	vec2 q = vec2(at * 49.0, drawn.y - 0.5 * line);
	d = min(d, face_hair(q, vec2(44.6, 2.6), 0.5 * line + 3.6 * l, 2.4));
	d = min(d, face_hair(q, vec2(39.8, 3.4), 0.5 * line + 3.2 * l, 2.3));
	d = min(d, face_hair(q, vec2(34.6, 3.2), 0.5 * line + 1.7 * l, 1.9));
	return d;
}

// A brow, one stroke on its ribbon: it sets in softly beside the nose, is widest at a third and runs out into a point.
// at: 0 inner end .. 1 outer end; high: over its middle (mm). Distance in mm, < 0 ink.
float face_brow(float at, float high, vec4 f_brow) {
	// (the ribbon's first joint is a corner: the stroke begins behind it)
	// a heavy one (a man's) sets in blunt and keeps its breadth longer
	float heavy = smoothstep(1.25, 1.55, f_brow.x);
	float wide = 1.15 * f_brow.x * pow(smoothstep(0.045, mix(0.32, 0.17, heavy), at), 0.55) * pow(1.0 - smoothstep(mix(0.34, 0.42, heavy), 1.03, at), mix(0.70, 0.85, heavy));
	return abs(high) - wide;
}

// How far the eye on this side is closed, 0 until the lids nearly touch. at: x in bind space
float face_shut(float at, vec4 mood) { return smoothstep(0.70, 0.96, at < 0.0 ? mood.y : mood.z); }

// soft edge of a shape at distance d (< 0 inside), never thinner than a pixel
float face_edge(float d, float soft) {
	float w = max(soft, fwidth(d) * 0.75);
	return 1.0 - smoothstep(-w, w, d);
}

float face_segment(vec2 p, vec2 a, vec2 b) {
	vec2 e = b - a;
	return length(p - a - e * clamp(dot(p - a, e) / dot(e, e), 0.0, 1.0));
}

// How far a point of the iris stands over the edge of the lower lid (m), both as this person wears them. p: bind space
float face_over_lid(vec3 p, vec4 f_lid) {
	vec2 lid = face_lids((abs(p.x) - 0.0145) / 0.039);
	return p.y + (p.y - FACE_IRIS.y) * f_lid.z - lid.y - f_lid.y * (lid.x - lid.y);
}

// The iris, a small picture: nearly black where the lid lies on it, deep colour round the pupil, clear flanks, a pool of
// light at the foot; a soft upright pupil, a dark rim that breaks up below, two lights just under the lid.
// uv: the disc's chart (v down); side: -1 / 1 which eye; key: the light in the head's axes; f_more.w: where the lid lies at
// rest; closed: how far it has come down since (below 0: raised); low: over the lower lid (face_over_lid). shine: what gives
// light by itself, x the lights, y the pool (it glows a little in the shade of a hat).
vec3 face_iris(vec2 uv, float side, vec3 key, vec3 deep, vec3 clear, vec3 pool, vec4 f_more, float closed, float far, float low, out vec2 shine) {
	vec2 q = (uv - vec2(0.5)) * 2.0;
	q.x *= side;
	float r = length(q);
	float near = 1.0 - smoothstep(1.6, 5.0, far);
	float open = clamp((q.y - f_more.w) / (1.0 - f_more.w), 0.0, 1.0);   // 0 under the lid .. 1 at the foot
	vec3 c = mix(deep, clear, smoothstep(0.10, 0.52, open + 0.10 * abs(q.x)));
	// the pool, cooler on one side than on the other
	vec2 w = (q - vec2(0.06, 0.66)) / vec2(0.74, 0.74);
	float pooled = max(1.0 - smoothstep(0.10, 1.0, length(w)), 0.55 * smoothstep(0.50, 0.95, open));   // the flanks keep their colour down to the foot
	c = mix(c, pool * mix(vec3(0.84, 0.98, 1.06), vec3(1.10, 0.98, 1.00), smoothstep(-0.6, 0.6, q.x)), pooled);
	// fine rays from the pupil into the pool
	float a = atan(q.x, q.y);
	float ray = sin(a * 13.0 + 1.7 * sin(a * 3.0)) * 0.5 + 0.5;
	c *= 1.0 + near * (0.24 * ray - 0.11) * smoothstep(0.26, 0.5, r) * (1.0 - smoothstep(0.66, 0.90, r)) * smoothstep(0.25, 0.6, open);
	// the rim: dark at both sides, round the foot a thin line of the iris' own colour: without it the pool runs into the white
	float foot = smoothstep(0.35, 0.90, q.y);
	float rim = smoothstep(mix(0.76, 0.84, foot), mix(0.92, 0.93, foot), r);
	rim = max(rim, foot * (1.0 - smoothstep(0.0004, 0.0013 + 0.5 * fwidth(low), low)));   // most eyes hide the foot of the disc: the line runs along the lid
	c = mix(c, mix(deep * 0.55, mix(deep, clear, 0.35) * 0.62, foot), rim * (1.0 - foot * 0.22 * smoothstep(0.1, 0.8, sin(a * 7.0 + 0.8))));
	// the pupil
	vec2 pq = (q - vec2(0.0, 0.02)) / (vec2(0.205, 0.290) * f_more.y);
	c = mix(c, deep * 0.34, face_edge(length(pq) - 1.0, 0.28));
	// the lid's shade comes down with it, the lights stay where they are. In a smile the lids leave only a strip of the eye:
	// there the shade is lighter and the lights go out, or it is a black bar with two white dots
	float strip = smoothstep(0.15, 0.60, closed);
	c *= mix(mix(vec3(0.17, 0.14, 0.27), vec3(0.62, 0.55, 0.62), strip), vec3(1.0), smoothstep(-0.05, 0.34, q.y - mix(f_more.w, 0.6, closed) - 0.14 * q.x * q.x));
	// two lights, a round one and its fainter partner by the other rim, leaning with the key
	vec2 lean = vec2(0.06 * key.x, -0.03 * key.y);
	float high = max(f_more.w + 0.22, -0.30);
	float one = face_edge(length((q - vec2(-0.50, high) - lean) / vec2(0.155, 0.130)) - 1.0, 0.10);
	float two = face_edge(length((q - vec2(0.54, high - 0.03) - lean) / vec2(0.125, 0.092)) - 1.0, 0.14);
	float dot_ = face_edge(length((q - vec2(0.34, 0.56)) / vec2(0.070, 0.056)) - 1.0, 0.25) * near;
	shine = vec2(clamp(one + two * 0.82 + dot_ * 0.60, 0.0, 1.0) * f_more.z * (1.0 - 0.75 * smoothstep(0.35, 0.75, closed)), pooled);
	return mix(c, vec3(1.0, 0.985, 0.97), shine.x);
}

// The white: warm paper, a lilac shade thrown by the upper lid. p: bind space
vec3 face_white(vec3 p) {
	float s = (abs(p.x) - 0.0145) / 0.039;
	vec2 lid = face_lids(clamp(s, 0.14, 0.86));
	float h = (lid.x - p.y) / 0.0264;
	vec3 c = mix(vec3(0.50, 0.43, 0.60), vec3(0.955, 0.915, 0.905), smoothstep(0.10, 0.52, h));
	c = mix(c, vec3(0.88, 0.70, 0.68), 0.35 * smoothstep(0.80, 1.02, s));
	return mix(c, vec3(0.93, 0.74, 0.69), 0.85 * (1.0 - smoothstep(0.03, 0.27, s)));   // the inner corner runs out into the skin
}

// Inside the mouth: wine red in the depth, a rose tongue, ivory teeth (a little over their paint: they stand in the lips' shade).
// paint: the model's own colours, dark red .. rose, white; aside: from the middle (m): the row of teeth ends in shade before
// the corner of the lips
vec3 face_mouth(vec3 paint, float aside) {
	float enamel = smoothstep(0.32, 0.83, min(paint.r, min(paint.g, paint.b))) * (1.0 - smoothstep(0.0076, 0.0084, aside));
	paint = mix(vec3(0.30, 0.05, 0.08), paint, max(1.0 - smoothstep(0.0076, 0.0084, aside), step(paint.g, 0.5)));
	vec3 soft = vec3(0.072, 0.039, 0.054) + paint.r * (vec3(0.328, 0.110, 0.176) + paint.r * vec3(0.619, 0.219, 0.240));
	return mix(soft, vec3(1.80, 1.74, 1.67), enamel);
}

// A man's ear under short hair. The head has one, rim and lobe, but in one flat tone it is a flap of skin: the shell lies in
// the shade, a groove runs inside the rim and curls into it, a line parts the lobe from the cheek. No beard grows there.
// at: on the head, before anybody's shape.
vec3 face_ear(vec3 c, vec3 at, vec3 base, float close) {
	vec2 e = at.zy - vec2(-0.0150, 1.3915);
	float ring = length(e / vec2(0.0178, 0.0255)), side = smoothstep(0.056, 0.062, abs(at.x));
	float ear = (1.0 - smoothstep(0.92, 1.06, ring)) * side;
	c = mix(c, base * vec3(0.97, 0.83, 0.80), ear);
	vec2 s = e - vec2(0.0026, 0.0010);
	s.x += 0.24 * s.y;
	float shell = (1.0 - smoothstep(0.50, 1.0, length(s / vec2(0.0070, 0.0145)))) * mix(0.45, 1.0, smoothstep(-0.0060, 0.0045, s.x));
	c *= mix(vec3(1.0), vec3(0.42, 0.27, 0.26), 0.85 * shell * ear);
	float line = abs(ring - 0.77) * 0.0200 + 0.02 * smoothstep(0.0020, 0.0085, e.x - 0.35 * e.y);
	line = min(line, face_segment(e, vec2(0.0088, 0.0135), vec2(0.0010, 0.0075)));
	c *= mix(vec3(1.0), vec3(0.42, 0.28, 0.26), 0.85 * face_edge(line - 0.0005, 0.0005) * ear * close);
	float lobe = face_edge(face_segment(at.zy, vec2(0.0012, 1.3880), vec2(-0.0012, 1.3705)) - 0.0004, 0.0005);
	return c * mix(vec3(1.0), vec3(0.46, 0.31, 0.28), 0.80 * lobe * close * side);
}

// The shade the hair throws on the skin: the locks before the face as seen from the front (1 open, 0 covered; actors/groom.gd),
// moved away from the light, soft at its edge, a second fainter one close to the hair. at: on the face as it is shaped (m).
// cropped: 1 under a man's short hairline, whose many small tips would throw a row of teeth: there it is one soft band.
vec3 face_fringe(sampler2D locks, vec3 at, vec3 key, float cropped) {
	vec2 from = vec2(clamp(key.x, -0.7, 0.7) * 0.010, 0.0050 + 0.0065 * clamp(key.y, 0.0, 1.0));
	vec2 q = vec2(at.x + 0.096, 1.500 - at.y);
	float open = texture(locks, (q + vec2(from.x, -from.y)) / 0.192).r, near = texture(locks, (q + vec2(from.x, -from.y) * 0.40) / 0.192).r;
	if (cropped > 0.5) {
		for (int i = 0; i < 4; i++) {
			vec2 aside = vec2(0.0022 * (float(i) - 1.5) * 1.6, 0.0012 * (i % 2 == 0 ? 1.0 : -1.0));
			open += texture(locks, (q + vec2(from.x, -from.y) + aside) / 0.192).r;
			near += texture(locks, (q + vec2(from.x, -from.y) * 0.40 + aside) / 0.192).r;
		}
		open *= 0.2;
		near *= 0.2;
	}
	float thrown = smoothstep(0.75, mix(0.25, 0.10, cropped), open), close = smoothstep(0.95, 0.10, near);
	float front = smoothstep(-0.010, 0.030, at.z);
	return mix(vec3(1.0), vec3(0.93, 0.74, 0.74), 0.92 * thrown * front) * mix(vec3(1.0), vec3(0.93, 0.86, 0.90), 0.6 * close * front);
}

// The skin of the face. line: the line map; base: the skin's own colour; mood.x: joy or shyness.
//   face_k  blush, grown lines, old lines, lips    face_more  beard, pupil, lights in the eye, -
//   bridge: 1 a drawn nose with a ridge, 0 a child's    high: how much rose shade the top of the forehead has by itself
vec3 face_skin(vec4 line, vec2 uv, vec3 at, vec3 base, vec3 hair, vec3 key, vec4 f_skin, vec4 f_more, float bridge, vec4 mood, float far, float high) {
	vec2 p = vec2(abs(uv.x * 0.24 - 0.12), 1.515 - uv.y * 0.24);
	float sx = uv.x * 0.24 - 0.12;
	vec3 c = base;
	if (f_more.x > 0.0) {
		// a short beard: chin, jaw and lip in the brows' colour, thinning out toward the cheek hair by hair
		// hairs of unequal length in uneven groups: an even row of them is a comb
		float hairs = 0.0014 * sin(sx * 5200.0 + 0.9 * sin(p.y * 1300.0)) * (0.5 + 0.5 * sin(sx * 730.0 + 1.1)) + 0.0009 * sin(sx * 8900.0 + 2.0) * (0.5 + 0.5 * sin(sx * 1170.0)) + 0.0010 * sin(sx * 410.0 + 0.6);
		float rise = 1.3370 + 0.62 * max(p.x - 0.0130, 0.0) + 9.0 * max(p.x - 0.0420, 0.0) * max(p.x - 0.0420, 0.0);
		float beard = (1.0 - smoothstep(-0.0036, 0.0020, p.y - rise + hairs)) * face_edge(1.0 - length((p - vec2(0.0, 1.3475)) / vec2(0.0150, 0.0078)), 0.10);
		float lip = abs(p.y - 1.3575 + 0.0022 * (p.x / 0.0135) * (p.x / 0.0135)) - 0.0027 * (1.0 - 0.72 * p.x / 0.0165) + hairs * 0.5;
		beard = max(beard, 0.62 * face_edge(lip, 0.0019) * (1.0 - smoothstep(0.0110, 0.0180, p.x)) * smoothstep(-0.0006, 0.0040, p.x));
		c = mix(c, mix(base * 0.72, hair, 0.60), clamp(beard * f_more.x, 0.0, 1.0));
	}
	// cheeks: a wash of peach; strokes only when she beams or blushes
	vec2 q = (p - vec2(0.0445, 1.3685)) / vec2(0.0225, 0.0125);
	float blush = exp(-1.35 * dot(q, q));
	float warm = f_skin.x * (1.0 + 0.9 * mood.x);
	c *= mix(vec3(1.0), vec3(1.03, 0.60, 0.60), clamp(blush * 0.74 * warm, 0.0, 1.0));
	float hatch = (p.x - 0.0445 + 0.45 * (p.y - 1.3685)) / 0.0052;
	float stroke = 1.0 - smoothstep(0.10, 0.19, abs(fract(hatch + 0.5) - 0.5));
	stroke *= (1.0 - smoothstep(0.55, 0.95, length((p - vec2(0.0445, 1.3690)) / vec2(0.0140, 0.0062)))) * (1.0 - smoothstep(0.35, 0.9, fwidth(hatch)));
	c *= mix(vec3(1.0), vec3(0.93, 0.58, 0.60), stroke * 0.75 * mood.x * smoothstep(0.3, 0.7, f_skin.x));
	// the face turns away toward cheek and jaw: a wash of rose that leaves the middle light, deeper on the side away from the key
	float turned = smoothstep(0.52, 1.04, length(vec2(p.x / 0.0700, (p.y - 1.3960) / 0.0850))) * (1.0 - smoothstep(1.4050, 1.4400, p.y));
	c *= mix(vec3(1.0), vec3(0.95, 0.79, 0.77), turned * mix(0.45, 0.95, smoothstep(-0.030, 0.030, key.x < 0.0 ? sx : -sx)));
	// a breath of colour round the eye, on the ears' side of the cheek and on the chin
	vec2 e = (p - vec2(0.0350, 1.4010)) / vec2(0.0270, 0.0210);
	c *= mix(vec3(1.0), vec3(1.0, 0.905, 0.895), 0.55 * exp(-1.6 * dot(e, e)));
	// the fringe keeps the top of the forehead in a soft rose shade
	c *= mix(vec3(1.0), vec3(0.95, 0.79, 0.79), 0.90 * high * smoothstep(1.4140, 1.4500, p.y + 0.10 * p.x));
	// nose: one light, one short shade on the side away from the key
	float side = key.x < 0.0 ? -1.0 : 1.0;
	float close = 1.0 - smoothstep(0.0009, 0.0026, fwidth(uv.y) * 0.24);
	vec2 n = vec2(sx * side, p.y);
	vec2 tip = (n - vec2(0.0008, 1.3752)) / vec2(0.0011, 0.0016);
	c = mix(c, min(base * 1.18 + 0.06, vec3(1.0)), 0.9 * face_edge(length(tip) - 1.0, 0.35) * close);
	float wing = min(face_segment(n, vec2(-0.0021, 1.3762), vec2(-0.0033, 1.3727)), face_segment(n, vec2(-0.0033, 1.3727), vec2(-0.0018, 1.3712)));
	c *= mix(vec3(1.0), vec3(0.58, 0.40, 0.37), 0.88 * (1.0 - bridge) * face_edge(wing - 0.00026, 0.00024) * close);
	vec2 foot = (n - vec2(-0.0010, 1.3694)) / vec2(0.0040, 0.0017);
	c *= mix(vec3(1.0), vec3(0.95, 0.74, 0.70), 0.62 * exp(-dot(foot, foot)) * close);
	if (bridge > 0.0) {
		// a grown man's nose: the plane beside the ridge that turns from the light, and the ridge's edge down to the wing
		float down = clamp((1.3930 - p.y) / 0.0192, 0.0, 1.0);
		float aside = mix(-0.0022, -0.0046, down) - n.x;
		float grown = smoothstep(0.45, 0.90, bridge);
		float plane = smoothstep(-0.0003, 0.0003, aside) * (1.0 - smoothstep(0.20, 1.0, aside / mix(0.0030, 0.0066, down)));
		plane *= smoothstep(1.3690, 1.3730, p.y) * (1.0 - smoothstep(1.3880, mix(1.4020, 1.4090, grown), p.y));
		c *= mix(vec3(1.0), mix(vec3(0.86, 0.62, 0.56), vec3(0.62, 0.37, 0.32), grown), mix(0.70, 0.85, grown) * bridge * plane);
		float dn = min(face_segment(n, vec2(-0.0022, 1.3930), vec2(-0.0046, 1.3738)), face_segment(n, vec2(-0.0046, 1.3738), vec2(-0.0014, 1.3702)));
		float ridge = face_edge(dn - mix(0.00032, 0.00042, grown), 0.00022) * (1.0 - smoothstep(1.3800, 1.3945, p.y));
		c *= mix(vec3(1.0), mix(vec3(0.52, 0.34, 0.30), vec3(0.36, 0.21, 0.19), grown), 0.85 * min(1.35 * bridge, 1.0) * ridge);
		if (bridge > 0.5) {
			// the bones of a man's face in thin washes: the hollow from the ear down to the corner of the mouth, the corner between
			// brow and nose, the ball of the chin; deeper on the side away from the light
			float away = n.x < 0.0 ? 1.0 : 0.55;
			vec2 h = p - vec2(0.0500, 1.3580);
			h = vec2(h.x + 0.50 * h.y, h.y - 0.42 * h.x) / vec2(0.0200, 0.0100);
			h.y *= h.y > 0.0 ? 1.7 : 0.9;   // the bone draws its upper edge, below it runs out
			vec2 socket = (p - vec2(0.0150, 1.4085)) / vec2(0.0065, 0.0085);
			vec2 ball = vec2(p.x, p.y - 1.3330 - 0.0030 * (p.x / 0.0100) * (p.x / 0.0100)) / vec2(0.0120, 0.0022);
			float wash = mix(0.62, 1.05, grown) * exp(-1.2 * dot(h, h)) * smoothstep(-0.005, 0.035, at.z) * away + mix(0.62, 0.90, grown) * exp(-1.3 * dot(socket, socket)) * away + mix(0.30, 0.55, grown) * exp(-dot(ball, ball));
			c *= mix(vec3(1.0), mix(vec3(0.87, 0.66, 0.61), vec3(0.77, 0.60, 0.55), grown), min(wash, 0.9));
			// under the lower lip, a short soft dash
			vec2 dash = vec2(p.x / 0.0072, (p.y - 1.3415) / 0.0014);
			c *= mix(vec3(1.0), vec3(0.74, 0.54, 0.49), 0.85 * grown * exp(-dot(dash, dash)));
			c = face_ear(c, at, base, close);
		}
	}
	// the lines: the fold over the eye, the shade of the lower lip. Full sun bleaches them, so they are deeper than they look.
	float ink = line.r;
	c *= mix(vec3(1.0), p.y > 1.36 ? vec3(0.66, 0.43, 0.40) : vec3(0.92, 0.60, 0.58), line.g * 0.95 * (p.y > 1.36 ? 1.0 : f_skin.w));
	// the bags under the eyes smooth out while a laugh pushes the cheeks up
	float bags = smoothstep(1.3690, 1.3730, p.y) * (1.0 - smoothstep(1.3900, 1.3950, p.y)) * (1.0 - smoothstep(0.0540, 0.0600, p.x));
	c *= mix(vec3(1.0), vec3(0.72, 0.46, 0.41), clamp(line.b * f_skin.y + line.a * f_skin.z, 0.0, 1.0) * 0.85 * (1.0 - bags * mood.x));
	// the turned-in rim of the lids carries on the white in its shade
	vec2 lid = face_lids((p.x - 0.0145) / 0.039);
	float inside = smoothstep(-0.00042, -0.00012, min(lid.x - p.y, p.y - lid.y)) * step(0.0145, p.x) * step(p.x, 0.0535);
	// a thin line under the eye: without it the white is a hole cut into the skin
	float along = (p.x - 0.0145) / 0.039;
	float under = 1.0 - smoothstep(0.00045, 0.00095 + 0.5 * fwidth(p.y), abs(lid.y - 0.00035 - p.y));
	c *= mix(vec3(1.0), vec3(0.55, 0.36, 0.37), 0.72 * under * smoothstep(0.04, 0.34, along) * (1.0 - smoothstep(0.78, 0.98, along)));
	ink *= 1.0 - inside;
	vec3 inked = p.y < 1.36 ? base * vec3(0.18, 0.122, 0.14) : base * vec3(0.10, 0.055, 0.085);
	vec3 rim = mix(vec3(0.60, 0.50, 0.62), vec3(0.86, 0.76, 0.76), smoothstep(0.001, 0.013, lid.x - p.y));
	rim = mix(base * vec3(0.98, 0.84, 0.82), rim, smoothstep(0.0020, 0.0080, p.y - lid.y));   // the edge of the lower lid is skin: in white it stands under the iris like fright
	c = mix(c, mix(rim, inked, face_shut(sx, mood)), inside);
	return mix(c, inked, ink);
}
