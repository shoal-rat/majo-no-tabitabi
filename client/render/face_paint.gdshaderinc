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

// A pointed lash at one vertex of the ribbon (28 pieces): how far this vertex reaches out
float face_spike(float k, float at) { return max(0.0, 1.0 - abs(k - at)); }

//   lash_k  weight, length of the points, outer wing, lower lid
//   brow_k  weight, arch (1 as built, 0 straight), inner end up (m), whole brow up (m)
vec3 face_ink_shape(vec3 p, vec2 uv, vec2 ink, vec4 f_lash, vec4 f_brow) {
	float u = uv.x;
	vec2 o = vec2(0.0);
	float z = 0.0;
	if (ink.y < 0.5) {
		float s = 1.14 * u - 0.025, k = floor(u * 28.0 + 0.5);
		float th = 0.00065 + 0.0028 * smoothstep(0.02, 0.45, s) + 0.00145 * smoothstep(0.5, 0.9, s) - 0.0006 * smoothstep(0.9, 1.0, s);
		th *= 1.0 - smoothstep(1.0, 1.115, s);
		if (ink.x > 0.5) {
			o.y += th * (f_lash.x - 1.0);
			o += f_lash.y * (vec2(0.0031, 0.0021) * face_spike(k, 24.0) + vec2(0.0024, 0.0027) * face_spike(k, 21.0) + vec2(0.0010, 0.0013) * face_spike(k, 18.0)
				+ vec2(-0.0016, 0.0010) * face_spike(k, 4.0));
			o.y -= f_lash.y * 0.0007 * (face_spike(k, 25.0) + face_spike(k, 22.0) + face_spike(k, 19.0));
			o += f_lash.z * vec2(0.0022, 0.0016) * face_spike(k, 28.0);
		} else {
			o += f_lash.z * vec2(0.0022, 0.0016) * face_spike(k, 28.0);
			o.y -= f_lash.z * 0.0013 * (face_spike(k, 25.0) * 0.6 + face_spike(k, 26.0) + face_spike(k, 27.0) * 0.4);
			o.y -= 0.0004 * f_lash.x;
		}
	} else if (ink.y < 1.5) {
		// one point down along the outer edge of the eye, thinning out under the iris
		float w = smoothstep(0.35, 1.0, u);
		if (ink.x > 0.5) o += f_lash.w * vec2(0.0012 * w, -0.0016 * w * (1.0 - 0.35 * smoothstep(0.85, 1.0, u)));
		else o.y += 0.0002;
		z = -0.004 * (1.0 - smoothstep(0.16, 0.46, u));
	} else if (ink.y < 2.5) {
		float half_w = u < 0.04 ? 0.0001 : 0.0003 + 0.00082 * smoothstep(0.04, 0.30, u) - 0.00062 * smoothstep(0.4, 1.0, u);
		float want = 0.00115 * f_brow.x * smoothstep(-0.02, 0.22, u) * (1.0 - 0.86 * smoothstep(0.45, 1.0, u));
		o.y += (ink.x > 0.5 ? 1.0 : -1.0) * (want - half_w);
		o.y += f_brow.w + f_brow.z * (1.0 - u) - (1.0 - f_brow.y) * 0.0052 * (4.0 * u * (1.0 - u));
	} else {
		z = -0.014;   // two dashes the painted eye does without
	}
	return p + vec3(p.x < 0.0 ? -o.x : o.x, o.y, z);
}

// Lashes: near black at the lid, warmer where the light comes through their points; brows in the hair's shade.
vec3 face_ink(vec2 ink, vec3 lash, vec3 brow) {
	if (ink.y > 1.5) return brow;
	return mix(lash, lash * 1.9 + vec3(0.022, 0.006, 0.010), smoothstep(0.35, 1.0, ink.x));
}

// soft edge of a shape at distance d (< 0 inside), never thinner than a pixel
float face_edge(float d, float soft) {
	float w = max(soft, fwidth(d) * 0.75);
	return 1.0 - smoothstep(-w, w, d);
}

float face_segment(vec2 p, vec2 a, vec2 b) {
	vec2 e = b - a;
	return length(p - a - e * clamp(dot(p - a, e) / dot(e, e), 0.0, 1.0));
}

