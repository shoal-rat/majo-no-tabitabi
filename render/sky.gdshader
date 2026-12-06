// Sky: port of the web dome (web src/render/skydome.js FRAG_LOW/HIGH + cloudVolume.js traceCloud). The half-res
// pass draws the gradient, haze, glare and the painted cumulus slab (alpha = cloud cover); the full-res pass adds
// the sharp parts (sun disc, eclipse moon + golden ring, stars). Colours arrive pre-mixed from systems/sky (zen, hor,
// fog at the camera, weather and night already applied), like the web's camera palette at veil 0.
shader_type sky;
render_mode use_half_res_pass;

#include "res://render/look.gdshaderinc"
global uniform vec4 mv_moon;          // xyz direction to the Moon (eclipse), w cover of the sun disc 0..1

uniform vec3 zen_col = vec3(0.03, 0.25, 0.6);
uniform vec3 hor_col = vec3(0.25, 0.6, 0.8);
uniform vec3 cloud_lit = vec3(1.25);
uniform vec3 cloud_sh = vec3(0.27, 0.42, 0.64);
uniform vec4 cloud_shape = vec4(0.52, 0.4, 1.0, 0.0);   // threshold, sheet fraction, extinction, billow phase
uniform int cloud_steps = 7;
uniform float sun_vis = 1.0;
uniform vec3 flash = vec3(0.0);
uniform sampler2D noise4 : filter_linear_mipmap, repeat_enable;
uniform sampler3D cloud3d : filter_linear, repeat_enable;

const float CLOUD_DEPTH = 66.0;
const float RS = 0.025;
const float RM = 0.0258;
const vec3 RING_COL = vec3(1.0, 0.527, 0.122);

float ang_to(vec3 a, vec3 b) { return 2.0 * asin(min(length(a - b) * 0.5, 1.0)); }

float cloud_density(vec3 p) {
	float h = (p.y - mv_cloud.y) / CLOUD_DEPTH;
	if (h <= 0.0 || h >= 1.0) return 0.0;
	float weather = mv_cloud_macro(noise4, p.xz);
	vec2 adv = p.xz + mix(mv_cloud_flow.xy, mv_cloud_flow.zw, h * (0.5 + 0.5 * h));
	vec3 v = vec3(adv.x, 125.0 + h * 108.0, adv.y) / 330.0;
	float billow = texture(cloud3d, v + vec3(0.0, cloud_shape.w * 0.3, 0.0)).r;
	float detail = texture(cloud3d, v * 3.13 + vec3(0.17, cloud_shape.w, 0.45)).r;
	float shape_k = mix(0.31, 0.22, cloud_shape.y);
	float ruffle = mix(0.55, 0.26, cloud_shape.y);
	float body = weather - mv_cloud.x + ruffle * (billow - 0.45) + 0.105 * (detail - 0.5);
	float d = smoothstep(-0.022, 0.115, body - shape_k * h * h);
	return d * smoothstep(0.0, 0.15, h) * (1.0 - smoothstep(0.8, 1.0, h)) * cloud_shape.z;
}

vec4 trace_cloud(vec3 cam, vec3 dir, vec3 hor, float jitter) {
	float dy = abs(dir.y) < 0.0001 ? (dir.y < 0.0 ? -0.0001 : 0.0001) : dir.y;
	float first = (mv_cloud.y - cam.y) / dy, last = (mv_cloud.y + CLOUD_DEPTH - cam.y) / dy;
	float lo = max(0.0, min(first, last)), hi = min(3200.0, max(first, last));
	if (hi <= lo) return vec4(0.0);
	vec3 sun = normalize(vec3(mv_sun_dir.x, max(0.18, mv_sun_dir.y), mv_sun_dir.z));
	float glare = pow(max(dot(dir, sun), 0.0), 9.0) * sun_vis;
	float span = hi - lo;
	float grazing = smoothstep(220.0, 540.0, span);
	int samples = int(float(cloud_steps) * (1.0 + 1.4 * grazing) + 0.5);
	float tr = 1.0;
	vec3 acc = vec3(0.0);
	float shadow = 1.0;
	float dark = max(mv_sky.x, mv_sky.w * 0.92);
	for (int i = 0; i < 40; i++) {
		if (i >= samples) break;
		float f = float(i) / float(samples), g = float(i + 1) / float(samples);
		float a = mix(f, f * f, 0.52), b = mix(g, g * g, 0.52);
		float step_len = (b - a) * span;
		float far_filter = smoothstep(8.0, 40.0, step_len);
		float phase = fract(jitter + 0.5 + float(i) * 0.61803399) - 0.5;
		float t = mix(lo, hi, mix(a, b, 0.5 + phase * 0.86 * far_filter));
		vec3 p = cam + dir * t;
		float den = cloud_density(p);
		if (den < 0.008) continue;
		float h = clamp((p.y - mv_cloud.y) / CLOUD_DEPTH, 0.0, 1.0);
		float lit = cloud_density(p + sun * mix(17.0, 28.0, grazing));
		shadow = exp(-(1.45 + 0.95 * grazing) * lit);
		// anime cumulus: bright crowns over grey-blue bellies even when the sun is behind the viewer
		float facing = clamp(0.05 + 0.58 * h + 0.46 * shadow, 0.0, 1.0);
		vec3 pigment = mix(cloud_sh, cloud_lit, smoothstep(0.12, 0.93, facing));
		float grey = mv_sky.z * (1.0 - 0.72 * smoothstep(0.38, 0.92, h) * shadow);
		pigment *= mix(vec3(1.0 + 0.07 * mv_sky.y, 1.0, 1.0 - 0.07 * mv_sky.y), vec3(0.49, 0.56, 0.66), grey);
		pigment += cloud_lit * 0.27 * glare * shadow * (1.0 - den * 0.65) * (1.0 - mv_sky.w);
		pigment *= mix(vec3(1.0), vec3(0.24, 0.31, 0.42), dark);
		pigment = mix(pigment, hor, 0.48 * smoothstep(800.0, 3200.0, t));
		float optical = den * step_len * 0.079;
		float opacity = 1.0 - exp(-optical);
		acc += tr * opacity * pigment;
		tr *= 1.0 - opacity;
		if (tr < 0.015) break;
	}
	return vec4(acc, 1.0 - tr);
}

