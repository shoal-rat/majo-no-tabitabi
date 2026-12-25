shader_type spatial;
// The dyers' cloth of the Painted Downs (systems/regions/places/painted_downs.gd): long lengths hung up to dry, streamers on
// a mast, pennants on a line, the liquor in the vats. Undyed it is cream; a colour she has brought climbs in it from the
// wet hem upward. The sun shines through, and whoever walks between the lengths pushes them aside.
// UV: x across 0..1, y 0 where it is held .. 1 its free end. COLOR.r how much of the wind it takes, g its pattern (0 none).
// INSTANCE_CUSTOM: x which of the eight colours, y a phase of its own 0..1, z the way it hangs: 0 a length, 1 a streamer,
// 2 a pennant, 3 the liquor of a vat, 4 the cloth of a gate, 5 thread wound on a bobbin, 6 a band held at both ends; w of a
// gate's cloth: how lately it was passed, of a length: 1 a sample of last year's, long since dyed.
render_mode world_vertex_coords, cull_disabled, depth_draw_opaque, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 dye[8];                    // linear
uniform float have[8];                  // 0 undyed .. 1 dyed through
uniform vec4 her = vec4(0.0, -999.0, 0.0, 0.0);   // where she walks, w how fast (0..1)
uniform float gust = 0.0;               // a sudden wind through the whole yard, 0..1
uniform vec3 raw = vec3(0.875, 0.800, 0.660);

varying vec3 v_wp;
varying vec4 v_i;
varying float v_fold;
varying float v_pat;
varying vec3 v_a;                       // along the pole

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz, across = MODEL_MATRIX[0].xyz, down = -MODEL_MATRIX[1].xyz;
	float wide = length(across), tall = length(down), ph = INSTANCE_CUSTOM.y * 6.2832, t = mv_wind.w, u = UV.x - 0.5, v = UV.y;
	int way = int(INSTANCE_CUSTOM.z + 0.5);
	vec3 a = across / wide, d = down / tall, w3 = vec3(mv_wind.x, 0.0, mv_wind.y), n = normalize(cross(a, d));
	float blow = (0.35 + 0.75 * mv_wind.z) * COLOR.r + 1.7 * gust * COLOR.r;
	vec3 p = VERTEX;
	float fold = 0.0;
	if (way == 0 || way == 4) {
		// a length: folds fall from the pole, a slow swing of the whole and ripples that run down it
		float at = v * tall, side = dot(w3, n), torn = way == 4 ? INSTANCE_CUSTOM.w : 0.0;
		fold = sin(u * 15.0 + ph) * 0.030 * (1.0 - 0.55 * v) + sin(u * 7.0 - ph * 2.0) * 0.035;
		float swing = blow * (0.055 * at * v * (0.75 + 0.55 * sin(t * 0.9 + ph + o.x * 0.21 + o.z * 0.17)));
		float run = sin(at * 1.45 - t * 2.6 + ph + u * 1.1) * 0.085 + sin(at * 3.1 - t * 4.1 + ph * 3.0 - u * 2.3) * 0.030;
		p += n * (fold + run * v * (0.5 + blow) + swing * (side >= 0.0 ? 1.0 : -1.0));
		p += a * swing * 0.35 * dot(w3, a);
		p.y += swing * swing * 0.10 + abs(run) * 0.05 * v;
		fold += run * v;
		p += n * torn * v * 1.5 * sin(t * 9.0 + ph + at) * 0.35;
		// she pushes it aside
		vec3 to = p - her.xyz;
		float near_ = (1.0 - smoothstep(0.35, 1.35, length(to.xz))) * smoothstep(-0.4, 0.5, to.y + 0.3) * (1.0 - smoothstep(1.5, 2.5, to.y));
		float lower = max(near_, (1.0 - smoothstep(0.35, 1.35, length(to.xz))) * step(to.y, 0.4));
		p += n * lower * 0.85 * (dot(to, n) >= 0.0 ? 1.0 : -1.0);
	} else if (way == 1) {
		// a streamer lies on the wind: held at one end, it climbs and falls in waves that grow towards the tip
		float at = v * tall;
		vec3 f = normalize(w3 * (0.4 + mv_wind.z + 0.8 * gust) + vec3(0.0, -0.30, 0.0));
		vec3 s = normalize(cross(f, vec3(0.0, 1.0, 0.0)));
		float wave = sin(at * 0.62 - t * 3.0 + ph) * 0.40 + sin(at * 1.33 - t * 5.2 + ph * 2.0) * 0.15;
		float sway = sin(at * 0.37 - t * 1.9 + ph * 1.7) * 0.55;
		p = o + f * at + vec3(0.0, wave * v * 1.6, 0.0) + s * (sway * v * 1.5) + vec3(0.0, 1.0, 0.0) * u * wide * (1.0 - 0.45 * v);
		n = normalize(s + vec3(0.0, 0.25, 0.0) * cos(at * 0.62 - t * 3.0 + ph));
		fold = wave * 0.12;
	} else if (way == 2) {
		float flap = sin(t * 5.0 + ph + v * 2.6) * 0.5 + sin(t * 8.3 + ph * 2.0) * 0.2;
		vec3 f = normalize(w3 * (0.25 + 0.9 * mv_wind.z + gust) + vec3(0.0, -0.75, 0.0));
		p = o + a * u * wide * (1.0 - v) + f * v * tall + a * flap * v * tall * 0.22;
		n = normalize(cross(a, f));
	}
	else if (way == 6) {
		// a band between two points hangs through and ripples, most in the middle; it is turned a little about itself
		float mid = 4.0 * v * (1.0 - v), at = v * tall, roll_ = 0.9 * sin(at * 0.55 + ph) * mid;
		vec3 s = normalize(cross(a, d));
		float run = sin(at * 1.1 - t * 2.3 + ph) * 0.10 + sin(at * 2.6 - t * 4.2 + ph * 2.0) * 0.035;
		p = o + d * at + (a * cos(roll_) + s * sin(roll_)) * u * wide;
		p += vec3(0.0, -tall * 0.075 * mid + run * mid, 0.0) + w3 * mid * (0.10 + 0.22 * blow) * (0.7 + 0.3 * sin(t * 0.8 + ph));
		n = normalize(s * cos(roll_) - a * sin(roll_));
		fold = run * 0.5;
	}
	VERTEX = p;
	NORMAL = way == 3 ? vec3(0.0, 1.0, 0.0) : way == 5 ? normalize(NORMAL) : n;
	v_wp = p;
	v_i = INSTANCE_CUSTOM;
	v_fold = fold;
	v_pat = COLOR.g;
	v_a = a;
}

