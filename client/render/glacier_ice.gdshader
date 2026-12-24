shader_type spatial;
// Old ice (systems/regions/ice.gd): what the glacier breaks off. A pale, sun-eaten crust on most of it, blue all through
// where it broke today; a few large breaks run through a block as flat sheets and slide past each other as one walks by.
// Light that enters on one side comes out on the other: the shady side is never dark, thin edges and high crests glow.
// COLOR: r how open to the sky, g how much old snow lies on it, b how thick it is behind the skin (0 an edge .. 1), a its number.
// UV: with `own`, the middle of the piece in a mesh of many. Clear ice one looks through is render/clear_ice.gdshader.
render_mode depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform float clear = 0.0;                         // 0 a block of the glacier .. 1 young, dark, bubbles only
uniform float still = 0.0;                         // 1 a frozen cove: level, its snow in long tongues
uniform float bob = 0.0;                           // m: how far it goes up and down with the swell
uniform float own = 0.0;                           // 1: many pieces in one mesh, UV holds the middle of each
uniform float inner = 0.0;                         // light it keeps for the night
uniform float flute = 0.0;                         // 1 a frozen fall: strings of white ice
instance uniform float held = 0.0;                 // something in it shines, 0..1

varying vec3 v_p;                                  // on the ice itself, metres: it drifts and turns
varying vec3 v_ln;
varying vec3 v_eye;
varying vec3 v_wp;
varying vec3 v_n;
varying float v_thin;
varying float v_wet;
varying float v_open;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	mat3 turn = mat3(MODEL_MATRIX[0].xyz / size.x, MODEL_MATRIX[1].xyz / size.y, MODEL_MATRIX[2].xyz / size.z);
	if (bob > 0.0) {
		vec2 at = own > 0.5 ? UV : MODEL_MATRIX[3].xz;
		float t = mv_wind.w;
		float up = sin(t * 0.61 + at.x * 0.19 + at.y * 0.07) * 0.6 + sin(t * 0.97 - at.x * 0.05 + at.y * 0.23) * 0.4;
		vec2 tip = vec2(sin(t * 0.53 + at.x * 0.31), cos(t * 0.47 + at.y * 0.27)) * 0.18 * bob;
		vec3 off = own > 0.5 ? VERTEX - vec3(UV.x, 0.0, UV.y) : turn * (VERTEX * size);
		vec3 w = vec3(0.0, bob * up + dot(off.xz, tip), 0.0) - vec3(tip.x, 0.0, tip.y) * off.y;
		VERTEX += (transpose(turn) * w) / size;
	}
	v_p = VERTEX * size + COLOR.a * vec3(37.0, 11.0, 23.0);
	v_ln = NORMAL;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize(turn * (NORMAL / size));
	v_eye = transpose(turn) * (CAMERA_POSITION_WORLD - v_wp);
	v_open = COLOR.r;
}

// the noise on whichever of the three walls of space the skin lies closest to; lod by hand, so that no seam shows
vec4 wrap(vec3 p, vec3 w, float m, float px) {
	float lod = log2(max(px * 256.0 / m, 1.0));
	vec4 c = vec4(0.0);
	if (w.x > 0.02) c += w.x * textureLod(look_noise, p.zy / m, lod);
	if (w.y > 0.02) c += w.y * textureLod(look_noise, p.xz / m + 0.31, lod);
	if (w.z > 0.02) c += w.z * textureLod(look_noise, p.xy / m + 0.67, lod);
	return c;
}

// The breaks inside a block: flat sheets that run through it in two directions, a new one every few metres. The bent ray
// is followed to the next of them; bright where the break ends, fading along it, so they slide as one walks by.
float breaks(vec3 p, vec3 go, float id, float every, float px) {
	float r = 6.2832 * id;
	vec3 m = normalize(vec3(cos(r), 0.75 * sin(r * 2.3 + 1.0), sin(r)));
	vec3 u = normalize(cross(m, vec3(0.13, 1.0, 0.07))), v = cross(m, u);
	float at = dot(p, m) / every, rate = dot(go, m) / every;
	rate = abs(rate) < 0.004 ? 0.004 : rate;
	float k = rate > 0.0 ? ceil(at) : floor(at), t = (k - at) / rate;
	vec3 q = p + go * t;
	float f = textureLod(look_noise, vec2(dot(q, u), dot(q, v)) / (every * 5.2) + k * 0.371 + id, log2(max(px * 256.0 / (every * 5.2), 1.0))).g;
	float e = 0.010 + 0.5 * px / every;
	return smoothstep(0.53 - e, 0.53 + e, f) * (1.0 - 0.86 * smoothstep(0.53, 0.63, f)) * exp(-t * 0.42) * (0.45 + 0.55 * sqrt(clamp(1.0 - abs(rate) * every, 0.0, 1.0)));
}

