// Sky: port of the web dome (web src/render/skydome.js FRAG_LOW/HIGH + cloudVolume.js traceCloud). The half-res
// pass draws the gradient, haze, glare and the painted cumulus slab (alpha = cloud cover); the full-res pass adds
// the sharp parts (sun disc, eclipse moon + golden ring, the night Moon, stars). Colours arrive pre-mixed from
// systems/sky (zen, hor, fog at the camera, weather and night already applied), like the web's camera palette at veil 0.
// The night Moon (docs/systems/sky.md "The Moon"): mv_moon.xyz is its direction, mv_moon_k() how much of it is out; its
// halo sits in the half-res pass, the disc in the full-res pass behind the clouds, and the clouds take their light
// from its side.
shader_type sky;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
render_mode use_half_res_pass;
#endif

#include "res://render/look.gdshaderinc"

uniform vec3 zen_col = vec3(0.03, 0.25, 0.6);
uniform vec3 hor_col = vec3(0.25, 0.6, 0.8);
uniform vec3 cloud_lit = vec3(1.25);
uniform vec3 cloud_sh = vec3(0.27, 0.42, 0.64);
uniform int cloud_steps = 7;
uniform float sun_vis = 1.0;
uniform vec3 flash = vec3(0.0);
// systems/weather sets it while its deck over the world (cloud_veil.gdshader) draws every downward ray's clouds (the camera
// in or over the deck). A narrow band shares the same optical depth between both passes.
uniform bool veil_below = false;
#include "res://systems/weather/cloud_density.gdshaderinc"
const float RS = 0.025;
const float RM = 0.0258;
const vec3 RING_COL = vec3(1.0, 0.527, 0.122);
const float MOON_R = 0.021;                       // the night Moon's angular radius (rad): ~2.4° across, stylised
const float MOON_PHASE = 0.8;                     // rad between full and its light: a fixed gibbous (~85 % lit)
const vec3 MOON_GLOW = vec3(0.74, 0.82, 1.0);     // halo and silver-lining tint

float ang_to(vec3 a, vec3 b) { return 2.0 * asin(min(length(a - b) * 0.5, 1.0)); }

