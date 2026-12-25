// The shape of a face, person by person. Every rig carries the same head (one mesh, 13 dialogue shapes), so a person is a
// row of numbers (actors/faces.gd) that moves the head's points in bind space after the dialogue shapes and before the
// pose: lids, lashes, iris and lines share one field, close with every blink and need no mesh of their own.
// Used by render/cel.gdshader and by the ink hull (render/outline.gdshader). Metres in the model's rest pose; both
// halves mirror in x. The field is zero at z <= 0.024: the 228-point ring where the head meets the body stays shut.
// part: 1 skin 2 white 3 iris 4 lights 5 lashes and brows 6 mouth
//   shape_eye  taller, wider (share of the eye), outer corner up (slope), whole eye up (m)
//   shape_lid  upper lid lowered, lower lid raised (share of the opening), iris size, eyes further apart (m)
//   shape_mid  nose up (m), nose forward (m), mouth wider (share), mouth up (m)
//   shape_jaw  chin down (m), jaw wider, cheeks wider (share), forehead / brow ridge forward (m)
//   shape_lip  corners of the mouth up (m), the other corner less (share), hollow cheek and the jaw's corner (m),
//              brows behind the fringe (1) instead of drawn over it (0)
//   shape_grow a grown head: features up (m), jaw of a grown face (0..1: drawn in to a narrow chin, or a man's, broad), chin
//              longer (m), a man's bones: nose with a ridge (drawn), broad jaw (0..1)
//   joy        how much this face beams, 0..1
//   shape_smile (face_smile; a row per rig) lower lip further down in a beaming face (m); the line between its lips: middle over
//              y 1.35 (m), half its width (m), how much higher its corners are (m)

const vec2 FACE_IRIS = vec2(0.0336, 1.3947);

// the painted lids of the source head: s 0 inner corner .. 1 outer corner -> upper, lower height
vec2 face_lids(float s) {
	float t = clamp(s, 0.0, 1.0), line = mix(1.3946, 1.3931, t);
	return vec2(line + 0.0153 * pow(max(sin(3.14159 * pow(t, 1.01)), 0.0), 0.68),
		line - 0.0111 * pow(max(sin(3.14159 * pow(t, 1.04)), 0.0), 0.87));
}

