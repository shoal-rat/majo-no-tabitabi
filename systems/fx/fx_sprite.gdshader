// fx particles, draw pass: the procedural soft sprites of the web atlas (src/fx/atlas.js) drawn analytically, so they
// stay soft at any size and need no texture. Premultiplied blending: a particle's additive share (CUSTOM.z) is light,
// the rest is soft alpha that takes the sky's light (smoke, dust, debris dim at night, glows do not). Soft particles:
// they fade where they meet the ground instead of cutting a hard line.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled;

// sprite ids: systems/fx/specs.gd S
uniform int sprite = 0;
uniform int mode = 0;          // 0 camera-facing (turns with the particle angle), 1 as the particle transform (streaks), 2 flat
uniform float lit = 0.0;       // how much the soft share takes the sky light
uniform float soft_depth = 0.45;
uniform vec2 intensity = vec2(1.0);   // the spec's I (birth, death): the soft share's opacity, the additive share's light
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

global uniform vec3 mv_hemi_sky;
global uniform vec3 mv_hemi_gnd;
global uniform vec3 mv_sun_col;
global uniform vec3 mv_sun_dir;

varying vec4 v_cu;
varying vec3 v_k;      // intensity now, additive budget (big on screen = dimmer), near fade

void vertex() {
	// web particles.js: soft-compress light above 2 and dim quads that cover much of the screen, so a stack of
	// flashes and glows reads as glowing colour, never a white sheet; never slap a big quad across the lens
	vec3 vo = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float dz = max(-vo.z, 0.1);
	float ksz = length(MODEL_MATRIX[0].xyz);
	float scr = ksz * abs(PROJECTION_MATRIX[1][1]) / dz;   // abs: the y scale is negative in the sky's HDR view (flipped target)
	float i0 = mix(intensity.x, intensity.y, clamp(INSTANCE_CUSTOM.y, 0.0, 1.0));
	v_k = vec3(i0, 1.0 / (1.0 + max(scr - 0.25, 0.0) * 2.5), smoothstep(0.35, 1.6, dz));
	if (mode == 0) {
		float c = cos(INSTANCE_CUSTOM.x);
		float s = sin(INSTANCE_CUSTOM.x);
		mat4 w = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
		w = w * mat4(vec4(c, -s, 0.0, 0.0), vec4(s, c, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * w;
		float k = length(MODEL_MATRIX[0].xyz);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(k, 0.0, 0.0, 0.0), vec4(0.0, k, 0.0, 0.0), vec4(0.0, 0.0, k, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
	v_cu = INSTANCE_CUSTOM;
}

// smoothstep that also takes reversed edges (GLSL leaves edge0 >= edge1 undefined; Metal returns garbage)
float sst(float e0, float e1, float x) {
	return e0 < e1 ? smoothstep(e0, e1, x) : 1.0 - smoothstep(e1, e0, x);
}

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.03 + 7.1) * 0.3 + vnoise(p * 4.1 + 3.7) * 0.15;
}

float lineband(float d, float w) {
	return exp(-(d * d) / (w * w));
}

// x = coverage (0..1), y = hot core (0..1)
// the web atlas smoke cell's volume (atlas.js drawSmoke): lit from the upper left, shaded toward the lower right (a
// linear ramp, 8 % dark at .45 of the way, 52 % at the far corner), with soft creases inside the silhouette
float smoke_shade(vec2 uv, float seed) {
	vec2 e = vec2(1.2, 1.6);
	float t = clamp(dot(uv - vec2(-0.6, -0.75), e) / dot(e, e), 0.0, 1.0);
	float dark = t < 0.45 ? 0.08 * t / 0.45 : 0.08 + 0.44 * (t - 0.45) / 0.55;
	float n = fbm(uv * 2.3 + seed * 17.0);
	dark += 0.13 * sst(0.42, 0.3, n) * sst(1.0, 0.4, length(uv));
	return 1.0 - dark;
}

vec2 shape_of(vec2 uv, float seed) {
	float r = length(uv);
	float ang = atan(uv.y, uv.x);
	if (sprite == 0) { // GLOW
		return vec2(exp(-r * r * 4.5) * (1.0 - sst(0.75, 1.0, r)), exp(-r * r * 28.0));
	} else if (sprite == 1) { // DOT
		return vec2((exp(-r * r * 10.0) + 0.3 * exp(-r * r * 3.0)) * (1.0 - sst(0.8, 1.0, r)), exp(-r * r * 40.0));
	} else if (sprite == 2) { // STAR4
		float rays = max(exp(-abs(uv.x) * 16.0) * (1.0 - abs(uv.y)), exp(-abs(uv.y) * 16.0) * (1.0 - abs(uv.x)));
		float diag = max(exp(-abs(uv.x + uv.y) * 22.0), exp(-abs(uv.x - uv.y) * 22.0)) * max(0.0, 1.0 - r * 1.6) * 0.5;
		return vec2(clamp(rays + diag + exp(-r * r * 14.0) * 0.8, 0.0, 1.0), exp(-r * r * 60.0));
	} else if (sprite == 3) { // SPARK (long quad, head at +y)
		float a = exp(-uv.x * uv.x * 7.0) * (1.0 - sst(0.7, 1.0, abs(uv.y)));
		return vec2(a * (0.35 + 0.65 * sst(-1.0, 0.8, uv.y)), exp(-uv.x * uv.x * 30.0) * sst(-0.2, 0.7, uv.y));
	} else if (sprite == 4) { // SMOKE (billowy; a warm heart when it is light)
		float n = fbm(uv * 1.7 + seed * 31.0);
		float rr = r + (n - 0.5) * 0.9;
		float a = sst(1.0, 0.15, rr) * sst(1.0, 0.6, r);   // the noise never reaches the quad's edge
		return vec2(a * (0.45 + 0.8 * n), sst(0.6, 0.0, rr) * n * 1.4);
	} else if (sprite == 5) { // RING
		return vec2(lineband(r - 0.82, 0.07) + 0.12 * exp(-r * r * 3.0) * sst(0.9, 0.5, r), lineband(r - 0.82, 0.025));
	} else if (sprite == 6) { // PUFF_RING
		float n = vnoise(vec2(ang * 3.0 + seed * 20.0, r * 3.0));
		return vec2(lineband(r - 0.7, 0.16 + 0.06 * n) * (0.55 + 0.7 * n) * sst(1.0, 0.85, r), 0.0);
	} else if (sprite == 7) { // SHARD (crystal facet)
		vec2 q = vec2(uv.x * (1.4 + seed), uv.y);
		float d = abs(q.x) * 2.0 + abs(q.y);
		float a = sst(1.0, 0.9, d);
		float face = q.x > 0.0 ? 0.55 : 1.0;
		return vec2(a * face, sst(0.92, 0.99, d) * a + exp(-abs(q.x) * 30.0) * a * 0.6);
	} else if (sprite == 8) { // CHUNK (rock, lit from above)
		float e = 0.72 + 0.16 * sin(ang * 3.0 + seed * 20.0) + 0.08 * sin(ang * 5.0 + seed * 7.0);
		float a = sst(e, e - 0.1, r);
		float shade = 0.55 + 0.45 * clamp(dot(uv, vec2(-0.5, 0.8)) + 0.4, 0.0, 1.0);
		return vec2(a * shade, 0.0);
	} else if (sprite == 9) { // LEAF
		vec2 q = uv;
		float a = sst(1.0, 0.92, length(q - vec2(0.55, 0.0))) * sst(1.0, 0.92, length(q + vec2(0.55, 0.0)));
		a *= sst(-1.0, -0.8, q.y) * sst(1.0, 0.8, q.y);
		return vec2(a * (1.0 - 0.35 * lineband(q.x, 0.04)), 0.0);
	} else if (sprite == 10) { // FLAME (teardrop, tip up)
		float y = uv.y * 0.5 + 0.5;
		float n = fbm(vec2(uv.x * 1.6 + seed * 9.0, y * 2.2 - seed * 5.0));
		float w = sqrt(max(0.0, 1.0 - y)) * 0.75 * (0.75 + 0.5 * n) * sst(0.0, 0.18, y);
		float x = abs(uv.x + (n - 0.5) * 0.4 * y);
		float a = sst(w, w * 0.35, x) * sst(1.0, 0.6 + 0.3 * n, y);
		return vec2(a, sst(0.55, 0.0, x / max(w, 0.01)) * sst(0.75, 0.1, y) * a);
	} else if (sprite == 11) { // FORK (lightning)
		float y = uv.y;
		float off = (vnoise(vec2(y * 4.0, seed * 50.0)) - 0.5) * 0.7 + (vnoise(vec2(y * 11.0, seed * 31.0)) - 0.5) * 0.22;
		float d = abs(uv.x - off);
		float br = y > 0.0 ? abs(uv.x - off - y * (seed > 0.5 ? 0.7 : -0.7)) : 9.0;
		float a = max(lineband(d, 0.05) + 0.35 * lineband(d, 0.2), (lineband(br, 0.04) + 0.25 * lineband(br, 0.15)) * 0.8);
		a *= 1.0 - sst(0.75, 1.0, abs(y));
		return vec2(clamp(a, 0.0, 1.0), lineband(d, 0.02));
	} else if (sprite == 12) { // CRESCENT
		float a = sst(0.85, 0.75, r) * sst(0.62, 0.74, length(uv - vec2(0.32, 0.2)));
		return vec2(a, a * 0.4);
	} else if (sprite == 13) { // SNOW (six arms)
		float a = 0.0;
		for (int i = 0; i < 3; i++) {
			float t = float(i) * 1.0472;
			float d = abs(dot(uv, vec2(-sin(t), cos(t))));
			a += lineband(d, 0.05) * sst(0.95, 0.2, r);
		}
		return vec2(clamp(a + exp(-r * r * 30.0), 0.0, 1.0), exp(-r * r * 50.0));
	} else if (sprite == 14) { // SLASH (one arc stroke)
		float arc = lineband(r - 0.72, 0.07 + 0.05 * (uv.y * 0.5 + 0.5));
		return vec2(arc * sst(-0.55, 0.45, uv.y) * sst(1.0, 0.8, uv.y), lineband(r - 0.72, 0.02) * sst(0.0, 0.6, uv.y));
	} else if (sprite == 15) { // SPIRAL
		float ph = ang * 2.0 + log(max(r, 0.02)) * 4.5;
		float a = sst(0.5, 1.0, cos(ph)) * sst(1.0, 0.5, r) * sst(0.05, 0.2, r);
		return vec2(a, 0.0);
	} else if (sprite == 16) { // FEATHER
		float w = 0.32 * (1.0 - uv.y * uv.y);
		float barbs = 0.75 + 0.25 * sin((uv.y + abs(uv.x)) * 40.0);
		float a = sst(w, w - 0.08, abs(uv.x)) * sst(1.0, 0.85, abs(uv.y)) * barbs;
		return vec2(a, lineband(uv.x, 0.03) * 0.3);
	} else if (sprite == 17) { // PAPER (slip, folded)
		float a = sst(0.62, 0.55, abs(uv.x)) * sst(0.92, 0.85, abs(uv.y));
		return vec2(a * (uv.x > 0.0 ? 0.85 : 1.0), 0.0);
	} else if (sprite == 18) { // PETAL
		vec2 q = vec2(uv.x / (0.62 * (0.55 + 0.45 * (uv.y * 0.5 + 0.5))), uv.y);
		float a = sst(1.0, 0.85, length(q)) * (1.0 - lineband(uv.x, 0.03) * sst(0.6, 1.0, uv.y));
		return vec2(a, 0.0);
	} else if (sprite == 19) { // BUBBLE
		float a = lineband(r - 0.8, 0.09) + 0.15 * sst(0.85, 0.0, r) + exp(-dot(uv - vec2(-0.35, 0.35), uv - vec2(-0.35, 0.35)) * 60.0);
		return vec2(clamp(a, 0.0, 1.0), 0.0);
	} else if (sprite == 20) { // RAY (long soft beam)
		float a = exp(-uv.x * uv.x * 9.0) * pow(max(0.0, 1.0 - abs(uv.y)), 1.3);
		return vec2(a, exp(-uv.x * uv.x * 60.0) * (1.0 - abs(uv.y)));
	} else if (sprite == 21) { // RUNE (a small glyph)
		float a = lineband(r - 0.78, 0.05) * 0.8;
		float k = floor(seed * 4.0);
		a = max(a, lineband(uv.x, 0.06) * step(abs(uv.y), 0.6));
		a = max(a, lineband(abs(uv.y + 0.1 * k) - 0.3, 0.06) * step(abs(uv.x), 0.42));
		a = max(a, lineband(dot(uv, normalize(vec2(1.0, k - 1.5))), 0.05) * step(r, 0.55));
		return vec2(a * sst(1.0, 0.9, r), lineband(r - 0.78, 0.02));
	}
	return vec2(exp(-r * r * 4.0), 0.0);
}

void fragment() {
	float seed = fract(v_cu.w);
	vec2 sh = shape_of(UV * 2.0 - 1.0, seed);
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float scene = -vp.z / vp.w;
	float soft = clamp((scene + VERTEX.z) / soft_depth, 0.0, 1.0);
	// web fxOut: the additive share is light (tint x I), the soft share is the tint lit by the sky with I as opacity
	float add = clamp(v_cu.z, 0.0, 1.0);
	float i0 = max(v_k.x, 1e-3);
	vec3 tint = COLOR.rgb / i0;                       // the process pass multiplied I (and any flicker) in
	float env = COLOR.a * v_k.z;
	float cov = clamp(sh.x, 0.0, 1.0) * soft;
	float i_add = (i0 <= 2.0 ? i0 : 2.0 + log(i0 - 1.0)) * v_k.y;
	vec3 amb = clamp(mv_hemi_sky * 0.9 + mv_hemi_gnd * 0.15 + mv_sun_col * 0.25 * clamp(mv_sun_dir.y * 3.0 + 0.2, 0.0, 1.0), vec3(0.03), vec3(1.1));
	vec3 base = tint * mix(vec3(1.0), amb, lit);
	if (sprite == 4) {
		base *= smoke_shade(UV * 2.0 - 1.0, seed);
	}
	float a = cov * clamp(i0, 0.0, 1.0) * env * (1.0 - add);
	float mx = max(tint.r, max(tint.g, tint.b));
	vec3 hot = mix(tint, vec3(mx) * vec3(1.0, 0.86, 0.6), clamp(sh.y, 0.0, 1.0) * 0.45);   // hot cores lean gold-white
	vec3 glow = hot * (i_add * env * add) * (1.0 + sh.y * 1.6) * cov;
	ALBEDO = base * a + glow;
	ALPHA = clamp(a, 0.0, 1.0);
}
