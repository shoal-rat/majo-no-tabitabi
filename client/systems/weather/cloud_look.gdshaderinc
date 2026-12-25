// The clouds' picture (cloud_view.gdshader) turned into colour, at the full resolution of whoever draws it: the dome
// (render/sky.gdshader) and the clouds in front of the land (cloud_veil.gdshader). Needs render/look.gdshaderinc.

// The picture stores a distance (m) so that half floats and bytes both keep it to a few percent, 0 .. 1.
float cloud_code(float m) { return log2(1.0 + m / 50.0) / 8.0; }
float cloud_metres(float code) { return (exp2(code * 8.0) - 1.0) * 50.0; }
const float FOG_M = 38.0;   // how far one sees inside a cloud
const float CLOUD_WHITE = 5.9;   // the brightest a cloud gets: under the day's bloom (systems/sky _look)

uniform sampler2D cloud_view : filter_linear, repeat_disable, hint_default_transparent;     // the picture; where it is
uniform sampler2D cloud_view_b : filter_linear, repeat_disable, hint_default_transparent;   // built up over time, two in turn
uniform vec3 cloud_lit = vec3(4.4, 4.2, 3.6);        // the sunlit crown
uniform vec3 cloud_mid = vec3(1.5, 1.95, 2.85);      // the turn from light to shade
uniform vec3 cloud_sh = vec3(0.47, 0.66, 1.14);      // its shade under the open sky
uniform vec3 cloud_belly = vec3(0.24, 0.35, 0.68);   // the flat foot
uniform vec3 cloud_rim = vec3(3.2, 2.6, 1.9);        // light coming through a thin edge toward the sun

// tone: light, sky, distance code as the picture holds them (not premultiplied); air = the dome behind (mv_dome)
vec3 cloud_colour(vec3 tone, vec3 air) {
	float sun = tone.x * 2.0;
	vec3 c = mix(cloud_belly, cloud_sh, tone.y);
	c = mix(c, cloud_mid, smoothstep(0.04, 0.56, sun));
	c = mix(c, cloud_lit, smoothstep(0.50, 1.06, sun));
	c = min(c + cloud_rim * (max(sun - 1.0, 0.0) * 0.6), vec3(CLOUD_WHITE));
	return mix(c, air, 1.0 - exp(-pow(cloud_metres(tone.z) / mix(9500.0, 4500.0, mv_sky.z), 1.5 + 0.7 * mv_sky.z)));   // a wet day's air is thicker
}

// The clouds at a point of the screen: their tone (for cloud_colour) and cover; at = how far off (m).
vec4 cloud_seen(vec2 uv, out float at) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 g = textureLod(cloud_view, uv, 0.0);
#else
	vec4 g = mv_cloud_flow.z > 0.5 ? textureLod(cloud_view_b, uv, 0.0) : textureLod(cloud_view, uv, 0.0);
#endif
	at = 1e6;
	float cover = smoothstep(0.18, 0.82, g.a);   // a crown's outline, four of the picture's pixels wide, in two of the screen's
	if (cover < 0.002) return vec4(0.0);
	g.rgb /= max(g.a, 1e-3);
	at = cloud_metres(g.b);
	return vec4(g.rgb, cover);
}

// The giants' cylinder: its radius round the middle of the world, the height it shows, their foot (m) and their scale.
const float BANK_R = 9000.0, BANK_TOP = 3700.0, BANK_Y = 420.0, BANK_SCALE = 4.5;
uniform sampler2D cloud_banks : filter_linear, repeat_disable, hint_default_transparent;
uniform float bank_k = 1.0;   // how much of them shows

// the giants in a direction: tone and cover, like cloud_seen
vec4 banks_seen(vec3 eye, vec3 dir) {
	// from inside the cylinder to its wall
	float a = dot(dir.xz, dir.xz), b = dot(eye.xz, dir.xz), c = dot(eye.xz, eye.xz) - BANK_R * BANK_R;
	float t = (sqrt(max(b * b - a * c, 0.0)) - b) / max(a, 1e-4);
	vec3 p = eye + dir * t;
	float v = 1.0 - p.y / BANK_TOP;
	if (v <= 0.0 || v >= 1.0 || bank_k <= 0.0) return vec4(0.0);
	vec4 g = textureLod(cloud_banks, vec2(fract(atan(p.z, p.x) / TAU), v), 0.0);
	if (g.a < 0.004) return vec4(0.0);
	return vec4(g.rgb / g.a, smoothstep(0.18, 0.82, g.a) * smoothstep(0.0, 0.03, v) * bank_k);
}

// The rainbow after a shower: drops send the light back 40 (violet) to 42.5 degrees (red) round the point opposite the
// sun, and in a fainter second bow the other way round at 50.5 to 53.5; the air is paler inside the first and darker
// between the two. Returns what it adds, and in a how far it dims what stands behind.
uniform float bow = 0.0;
vec3 bow_bands(float t) {   // t: 0 the violet edge .. 1 the red; blue and violet stand on a pale ground, or a blue sky swallows them
	vec3 x = (vec3(t) - vec3(0.80, 0.55, 0.22)) / vec3(0.28, 0.22, 0.20);
	vec3 c = exp(-x * x);
	c.r += 0.34 * exp(-pow((t - 0.08) / 0.17, 2.0));
	return c + 0.22 * exp(-pow((t - 0.22) / 0.26, 2.0));
}
vec4 rainbow(vec3 dir) {
	float c = -dot(dir, mv_sun_dir);
	if (bow <= 0.001 || c < 0.585 || c > 0.94) return vec4(0.0);
	float a = degrees(acos(c));
	vec3 light = bow_bands((a - 39.5) / 3.4) + 0.16 * bow_bands((54.0 - a) / 4.0) + 0.10 * smoothstep(24.0, 40.0, a) * (1.0 - smoothstep(40.2, 41.6, a));
	float dim = 0.72 * exp(-pow((a - 42.0) / 1.05, 2.0)) + 0.16 * exp(-pow((a - 52.0) / 1.6, 2.0)) + 0.09 * smoothstep(41.5, 44.0, a) * (1.0 - smoothstep(48.0, 51.0, a));
	return vec4(light * mv_sun_col * 0.135, dim) * bow;
}
const vec3 BOW_DIM = vec3(0.25, 0.35, 1.0);   // of the dimming: blue most of all, or yellow turns white on a clear sky
