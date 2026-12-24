// Painted character detail for render/cel.gdshader: port of the web edition's src/actors/face-shading.js (the face key
// mask: one temple / cheek cut, the jaw, a small nose cast; the back light on the outer cheek) and
// src/actors/hair-shading.js (silver hair: painted lock planes, crest glints) plus celmat.js celVN / celGrain.
// Coordinates: `obj` is the vertex in bind space relative to the head centre (metres; render/cel.gdshader v_obj),
// `key` the key light's direction in the head's own axes (x right, y up, z forward).

float cel_h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float cel_vn(vec3 x) {
	vec3 i = floor(x), f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(cel_h3(i), cel_h3(i + vec3(1, 0, 0)), f.x), mix(cel_h3(i + vec3(0, 1, 0)), cel_h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(cel_h3(i + vec3(0, 0, 1)), cel_h3(i + vec3(1, 0, 1)), f.x), mix(cel_h3(i + vec3(0, 1, 1)), cel_h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// painterly grain (web celGrain): soft vertical brush strokes + fine tooth fixed to the surface, fading with distance;
// garments: long soft strokes alone (leather: with a pebbled grain)
float cel_grain(vec3 p, float dist, bool garment, bool leather) {
	float near_k = 1.0 - smoothstep(3.0, 11.0, dist);
	if (garment) {
		float br = cel_vn(vec3(p.x * 22.0, p.y * 5.0, p.z * 22.0)) - 0.5;
		if (leather) br += (cel_vn(p * 180.0) - 0.5) * (1.0 - smoothstep(0.03, 0.09, fwidth(p.y) * 180.0)) * 0.45;
		return br * near_k;
	}
	float g = cel_vn(vec3(p.x * 34.0, p.y * 9.0, p.z * 34.0)) * 0.6 + cel_vn(p * 120.0) * 0.4;
	return (g - 0.5) * near_k;
}

float face_feather(float d, float width) {
	float aa = max(width, fwidth(d) * 0.82);
	return smoothstep(-aa, aa, d);
}

// 1 = lit plane of the face, 0 = the painted shade cut (web faceKeyMask)
float face_key_mask(vec3 obj, vec3 key_head) {
	vec3 key = normalize(key_head);
	vec2 p = obj.xy / vec2(0.082, 0.100);
	float turn = atan(key.x, key.z);
	float side = key.x < 0.0 ? -1.0 : 1.0;
	float x = -p.x * side;
	float border = mix(1.22, -1.18, smoothstep(0.34, 2.85, abs(turn)));
	border += 0.10 * (1.0 - smoothstep(0.02, 0.40, abs(p.y + 0.31))) - 0.18 * smoothstep(0.44, 0.95, -p.y);
	float cheek = face_feather(x - border, 0.026);
	float depth = 1.0 - smoothstep(-0.003, 0.048, obj.z);
	float jaw_line = -0.983 + 0.30 * abs(p.x) + 0.23 * p.x * p.x + 0.20 * depth;
	float jaw = face_feather(jaw_line - p.y, 0.024) * smoothstep(-0.28, 0.40, key.y);
	float side_light = smoothstep(0.15, 0.79, abs(key.x));
	float width = mix(0.045, 0.122, side_light);
	float along = x / width;
	float tip = -0.377 - 0.040 * along;
	float upper = tip + 0.017 * (1.0 - clamp(along, 0.0, 1.0));
	float lower = tip - 0.034 * (1.0 - clamp(along, 0.0, 1.0));
	float nose = face_feather(min(min(along + 0.11, 1.0 - along) * width, min(upper - p.y, p.y - lower)), 0.007)
		* side_light * smoothstep(0.015, 0.045, obj.z);
	return 1.0 - max(max(cheek, jaw * 0.83), nose * 0.75);
}

// a back light only catches the outer cheek / jaw on its own side (web faceEdgeLight); n, view_dir in view space
float face_edge_light(vec3 n, vec3 view_dir, vec3 obj, vec3 key_head) {
	vec2 p = obj.xy / vec2(0.082, 0.100);
	float outside = max(smoothstep(0.49, 0.81, abs(p.x)), 1.0 - smoothstep(-0.98, -0.74, p.y));
	float silhouette = 1.0 - smoothstep(0.065, 0.32, abs(dot(n, view_dir)));
	float toward = smoothstep(-0.20, 0.28, p.x * key_head.x);
	return silhouette * outside * toward * (1.0 - smoothstep(-0.77, -0.20, key_head.z));
}

// Silk on the actual lock, never an extruded black shell. UV.x crosses
// the ribbon once. Stagger two fine, tapering strokes along the broad
// plane and integrate them out before a whole lock shrinks to a pixel.
vec3 lock_colour(vec2 uv, vec3 p, float nv, float key, float crown) {
	float light = smoothstep(-0.15, 0.63, key);
	float foot = min(fwidth(uv.x), 0.18);
	float tip = 1.0 - smoothstep(0.019, 0.093, foot);
	float flank = abs(uv.x - 0.50);
	float edge = smoothstep(0.20 - foot, 0.325 + foot, flank);
	float deep = smoothstep(0.175, 0.485, uv.y);
	float crease = max(edge * (0.34 + 0.66 * deep), 1.0 - smoothstep(0.08, 0.30, nv));
	// One cool, narrow side and a warm, reflected edge towards the sun.
	float mark = (1.0 - crown) * (1.0 - 0.52 * light) * (0.48 + 0.52 * tip) * crease;
	vec3 ink = mix(vec3(1.0), vec3(0.58, 0.47, 0.68), mark);
	float phase = p.y * 19.0 + p.x * 12.0 + p.z * 9.0;
	float bend = sin(phase);
	float fine = abs(uv.x - 0.314 - 0.035 * bend);
	float second = abs(uv.x - 0.623 + 0.027 * bend);
	float aa = max(0.0015, foot * 0.60);
	float stripe = 1.0 - smoothstep(0.008 - aa, 0.019 + aa, fine);
	float thread = 1.0 - smoothstep(0.002 - aa, 0.012 + aa, second);
	float stroke = tip * (1.0 - crown) * (1.0 - deep) * (0.61 + 0.39 * bend);
	ink *= mix(vec3(1.0), vec3(0.74, 0.73, 0.89), stroke * stripe);
	ink += vec3(0.31, 0.294, 0.25) * (thread + 0.44 * edge) * stroke * (0.32 + 0.68 * light);
	return ink;
}

// Silver hair (web hairShading silverHairPaint): the painted planes of each lock (u across the lock, v its painted
// depth) and a few broad pointed glints over the crest. Returns the multiplier of the light (rgb); `whorl` out.
// n_dot_key: dot(normal, key light) in any space; day_k 1 by day; base: the hair's albedo.
vec3 silver_hair_lift(vec2 fibre, vec3 p, float n_dot_key, float day_k, vec3 base, out float whorl_out) {
	float theta = atan(p.x + 0.012, p.z + 0.035);
	float facing = smoothstep(-0.35, 0.60, n_dot_key);
	float depth = fibre.y;
	float root = smoothstep(0.071, 0.113, p.y + 0.016 * cos(theta - 0.4));
	float below = smoothstep(0.012, 0.145, -p.y);
	float long_fold = below * smoothstep(0.41, 0.76, fibre.x + 0.13 * sin(p.y * 13.0 + theta));
	float plane = depth + 0.15 * (1.0 - facing) + 0.14 * root + 0.09 * long_fold;
	// at the whorl the brushstrokes converge into a single root shadow
	float whorl = smoothstep(0.092, 0.120, p.y);
	plane = mix(plane, 0.31 + 0.07 * (1.0 - facing), whorl);
	float aa = clamp(fwidth(plane) * 1.1, 0.045, 0.08);        // painted planes run into each other, no cut-out edge
	float shade = smoothstep(0.27 - aa, 0.27 + aa, plane);
	float deep = smoothstep(0.49 - aa, 0.49 + aa, plane);
	vec3 ink = mix(vec3(1.18, 0.955, 1.075), vec3(0.82, 0.65, 0.92), shade);
	ink = mix(ink, vec3(0.58, 0.475, 0.80), deep * 0.66);
	ink *= mix(vec3(1.0), vec3(0.95, 0.89, 0.98), root);
	float center = 0.066 + 0.013 * cos(theta + 0.33) + 0.006 * sin(2.0 * theta - 0.42);
	center += 0.028 * (fibre.x - 0.46) + 0.0025 * cos(3.0 * theta + 1.0);
	float brush = 1.0 - smoothstep(0.17, 0.34, abs(fibre.x - 0.47));
	float lit_lock = 1.0 - smoothstep(0.20, 0.40, depth);
	float half_w = 0.012 * brush * (0.60 + 0.40 * facing) * mix(0.68, 1.0, smoothstep(-0.70, 0.45, cos(theta)));
	float stroke_aa = max(0.0008, min(0.004, fwidth(p.y - center)));
	float ribbon = (1.0 - smoothstep(half_w - stroke_aa, half_w + stroke_aa, abs(p.y - center))) * brush * lit_lock;
	float turn = (1.0 - smoothstep(0.06, 0.16, abs(fibre.x - (0.43 + 0.06 * sin(11.0 * p.y + theta)))))
		* smoothstep(0.06, 0.13, -p.y) * (1.0 - smoothstep(0.24, 0.43, -p.y)) * lit_lock;
	float paint = max(ribbon * 0.83, turn * 0.30) * (0.55 + 0.45 * facing) * (0.66 + 0.34 * day_k);
	// Break the broad reflection into tapered groups. The profile follows the supplied UVs.
	float flare = abs(fibre.x - 0.51) + 0.18 * sin(theta * 8.0 + fibre.x * 7.0);
	float gap = smoothstep(0.10, 0.20, abs(flare - 0.24));
	float line = 1.0 - smoothstep(0.001, 0.004 + stroke_aa, abs(p.y - center - 0.011 + 0.004 * flare));
	float comb = line * lit_lock * brush * gap * (1.0 - whorl);
	vec3 lift = mix(ink, vec3(1.44, 1.47, 1.54), clamp(paint + comb * 0.62, 0.0, 1.0));
	lift *= mix(vec3(1.0), vec3(0.78) / max(base, vec3(0.18)), 0.33 * whorl);
	// Smaller secondary stroke over the curved locks. It narrows towards
	// the sides and disappears under minification or the hat.
	float flank = abs(fibre.x - 0.5);
	float cap = 1.0 - smoothstep(0.09, 0.25, flank);
	float strand = abs(p.y - center + 0.018 - 0.016 * flank);
	float pearl = 1.0 - smoothstep(0.001 - stroke_aa, 0.003 + stroke_aa, strand);
	float shine = pearl * cap * lit_lock * (1.0 - smoothstep(0.001, 0.004, stroke_aa));
	lift = mix(lift, vec3(1.65, 1.64, 1.78), shine * (0.29 + facing * 0.42) * (0.44 + 0.56 * day_k));
	whorl_out = whorl;
	return lift;
}

// Combed hair (actors/groom.gd): one lock's paint. sheet: r a strand's tone, g the thin lines, b how it takes the gloss;
// lock: r its tone, g 0 under others .. 1 on top, b its number, a looseness; run 0 at the root .. 1 at the tip; dark 1
// for black hair, silver 1 for hers; outer: the side that faces away from the head; hat: the brim's height, 0 without one.
// Returns the light's multiplier.
vec3 combed_colour(vec4 sheet, vec4 lock, vec3 p, float run, float facing_eye, float facing_key, float dark, float silver, bool outer, float hat, out float gloss_out) {
	vec3 lit = mix(mix(vec3(1.27, 1.18, 1.14), vec3(1.42, 1.30, 1.26), dark), vec3(1.46, 1.17, 1.26), silver);
	vec3 mid = mix(mix(vec3(0.82, 0.69, 0.73), vec3(1.06, 0.95, 1.02), dark), vec3(1.16, 0.85, 1.12), silver);
	vec3 deep = mix(mix(vec3(0.58, 0.44, 0.53), vec3(0.64, 0.55, 0.69), dark), vec3(0.70, 0.48, 0.78), silver);
	if (!outer) deep *= mix(vec3(1.0), vec3(0.76, 0.86, 0.95), silver);   // the inside of her curtain is the bluest
	vec3 line = mix(mix(vec3(0.44, 0.30, 0.36), vec3(0.38, 0.33, 0.47), dark), vec3(0.45, 0.32, 0.60), silver);
	// the lock's own plane: a lit side and a shaded one, a soft turn between them; then what lies under others and the
	// inside of the curtain; the ends thin into lilac
	float shade = clamp(0.80 * smoothstep(mix(0.70, 0.95, silver), mix(-0.10, 0.22, silver), facing_key) + (0.55 - lock.r) * mix(0.50, 0.80, silver) + (0.45 - min(sheet.r, 0.85)) * 0.45 + 0.30 * smoothstep(0.55, 1.0, run), 0.0, 1.0);
	float under = outer ? 0.75 * (1.0 - lock.g) : max(0.8, 1.0 - lock.g);
	vec3 ink = mix(mix(lit, mid, shade), deep, under);
	// every lock has a value of its own, near its neighbour's (further apart they are stripes), the strands in it closer still
	ink *= 1.0 + (lock.r - 0.55) * mix(mix(0.46, 0.60, dark), 0.50, silver) + (min(sheet.r, 0.85) - 0.45) * mix(mix(0.26, 0.36, dark), 0.26, silver);
	// one light hair among them, most of all in black hair
	ink *= 1.0 + smoothstep(0.86, 1.0, sheet.r) * mix(mix(0.18, 0.42, dark), 0.08, silver) * (0.35 + 0.65 * lock.g);
	ink *= mix(vec3(1.0), line, sheet.g * 0.85);
	ink *= mix(vec3(1.0), mix(vec3(0.74, 0.62, 0.70), vec3(0.76, 0.64, 0.86), silver), 0.8 * smoothstep(0.66, 0.96, 1.0 - facing_eye));
	// the gloss: one band round the crown, broken between the locks and ragged along the strands; some locks miss it. A hat
	// covers that place: there the band lies below its brim
	float turn = atan(p.x, p.z + 0.035);
	float at = (hat > 0.0 ? min(0.062, hat - 0.034) : 0.062) + 0.004 * sin(turn * 3.0) + 0.010 * (sheet.b - 0.7) + 0.012 * (lock.b - 0.5);
	float half_w = mix(0.002, 0.004, silver) + 0.010 * sheet.b;
	float aa = max(fwidth(p.y), 0.0006);
	gloss_out = (1.0 - smoothstep(half_w * 0.55 - aa, half_w + aa, abs(p.y - at))) * smoothstep(0.30, 0.62, sheet.b) * smoothstep(0.10, 0.30, fract(lock.b * 7.3))
		* (1.0 - 0.9 * sheet.g) * lock.g * (outer ? 1.0 : 0.0) * smoothstep(0.1, 0.5, facing_eye) * smoothstep(-0.35, 0.4, facing_key);
	return mix(ink, vec3(2.05, 1.84, 1.82), gloss_out * silver * mix(0.35, 0.85, lock.b));
}
