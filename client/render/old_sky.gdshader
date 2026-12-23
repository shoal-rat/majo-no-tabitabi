shader_type spatial;
// A small round water that still holds yesterday's sky (systems/regions/places/old_sky.gd): at noon the stars, at night
// a blue day with clouds. Drawn by the direction the still surface would throw the eye's ray; the bed shows at the rim.
render_mode unshaded, depth_draw_opaque, cull_back, shadows_disabled;
#include "res://render/look.gdshaderinc"

uniform float radius = 2.4;
uniform vec4 rings = vec4(0.0, 0.0, -100.0, 0.0);    // a pebble or a finger: x, z from the middle (m), when (mv_wind.w), how strong
uniform vec3 stone_col : source_color = vec3(0.50, 0.46, 0.42);
varying vec3 world_pos;
varying vec2 at;

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float value(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 4; i++) { s += a * value(p); p = p * 2.07 + vec2(3.1, 7.7); a *= 0.5; }
	return s;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at = VERTEX.xz;
}

// the vault laid flat, turning slowly
vec2 vault(vec3 d) {
	float t = mv_wind.w * 0.0016;
	return mat2(vec2(cos(t), sin(t)), vec2(-sin(t), cos(t))) * (d.xz / (0.35 + clamp(d.y, 0.0, 1.0)));
}

// px: from the vault to pixels, so that a star is round whatever the angle
vec3 night(vec3 d, vec2 p, mat2 px, float dot_px) {
	float up = clamp(d.y, 0.0, 1.0);
	vec3 c = mix(vec3(0.026, 0.050, 0.140), vec3(0.004, 0.009, 0.042), smoothstep(0.0, 0.85, up));
	float along = p.x * 0.74 + p.y * 0.67;
	float across = -p.x * 0.67 + p.y * 0.74 + 0.10 * sin(along * 2.1);
	float veil = fbm(p * 3.4 + 5.0);
	float way = exp(-across * across * 9.0) * (0.35 + 0.95 * veil) * (1.0 - 0.55 * smoothstep(0.50, 0.72, fbm(p * 5.1 + 21.0)));
	c += way * mix(vec3(0.12, 0.17, 0.36), vec3(0.46, 0.33, 0.44), smoothstep(0.45, 0.75, veil)) * 0.85;
	for (int k = 0; k < 3; k++) {                                  // three sizes of stars
		float n = k == 0 ? 13.0 : (k == 1 ? 27.0 : 52.0);
		vec2 g = p * n + float(k) * 19.0, i = floor(g), f = fract(g) - 0.5;
		float r = h2(i);
		vec2 o = (vec2(h2(i + 7.0), h2(i + 13.0)) - 0.5) * 0.7;
		float wide = (k == 0 ? 1.55 : (k == 1 ? 1.0 : 0.75)) * (0.8 + 0.5 * h2(i + 29.0)) * dot_px;
		float s = (1.0 - smoothstep(wide * 0.45, wide * 1.25, length(px * ((f - o) / n)))) * step(k == 0 ? 0.86 : 0.66 - 0.30 * way, r);
		float blink = 0.72 + 0.28 * sin(mv_wind.w * (1.5 + 3.0 * r) + r * 60.0);
		c += s * blink * (k == 0 ? 2.6 : (k == 1 ? 1.1 : 0.5)) * mix(vec3(0.72, 0.84, 1.0), vec3(1.0, 0.86, 0.66), step(0.93, r));
	}
	vec2 m = p - vec2(0.42, -0.30);                                // a thin moon
	float disc = 1.0 - smoothstep(0.093, 0.099, length(m));
	float bite = 1.0 - smoothstep(0.088, 0.100, length(m - vec2(0.042, 0.018)));
	c = mix(c, vec3(1.35, 1.25, 1.02), disc * (1.0 - bite));
	c += vec3(0.30, 0.34, 0.42) * exp(-dot(m, m) * 22.0) * 0.55;
	return c;
}

vec3 day(vec3 d) {
	float up = clamp(d.y, 0.0, 1.0);
	vec3 c = mix(vec3(0.62, 0.84, 0.98), vec3(0.13, 0.40, 0.84), smoothstep(0.0, 0.75, up));
	vec2 p = d.xz / (0.30 + up) * 1.5 + vec2(mv_wind.w * 0.010, mv_wind.w * 0.004);
	float n = fbm(p * 1.7);
	float cloud = smoothstep(0.50, 0.62, n);
	float lit = smoothstep(-0.04, 0.10, n - fbm(p * 1.7 + vec2(0.16, -0.12)));
	c = mix(c, mix(vec3(0.72, 0.80, 0.95), vec3(1.06, 1.03, 0.98), lit), cloud * 0.95);
	return c;
}

void fragment() {
	float r = length(at) / radius;
	vec3 eye = normalize(CAMERA_POSITION_WORLD - world_pos);
	float t = mv_wind.w;
	vec2 n = vec2(value(world_pos.xz * 1.7 + t * 0.21) - 0.5, value(world_pos.xz * 1.7 + 31.0 - t * 0.17) - 0.5) * 0.030;
	float age = t - rings.z;                                       // the rings of what was dropped in
	if (age >= 0.0 && age < 7.0) {
		vec2 q = at - rings.xy;
		float l = length(q) + 1e-3;
		float w = sin(l * 11.0 - age * 9.0) * exp(-1.1 * abs(l - age * 0.82)) * exp(-age * 0.45) * rings.w;
		n += q / l * w * 0.10;
	}
	vec3 nn = normalize(vec3(n.x, 1.0, n.y));
	vec3 d = reflect(-eye, nn);
	d.y = abs(d.y);
	vec2 flat_ = vault(d), jx = dFdx(flat_), jy = dFdy(flat_);
	float det = jx.x * jy.y - jx.y * jy.x;
	det = abs(det) < 1e-12 ? 1e-12 : det;
	mat2 px = mat2(vec2(jy.y, -jx.y), vec2(-jy.x, jx.x)) * (1.0 / det);
	float gone = smoothstep(0.30, 0.70, mv_sky.x);                 // how much of a night it is here
	vec3 other = mix(night(d, flat_, px, VIEWPORT_SIZE.y / 900.0), day(d), gone);
	float look = pow(1.0 - clamp(dot(eye, nn), 0.0, 1.0), 4.0);
	vec3 bed = stone_col * (mv_hemi_sky * 0.20 + mv_sun_col * 0.10 * mv_light.y) * (0.75 + 0.5 * value(world_pos.xz * 5.0));
	float shore = smoothstep(0.80, 1.0, r + 0.05 * (value(world_pos.xz * 3.0) - 0.5));
	vec3 c = mix(other, bed, shore * (0.72 - 0.5 * look));
	c += mix(vec3(0.20, 0.34, 0.72), vec3(1.0, 0.92, 0.70), gone) * exp(-pow((r - 0.97) * 24.0, 2.0)) * mix(0.16, 0.42, gone);      // a thin bright hem
	ALBEDO = mv_surface_out(c * mix(1.0, 0.85, look));
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = mix(ALBEDO, mv_surface_out(FOG.rgb), FOG.a);
	FOG = vec4(0.0);
#endif
}
