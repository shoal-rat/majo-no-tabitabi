// Sea / lake surface: port of the web water look (web src/world/water/glsl.js): body colour by depth (shallow /
// mid / deep, blended sun / dusk / night), optical path alpha, shore lip + swash foam lines, broom / swim wake foam
// from a trail of points (systems/water wake()), fresnel reflection of the analytic sky + the sun path glint,
// refraction of the bed from the screen (med and up), rain rings in showers and the eclipse ring over the lake (web
// wRainRings / wRingK). Thickness comes from the depth buffer, so any ground works.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"
global uniform vec4 mv_moon;        // xyz direction to the Moon (eclipse), w cover of the sun disc 0..1

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 zen_col = vec3(0.03, 0.25, 0.6);
uniform vec3 hor_col = vec3(0.25, 0.6, 0.8);
uniform bool refraction = true;
uniform vec3 land = vec3(1.0, 0.0, 0.0);   // the place's sun / dusk / night weights (web Veil zones wSun/wDusk/wNight)
uniform float calm = 0.0;           // 1 = sheltered lake (smaller waves, fewer swash lines)
uniform vec4 wake[32];              // xyz position, w freshness 0..1 (0 = unused)
uniform int wake_count = 0;

varying vec3 v_wp;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

vec2 wave_grad(vec2 xz, float t) {
	vec2 g = vec2(0.0);
	vec4 a = texture(look_noise, xz / 23.0 + vec2(t * 0.013, t * 0.008));
	vec4 b = texture(look_noise, mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * xz / 9.7 - vec2(t * 0.021, -t * 0.017));
	vec4 c = texture(look_noise, xz / 3.1 + vec2(-t * 0.04, t * 0.031));
	g += (a.rg - 0.5) * 0.9 + (b.gb - 0.5) * 0.6 + (c.ba - 0.5) * 0.35 * (1.0 - calm * 0.6);
	return g * mix(1.0, 0.45, calm);
}

