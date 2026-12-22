// The sky (docs/systems/sky.md). The half-resolution pass draws the clouds alone, premultiplied (alpha = cover); the
// full-resolution pass draws the dome (mv_dome, render/look.gdshaderinc), the sun, the eclipse's Moon and golden ring, the
// night Moon and the stars, and lays the clouds over them. The colours arrive ready from systems/sky/sky.gd.
// mv_moon.xyz is the Moon's direction, mv_moon_k() how much of the night Moon is out.
shader_type sky;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
render_mode use_half_res_pass;
#endif

#include "res://render/look.gdshaderinc"

uniform float sun_vis = 1.0;
uniform vec3 flash = vec3(0.0);
uniform sampler2D noise4 : filter_linear_mipmap, repeat_enable;
// systems/weather sets it while the clouds over the land (cloud_veil.gdshader) take every downward ray (the camera in or
// over the deck). A narrow band shares the same optical depth between both passes.
uniform bool veil_below = false;
#include "res://systems/weather/cloud_density.gdshaderinc"
#include "res://systems/weather/cloud_trace.gdshaderinc"
const float RS = 0.025;
const float RM = 0.0258;
const vec3 RING_COL = vec3(1.0, 0.527, 0.122);
const float MOON_R = 0.021;                       // the night Moon's angular radius (rad): ~2.4° across, stylised
const float MOON_PHASE = 0.8;                     // rad between full and its light: a fixed gibbous (~85 % lit)
const vec3 MOON_GLOW = vec3(0.74, 0.82, 1.0);     // halo and silver-lining tint

float ang_to(vec3 a, vec3 b) { return 2.0 * asin(min(length(a - b) * 0.5, 1.0)); }

