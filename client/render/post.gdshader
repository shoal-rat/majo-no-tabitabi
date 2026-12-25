// Apply the same AgX curve to both viewports. The 3D view keeps its HDR
// values on Forward+, while Compatibility needs its screen sample decoded
// first. Grade once in display space before the separate, ungraded HUD.
shader_type canvas_item;
render_mode unshaded;

#include "res://render/colour_space.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform vec3 lift = vec3(0.006, 0.01, 0.018);
uniform vec3 gain = vec3(1.012, 1.0, 0.978);
uniform vec3 sh_tint = vec3(0.965, 0.995, 1.06);
uniform vec3 vig_col = vec3(0.9, 0.94, 1.0);
uniform vec3 flash = vec3(0.0);
uniform float tone_exp = 1.05;
uniform float tone_ct = 1.13;
uniform float tone_sat = 1.03;
uniform float tone_pow = 1.0;
uniform float sat = 1.24;
uniform float vib = 0.55;
uniform float knee = 0.3;
uniform float contrast = 1.07;
uniform float mid_lift = 0.06;
uniform float hi_roll = 0.65;
uniform float vig = 0.06;
uniform float sharp = 0.8;
uniform float grade_on = 1.0;
uniform float night_eye = 0.0;   // by night, out of doors: how far dim things lose their hue

