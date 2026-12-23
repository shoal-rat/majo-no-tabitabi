shader_type spatial;
// White stone standing in the sea (systems/regions/places/white_combs.gd): chalk laid down in level beds, the hard ones a
// little proud of the soft ones, a thin broken line of flint between some of them. Rain has drawn grey and ochre down its
// face, the surf has bitten in at the foot and left it dark and green, gulls have whitened the crown. The sun on the sea
// throws moving light up its shady side.
// COLOR: r how open to the sky, g height 0..1, b the blade's own number / 8.
render_mode depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 pale = vec3(0.865, 0.845, 0.785);
uniform vec3 warm = vec3(0.800, 0.690, 0.520);
uniform vec3 cool = vec3(0.700, 0.735, 0.755);

varying vec3 v_wp;
varying vec3 v_n;
varying float v_open;
varying float v_play;                          // light off the water, 0..1

float h1(float x) { return fract(sin(x * 91.17 + 4.1) * 43758.5453); }

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_open = COLOR.r;
}

// the noise laid on the wall from the side it faces; m: metres a tile, across and up
vec4 on_wall(vec3 p, float side, vec2 m, float seed) {
	return mix(texture(look_noise, p.xy / m + seed), texture(look_noise, p.zy / m + seed + 0.31), side);
}