// The iris, a small picture: deep under the lid, clear in the middle, a pool of light below; a slim upright pupil, a
// broken rim, two lights. uv: the disc's chart (v down); side: -1 / 1 which eye; key: the light in the head's axes.
// light: the part of the result that shines by itself.
vec3 face_iris(vec2 uv, float side, vec3 key, vec3 deep, vec3 clear, vec3 pool, vec4 f_iris, float far, out float light) {
	vec2 q = (uv - vec2(0.5)) * 2.0;
	q.x *= side;
	float r = length(q), t = q.y * 0.5 + 0.5;
	float near = 1.0 - smoothstep(1.6, 5.0, far);
	vec3 c = mix(deep, clear, smoothstep(0.10, 0.56, t));
	c = mix(c, pool, smoothstep(0.50, 0.92, t + 0.05 * (1.0 - q.x * q.x)));
	// fine rays from the pupil into the pool
	float a = atan(q.x, q.y);
	float ray = sin(a * 13.0 + 1.7 * sin(a * 3.0)) * 0.5 + 0.5;
	c *= 1.0 + near * (0.20 * ray - 0.09) * smoothstep(0.26, 0.5, r) * (1.0 - smoothstep(0.62, 0.86, r)) * smoothstep(0.30, 0.6, t);
	// the bright ring round the pupil's foot
	float ring = (1.0 - smoothstep(0.05, 0.16, abs(length(q * vec2(1.0, 0.84) - vec2(0.0, 0.05)) - 0.50))) * smoothstep(0.40, 0.75, t);
	c = mix(c, mix(clear, pool, 0.75) * 1.10, 0.45 * ring);
	// rim: dark above, thin and broken below
	float rim = smoothstep(0.80, 0.93, r);
	float gap = smoothstep(0.62, 0.95, t) * (0.55 + 0.45 * smoothstep(-0.2, 0.5, sin(a * 5.0 + 0.8)));
	c = mix(c, deep * 0.78, rim * (1.0 - 0.72 * gap));
	// pupil
	vec2 pq = (q - vec2(0.0, 0.02)) / (vec2(0.225, 0.325) * f_iris.y);
	c = mix(c, deep * 0.36, face_edge(length(pq) - 1.0, 0.16));
	// the lid's shade
	c *= mix(vec3(0.40, 0.34, 0.52), vec3(1.0), smoothstep(-0.92, -0.18, q.y + 0.10 * q.x * q.x));
	// two lights, a round one and its smaller partner at the far rim, leaning with the key
	vec2 lean = vec2(0.06 * key.x, -0.03 * key.y);
	float one = face_edge(length((q - vec2(-0.47, -0.30) - lean) / vec2(0.205, 0.165)) - 1.0, 0.10);
	float two = face_edge(length((q - vec2(0.52, -0.34) - lean) / vec2(0.150, 0.130)) - 1.0, 0.12);
	float dot_ = face_edge(length((q - vec2(0.30, 0.52)) / vec2(0.075, 0.060)) - 1.0, 0.25) * near;
	light = clamp(one + two * 0.94 + dot_ * 0.65, 0.0, 1.0) * f_iris.z;
	return mix(c, vec3(1.0, 0.985, 0.97), light);
}

// The white: warm paper, a lilac shade thrown by the upper lid. p: bind space
vec3 face_white(vec3 p) {
	float s = (abs(p.x) - 0.0145) / 0.039;
	vec2 lid = face_lids(s);
	float h = (lid.x - p.y) / 0.0264;
	vec3 c = mix(vec3(0.62, 0.55, 0.70), vec3(0.955, 0.915, 0.905), smoothstep(0.06, 0.42, h));
	c = mix(c, vec3(0.88, 0.70, 0.68), 0.35 * smoothstep(0.80, 1.02, s));
	return mix(c, vec3(0.93, 0.76, 0.72), 0.55 * (1.0 - smoothstep(0.02, 0.24, s)));
}

