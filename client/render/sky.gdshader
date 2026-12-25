// The sky (docs/systems/sky.md): the dome (mv_dome, render/look.gdshaderinc), the sun, the eclipse's Moon and golden ring,
// the night Moon and the stars, with the clouds' picture (systems/weather/cloud_view.gdshader) laid over them. The colours
// arrive ready from systems/sky/sky.gd. mv_moon.xyz is the Moon's direction, mv_moon_k() how much of the night Moon is out.
shader_type sky;

#include "res://render/look.gdshaderinc"

uniform float sun_vis = 1.0;
uniform vec3 flash = vec3(0.0);
uniform sampler2D noise4 : filter_linear_mipmap, repeat_enable;
#include "res://systems/weather/cloud_look.gdshaderinc"
const float RS = 0.025;
const float RM = 0.0258;
const vec3 RING_COL = vec3(1.0, 0.527, 0.122);
const float MOON_R = 0.021;                       // the night Moon's angular radius (rad): ~2.4° across, stylised
const float MOON_PHASE = 0.8;                     // rad between full and its light: a fixed gibbous (~85 % lit)
const vec3 MOON_GLOW = vec3(0.74, 0.82, 1.0);     // halo and silver-lining tint

float ang_to(vec3 a, vec3 b) { return 2.0 * asin(min(length(a - b) * 0.5, 1.0)); }