vec3 sky_base(vec3 d) {
	float el = d.y, elp = max(el, 0.0);
	vec3 col = mix(zen_col, hor_col, pow(1.0 - elp, 3.2));
	if (el < 0.0) col = mix(hor_col, mv_fog_col * 0.85, 1.0 - smoothstep(-0.2, 0.0, el));
	float cs = dot(d, mv_sun_dir);
	col += vec3(1.0, 0.85, 0.65) * (pow(max(cs, 0.0), 24.0) * 0.3 + pow(max(cs, 0.0), 4.0) * 0.07) * sun_vis * (1.0 - mv_sky.x);
	// low sun: a warm glow on its side of the horizon
	float wH = exp(-elp * 9.0);
	col += vec3(1.0, 0.62, 0.3) * mv_sky.y * 0.35 * pow(max(cs, 0.0), 4.0) * (0.4 + 0.6 * wH) * (1.0 - mv_sky.x);
	return col;
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}
float stars(vec3 d, float scale, float density, float t) {
	vec3 p = d * scale;
	vec3 ci = floor(p);
	vec3 h = hash33(ci);
	if (h.z > density) return 0.0;
	vec3 c = normalize(ci + 0.2 + 0.6 * h) * scale;
	float r = length(p - c);
	float size = 0.035 + 0.06 * h.x;
	float tw = 0.75 + 0.25 * sin(t * (1.0 + 3.0 * h.y) + h.x * 40.0);
	return smoothstep(size, 0.0, r) * (0.25 + 1.6 * h.y * h.y) * tw;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float el = d.y, elp = max(el, 0.0);
	if (AT_CUBEMAP_PASS) {
		COLOR = sky_base(d);
	} else if (AT_HALF_RES_PASS) {
		vec3 col = sky_base(d);
		float aS = ang_to(d, mv_sun_dir);
		// the sun wheel's wide pale halo with a faint prism edge
		float sunK = sun_vis * (1.0 - mv_sky.x);
		float hr = (aS - 0.36) / 0.016;
		col += (vec3(1.0, 0.72, 0.55) * exp(-hr * hr) + vec3(0.55, 0.7, 1.0) * exp(-(hr - 1.4) * (hr - 1.4))) * 0.05 * sunK * smoothstep(-0.05, 0.1, el);
		float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
		vec4 cl = trace_cloud(POSITION, d, hor_col, jitter);
		col = col * (1.0 - cl.a) + cl.rgb;
		// horizon haze: the far air thickens into the land's fog colour
		col = mix(col, mv_fog_col * 1.04, exp(-elp * 16.0) * 0.45 * smoothstep(-0.05, 0.01, el));
		float glare = (exp(-max(aS - RS, 0.0) * 70.0) * 0.7 + exp(-aS * 14.0) * 0.1) * sun_vis * sun_vis * (1.0 - mv_sky.x);
		col += glare * vec3(1.0, 0.86, 0.66) * 1.4 * (1.0 - 0.6 * cl.a);
		COLOR = col;
		ALPHA = cl.a;
	} else {
		vec3 col = HALF_RES_COLOR.rgb;
		float cloud = HALF_RES_COLOR.a;
		float aS = ang_to(d, mv_sun_dir);
		vec3 md = normalize(mv_moon.xyz);
		float aM = ang_to(d, md);
		float in_moon = (1.0 - smoothstep(RM - 0.0015, RM + 0.0015, aM)) * step(0.001, mv_moon.w + 0.001) * step(-0.5, mv_moon.y);
		// sun disc (hidden by the Moon where they overlap)
		float disc = 1.0 - smoothstep(RS - 0.0015, RS + 0.0015, aS);
		col += vec3(1.0, 0.93, 0.8) * 9.0 * disc * (1.0 - in_moon) * (1.0 - mv_sky.x) * smoothstep(-0.03, 0.01, el) * (1.0 - cloud);
		// eclipse: dark Moon disc, corona and the golden ring when the Sun is nearly covered
		float ringK = smoothstep(0.86, 0.995, mv_moon.w);
		float outside = max(aM - RM, 0.0);
		col += mix(RING_COL * 1.1, vec3(0.8, 0.86, 1.0), smoothstep(0.0, RM * 1.5, outside)) * (exp(-outside / (RM * 0.5)) + exp(-outside / (RM * 1.6)) * 0.35) * (1.0 - in_moon) * ringK * 0.7;
		col += RING_COL * exp(-outside / 0.01) * 0.6 * ringK * (1.0 - in_moon) * 4.0;
		col = mix(col, vec3(0.012, 0.014, 0.02), in_moon * step(0.02, mv_moon.w));
		// stars by night
		float nightK = smoothstep(0.55, 0.95, max(mv_sky.x, mv_sky.w * 0.85)) * smoothstep(-0.05, 0.12, el);
		if (nightK > 0.001) {
			float s = stars(d, 220.0, 0.16, mv_look.w) + stars(d, 520.0, 0.1, mv_look.w) * 0.6;
			col += vec3(0.85, 0.9, 1.0) * s * nightK * (1.0 - cloud) * 1.6;
		}
		COLOR = col + flash;
	}
}
