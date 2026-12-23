shader_type spatial;
// Old ice (systems/regions/ice.gd): what the glacier breaks off. White and dull where sun and wind have worked on it, blue
// and clear where it broke today; cracks and trains of bubbles hang inside at three depths and slide past each other as
// one walks by. Light that enters on one side comes out on the other: the shady side is never dark, thin edges glow.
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

void fragment() {
	vec3 ln = normalize(v_ln), to = normalize(v_eye);
	float dist = length(VERTEX), px = max(length(dFdx(v_wp)), length(dFdy(v_wp)));
	float near_ = 1.0 - smoothstep(0.02, 0.10, px), mid_ = 1.0 - smoothstep(0.12, 0.6, px);
	vec3 w = pow(abs(ln), vec3(6.0));
	w /= w.x + w.y + w.z;
	vec4 a = wrap(v_p * vec3(1.0, 0.62, 1.0), w, 8.7, px), b = wrap(v_p * vec3(1.0, 0.8, 1.0), w, 2.3, px), g = vec4(0.5);
	if (near_ > 0.0) g = wrap(v_p, w, 0.61, px);
	// the skin: shallow bowls the warm wind has melted into it, sharp between them
	vec3 bowl = vec3(b.r, a.g, b.g) - 0.5;
	ln = normalize(ln + (bowl * mix(0.34, 0.60, clear) * mid_ + (vec3(g.r, g.g, g.b) - 0.5) * 0.14 * near_) * (1.0 - 0.94 * still));
	float facing = clamp(dot(ln, to), 0.0, 1.0), rim = pow(1.0 - facing, 3.0);
	float thick = clamp(COLOR.b + 0.30 * (a.b - 0.5), 0.0, 1.0);
	// inside
	vec3 go = refract(-to, ln, 0.763);
	vec3 one = step(w.yzx, w) * step(w.zxy, w);
	float white = 0.0, deepest = 0.0;
	for (int i = 0; i < 3; i++) {
		float k = float(i), m = 4.3 + 2.3 * k;
		vec3 q = v_p + go * (0.10 + 0.42 * k + 0.30 * k * k) * mix(1.0, 0.45, clear);
		vec4 n = wrap(q * vec3(1.0, 0.55, 1.0), one, m, px);
		float thin = 0.0055 + 0.55 * px / m;
		float sheet = (1.0 - smoothstep(thin, thin * 3.4, abs(n.r - 0.5))) * smoothstep(0.42, 0.66, n.g);          // a crack seen from the side
		float train = smoothstep(0.66, 0.80, wrap(q, one, 0.9, px).g) * smoothstep(0.55, 0.68, n.b) * near_;      // bubbles, in swarms
		white += (sheet * 0.60 + train * 0.40) * (1.0 - 0.27 * k);
		deepest = max(deepest, smoothstep(0.55, 0.75, n.a) * (0.4 + 0.3 * k));
	}
	white = min(white, 0.85) * (0.35 + 0.65 * mid_);
	// each block has its age: blue where it broke today, white and rotten where it has stood for a summer
	float age = fract(COLOR.a * 7.31 + 0.13), young = smoothstep(0.62, 0.30, age);
	vec3 deep = mix(vec3(0.170, 0.590, 0.780), vec3(0.008, 0.175, 0.470), clamp(thick * (0.35 + 0.65 * facing) * mix(0.62, 1.12, young) + 0.25 * deepest, 0.0, 1.0));
	deep = mix(deep, vec3(0.56, 0.82, 0.92), (0.34 + 0.22 * a.r - 0.34 * thick) * mix(1.15, 0.72, young));
	// the glacier's years: pale and dark layers that rise a little towards its front
	float year = wrap(vec3(dot(v_wp, vec3(0.11, 1.0, 0.23)) / 1.0, v_wp.x * 0.07, v_wp.z * 0.07), vec3(0.0, 1.0, 0.0), 13.0, px).g;
	deep = mix(deep, mix(vec3(0.03, 0.27, 0.56), vec3(0.62, 0.84, 0.93), smoothstep(0.40, 0.60, year)), 0.26 * (1.0 - clear) * (1.0 - still));
	deep = mix(deep, mix(vec3(0.55, 0.80, 0.86), vec3(0.05, 0.27, 0.36), facing * (0.35 + 0.6 * thick)), clear);
	vec3 c = mix(deep, vec3(0.80, 0.92, 0.97), white);
	// thin edges carry the light
	c = mix(c, vec3(0.66, 0.90, 0.97), 0.55 * smoothstep(0.42, 0.0, COLOR.b) * (1.0 - still));
	// old snow and rotten ice on what looks up; a grey seam of ash runs through some blocks
	float up = v_n.y;
	float firn = clamp(COLOR.g * smoothstep(0.02, 0.62, up + 0.55 * (a.r - 0.5) + 0.30 * (b.b - 0.5)) * 1.25, 0.0, 1.0) * (1.0 - clear);
	float blown = texture(look_noise, vec2(dot(v_p.xz, vec2(0.8645, 0.5026)) / 31.0, dot(v_p.xz, vec2(-0.5026, 0.8645)) / 6.5)).g;
	firn = mix(firn, smoothstep(0.62, 0.80, COLOR.g * 0.62 + blown * 0.55) * step(0.5, up), still);
	float pale = (1.0 - clear) * (1.0 - 0.6 * still) * smoothstep(0.50, 0.66, 0.55 * a.g + 0.45 * b.r + 0.10 * COLOR.g) * mix(0.62, 0.22, young);
	c = mix(c, vec3(0.68, 0.84, 0.92), pale);
	c = mix(c, mix(vec3(0.74, 0.83, 0.92), vec3(0.88, 0.92, 0.95), b.g), firn);
	float ash = abs(fract((v_p.y + 0.4 * v_p.x + 2.4 * (a.r - 0.5)) / 9.0 + COLOR.a) - 0.5);
	c = mix(c, c * vec3(0.46, 0.48, 0.52), (1.0 - smoothstep(0.014, 0.040 + px * 0.1, ash)) * step(0.62, fract(COLOR.a * 17.0)) * (1.0 - clear) * (1.0 - still) * 0.55);
	// at the waterline it is wet and glassy, below it a green lamp
	v_wet = smoothstep(0.75, 0.15, v_wp.y + 0.35 * (b.r - 0.5)) * (1.0 - still);
	c = mix(c, mix(c, vec3(0.10, 0.56, 0.62), 0.72), smoothstep(0.10, -0.50, v_wp.y) * (1.0 - 0.6 * clear));
	c = mix(c, c * vec3(0.72, 0.88, 0.95), v_wet * 0.6);
	c *= mix(0.50, 1.0, COLOR.r);
	v_thin = (1.0 - thick) * 0.65 + 0.35 * rim;
	v_thin *= 1.0 - 0.75 * firn;
	ALBEDO = c;
	vec3 nw = normalize(mat3(MODEL_MATRIX) * ln);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	// the sky on its wet skin
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_wp), m = reflect(-v, nw);
	vec3 seen = mix(mv_hor, mv_zen, pow(clamp(m.y, 0.0, 1.0), 0.6)) * mix(0.55, 1.0, smoothstep(-0.25, 0.10, m.y));
	float glass = (0.03 + 0.72 * rim) * (1.0 - 0.85 * firn) * mix(0.55, 1.0, max(clear, v_wet));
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