void fragment() {
	vec3 ln = normalize(v_ln), to = normalize(v_eye);
	float dist = length(VERTEX), px = max(length(dFdx(v_wp)), length(dFdy(v_wp))), rim_px = fwidth(COLOR.b);
	float near_ = 1.0 - smoothstep(0.02, 0.10, px), mid_ = 1.0 - smoothstep(0.12, 0.6, px);
	vec3 w = pow(abs(ln), vec3(6.0));
	w /= w.x + w.y + w.z;
	vec4 big = wrap(v_p * vec3(1.0, 0.6, 1.0), w, 29.0, px), a = wrap(v_p * vec3(1.0, 0.7, 1.0), w, 8.7, px), g = vec4(0.5);
	if (near_ > 0.0) g = wrap(v_p, w, 0.83, px);
	// a frozen fall: the water ran down in strings
	vec4 run = flute > 0.0 ? wrap(v_p * vec3(1.0, 0.05, 1.0), w, 6.1, px) : vec4(0.5);
	// the skin: flat where it broke, shallow bowls where the warm wind has been at it
	vec3 bowl = (big.rgb - 0.5) * 0.30 + (a.gbr - 0.5) * (0.12 + 0.30 * clear) * mid_ + (g.rgb - 0.5) * 0.11 * near_;
	ln = normalize(ln + bowl * (1.0 - 0.94 * still) + (run.rgb - 0.5) * vec3(1.0, 0.0, 1.0) * 0.8 * flute);
	float facing = clamp(dot(ln, to), 0.0, 1.0), rim = pow(1.0 - facing, 3.0), up = v_n.y;
	// each block has its age: one in four broke today and is blue all through; the others wear a white, sun-eaten crust, and
	// the blue lies in their feet, in their hollows and behind their edges
	float age = fract(COLOR.a * 7.31 + 0.13), young = smoothstep(0.36, 0.14, age), foot = smoothstep(30.0, 0.0, v_wp.y);
	float edge = (1.0 - smoothstep(0.0, 0.62, COLOR.b)) * (1.0 - smoothstep(0.10, 0.42, rim_px)) * (1.0 - still);
	float thick = clamp(COLOR.b * 0.85 + 0.5 * (big.b - 0.5), 0.0, 1.0);
	float blue = clamp(0.20 + 0.62 * young + 0.36 * foot + 0.9 * (big.r - 0.5) + 0.30 * (a.g - 0.5) + 0.55 * (0.72 - COLOR.r) - 0.22 * max(up, 0.0), 0.0, 1.0);
	blue = mix(blue, 0.62 + 0.5 * (big.r - 0.5), still);
	vec3 crust = mix(vec3(0.345, 0.710, 0.905), vec3(0.735, 0.915, 0.985), clamp(0.55 + 1.5 * (big.g - 0.5), 0.0, 1.0));
	vec3 heart = mix(vec3(0.155, 0.560, 0.790), vec3(0.012, 0.215, 0.545), smoothstep(0.35, 1.0, thick) * (0.35 + 0.65 * facing) * mix(0.75, 1.0, blue));
	vec3 deep = mix(crust, heart, smoothstep(0.22, 0.92, blue));
	// the glacier's years: broad pale and dark layers that rise a little towards its front, a line of ash here and there
	float level = dot(v_wp, vec3(0.11, 1.0, 0.23)) + 2.6 * (big.g - 0.5);
	float year = textureLod(look_noise, vec2(level / 47.0, 0.37), log2(max(px * 256.0 / 47.0, 1.0))).g;
	deep = mix(deep, mix(deep * vec3(0.62, 0.80, 0.90), mix(deep, vec3(0.80, 0.93, 0.98), 0.45), smoothstep(0.36, 0.64, year)), 0.55 * (1.0 - clear) * (1.0 - still) * (1.0 - flute));
	deep = mix(deep, mix(vec3(0.55, 0.80, 0.86), vec3(0.05, 0.27, 0.36), facing * (0.35 + 0.6 * thick)), clear);
	vec3 c = deep;
	// inside
	vec3 go = refract(-to, ln, 0.763);
	float white = 0.0;
	if (mid_ > 0.0 && flute < 0.5) {
		float scale = mix(1.0, 0.36, max(clear, still));
		white = 0.75 * breaks(v_p, go, fract(COLOR.a * 13.7 + 0.21), 4.3 * scale, px) + 0.5 * breaks(v_p + 1.7, go, fract(COLOR.a * 5.9 + 0.64), 2.9 * scale, px);
		white *= mix(1.0, 0.35, still);
		if (near_ > 0.0) {                           // strings of bubbles that rose while it froze
			vec3 one = step(w.yzx, w) * step(w.zxy, w), q = v_p + go * 0.25;
			white += smoothstep(0.70, 0.78, wrap(q, one, 0.62, px).g) * smoothstep(0.56, 0.70, wrap(q * vec3(1.0, 0.16, 1.0), one, 3.1, px).b) * near_ * 0.5;
		}
		white = min(white, 0.8) * mid_;
	}
	c = mix(c, vec3(0.83, 0.95, 0.99), white * mix(0.45, 0.85, smoothstep(0.2, 0.8, blue)));
	// thin edges carry the light
	c = mix(c, vec3(0.70, 0.93, 0.98), 0.50 * edge * (1.0 - flute));
	// a frozen fall is white with air, blue between its strings, and clear and blue all through where it is young (COLOR.r)
	vec3 string_ = mix(mix(vec3(0.10, 0.42, 0.70), vec3(0.20, 0.55, 0.78), smoothstep(0.62, 0.90, COLOR.r)), vec3(0.62, 0.83, 0.93), smoothstep(0.05, 0.55, COLOR.b));
	c = mix(c, mix(string_, vec3(0.88, 0.95, 0.98), smoothstep(0.40, 0.68, 0.7 * run.g + 0.3 * big.g) * mix(0.35, 1.0, smoothstep(0.62, 0.92, COLOR.r))), flute);
	// old snow on what looks up
	float firn = clamp(COLOR.g * smoothstep(0.10, 0.55, up + 0.42 * (a.r - 0.5) + 0.20 * (big.b - 0.5)) * 1.25, 0.0, 1.0) * (1.0 - clear);
	float blown = texture(look_noise, vec2(dot(v_p.xz, vec2(0.8645, 0.5026)) / 31.0, dot(v_p.xz, vec2(-0.5026, 0.8645)) / 6.5)).g;
	if (still > 0.0) {                               // the tongues of snow on a frozen cove end in feathered edges; the ice between them is cracked and scratched
		float lies = COLOR.g * 0.62 + blown * 0.55 + (0.14 * (a.g - 0.5) + 0.07 * (g.b - 0.5) * near_) * mid_;
		firn = mix(firn, smoothstep(0.685, 0.725 + 0.4 * px, lies) * step(0.5, up), still);
		vec2 q = v_p.xz + 0.6 * (a.rg - 0.5);
		float parted = textureLod(look_noise, q / 19.0, log2(max(px * 256.0 / 19.0, 1.0))).r, e = 0.0035 + 0.03 * px;
		float crack = (1.0 - smoothstep(e, 2.6 * e, abs(parted - 0.47))) * smoothstep(0.40, 0.58, big.b) * (1.0 - smoothstep(0.10, 0.45, px));
		float scratch = smoothstep(0.64, 0.74, textureLod(look_noise, vec2(dot(q, vec2(0.62, 0.78)) / 9.0, dot(q, vec2(-0.78, 0.62)) / 0.55), log2(max(px * 256.0 / 0.55, 1.0))).g) * near_;
		c = mix(c, vec3(0.86, 0.95, 0.99), max(crack * 0.75, scratch * 0.28) * still);
		c *= 1.0 - 0.20 * still * (1.0 - smoothstep(0.02, 0.14, abs(lies - 0.66))) * mid_;      // (a shade along the drifts)
	}
	c = mix(c, mix(vec3(0.76, 0.85, 0.93), vec3(0.89, 0.93, 0.96), a.g), firn);
	float ash = abs(fract((level + 0.35 * v_wp.x) / 13.0 + COLOR.a) - 0.5);
	c = mix(c, c * vec3(0.50, 0.55, 0.62), (1.0 - smoothstep(0.010, 0.030 + px * 0.1, ash)) * step(0.70, fract(COLOR.a * 17.0)) * (1.0 - clear) * (1.0 - still) * (1.0 - flute) * mid_ * 0.45);
	// at the waterline it is wet and glassy, below it a green lamp
	v_wet = smoothstep(0.75, 0.15, v_wp.y + 0.35 * (a.r - 0.5)) * (1.0 - still);
	c = mix(c, mix(c, vec3(0.10, 0.60, 0.66), 0.78), smoothstep(0.10, -0.50, v_wp.y) * (1.0 - 0.6 * clear));
	c = mix(c, c * vec3(0.66, 0.88, 0.96), v_wet * 0.6);
	c *= mix(0.62, 1.0, COLOR.r);
	// (its front never sees the sun: a face turned towards it is still lighter than one turned away)
	c *= 1.0 + 0.16 * dot(normalize(v_n.xz + 1e-4), normalize(mv_sun_dir.xz + 1e-4)) * (1.0 - abs(up)) * (1.0 - still);
	v_thin = (1.0 - thick) * 0.50 + 0.30 * rim + 0.45 * edge;
	v_thin *= (1.0 - 0.75 * firn) * mix(0.35, 1.0, smoothstep(0.40, 0.95, COLOR.r));
	ALBEDO = c;
	vec3 nw = normalize(mat3(MODEL_MATRIX) * ln);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	// the sky on its wet skin
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_wp), m = reflect(-v, nw);
	vec3 seen = mix(mv_hor, mv_zen, pow(clamp(m.y, 0.0, 1.0), 0.6)) * mix(0.55, 1.0, smoothstep(-0.25, 0.10, m.y));
	float glass = (0.03 + 0.62 * rim) * (1.0 - 0.85 * firn) * mix(0.45, 1.0, max(clear, max(v_wet, young * 0.8)));
	EMISSION = seen * glass * 0.62 * mix(0.5, 1.0, COLOR.r);
	ALBEDO *= 1.0 - 0.7 * glass;
	// at night the blue it drank by day; and whatever shines in it
	float dark = clamp(mv_sky.x, 0.0, 1.0);
	EMISSION += vec3(0.060, 0.340, 0.460) * inner * dark * (0.30 + 0.70 * v_thin + 0.5 * white) * (1.0 - 0.8 * firn);
	EMISSION += vec3(1.0, 0.62, 0.26) * held * (0.10 + 0.55 * white + 0.35 * facing) * (1.0 - firn);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	AO_LIGHT_AFFECT = 0.35 * mv_ao_affect(ALBEDO, dist);
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float cloud = mv_cloud_shadow(look_noise, v_wp), sh = ATTENUATION * cloud;
		float sun = mix(smoothstep(-0.20, 0.85, ndl), smoothstep(0.02, 0.22, ndl), 0.45) * sh;
		vec3 light = LIGHT_COLOR * sun;
		// through the block: from behind it burns green and blue, sideways it still carries
		float through = pow(clamp(dot(VIEW, -LIGHT) * 0.5 + 0.5, 0.0, 1.0), 3.0);
		light += LIGHT_COLOR * vec3(0.34, 0.86, 1.0) * (0.13 + 0.95 * through * v_thin + 0.20 * v_thin) * mix(0.45, 1.0, ATTENUATION) * cloud * (1.0 - 0.6 * sun);
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		light += mv_ambient_at(nw, sun, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * mix(0.62, 1.15, v_open);
		// the sun itself, small and hard, on every wet edge
		vec3 half_ = normalize(LIGHT + VIEW);
		float spark = pow(max(dot(NORMAL, half_), 0.0), 240.0) * 2.6 + pow(max(dot(NORMAL, half_), 0.0), 40.0) * 0.10;
		SPECULAR_LIGHT += LIGHT_COLOR * spark * sh * step(0.0, ndl) * mix(0.55, 1.4, max(clear, v_wet));
		DIFFUSE_LIGHT += light / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.6 + 0.4, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