void fragment() {
	vec3 n = normalize(v_n);
	float dist = length(VERTEX), px = max(length(dFdx(v_wp)), length(dFdy(v_wp)));
	float side = smoothstep(0.36, 0.64, abs(n.x) / (abs(n.x) + abs(n.z) + 1e-4));
	float near_ = 1.0 - smoothstep(0.05, 0.24, px), mid_ = 1.0 - smoothstep(0.25, 1.1, px);
	vec4 broad = on_wall(v_wp, side, vec2(41.0, 67.0), COLOR.b * 3.0), mid = on_wall(v_wp, side, vec2(9.0, 7.0), 0.1), fine = on_wall(v_wp, side, vec2(1.9, 1.3), 0.7);
	float y = v_wp.y;
	// the beds: each its own thickness and its own white, their joints fine and nearly level
	float u = (y + 0.035 * v_wp.z + 0.55 * (broad.g - 0.5)) / 2.9, cell = floor(u), f = u - cell, wu = max(px * 1.2 / 2.9, 0.010);
	float hard = h1(cell), along = mix(v_wp.x, v_wp.z, side);
	float tint = clamp(0.62 + 1.5 * (broad.r - 0.5) + 0.40 * (hard - 0.5), 0.0, 1.0);
	vec3 c = mix(mix(cool, pale, smoothstep(0.10, 0.60, tint)), warm, 0.34 * smoothstep(0.72, 1.0, tint));
	c *= 1.0 + 0.14 * (mid.g - 0.5) * mid_ + 0.12 * (fine.b - 0.5) * near_ + 0.05 * (hard - 0.5);
	// where a slab has come off lately the stone is whiter, with a clean edge above
	float scar = smoothstep(0.60, 0.63, broad.b + 0.10 * (mid.r - 0.5));
	c = mix(c, vec3(0.900, 0.890, 0.850), 0.55 * scar);
	// a lip over a hollow at a joint, deep here and gone there
	float worn = smoothstep(0.36, 0.66, mid.b * 0.5 + broad.a * 0.5) * (0.35 + 0.65 * hard);
	float lip = smoothstep(1.0 - 0.14 - wu, 1.0 - wu * 0.5, f), under = 1.0 - smoothstep(0.0, 0.10 + wu, f);
	n = normalize(n + vec3(0.0, 1.0, 0.0) * (0.42 * lip - 0.40 * under) * mid_ * worn + (vec3(fine.r, fine.g, fine.b) - 0.5) * 0.30 * near_ + (mid.rgb - 0.5) * 0.42 * mid_);
	c *= mix(1.0, 0.84, under * mid_ * worn);
	// flint: single dark lumps along one bed in three, none like the next
	float slot = floor(along / 0.95), who = h1(slot * 3.1 + cell * 17.3 + COLOR.b * 41.0);
	vec2 off = vec2((fract(along / 0.95) - 0.5 - 0.5 * (h1(slot + cell * 5.0) - 0.5)) * 0.95, (f - 0.055) * 2.9);
	float lump = length(off / vec2(0.10 + 0.20 * who, 0.050 + 0.055 * h1(who * 9.0)));
	lump = (1.0 - smoothstep(1.0 - 0.12 - 5.0 * px, 1.0 + 0.10 + 5.0 * px, lump)) * step(who, 0.52) * step(0.66, h1(cell * 1.7 + 2.0));
	c = mix(c, vec3(0.200, 0.205, 0.220), lump * 0.80 * (1.0 - smoothstep(0.03, 0.16, px)));
	// rain: grey where it always runs, ochre where it has washed iron out of a bed
	vec4 run = on_wall(v_wp, side, vec2(4.6, 74.0), 0.2);
	c = mix(c, c * vec3(0.76, 0.80, 0.84), 0.46 * smoothstep(0.52, 0.80, run.g) * (1.0 - scar));
	c = mix(c, c * vec3(1.04, 0.80, 0.56), 0.34 * smoothstep(0.58, 0.84, run.b) * smoothstep(0.35, 0.6, broad.g) * (1.0 - scar));
	// gulls on the crown, the sea at the foot
	c = mix(c, vec3(0.86, 0.85, 0.80), 0.7 * smoothstep(0.88, 0.985, COLOR.g + 0.10 * (run.r - 0.5)));
	float wet = smoothstep(3.0, 1.0, y + 1.9 * (mid.g - 0.5) + 1.2 * (broad.g - 0.5));
	c *= mix(vec3(1.0), vec3(0.46, 0.45, 0.42), wet);
	c = mix(c, vec3(0.120, 0.172, 0.052) * (0.7 + 0.7 * fine.g), smoothstep(1.7, 0.4, y + 1.1 * (mid.r - 0.5)) * smoothstep(0.34, 0.56, mid.b * 0.6 + fine.r * 0.4) * 0.8);
	c *= mix(0.74, 1.0, COLOR.r);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// what the waves send up: bands of light that wander along the foot, thinner the higher it gets
	float t = mv_wind.w;
	vec2 q = vec2(along * 0.52, y * 1.35);
	float net = abs(texture(look_noise, q / 6.1 + vec2(t * 0.013, -t * 0.021)).r - texture(look_noise, q / 4.7 - vec2(t * 0.017, t * 0.012) + 0.5).g);
	v_play = mix(0.24, 0.62 * smoothstep(0.15, 0.0, net) + 0.08, near_ * 0.6 + mid_ * 0.4) * smoothstep(0.30, 0.62, broad.g) * exp(-max(y - 0.6, 0.0) / 5.5);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	AO_LIGHT_AFFECT = mv_ao_affect(ALBEDO, dist);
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
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float form = smoothstep(-0.08, 0.78, ndl), plane = smoothstep(0.02, 0.20, ndl);
		float sun = mix(form, plane, 0.34) * sh * smoothstep(0.0, 0.16, ndl + 0.04);
		vec3 light = LIGHT_COLOR * sun;
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0) * clamp(ndl * 0.7 + 0.45, 0.0, 1.0);
		light += LIGHT_COLOR * rim * 0.22 * sh;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		light += mv_ambient_at(nw, sun, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * mix(0.62, 1.10, v_open);
		// white stone lights itself: what one side sends to the sea comes back to the other
		light += LIGHT_COLOR * vec3(0.105, 0.118, 0.120) * (1.0 - sun) * mv_light.y;
		light += LIGHT_COLOR * vec3(0.46, 0.60, 0.56) * v_play * (1.0 - 0.75 * sun) * mv_light.y;
		DIFFUSE_LIGHT += light / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