vec3 face_shape(vec3 p, int part, vec4 f_eye, vec4 f_lid, vec4 f_mid, vec4 f_jaw, vec4 f_lip, vec4 f_grow, float joy) {
	float front = smoothstep(0.024, 0.056, p.z);
	if (p.z < -0.02 || p.y > 1.50) return p;
	float x = abs(p.x), y = p.y;
	vec2 o = vec2(0.0);
	float z = 0.0;
	if (part == 6) {
		// the inside of the mouth, wide enough for the corners of a laugh
		o.x += x * 0.45;
		z -= 0.0034 * smoothstep(0.003, 0.0105, x) + 0.0004;
	}
	if (part == 3) {
		vec2 c = vec2(x, y) - FACE_IRIS;
		o += c * vec2(f_lid.z - 0.08, f_lid.z);   // a drawn iris stands upright
	} else if (part == 1 || part == 5) {
		// a lowered or raised lid: a share of its height over the other one, so a closing eye still meets its line
		float s = (x - 0.0145) / 0.039;
		vec2 lid = face_lids(s);
		float open = lid.x - lid.y, up = y - lid.y;
		float within = smoothstep(-0.10, 0.08, s) * (1.0 - smoothstep(0.98, 1.22, s));
		o.y -= within * f_lid.x * (up < open ? max(up, 0.0) : open * (1.0 - smoothstep(0.0, 0.021, up - open)));
		float below = lid.x - y;
		o.y += within * f_lid.y * (below < open ? max(below, 0.0) : open * (1.0 - smoothstep(0.0, 0.013, below - open)));
		// beaming: both lids meet in an arch, the cheek pushes the lower one up
		o.y += within * joy * 0.0046 * sin(3.14159 * clamp(s, 0.0, 1.0)) * smoothstep(-0.012, -0.001, up) * (1.0 - smoothstep(open - 0.002, open + 0.012, up));
	}
	float eye = smoothstep(0.002, 0.014, x) * (1.0 - smoothstep(0.056, 0.079, x));
	eye *= smoothstep(1.360, 1.383, y) * (1.0 - smoothstep(1.413, 1.455, y));
	o += eye * vec2((x - 0.034) * f_eye.y + f_lid.w, (y - 1.395) * f_eye.x + (x - 0.034) * f_eye.z + f_eye.w);
	float nose = (1.0 - smoothstep(0.002, 0.021, x)) * (1.0 - smoothstep(0.003, 0.025, abs(y - 1.3725)));
	o.y += nose * f_mid.x;
	z += nose * f_mid.y;
	float lips = (1.0 - smoothstep(0.012, 0.034, x)) * (1.0 - smoothstep(0.012, 0.027, abs(y - 1.345)));
	float corner = min(x / 0.0095, 1.25);
	o += lips * vec2(x * f_mid.z, f_mid.w + f_lip.x * corner * corner * (p.x < 0.0 ? 1.0 - f_lip.y : 1.0));
	z -= f_lip.z * exp(-pow((x - 0.047) / 0.012, 2.0) - pow((y - 1.350) / 0.016, 2.0));
	// a hollow cheek comes with a jaw that has a corner
	float angle = f_lip.z * exp(-pow((x - 0.040) / 0.017, 2.0) - pow((y - 1.333) / 0.013, 2.0));
	o += angle * vec2(2.6, -1.1);
	float jaw = 1.0 - smoothstep(1.308, 1.366, y);
	o.x += x * (f_jaw.y * jaw + f_jaw.z * (1.0 - smoothstep(0.0, 0.046, abs(y - 1.364))));
	o.y -= f_jaw.x * jaw * mix(0.62, 1.0, 1.0 - smoothstep(0.0, 0.045, x));
	z += f_jaw.w * smoothstep(1.408, 1.430, y) * (1.0 - smoothstep(1.440, 1.475, y)) * (1.0 - smoothstep(0.034, 0.070, x));
	// a grown head: the features sit higher over a longer jaw, the cheeks run straight down to its corners. At the sides
	// this reaches further back than the rest: there the open ring lies behind z -0.03.
	vec2 g = vec2(0.0);
	g.y = f_grow.x * smoothstep(1.336, 1.388, y) * (1.0 - smoothstep(1.432, 1.500, y)) - f_grow.z * (1.0 - smoothstep(1.296, 1.346, y));
	// a woman's chin draws in to a soft point; a man's jaw (his share of the ridge) runs from the ear to its corner beside the
	// mouth and from there in to a firm chin, a third of the face wide
	float under = 0.40 * clamp((1.336 - y) / 0.036, 0.0, 1.0);
	float broad = 0.12 * (1.0 - smoothstep(1.330, 1.378, y)) + 0.18 * (1.0 - smoothstep(1.298, 1.334, y));
	g.x = -x * f_grow.y * (mix(under, broad, f_grow.w) + mix(0.035, 0.105, f_grow.w * f_grow.y) * exp(-pow((y - 1.372) / mix(0.022, 0.034, f_grow.w * f_grow.y), 2.0)));
	g.y += min(2.0 * f_grow.y, 1.0) * f_grow.w * 0.0008 * (1.0 - smoothstep(1.302, 1.324, y)) * (1.0 - smoothstep(0.0, 0.016, x));
	// the bridge of the nose lies deeper than the forehead it moves up to: bring it forward between the brows
	z += f_grow.x * 0.31 * smoothstep(1.384, 1.402, y) * (1.0 - smoothstep(1.418, 1.450, y)) * (1.0 - smoothstep(0.010, 0.032, x));
	// a man's chin stands forward, or his profile falls away under the mouth
	z += f_grow.y * f_grow.w * 0.0065 * (1.0 - smoothstep(1.306, 1.344, y)) * (1.0 - smoothstep(0.010, 0.044, x));
	g *= smoothstep(0.0, 0.032, p.z - mix(0.024, -0.020, smoothstep(0.034, 0.055, x)));
	return p + front * vec3(p.x < 0.0 ? -o.x : o.x, o.y, z) + vec3(p.x < 0.0 ? -g.x : g.x, g.y, 0.0);
}

// A beaming mouth. The dialogue shape parts the lips by as much as the teeth are high: nothing but a grey sickle to see. So the
// lower lip sinks further, the tongue comes up behind it, and the teeth are the narrow band under the upper lip.
// uv: of the mouth's own surface, inside | teeth over tongue
vec3 face_smile(vec3 p, int part, vec2 uv, vec4 f_smile, float joy) {
	float much = smoothstep(0.35, 1.0, joy);
	if (part == 6) {
		if (uv.x > 0.5) return p + vec3(0.0, much * (uv.y > 0.5 ? 0.0036 : 0.0010), 0.0);
		// the hollow behind the lips comes up to their corners, or one looks past it from the side
		float edge = smoothstep(0.057, 0.066, p.z);
		return p + vec3(p.x * 0.16 * edge, 0.0, 0.0042 * edge * smoothstep(0.002, 0.0095, abs(p.x)));
	}
	if (part != 1) return p;
	float s = p.x / f_smile.z;
	float under = 1.35 + f_smile.y + mix(0.0014, f_smile.w * s * s, joy) - p.y;   // how far below the line between the lips
	if (under < 0.0) return p;
	return p - vec3(0.0, f_smile.x * much * max(1.0 - s * s, 0.0) * (1.0 - smoothstep(0.004, 0.034, under)), 0.0);
}