vec4 trace_cloud(vec3 cam, vec3 dir, vec3 hor) {
	float dy = abs(dir.y) < 0.0001 ? (dir.y < 0.0 ? -0.0001 : 0.0001) : dir.y;
	float first = (mv_cloud.y - cam.y) / dy, last = (mv_cloud.y + CLOUD_DEPTH - cam.y) / dy;
	float lo = max(0.0, min(first, last)), hi = min(3200.0, max(first, last));
	if (hi <= lo) return vec4(0.0);
	// the crowns' light: the sun (held a little over the horizon), by night the Moon when it is up
	float mk = mv_moon_k();
	vec3 sun = normalize(vec3(mv_sun_dir.x, max(0.18, mv_sun_dir.y), mv_sun_dir.z));
	sun = normalize(mix(sun, normalize(vec3(mv_moon.x, max(0.18, mv_moon.y), mv_moon.z)), mk));
	float glare = pow(max(dot(dir, sun), 0.0), 9.0) * sun_vis;
	// thin cloud round the Moon glows silver (forward scatter): a tight core and a wide skirt
	float mc = max(dot(dir, mv_moon.xyz), 0.0);
	float silver = mk * (pow(mc, 900.0) * 2.2 + pow(mc, 60.0) * 0.55 + pow(mc, 8.0) * 0.07);
	float span = hi - lo;
	float grazing = smoothstep(220.0, 540.0, span);
	vec2 shells = mv_cloud_shells(cloud_steps, lo);
	float start = lo;
	float tr = 1.0;
	vec3 acc = vec3(0.0);
	float shadow = 1.0;
	float dark = max(mv_sky.x, mv_sky.w * 0.92);
	for (int i = 0; i < 64; i++) {
		if (start >= hi) break;
		float end = min(hi, shells.x - 88.0);
		float step_len = max(0.0, end - start);
		float t = 0.5 * (start + end);
		start = end;
		shells.x *= shells.y;
		vec3 p = cam + dir * t;
		// Use the mean field for unresolved billows at the far end of the ray.
		float keep = 1.0 - smoothstep(25.0, 70.0, step_len);
		float den = mix(keep < 1.0 ? cloud_density_mean(p) : 0.0,
			keep > 0.0 ? cloud_density(p) : 0.0, keep);
		if (den < 0.008) continue;
		float h = clamp((p.y - mv_cloud.y) / CLOUD_DEPTH, 0.0, 1.0);
		vec3 q = p + sun * mix(17.0, 28.0, grazing);
		float ext = 1.45 + 0.95 * grazing;
		shadow = mix(keep < 1.0 ? exp(-ext * cloud_density_mean(q)) : 1.0,
			keep > 0.0 ? exp(-ext * cloud_density(q)) : 1.0, keep);
		// anime cumulus: bright crowns over grey-blue bellies even when the sun is behind the viewer
		float facing = clamp(0.05 + 0.58 * h + 0.46 * shadow, 0.0, 1.0);
		// r18: on a clear day the turn to the sunlit crown is crisper; r19: its bellies a light cool blue-grey (white
		// clouds with soft shading; r18's deeper slate blue x (0.68, 0.72, 0.88) read as lavender under the grade)
		float clear = (1.0 - mv_sky.z) * (1.0 - mv_sky.x);
		vec3 belly = mix(cloud_sh, CLEAR_BELLY * mv_lum(cloud_sh) / 0.4, clear * (1.0 - mv_sky.y));
		vec3 crown = cloud_lit * (1.0 + 0.25 * mk) * mix(vec3(1.0), CLEAR_CROWN, clear * (1.0 - mv_sky.y));
		vec3 pigment = mix(belly, crown, mix(smoothstep(0.12, 0.93, facing), 0.34 * smoothstep(0.21, 0.45, facing) + 0.66 * smoothstep(0.476, 0.71, facing), clear));
		// Carve a lit lip where a light-facing cloud thins into clear air.
		float lip = shadow * (1.0 - smoothstep(0.12, 0.68, den)) * smoothstep(0.22, 0.66, h);
		pigment += vec3(1.0, 0.92, 0.75) * lip * (0.31 + glare * 0.75) * clear;
		float grey = mv_sky.z * (1.0 - 0.72 * smoothstep(0.38, 0.92, h) * shadow);
		pigment *= mix(vec3(1.0 + 0.07 * mv_sky.y, 1.0, 1.0 - 0.07 * mv_sky.y), vec3(0.49, 0.56, 0.66), grey);
		pigment += cloud_lit * 0.27 * glare * shadow * (1.0 - den * 0.65) * (1.0 - mv_sky.w);
		pigment *= mix(vec3(1.0), vec3(0.24, 0.31, 0.42), dark);
		pigment += MOON_GLOW * silver * (1.0 - smoothstep(0.0, 0.7, den)) * (1.0 - 0.6 * mv_sky.z);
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
	// r19: on a clear day the light horizon band is narrower (exponent 4.2, was 3.2), so the sky deepens to its azure
	// a little above the horizon instead of a pale blue over half the dome
	float clr = (1.0 - mv_sky.z) * (1.0 - mv_sky.x) * (1.0 - mv_sky.y);
	vec3 col = mix(zen_col, hor_col, pow(1.0 - elp, mix(3.2, 4.2, clr)));
	if (el < 0.0) col = mix(hor_col, mv_fog_col * 0.85, 1.0 - smoothstep(-0.2, 0.0, el));
	// Keep a cyan strip at the skyline and carry a deeper blue up the dome.
	col *= mix(vec3(1.0), vec3(0.43, 0.88, 1.14), clr * smoothstep(0.025, 0.38, elp));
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

// Compatibility has no half-resolution sky buffer. Evaluate the same atmospheric
// layer inline there so cloud opacity still masks the sun, moon and stars.
vec4 atmosphere(vec3 cam, vec3 d) {
	float el = d.y;
	vec3 col = sky_base(d);
	// Wind-stretched high cirrus behind the cumulus, thin enough to
	// pick up the evening colours. No extra volume march.
	if (el > 0.025 && cloud_steps > 4) {
		vec2 ray = d.xz / (0.16 + d.y);
		vec2 cirrus = vec2(ray.x + 0.55 * ray.y, ray.y - ray.x * 0.55) * vec2(0.126, 0.376);
		cirrus += mv_cloud_flow.zw * 0.00013;
		vec3 body = textureLod(noise4, cirrus * 0.7, 0.0).rgb;
		float thread = textureLod(noise4, cirrus * vec2(1.3, 1.7) + body.rg * 0.25, 0.0).g;
		float wisp = smoothstep(0.54, 0.79, body.r * 0.42 + body.g * 0.29 + thread * 0.29);
		float air = smoothstep(0.03, 0.23, el) * (1.0 - mv_sky.z) * (1.0 - mv_sky.x) * smoothstep(0.45, 0.65, body.b);
		col = mix(col, cloud_lit * vec3(0.94, 0.96, 1.0), wisp * air * mix(0.07, 0.16, mv_sky.y));
	}
	float aS = ang_to(d, mv_sun_dir);
	// the sun wheel's wide pale halo with a faint prism edge
	float sunK = sun_vis * (1.0 - mv_sky.x);
	float hr = (aS - 0.36) / 0.016;
	col += (vec3(1.0, 0.72, 0.55) * exp(-hr * hr) + vec3(0.55, 0.7, 1.0) * exp(-(hr - 1.4) * (hr - 1.4))) * 0.05 * sunK * smoothstep(-0.05, 0.1, el);
	// the night Moon's halo: a wide glow in the air behind the clouds, a tighter one that thin cloud lets through
	float mk = mv_moon_k();
	float aM = ang_to(d, mv_moon.xyz);
	col += MOON_GLOW * exp(-aM / 0.30) * 0.035 * mk;
	vec3 halo = MOON_GLOW * (exp(-max(aM - MOON_R, 0.0) / 0.022) * 0.22 + exp(-max(aM - MOON_R, 0.0) / 0.09) * 0.06) * mk;
	float share = veil_below ? smoothstep(-0.02, 0.02, d.y) : 1.0;
	vec4 cl = share > 0.0 ? mv_cloud_share(trace_cloud(cam, d, hor_col), share) : vec4(0.0);
	col = col * (1.0 - cl.a) + cl.rgb;
	col += halo * (1.0 - 0.7 * cl.a) * smoothstep(-0.03, 0.05, d.y);
	// horizon haze: the far air thickens into the land's fog colour
	// (r18: a clear day's band is thinner, so the horizon keeps its cyan-blue instead of a white seam)
	col = mix(col, mv_fog_col * 1.04, mv_horizon_haze(el));
	float glare = (exp(-max(aS - RS, 0.0) * 70.0) * 0.7 + exp(-aS * 14.0) * 0.1) * sun_vis * sun_vis * (1.0 - mv_sky.x);
	col += glare * vec3(1.0, 0.86, 0.66) * 1.4 * (1.0 - 0.6 * cl.a);
	return vec4(col, cl.a);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float el = d.y;
	if (AT_CUBEMAP_PASS) {
		COLOR = mv_surface_out(sky_base(d));
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	} else if (AT_HALF_RES_PASS) {
		vec4 layer = atmosphere(POSITION, d);
		COLOR = layer.rgb;
		ALPHA = layer.a;
#endif
	} else {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec4 layer = atmosphere(POSITION, d);
#else
		vec4 layer = HALF_RES_COLOR;
#endif
		vec3 col = layer.rgb;
		float cloud = layer.a;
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
		// the night Moon: a gibbous lit from the sun's side, soft maria, behind the clouds
		float mk = mv_moon_k();
		if (mk > 0.001 && aM < MOON_R * 1.3) col += moon_disc(d, md) * mk * (1.0 - cloud);
		// stars by night (fewer in the Moon's light, hardly any beside it)
		float nightK = smoothstep(0.55, 0.95, max(mv_sky.x, mv_sky.w * 0.85)) * smoothstep(-0.05, 0.12, el);
		nightK *= (1.0 - 0.25 * mk) * (1.0 - 0.92 * mk * exp(-aM / 0.22));
		if (nightK > 0.001) {
			float s = stars(d, 220.0, 0.16, mv_look.w) + stars(d, 520.0, 0.1, mv_look.w) * 0.6;
			col += vec3(0.85, 0.9, 1.0) * s * nightK * (1.0 - cloud) * 1.6;
		}
		COLOR = mv_surface_out(col + flash);
	}
}