// The skin of the face. line: the line map; base: the skin's own colour; mood.x: joy or shyness.
//   face_k  blush, grown lines, old lines, lips    bridge: 1 a drawn nose with a ridge, 0 a child's
vec3 face_skin(vec4 line, vec2 uv, vec3 base, vec3 key, vec4 f_skin, float bridge, vec4 mood, float far) {
	vec2 p = vec2(abs(uv.x * 0.24 - 0.12), 1.515 - uv.y * 0.24);
	float sx = uv.x * 0.24 - 0.12;
	vec3 c = base;
	// cheeks: a wash of peach; strokes only when she beams or blushes
	vec2 q = (p - vec2(0.0445, 1.3685)) / vec2(0.0225, 0.0125);
	float blush = exp(-1.35 * dot(q, q));
	float warm = f_skin.x * (1.0 + 0.9 * mood.x);
	c *= mix(vec3(1.0), vec3(1.0, 0.765, 0.735), clamp(blush * 0.62 * warm, 0.0, 1.0));
	float hatch = (p.x - 0.0445 + 0.45 * (p.y - 1.3685)) / 0.0052;
	float stroke = 1.0 - smoothstep(0.10, 0.19, abs(fract(hatch + 0.5) - 0.5));
	stroke *= (1.0 - smoothstep(0.55, 0.95, length((p - vec2(0.0445, 1.3690)) / vec2(0.0140, 0.0062)))) * (1.0 - smoothstep(0.35, 0.9, fwidth(hatch)));
	c *= mix(vec3(1.0), vec3(0.93, 0.58, 0.60), stroke * 0.75 * mood.x);
	// a breath of colour round the eye, on the ears' side of the cheek and on the chin
	vec2 e = (p - vec2(0.0350, 1.4010)) / vec2(0.0270, 0.0210);
	c *= mix(vec3(1.0), vec3(1.0, 0.905, 0.895), 0.55 * exp(-1.6 * dot(e, e)));
	// nose: one light, one short shade on the side away from the key
	float side = key.x < 0.0 ? -1.0 : 1.0;
	float close = 1.0 - smoothstep(0.0009, 0.0026, fwidth(uv.y) * 0.24);
	vec2 n = vec2(sx * side, p.y);
	vec2 tip = (n - vec2(0.0010, 1.3752)) / vec2(0.0021, 0.0027);
	c = mix(c, min(base * 1.16 + 0.05, vec3(1.0)), 0.85 * exp(-1.5 * dot(tip, tip)) * close);
	vec2 wing = n - vec2(-0.0032, 1.3716);
	wing.x += 2.0 * (wing.y * wing.y) / 0.0100;
	float shade = exp(-pow(wing.x / 0.0011, 2.0) - pow(wing.y / 0.0029, 2.0));
	c *= mix(vec3(1.0), vec3(0.93, 0.70, 0.66), 0.62 * shade * close);
	vec2 foot = (n - vec2(-0.0006, 1.3688)) / vec2(0.0042, 0.0012);
	c *= mix(vec3(1.0), vec3(0.95, 0.76, 0.73), 0.62 * exp(-dot(foot, foot)) * close);
	if (bridge > 0.0) {
		// a grown man's nose: the edge of the ridge down to the wing
		float dn = min(face_segment(n, vec2(-0.0022, 1.3930), vec2(-0.0046, 1.3738)), face_segment(n, vec2(-0.0046, 1.3738), vec2(-0.0014, 1.3702)));
		float ridge = face_edge(dn - 0.00032, 0.00022) * smoothstep(1.3945, 1.3800, p.y);
		c *= mix(vec3(1.0), vec3(0.82, 0.60, 0.54), 0.72 * bridge * ridge);
	}
	// the lines
	float ink = line.r;
	c *= mix(vec3(1.0), vec3(0.93, 0.66, 0.63), line.g * 0.80 * mix(1.0, f_skin.w, step(p.y, 1.36)));
	c *= mix(vec3(1.0), vec3(0.80, 0.55, 0.50), clamp(line.b * f_skin.y + line.a * f_skin.z, 0.0, 1.0) * 0.85);
	// the turned-in rim of the lids carries on the white in its shade
	vec2 lid = face_lids((p.x - 0.0145) / 0.039);
	float inside = smoothstep(-0.00042, -0.00012, min(lid.x - p.y, p.y - lid.y)) * step(0.0145, p.x) * step(p.x, 0.0535);
	ink *= 1.0 - inside;
	c = mix(c, mix(vec3(0.60, 0.50, 0.62), vec3(0.86, 0.76, 0.76), smoothstep(0.001, 0.013, lid.x - p.y)), inside);
	vec3 inked = p.y < 1.36 ? base * vec3(0.44, 0.20, 0.19) : base * vec3(0.10, 0.055, 0.085);
	return mix(c, inked, ink);
}