float petal5(vec2 q) {                  // a flower of five petals, 0 at its edge
	float a = atan(q.y, q.x) * 2.5;
	return length(q) - 0.27 - 0.13 * abs(cos(a));
}

void fragment() {
	int k = clamp(int(v_i.x * 8.0 + 0.02), 0, 7), way = int(v_i.z + 0.5);
	float got = max(have[k], way == 0 ? v_i.w : 0.0), dist = length(VERTEX);
	vec3 col = dye[k], c = raw;
	vec4 nz = texture(look_noise, vec2(UV.x * 0.7 + v_i.y * 3.0, UV.y * 1.7 + v_i.y));
	if (way == 3) {
		// the liquor: water with the sky on it, or colour in slow curls
		vec2 q = v_wp.xz;
		float curl = texture(look_noise, q / 1.9 + 0.10 * vec2(sin(mv_wind.w * 0.23), cos(mv_wind.w * 0.19)) + (nz.xy - 0.5) * 0.2).g;
		vec3 v = normalize(CAMERA_POSITION_WORLD - v_wp);
		float up = clamp(v.y, 0.0, 1.0), rim = smoothstep(0.80, 1.0, UV.y);
		c = mix(vec3(0.050, 0.110, 0.120), col * (0.55 + 0.75 * curl), smoothstep(0.0, 1.0, got));
		c = mix(c, c * 1.5 + 0.05, smoothstep(0.62, 0.72, curl) * 0.5 * got);
		c *= 1.0 - 0.35 * rim;
		EMISSION = mix(mv_zen, mv_hor, pow(1.0 - up, 1.4)) * (0.04 + 0.60 * pow(1.0 - up, 4.0));
	} else if (way == 5) {
		float turns = UV.y * 26.0 + UV.x, wt = fwidth(turns) + 1e-4, line = abs(fract(turns) - 0.5) * 2.0;
		c = mix(raw * 0.92, col, smoothstep(0.0, 0.6, got));
		c *= mix(0.95, mix(0.62, 1.16, smoothstep(0.0, 0.7, line)), 1.0 - smoothstep(0.25, 0.7, wt)) * (0.90 + 0.22 * nz.b);
	} else {
		// the colour climbs from the wet hem: uneven, darkest at its front while it rises
		float from_hem = 1.0 - UV.y, level = got * 1.25 - 0.10 + (nz.r - 0.5) * 0.16, inked = smoothstep(level + 0.03, level - 0.03, from_hem);
		float front = smoothstep(0.10, 0.0, abs(from_hem - level)) * step(got, 0.995) * step(0.005, got);
		c = mix(raw * (0.90 + 0.18 * nz.g), col * (0.86 + 0.30 * nz.b), inked) * (1.0 - 0.35 * front);
		// what was kept from the dye with paste: borders at both ends, flowers or bars between
		if (v_pat > 0.01 && dist < 60.0) {
			float tall = way == 0 ? 8.0 : 2.0, wide = 1.25, aa = fwidth(UV.y * tall) + 1e-4, mark = 0.0;
			vec2 q = vec2((UV.x - 0.5) * wide, UV.y * tall);
			float hem = tall - q.y;
			mark = max(mark, (1.0 - smoothstep(0.022, 0.022 + aa, abs(hem - 0.42))) + (1.0 - smoothstep(0.045, 0.045 + aa, abs(hem - 0.60))));
			mark = max(mark, 1.0 - smoothstep(0.022, 0.022 + aa, abs(hem - 0.78)));
			if (v_pat < 0.45) {
				vec2 g = vec2(q.x / 0.42 + 0.5 * mod(floor(q.y / 0.42), 2.0), q.y / 0.42), f = fract(g) - 0.5;
				if (hem > 0.95) mark = max(mark, (1.0 - smoothstep(-aa * 2.0, aa * 2.0, petal5(f * 1.15))) * smoothstep(0.07, 0.10, length(f)));
			} else if (v_pat < 0.8) {
				float bar = abs(fract(q.y / 0.55 + 0.10 * sin(q.x * 9.0)) - 0.5);
				if (hem > 0.95) mark = max(mark, 1.0 - smoothstep(0.05, 0.05 + aa * 2.0, bar));
			} else {
				vec2 f = fract(vec2(q.x / 0.31, q.y / 0.31)) - 0.5;
				if (hem > 0.95) mark = max(mark, 1.0 - smoothstep(0.14, 0.14 + aa * 3.0, abs(f.x) + abs(f.y)));
			}
			c = mix(c, raw * 1.08, clamp(mark, 0.0, 1.0) * inked * 0.88 * (1.0 - smoothstep(30.0, 60.0, dist)));
		}
		if (way == 0 && v_i.w > have[k]) c = mix(c, raw * 0.96, 0.24 * (1.0 - have[k]));      // (a year in the sun)
		c *= 1.0 + 1.6 * v_fold;                                                              // the hollows of the folds
		float slub = texture(look_noise, vec2(UV.x * 0.9 + v_i.y, UV.y * 38.0)).b;                          // the weave: a thicker thread here and there
		c *= mix(1.0, 0.95 + 0.10 * slub, 1.0 - smoothstep(2.0, 7.0, dist));
		// folds: broad soft ones that run down from the pole
		float pleat = sin(UV.x * 21.0 + v_i.y * 6.28 + 1.2 * sin(UV.y * 2.1 + v_i.y * 9.0)) * 0.5 + sin(UV.x * 9.0 - v_i.y * 4.0) * 0.5;
		if (way == 0 || way == 4) {
			c *= mix(vec3(0.84, 0.85, 0.89), vec3(1.07, 1.05, 1.0), smoothstep(-0.75, 0.6, pleat));
			// and each turns one side to the sun
			float turn = 0.46 * cos(UV.x * 21.0 + v_i.y * 6.28 + 1.2 * sin(UV.y * 2.1 + v_i.y * 9.0)) + 0.26 * cos(UV.x * 9.0 - v_i.y * 4.0);
			NORMAL = normalize(NORMAL - (VIEW_MATRIX * vec4(v_a, 0.0)).xyz * turn * (FRONT_FACING ? 1.0 : -1.0) * (1.0 - smoothstep(60.0, 160.0, dist)));
		}
		if (way == 4) EMISSION = c * v_i.w * 0.55;
	}
	ALBEDO = c;
	// (its own shadow map holds the cloth itself: what comes through is asked for a hand's breadth nearer to the sun)
	if (way != 3 && way != 5) LIGHT_VERTEX = VERTEX + mat3(VIEW_MATRIX) * mv_fog.xyz * 0.28;
	ROUGHNESS = 1.0;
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
		float front = smoothstep(-0.05, 0.75, ndl), through = (v_i.z > 2.5 && v_i.z < 3.5) || v_i.z > 4.5 ? 0.0 : smoothstep(0.0, 0.8, -ndl);
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		// half of the sun behind it comes through, warm, in the cloth's own colour once more
		vec3 lit = LIGHT_COLOR * sh * (front + through * vec3(1.07, 1.0, 0.88) * (0.14 + 0.56 * ALBEDO));
		// (and what lies in shade still has the bright yard behind it, and the warm sand below)
		vec3 glow = mv_ambient_at(n, front, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * mix(vec3(1.0), vec3(1.76, 1.55, 1.30), (1.0 - front) * mv_light.y);
		if (v_i.z < 0.5 || abs(v_i.z - 4.0) < 0.5) glow += LIGHT_COLOR * vec3(0.150, 0.118, 0.076) * UV.y * UV.y * mv_light.y;
		DIFFUSE_LIGHT += (lit + glow) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * (0.35 + 0.65 * abs(ndl)) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
