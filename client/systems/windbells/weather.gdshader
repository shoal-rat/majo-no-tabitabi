shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform int effect = 0;
uniform float strength = 1.0;
uniform float opening = 0.0;
global uniform vec4 mv_sky;          // x night 0..1
varying vec2 tile;
varying float opacity;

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
		// Wind shears the crest back up the concave face before the beads fall.
		float a = fract(s.x + t * (0.21 + s.z * 0.17));
		float swell = 0.5 + 0.5 * sin(1.75 * t - s.y * 9.0);
		float plume = (20.0 + 62.0 * s.z) * (0.64 + 0.36 * swell);
		pos += vec3(-35.0 + 53.0 * s.y + 13.0 * a, plume * a * (2.26 - 1.64 * a),
			10.0 + 50.0 * a - 43.0 * s.y + 2.5 * sin(i + t * 1.7));
		size = vec2(0.13, 0.47) * (0.7 + s.x);
		if (i < 76.0) {
			size = vec2(6.6, 9.8) * (0.6 + s.x);
		} else if (i < 132.0) {
			size = vec2(0.25 + a * 0.82, 6.3 - a * 2.3);
		}
		opacity = sin(a * 3.14159) * (i < 76.0 ? 0.19 : (i < 132.0 ? 0.52 : 0.98));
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
	if (effect == 1 && UV.x < 132.0) {
		v.x += sin(v.y * 3.6 + TIME * 1.15 + UV.x) * (0.85 - 0.7 * abs(v.x)) * 0.36;
	}
	if (effect == 2) {
		float flow = v.x * 9.0 + TIME * 0.19 + UV.x;
		v.y += sin(flow) * 0.12 + cos(flow * 2.17 + v.y * 3.0) * 0.047;
	}
	float r = dot(v, v);
	float k = 1.0 - smoothstep(0.03, 1.0, r);
	ALBEDO = effect == 2 ? mix(vec3(0.42, 0.67, 0.87), vec3(0.93, 0.97, 1.0), clamp(0.6 + v.y * 0.48 - v.x * 0.18, 0.0, 1.0)) : vec3(0.84, 0.94, 1.0);
	ALBEDO *= mix(vec3(1.0), vec3(0.24, 0.31, 0.46), mv_sky.x);      // (by night it has the Moon's light, not the day's)
	ALPHA = opacity * k * k;
}