// rain rings (web water/glsl.js wRainRings): two staggered 0.85 m cells of expanding rings, bending the normal
float rain_rings(vec2 p, float t, inout vec2 g) {
	float s = 0.0;
	for (int L = 0; L < 2; L++) {
		vec2 q = p / 0.85 + float(L) * vec2(0.37, 0.71);
		vec2 c = floor(q), f = fract(q);
		float h = fract(sin(dot(c + float(L) * 17.0, vec2(127.1, 311.7))) * 43758.5453), h2 = fract(h * 91.7);
		vec2 dv = f - (vec2(0.3) + 0.4 * vec2(h, h2));
		float ph = fract(t * 1.15 + h * 7.0);
		float d = length(dv), x = (d - ph * 0.3) / 0.022;
		float e = exp(-x * x) * (1.0 - ph);
		g += (dv / max(d, 1e-3)) * (-x * e) * 0.04;
		s += e;
	}
	return s;
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME;
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 view = normalize(v_wp - cam);
	float dist = length(v_wp - cam);
	float far_k = smoothstep(70.0, 360.0, dist);
	vec2 g = wave_grad(v_wp.xz, t) * mix(0.32, 0.08, far_k);
	// showers: rings on the surface near the camera (mv_weather.x, systems/weather)
	float rain_s = 0.0;
	if (mv_weather.x > 0.01 && dist < 50.0) rain_s = rain_rings(v_wp.xz, t, g) * mv_weather.x * (1.0 - smoothstep(25.0, 50.0, dist));
	vec3 nw = normalize(vec3(-g.x, 1.0, -g.y));
	// thickness of water along the ray from the depth buffer
	float zb = texture(depth_tex, SCREEN_UV).r;
	vec4 vb = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zb, 1.0);
	float bed_z = -vb.z / vb.w;
	float surf_z = -VERTEX.z;
	float thick = max(bed_z - surf_z, 0.0);
	float depth = thick * max(0.12, -view.y);   // vertical depth estimate
	float night = land.z, dusk = land.y, sun_w = land.x;
	vec3 shallow = lin(vec3(0.384, 0.910, 0.831)) * sun_w + lin(vec3(0.957, 0.722, 0.565)) * dusk + lin(vec3(0.086, 0.290, 0.384)) * night;
	vec3 mid = lin(vec3(0.102, 0.675, 0.800)) * sun_w + lin(vec3(0.737, 0.455, 0.565)) * dusk + lin(vec3(0.047, 0.173, 0.275)) * night;
	vec3 deep = lin(vec3(0.063, 0.322, 0.557)) * sun_w + lin(vec3(0.333, 0.220, 0.455)) * dusk + lin(vec3(0.016, 0.055, 0.133)) * night;
	float wb1 = texture(look_noise, v_wp.xz / 83.0 + vec2(t * 0.003, t * 0.002)).b;
	vec3 base = mix(shallow, mid, smoothstep(0.3, 3.5, depth));
	base = mix(base, deep, smoothstep(3.0, 14.0, depth + (wb1 - 0.5) * 3.0));
	base *= 0.9 + 0.2 * wb1;
	// optical path: see-through shallows, opaque in the deep and at grazing angles
	float a0 = 1.0 - exp(-thick * mix(0.42, 0.62, night)) * (1.0 - smoothstep(0.0, 1.0, dist / 700.0));
	a0 = clamp(a0 + 0.06, 0.0, 1.0);
	// foam: shore lip, swash lines rolling in, wake trail
	float wn = texture(look_noise, v_wp.xz / 7.0 + vec2(t * 0.02, -t * 0.013)).g;
	float wn2 = texture(look_noise, v_wp.xz / 19.0 - vec2(t * 0.008, 0.0)).r;
	float lip = (1.0 - smoothstep(0.08, 0.24 + wn * 0.3, depth)) * smoothstep(0.0, 0.05, depth);
	float swash = fract(depth * mix(0.75, 1.4, calm) - t * mix(0.3, 0.12, calm) + wn2 * 0.7);
	float line = smoothstep(0.76, 0.86, swash) * (1.0 - smoothstep(0.88, 0.99, swash));
	line *= (1.0 - smoothstep(0.6, 2.4, depth)) * smoothstep(0.3, 0.55, wn + 0.15) * mix(1.0, 0.5, calm);
	float trail = 0.0;
	for (int i = 0; i < 32; i++) {
		if (i >= wake_count) break;
		vec4 w = wake[i];
		float d = length(v_wp.xz - w.xz);
		float r = 0.6 + (1.0 - w.w) * 2.2;
		trail = max(trail, w.w * (1.0 - smoothstep(r * 0.4, r, d + (wn - 0.5) * 0.6)));
	}
	trail *= smoothstep(0.35, 0.65, wn * 0.6 + wn2 * 0.6) * 0.6 + 0.4;
	float foam = clamp(max(max(lip, line), trail), 0.0, 1.0) * (1.0 - smoothstep(250.0, 900.0, dist) * 0.7);
	float core = smoothstep(0.45, 0.7, foam);
	vec3 foam_hi = vec3(1.0) * sun_w + lin(vec3(1.0, 0.902, 0.824)) * dusk + lin(vec3(0.416, 0.604, 0.714)) * night;
	vec3 foam_lo = lin(vec3(0.749, 0.910, 0.941)) * sun_w + lin(vec3(0.910, 0.722, 0.753)) * dusk + lin(vec3(0.180, 0.353, 0.471)) * night;
	float foam_a = smoothstep(0.08, 0.4, foam);
	vec3 body = mix(base, mix(foam_lo, foam_hi, core), foam_a);
	a0 = max(a0, foam_a);
	// reflection: analytic sky (same keys as the dome), sun path glint
	float cs = clamp(dot(-view, nw), 0.0, 1.0);
	float F = 0.02 + 0.98 * pow(1.0 - cs, 5.0);
	F = clamp(mix(0.14 + 0.11 * calm, 0.96, F), 0.0, 0.96) * (1.0 - foam_a);
	vec3 R = reflect(view, nw);
	R.y = abs(R.y) + 0.002;
	R = normalize(R);
	vec3 sky = mix(hor_col, zen_col, pow(clamp(R.y, 0.0, 1.0), 0.6));
	sky = mix(sky, mv_fog_col, exp(-R.y * 16.0) * 0.45);
	float glint = pow(max(dot(R, mv_sun_dir), 0.0), 700.0) * 18.0 + pow(max(dot(R, mv_sun_dir), 0.0), 70.0) * 0.6;
	vec3 X = sky * F + mv_sun_col / 3.45 * glint * (1.0 - foam_a) * (1.0 - mv_sky.x) * mv_light.w;
	X += sky * rain_s * 0.25 * (1.0 - foam_a);
	// the eclipse: the golden ring mirrored off a calmer copy of the surface, the lunar disc dimming the sky behind it
	// (web water/glsl.js wRingK; ring radius = the sun's angular radius x 1.02)
	float ring_k = smoothstep(0.86, 0.995, mv_moon.w);
	if (ring_k > 0.001) {
		const float RING_R = 0.0255;
		vec3 nc = normalize(mix(vec3(0.0, 1.0, 0.0), nw, mix(0.22, 0.09, calm)));
		vec3 rc = reflect(view, nc);
		float ang = acos(clamp(dot(rc, mv_sun_dir), -1.0, 1.0));
		float rw = max(0.0035 + dist * 0.000019, fwidth(ang) * 0.85);
		float rx = (ang - RING_R) / rw;
		float ring = exp(-rx * rx) * 3.2 + exp(-max(ang - RING_R, 0.0) / 0.05) * smoothstep(RING_R * 0.6, RING_R, ang) * 0.12;
		float path = pow(max(dot(R, mv_sun_dir), 0.0), 70.0);
		float spark = smoothstep(0.55, 0.9, wn) * (0.6 + 0.4 * sin(t * 3.0 + wn2 * 20.0));
		float halo = exp(-ang / 0.16) * 0.07;
		float lunar = (1.0 - smoothstep(RING_R - rw, RING_R + rw, ang)) * ring_k;
		X *= 1.0 - 0.87 * lunar;
		X += vec3(1.0, 0.527, 0.122) * (ring + path * (0.16 + spark * mix(2.2, 0.6, calm)) * (1.0 - lunar) + halo) * ring_k * (1.0 - foam_a * 0.8);
	}
	// refraction: the bed from the screen, bent by the waves in proportion to the thickness
	vec3 bed = vec3(0.0);
	float bed_k = 0.0;
	if (refraction) {
		vec2 off = (VIEW_MATRIX * vec4(nw, 0.0)).xz * 0.05 / (1.0 + surf_z * 0.03) * smoothstep(0.0, 1.2, thick);
		vec2 su = clamp(SCREEN_UV + off, vec2(0.001), vec2(0.999));
		bed = textureLod(screen_tex, su, 0.0).rgb;
		bed_k = 1.0;
	}
	ALBEDO = body * (1.0 - F);
	EMISSION = X + bed * (1.0 - a0) * (1.0 - F) * bed_k;
	ALPHA = mix(max(1.0 - (1.0 - a0) * (1.0 - F), 0.004), 1.0, bed_k) * smoothstep(0.0, 0.1, depth);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ROUGHNESS = 1.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		DIFFUSE_LIGHT += (LIGHT_COLOR * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * (0.35 + 0.65 * sh) * 0.6 + mv_ambient(nw, sh, 1.0)) / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.4 / PI;
	}
}
