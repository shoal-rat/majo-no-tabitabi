shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform int effect = 0;
uniform float strength = 1.0;
uniform float opening = 0.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
global uniform vec4 mv_sky;          // x night 0..1
varying vec2 tile;
varying float opacity;
varying float kind;                  // effect 1: 0 a bead, 1 a fan of spray, 2 a veil
varying float seed;

const vec3 LEE = vec3(0.45, 0.0, 0.89);          // over the lake into the rock

// The waterline of the cliff over the lake, seen from the node (trails.gd LAKE_SPRAY).
float cliff_foot(float x) {
	return 36.0 - 0.62 * (x + 30.0) + 0.0018 * (x + 30.0) * (x + 30.0);
}

void vertex() {
	float t = TIME;
	float i = UV.x;
	vec3 s = fract(vec3(i * 0.61803, i * 0.75488, i * 0.56984));
	float f = float(VERTEX_ID % 4);
	tile = vec2((f == 1.0 || f == 2.0) ? 1.0 : -1.0, UV.y * 2.0 - 1.0);
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec2 size = vec2(0.0);
	if (effect == 0) {
		// Local storm. Keep the pattern anchored in world space while following the rider.
		vec3 cell = vec3(32.0, 17.0, 32.0);
		vec3 v = vec3(8.7, -3.1, 2.4) * t + sin(t * 1.7 + i);
		vec3 offset = (fract(s + (v - pos) / cell) - 0.5) * cell;
		pos += offset;
		size = vec2(0.105, 0.047) * (0.53 + s.y);
		opacity = strength * (1.0 - smoothstep(9.0, 15.0, length(offset)));
		if (i < 38.0) {
			float a = i * 2.4 + t * 0.084;
			pos = MODEL_MATRIX[3].xyz + vec3(sin(a) * 28.0, -11.0 + s.z * 28.0, cos(a) * 28.0);
			size = vec2(34.0, 23.0);
			opacity = 0.245 * strength;
		}
	} else if (effect == 1) {
		// The sealed wind drives the lake against the foot of the cliff: fans of spray along the waterline, up in a breath and
		// slowly down again, thin veils it blows on up the rock, beads that fall back.
		float x = -44.0 + 112.0 * (i < 16.0 ? (i + 0.7 * s.y) / 16.0 : s.y);
		float gust = 0.72 + 0.28 * sin(t * 0.43 - x * 0.045);
		float p = fract(s.x + t * (0.15 + 0.07 * s.z));
		pos += vec3(x, 0.0, cliff_foot(x));
		if (i < 16.0) {
			float tall = (8.0 + 9.0 * s.z) * gust * smoothstep(0.0, 0.2, p) * (1.0 - 0.55 * smoothstep(0.3, 1.0, p));
			size = vec2(2.6 + 0.42 * tall, 0.5 * tall);
			pos += LEE * (0.1 * tall - 1.6) + vec3(0.0, size.y - 0.5, 0.0);
			opacity = 0.85 * smoothstep(0.0, 0.08, p) * (1.0 - smoothstep(0.34, 0.96, p));
			kind = 1.0;
		} else if (i < 46.0) {
			float up = 1.5 + 17.0 * p * gust;
			size = vec2(8.0 + 7.0 * p, 3.6 + 4.6 * p) * (0.8 + 0.5 * s.z);
			pos += LEE * (0.38 * up - 3.0) + vec3(0.0, up, 0.0);
			opacity = 0.22 * sin(p * 3.14159) * (1.0 - 0.55 * p);
			kind = 2.0;
		} else {
			float climb = 8.0 + 7.0 * s.z, q = fract(s.x + t * 4.9 / climb), sec = q * climb / 4.9;
			pos += LEE * (-1.2 - 2.6 * q) + vec3(2.0 * sin(i) * q, (climb - 4.9 * sec) * sec, 0.0);
			size = vec2(0.07, 0.07 + 0.012 * abs(climb - 9.8 * sec));
			opacity = 0.85 * smoothstep(0.0, 0.06, q) * (1.0 - smoothstep(0.9, 1.0, q));
			kind = 0.0;
		}
		opacity *= strength;
		seed = s.y * 7.0 + floor(s.x + t * (0.15 + 0.07 * s.z)) * 0.37;
	} else {
		// Staggered banks move apart sideways and settle down to the sea.
		float k = smoothstep(0.0, 1.0, opening);
		float flank = s.y > 0.5 ? 1.0 : -1.0;
		vec2 shore = normalize(CAMERA_POSITION_WORLD.xz - pos.xz + vec2(0.0001, 0.0));
		vec2 across = vec2(-shore.y, shore.x);
		pos.xz += across * ((s.y - 0.5) * 174.0 + flank * 137.0 * k + sin(i + t * 0.19) * 6.0);
		pos.xz += shore * (12.0 + s.x * 32.0);
		pos.y += (10.0 + 21.0 * s.z) * (1.0 - k);
		size = vec2(76.0 + s.x * 26.0, 34.0 + 12.0 * s.y - 25.0 * k);
		opacity = 0.76 * (1.0 - k) * smoothstep(46.0, 139.0, distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz));
	}
	VERTEX = (VIEW_MATRIX * vec4(pos, 1.0)).xyz + vec3(tile * size, 0.0);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 v = tile;
	if (effect == 2) {
		float flow = v.x * 9.0 + TIME * 0.19 + UV.x;
		v.y += sin(flow) * 0.12 + cos(flow * 2.17 + v.y * 3.0) * 0.047;
	}
	float r = dot(v, v);
	float k = 1.0 - smoothstep(0.03, 1.0, r);
	if (effect == 1 && kind > 0.5) {
		float y = 0.5 + 0.5 * v.y;
		if (kind < 1.5) {               // hairs from one foot, each as high as it was thrown
			float hair = v.x / (0.30 + 0.62 * y);
			float thrown = clamp((texture(look_noise, vec2(hair * 0.13 + seed, seed)).r - 0.3) / 0.4, 0.0, 1.0);
			float strand = texture(look_noise, vec2(hair * 0.41 + seed, y * 0.23 - TIME * 0.31)).g;
			k = (1.0 - smoothstep(0.42, 1.0, abs(hair))) * (1.0 - smoothstep(0.10 + 0.62 * thrown, 0.34 + 0.66 * thrown, y));
			k *= mix(0.45 + 0.55 * smoothstep(0.38, 0.62, strand), 1.0, 1.0 - smoothstep(0.0, 0.3, y));
		} else {
			float torn = texture(look_noise, v * vec2(0.11, 0.07) + vec2(seed, -TIME * 0.05)).b;
			k *= 0.30 + 0.70 * smoothstep(0.24, 0.80, torn + 0.2 * k);
		}
	}
	ALBEDO = effect == 2 ? mix(vec3(0.42, 0.67, 0.87), vec3(0.93, 0.97, 1.0), clamp(0.6 + v.y * 0.48 - v.x * 0.18, 0.0, 1.0)) : vec3(0.84, 0.94, 1.0);
	ALBEDO *= mix(vec3(1.0), vec3(0.24, 0.31, 0.46), mv_sky.x);      // (by night it has the Moon's light, not the day's)
	ALPHA = opacity * k * k;
}