// the open sky at a direction whose dome colour is air
vec3 sky_base(vec3 d, vec3 air) {
	vec3 col = air * mix(0.8, 1.0, smoothstep(-0.2, 0.0, d.y));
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
// One star to a cell of an equal-area map of the sky (uv = xz / sqrt(1 + y), n cells to a unit, the share of them that
// hold one). None is drawn smaller than a pixel but dimmer instead, so they hold still under a moving camera.
vec3 stars(vec3 d, vec2 uv, float px, float n, float share, float size, float gain) {
	vec2 cell = floor(uv * n);
	vec3 h = hash33(vec3(cell, n) + 71.7);
	if (h.z > share) return vec3(0.0);
	vec2 at = (cell + 0.25 + 0.5 * h.xy) / n;
	float q = dot(at, at), far = sqrt(max(2.0 - q, 0.0));
	vec3 k = hash33(vec3(cell.yx, n) + 13.1);   // brightness (few are bright), colour, twinkle
	float k3 = k.x * k.x * k.x, mag = 0.10 + 0.35 * k.x * k.x + 2.4 * k3 * k3 * k3;
	float r = length(d - vec3(at.x * far, 1.0 - q, at.y * far));
	float own = size * (0.6 + 0.7 * k3), wide = max(own, px * 0.62);
	float light = exp(-r * r / (wide * wide)) * own * own / (wide * wide) + 0.05 * exp(-r / min(own * 3.5, 0.055 / n)) * k3 * k3;   // the glow ends within the cell
	vec3 tint = mix(mix(vec3(1.0, 0.72, 0.48), vec3(1.0, 0.95, 0.88), smoothstep(0.0, 0.16, k.y)), vec3(0.66, 0.80, 1.0), smoothstep(0.3, 0.8, k.y));
	return tint * light * gain * mag * (0.8 + 0.2 * sin(mv_look.w * (1.0 + 3.0 * k.z) + k.y * 40.0));
}

// The Milky Way: a faint band of light and star dust, dark lanes fraying along its middle, across the half of the sky the
// Moon leaves dark. Returns its light (rgb) and how many more faint stars stand in it (a).
const vec3 BAND_POLE = vec3(0.350, 0.550, 0.758);
vec4 milky_way(vec3 d) {
	float lat = dot(d, BAND_POLE);
	if (abs(lat) > 0.46) return vec4(0.0);
	float along = atan(dot(d, vec3(0.231, -0.835, 0.499)), dot(d, vec3(-0.908, 0.0, 0.419))) / TAU;   // whole tiles go round
	vec4 a = textureLod(noise4, vec2(along * 4.0, lat * 0.8 + 0.2), 0.0), b = textureLod(noise4, vec2(along * 9.0, lat * 1.6 + 0.6), 0.0);
	vec4 c = textureLod(noise4, vec2(along * 22.0, lat * 3.7), 0.0);
	lat += (a.r - 0.5) * 0.12 + (a.g - 0.5) * 0.07 + (b.g - 0.5) * 0.03;
	float band = exp(-lat * lat * 22.0), heart = exp(-lat * lat * 105.0);
	float grain = 0.35 + 1.25 * smoothstep(0.30, 0.70, 0.34 * a.g + 0.30 * b.g + 0.22 * c.g + 0.14 * c.b);
	float dust = 0.34 * b.r + 0.28 * a.b + 0.20 * c.r + 0.10 * b.b + 0.08 * c.g + 0.13 * exp(-pow((lat - 0.012) * 12.0, 2.0));
	float k = (0.22 * band + 0.78 * heart) * grain * (1.0 - 0.85 * smoothstep(0.50, 0.70, dust));
	return vec4(mix(vec3(0.44, 0.62, 1.0), vec3(1.0, 0.90, 0.88), clamp(heart * grain * 0.6, 0.0, 1.0)) * k, k);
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

void sky() {
	vec3 d = normalize(EYEDIR);
	float px = length(dFdx(d)), el = d.y;
	if (AT_CUBEMAP_PASS) {
		COLOR = mv_surface_out(sky_base(d, mv_dome(d)));
	} else {
		float far;
		vec4 cl = cloud_seen(SCREEN_UV, far), bank = cl.a < 1.0 ? banks_seen(POSITION, d) : vec4(0.0);
		float cloud = cl.a;
		vec3 air = mv_dome(d), col = sky_base(d, air);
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
		// the stars: a few bright, many faint, none beside the Moon; they come out once the sun is well down
		float night = max(smoothstep(0.03, 0.17, -mv_sun_dir.y), smoothstep(0.65, 1.0, mv_sky.w));
		if (night > 0.0 && cloud < 1.0 && el > -0.05) {
			vec2 uv = d.xz / sqrt(1.0 + d.y);
			vec4 way = milky_way(d);
			vec3 s = stars(d, uv, px, 11.0, 0.30, 0.0012, 4.0) + stars(d, uv, px, 38.0, 0.30, 0.0008, 1.6)
				+ stars(d, uv, px, 120.0, 0.16 + 0.44 * way.a, 0.0006, 1.0) + way.rgb * 0.060 * (1.0 - 0.35 * mk);
			if (way.a > 0.05) s += stars(d, uv, px, 260.0, 0.75 * min(way.a, 1.0), 0.0005, 0.9);   // star dust
			col += s * night * smoothstep(-0.04, 0.16, el) * (1.0 - 0.94 * mk * exp(-aM / 0.24));
		}
		if (bank.a > 0.0) col = mix(col, cloud_colour(bank.rgb, air), bank.a);
		if (cloud > 0.0) col = mix(col, cloud_colour(cl.rgb, air), cloud);
		cloud = 1.0 - (1.0 - cloud) * (1.0 - bank.a);
		vec4 arc = rainbow(d);
		col = col * (1.0 - arc.a * BOW_DIM) + arc.rgb;
		if (mk > 0.0) col += MOON_GLOW * (exp(-max(aM - MOON_R, 0.0) / 0.022) * 0.22 + exp(-max(aM - MOON_R, 0.0) / 0.09) * 0.06) * mk * (1.0 - 0.7 * cloud) * smoothstep(-0.03, 0.05, el);
		if (by_sun) {
			float glare = exp(-max(aS - RS, 0.0) * 70.0) * 0.7 * (1.0 - cloud) + exp(-aS * 14.0) * 0.1 * (1.0 - 0.6 * cloud);
			col += vec3(1.4, 1.2, 0.92) * glare * sun_vis * sun_vis * (1.0 - mv_sky.x);
		}
		COLOR = mv_surface_out(col + flash);
	}
}