vec3 sky_base(vec3 d) {
	vec3 col = mv_dome(d);
	col *= mix(0.8, 1.0, smoothstep(-0.2, 0.0, d.y));
	// the sun's own glow in the air round it, warmer and wider as it sinks
	float cs = max(dot(d, mv_sun_dir), 0.0), low = mv_eve_sun.w;
	float up = (1.0 - smoothstep(0.35, 0.95, mv_sky.x)) * sun_vis * (1.0 - 0.8 * mv_sky.z);
	float c4 = cs * cs * cs * cs, c24 = c4 * c4 * c4 * c4 * c4 * c4;
	col += mix(vec3(1.0, 0.85, 0.65), vec3(1.0, 0.62, 0.26), low) * (c24 * 0.3 + c4 * 0.07) * up;
	if (low > 0.0) col += vec3(1.0, 0.52, 0.16) * low * up * c24 * c24 * c24 * c24 * 0.9 * exp(-max(d.y, 0.0) * 5.0);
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

// The Moon's face at view direction d (nd = its centre): sphere-shaded gibbous (light MOON_PHASE off full, from the
// sun's side of the disc), seven soft maria and a bright crater fixed to the horizon's up, a faint limb darkening.
vec3 moon_disc(vec3 d, vec3 nd) {
	vec3 right = normalize(cross(nd, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(right, nd);
	vec2 o = vec2(dot(d - nd, right), dot(d - nd, up)) / MOON_R;
	float r = length(o);
	float mask = 1.0 - smoothstep(0.95, 1.03, r);
	if (mask <= 0.0) return vec3(0.0);
	float z = sqrt(max(1.0 - r * r, 0.0));
	vec3 n = right * o.x + up * o.y - nd * z;
	vec3 ts = mv_sun_dir - nd * dot(mv_sun_dir, nd);
	vec3 t = dot(ts, ts) > 1e-6 ? normalize(ts) : -up;
	vec3 L = -nd * cos(MOON_PHASE) + t * sin(MOON_PHASE);
	float lit = smoothstep(-0.05, 0.12, dot(n, L));
	float wob = texture(noise4, o * 0.55 + 0.37).r + 0.5 * texture(noise4, o * 1.3 + 0.11).b - 0.75;
	// each mare a soft pool (dark at its heart, fading out to its ragged rim); pools merge like the real near side
	float keep = 1.0;
	keep *= 1.0 - smoothstep(0.34, 0.08, length(o - vec2(-0.28, 0.38)) + wob * 0.30);   // Imbrium
	keep *= 1.0 - smoothstep(0.22, 0.05, length(o - vec2(0.17, 0.40)) + wob * 0.22);    // Serenitatis
	keep *= 1.0 - smoothstep(0.26, 0.06, length(o - vec2(0.31, 0.08)) + wob * 0.26);    // Tranquillitatis
	keep *= 1.0 - smoothstep(0.14, 0.03, length(o - vec2(0.68, 0.30)) + wob * 0.10);    // Crisium
	keep *= 1.0 - smoothstep(0.44, 0.10, length((o - vec2(-0.56, -0.02)) * vec2(1.0, 0.7)) + wob * 0.34);  // Procellarum
	keep *= 1.0 - smoothstep(0.21, 0.04, length(o - vec2(-0.12, -0.34)) + wob * 0.20);  // Nubium
	keep *= 1.0 - smoothstep(0.17, 0.04, length(o - vec2(0.52, -0.14)) + wob * 0.16);   // Fecunditatis
	float m = 1.0 - keep;
	float fine = texture(noise4, o * 1.7 + 0.61).g;
	float albedo = mix(1.0, 0.6, m) * (0.9 + 0.18 * fine);
	albedo += 0.35 * (1.0 - smoothstep(0.02, 0.06, length(o - vec2(-0.12, -0.70))));  // Tycho
	float limb = 0.82 + 0.18 * z;
	return vec3(1.0, 0.97, 0.9) * 1.25 * albedo * limb * (lit + 0.03) * mask;
}

// The clouds alone, premultiplied (the half-resolution pass; inline on the Compatibility renderer, which has none).
vec4 clouds(vec3 cam, vec3 d, float px) {
	float share = veil_below ? smoothstep(-0.02, 0.02, d.y) : 1.0;
	if (share <= 0.0) return vec4(0.0);
	float dy = abs(d.y) < 0.0001 ? (d.y < 0.0 ? -0.0001 : 0.0001) : d.y;
	float a = (mv_cloud.y - cam.y) / dy, b = (mv_cloud.y + mv_cloud_depth - cam.y) / dy;
	float lo = max(0.0, min(a, b)), hi = min(CLOUD_FAR, max(a, b));
	if (hi <= lo) return vec4(0.0);
	return mv_cloud_share(cloud_trace(cam, d, lo, hi, px), share);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float px = length(dFdx(d)), el = d.y;
	if (AT_CUBEMAP_PASS) {
		COLOR = mv_surface_out(sky_base(d));
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	} else if (AT_HALF_RES_PASS) {
		vec4 cl = clouds(POSITION, d, px);
		COLOR = cl.rgb;
		ALPHA = cl.a;
#endif
	} else {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec4 cl = clouds(POSITION, d, px);
		float cloud = cl.a;
#else
		vec4 cl = HALF_RES_COLOR;
		// the outlines come back up from half resolution: a ramp four pixels wide is drawn in one and a half
		float cloud = smoothstep(0.24, 0.76, cl.a);
#endif
		vec3 col = sky_base(d);
		float cs = dot(d, mv_sun_dir), aS = 1.0, in_moon = 0.0;
		bool by_sun = cs > 0.85 && mv_sky.x < 1.0;   // what is drawn round the sun ends within 30 degrees of it
		if (by_sun) aS = ang_to(d, mv_sun_dir);
		vec3 md = normalize(mv_moon.xyz);
		float mk = mv_moon_k(), aM = 4.0;
		if (mk > 0.0 || mv_moon.w > 0.0) {
			aM = ang_to(d, md);
			in_moon = mv_moon.w > 0.0 ? 1.0 - smoothstep(RM - 0.0015, RM + 0.0015, aM) : 0.0;
		}
		// the sun's disc, hidden by the Moon where they overlap
		if (by_sun) col += vec3(1.0, 0.93, 0.8) * 9.0 * (1.0 - smoothstep(RS - 0.0015, RS + 0.0015, aS)) * (1.0 - in_moon) * (1.0 - mv_sky.x) * smoothstep(-0.03, 0.01, el);
		// eclipse: dark Moon disc, corona and the golden ring when the Sun is nearly covered
		if (mv_moon.w > 0.0) {
			float ring_k = smoothstep(0.86, 0.995, mv_moon.w), outside = max(aM - RM, 0.0);
			col += mix(RING_COL * 1.1, vec3(0.8, 0.86, 1.0), smoothstep(0.0, RM * 1.5, outside)) * (exp(-outside / (RM * 0.5)) + exp(-outside / (RM * 1.6)) * 0.35) * (1.0 - in_moon) * ring_k * 0.7;
			col += RING_COL * exp(-outside / 0.01) * 0.6 * ring_k * (1.0 - in_moon) * 4.0;
			col = mix(col, vec3(0.012, 0.014, 0.02), in_moon * step(0.02, mv_moon.w));
		}
		// the night Moon: a gibbous lit from the sun's side, soft maria, behind the clouds
		if (mk > 0.0) {
			col += MOON_GLOW * exp(-aM / 0.30) * 0.035 * mk;
			if (aM < MOON_R * 1.3) col += moon_disc(d, md) * mk;
		}
		// stars by night (fewer in the Moon's light, hardly any beside it)
		float night = smoothstep(0.55, 0.95, max(mv_sky.x, mv_sky.w * 0.85));
		if (night > 0.0 && cloud < 1.0 && el > -0.05) {
			float s = stars(d, 220.0, 0.16, mv_look.w) + stars(d, 520.0, 0.1, mv_look.w) * 0.6;
			col += vec3(0.85, 0.9, 1.0) * s * 1.6 * night * smoothstep(-0.05, 0.12, el) * (1.0 - 0.25 * mk) * (1.0 - 0.92 * mk * exp(-aM / 0.22));
		}
		col = mix(col, cl.rgb / max(cl.a, 1e-3), cloud);
		if (mk > 0.0) col += MOON_GLOW * (exp(-max(aM - MOON_R, 0.0) / 0.022) * 0.22 + exp(-max(aM - MOON_R, 0.0) / 0.09) * 0.06) * mk * (1.0 - 0.7 * cloud) * smoothstep(-0.03, 0.05, el);
		if (by_sun) {
			float glare = exp(-max(aS - RS, 0.0) * 70.0) * 0.7 * (1.0 - cloud) + exp(-aS * 14.0) * 0.1 * (1.0 - 0.6 * cloud);
			col += vec3(1.4, 1.2, 0.92) * glare * sun_vis * sun_vis * (1.0 - mv_sky.x);
		}
		COLOR = mv_surface_out(col + flash);
	}
}