const vec3 WHITE_GAIN = vec3(0.995, 1.0, 1.02);   // r19: the gain on near-white, near-neutral pixels
float lum(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
const mat3 TO2020 = mat3(vec3(0.6274, 0.0691, 0.0164), vec3(0.3293, 0.9195, 0.0880), vec3(0.0433, 0.0113, 0.8956));
const mat3 FROM2020 = mat3(vec3(1.6605, -0.1246, -0.0182), vec3(-0.5876, 1.1329, -0.1006), vec3(-0.0728, -0.0083, 1.1187));
const mat3 AGX_IN = mat3(vec3(0.856627153315983, 0.137318972929847, 0.11189821299995), vec3(0.0951212405381588, 0.761241990602591, 0.0767994186031903), vec3(0.0482516061458583, 0.101439036467562, 0.811302368396859));
const mat3 AGX_OUT = mat3(vec3(1.1271005818144368, -0.1413297634984383, -0.14132976349843826), vec3(-0.11060664309660323, 1.157823702216272, -0.11060664309660294), vec3(-0.016493938717834573, -0.016493938717834257, 1.2519364065950405));
vec3 agx_sig(vec3 x) { vec3 x2 = x * x; vec3 x4 = x2 * x2; return 15.5 * x4 * x2 - 40.14 * x4 * x + 31.96 * x4 - 6.868 * x2 * x + 0.4298 * x2 + 0.1191 * x - 0.00232; }
vec3 agx(vec3 c) {
	c = AGX_IN * (TO2020 * (max(c, vec3(0.0)) * tone_exp));
	c = (log2(max(c, vec3(1e-10))) + 12.47393) / 16.499999;
	c = clamp(0.606 + (c - 0.606) * tone_ct, 0.0, 1.0);
	c = agx_sig(c);
	c = pow(max(c, vec3(0.0)), vec3(tone_pow));
	c = mix(vec3(lum(c)), c, tone_sat);
	c = AGX_OUT * c;
	c = FROM2020 * pow(max(c, vec3(0.0)), vec3(2.2));
	return clamp(c, 0.0, 1.0);
}
vec3 to_srgb(vec3 c) { return mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }
// a cheap curve of the tone map's shape: the sharpening weighs the neighbours on it, so only the pixel itself is graded
vec3 quick(vec3 c) { return sqrt(c / (c + 0.42)); }
vec3 near_by(vec2 uv) { return quick(max(mv_linear_input(texture(screen, uv).rgb), vec3(0.0))); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 raw = max(mv_linear_input(texture(screen, uv).rgb), vec3(0.0));
	if (sharp > 0.0) {
		vec2 px = SCREEN_PIXEL_SIZE;
		vec3 q0 = quick(raw);
		vec3 n = near_by(uv + vec2(0.0, px.y)), s = near_by(uv - vec2(0.0, px.y)), e = near_by(uv + vec2(px.x, 0.0)), w = near_by(uv - vec2(px.x, 0.0));
		vec3 mn = min(q0, min(min(n, s), min(e, w))), mx = max(q0, max(max(n, s), max(e, w)));
		vec3 amp = sqrt(clamp(min(mn, 1.0 - mx) / max(mx, vec3(1e-3)), 0.0, 1.0));
		// Keep detail on soft edges. Pull back the high-pass on narrow ink lines
		// and leaf silhouettes, where extra contrast made stair steps sparkle.
		float edge = smoothstep(0.12, 0.42, lum(mx - mn));
		vec3 k = -amp * sharp * mix(0.19, 0.065, edge);
		vec3 q1 = clamp((q0 + (n + s + e + w) * k) / (1.0 + 4.0 * k), mn, min(mx, vec3(0.995)));
		q1 *= q1;
		raw = 0.42 * q1 / (1.0 - q1);      // back from the quick curve
	}
	vec3 c = to_srgb(agx(raw));
	if (grade_on > 0.5) {
		// r19: near-white, near-neutral pixels (sunlit clouds, foam, snow, white cloth) stay a clean, faintly cool white:
		// the warm gain and the vibrance passed them by (round 18's day clouds read cream)
		float white = smoothstep(0.62, 0.85, lum(c)) * (1.0 - smoothstep(0.05, 0.16, max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b))));
		c = mix(gain, WHITE_GAIN, white) * (c + lift * (1.0 - c));
		float l = lum(c);
		float hi = max(c.r, max(c.g, c.b)), lo = min(c.r, min(c.g, c.b));
		float chroma = hi - lo;
		float peach = smoothstep(0.018, 0.105, c.r - c.g) * smoothstep(0.0, 0.06, c.g - c.b)
			* smoothstep(0.40, 0.68, l) * (1.0 - smoothstep(0.28, 0.51, chroma));
		float mids = smoothstep(0.035, 0.15, l) * (1.0 - smoothstep(0.85, 0.985, l));
		float quiet = 1.0 - smoothstep(0.08, 0.65, chroma);
		float scale = 1.0 + (sat - 1.0 + vib * quiet) * mids * (1.0 - 0.9 * peach) * (1.0 - 0.85 * white);
		scale *= 1.0 - knee * smoothstep(0.36, 0.9, chroma);
		float room = min(l / max(l - lo, 0.0001), (1.0 - l) / max(hi - l, 0.0001));
		c = mix(vec3(l), c, min(scale, max(1.0, room)));
		float lm = clamp(lum(c), 0.0, 1.0);
		float delta = lm * (1.0 - lm) * (4.0 * (contrast - 1.0) * (lm - 0.5) + mid_lift * (2.0 - lm));
		if (delta < 0.0) c *= 1.0 + delta / max(0.0001, lm);
		else {
			// Raising mids towards white drains colour from grass and dark
			// cloth. Share the lift across channels until one reaches white.
			float lift_y = min(delta, max(0.0, 1.0 - max(max(c.r, c.g), c.b)));
			c += lift_y + (1.0 - c) * (delta - lift_y) / max(0.0001, 1.0 - lm);
		}
		c *= 1.0 - hi_roll * 0.1 * smoothstep(0.58, 1.0, lum(c));
		float shd = 1.0 - smoothstep(0.0, 0.45, l);
		c *= mix(vec3(1.0), sh_tint, shd * shd);
		// moonlight: dim things turn to a cool blue-grey, as the eye has them; lamps and what they light keep their colour
		if (night_eye > 0.0) {
			float lamp = max(smoothstep(0.30, 0.80, max(c.r, max(c.g, c.b))), smoothstep(0.12, 0.45, c.r - c.b));
			c = mix(c, lum(c) * vec3(0.67, 1.02, 1.76), night_eye * (1.0 - lamp));
		}
		vec2 q = uv - 0.5;
		float v = 1.0 - smoothstep(0.2, 0.85, length(q * vec2(1.25, 1.0)));
		c = mix(c * vig_col, c, mix(1.0, v, vig));
	}
	c += flash;
	c += (hash(FRAGCOORD.xy) + hash(FRAGCOORD.xy + 17.31) - 1.0) / 255.0;
	// display sRGB: the sky's HDR view holds it as is, and the sRGB root draws the view texture without conversion
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
