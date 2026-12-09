// fx flame cards: every burning grass cell in one instanced draw. Port of the web's anime fire (src/elements/flames.js):
// a camera-turned card per cell; two octaves of rising noise run through a teardrop mask, so each tongue licks upward,
// splits into two or three tips and flickers on its own phase. Dark-red soft edge, orange-red body, orange heat and a
// golden heart that stays under the bloom threshold (never white). Cards come in three layers by seed (back: big, dim,
// red; front: small, hot) for depth. Premultiplied: mostly painted colour, a little light from the heart.
// Instance transform: origin = cell foot, basis scale = card size (m). Custom data: x strength 0..1 (0 hides), y seed,
// z layer + 1 (0: picked by seed), w height / width (0: the height follows the strength). A tongue with z and w set is
// the web's tongue(w, h, heat, layer): width = size, height = size x w, heat = strength.
// The web's other card kinds share the draw (custom z = kind): 10 ember and 11 smoke, stateless loops (born at a
// random spot of the source, rising, drifting downwind, reborn: web emberLoop / smokeLoop), and 12 the firelight pooled
// on the ground. Their basis columns carry numbers, not a rotation: x = (spread m, rise m, puff size m), y = (wind x,
// wind z m/s, rate 1/s; a negative rate is the -phase of a timed card the CPU places), z = (swirl m, -, -); a glow
// card's x = (width, depth, -).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, skip_vertex_transform;

uniform float now = 0.0;
global uniform vec4 mv_wind;
global uniform vec4 mv_sky;      // x night
global uniform vec3 mv_hemi_sky;
global uniform vec3 mv_sun_col;
varying vec4 v_d;      // strength (heat), seed, layer, near fade
varying vec4 v_x;      // kind (0 tongue, 10 ember, 11 smoke, 12 glow), loop phase, card uv

float h11(float n) { return fract(sin(n * 127.1 + 0.37) * 43758.5453); }

// the web's looping ember / smoke and the ground glow (elements/flames.js VS, types 2-4)
vec3 loop_vertex(vec3 vtx, vec3 o, float kind, float seed, mat4 mm, mat4 iv, out float ph, out float near, out vec2 c) {
	vec3 cam_right = iv[0].xyz;
	vec3 cam_up = iv[1].xyz;
	vec3 cam = iv[3].xyz;
	c = vec2(vtx.x, vtx.y + 0.5);   // web position: x -.5..+.5, y 0..1
	vec3 wp;
	ph = 0.0;
	near = 1.0;
	if (kind > 11.5) {   // firelight pooled on the ground: a flat card .35 m up
		wp = o + vec3(c.x * mm[0].x, 0.35, (c.y - 0.5) * mm[0].y);
	} else {
		vec3 a = mm[0].xyz;   // spread, rise, puff size
		vec3 b = mm[1].xyz;   // wind x, wind z, rate (< 0: -phase of a timed card the CPU moves, web emitTimed)
		vec3 p = o;
		if (b.z < 0.0) {
			ph = -b.z;
		} else {
			float life = 1.0 / max(b.z, 1e-3);
			ph = fract(now * b.z + h11(seed * 13.7));
			float a0 = h11(seed * 3.1) * 6.2832;
			float r0 = sqrt(h11(seed * 5.7)) * a.x;
			float sw = mm[2].x;
			if (kind < 10.5 && sw > 0.0) {
				float ang = a0 + ph * 5.5;
				float rr = r0 * 0.6 + sw * (0.5 + ph);
				p = o + vec3(cos(ang) * rr, 0.0, sin(ang) * rr);
			} else {
				p = o + vec3(cos(a0) * r0, 0.0, sin(a0) * r0);
			}
			p.xz += b.xy * (0.5 * ph * life);
			p.y += a.y * ph * (1.45 - 0.45 * ph);
		}
		if (kind < 10.5) {   // ember: a hot speck, a little taller than wide
			p.x += sin(ph * 9.0 + seed * 20.0) * 0.3 * ph;
			p.z += cos(ph * 7.0 + seed * 11.0) * 0.3 * ph;
			float s = 0.1 * (1.0 - 0.45 * ph) * (0.7 + 0.6 * h11(seed));
			wp = p + cam_right * (c.x * s) + cam_up * ((c.y - 0.5) * s * 3.2);
		} else {   // smoke: a turning puff that swells as it rises
			float s = a.z * mix(0.55, 1.35, ph);
			float rot = seed * 6.2832 + ph * (h11(seed * 2.3) - 0.5) * 2.4;
			vec2 l = vec2(c.x, c.y - 0.5);
			l = vec2(l.x * cos(rot) - l.y * sin(rot), l.x * sin(rot) + l.y * cos(rot));
			wp = p + (cam_right * l.x + cam_up * l.y) * s;
			near = smoothstep(0.5, 1.2, length(cam - p) / max(s, 0.5));
		}
	}
	return wp;
}

void vertex() {
	float sz = length(MODEL_MATRIX[0].xyz);
	vec3 o = MODEL_MATRIX[3].xyz;
	float str = INSTANCE_CUSTOM.x;
	float seed = INSTANCE_CUSTOM.y;
	if (INSTANCE_CUSTOM.z > 9.5) {
		float ph;
		float near;
		vec2 c;
		vec3 wp = loop_vertex(VERTEX, o, INSTANCE_CUSTOM.z, seed, MODEL_MATRIX, INV_VIEW_MATRIX, ph, near, c);
		VERTEX = str > 0.001 ? (VIEW_MATRIX * vec4(wp, 1.0)).xyz : vec3(0.0, 0.0, 10.0);
		v_d = vec4(str, seed, 1.0, near);
		v_x = vec4(INSTANCE_CUSTOM.z, ph, c);
	} else {
	float layer = INSTANCE_CUSTOM.z > 0.5 ? INSTANCE_CUSTOM.z - 1.0 : floor(h11(seed * 7.31) * 2.999);
	float aspect = INSTANCE_CUSTOM.w;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	// stands on its foot, turns to the camera and tilts back a little when seen from above
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), cam_up, 0.4));
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	right = normalize(right - up * dot(right, up));
	float lsz = aspect > 0.0 ? sz : sz * (1.25 - 0.2 * layer);   // back cards bigger, front ones smaller
	float t = now * (0.9 + 0.3 * h11(seed * 7.0)) + seed * 37.0;
	float h = (aspect > 0.0 ? sz * aspect : lsz * (0.85 + 0.9 * min(str, 1.2))) * (1.0 + 0.09 * sin(t * 6.1) + 0.05 * sin(t * 13.3 + 1.7));
	float y = VERTEX.y + 0.5;
	float sway = (0.09 * sin(t * 2.3 + y * 2.2) + 0.045 * sin(t * 4.9 - y * 4.6)) * y;
	vec3 wp = o + right * ((VERTEX.x + sway) * lsz) + up * (y * h);
	// tips lean downwind
	vec2 lean = mv_wind.xy * (0.4 + mv_wind.z) * 0.25 * h;
	wp.xz += lean * y * y;
	wp.y -= length(lean) * y * y * 0.3;
	vec3 to_cam = cam - o;
	wp += normalize(to_cam) * ((layer - 1.0) * 0.3 + 0.1) * lsz;
	float dc = length(to_cam - vec3(0.0, h * 0.4, 0.0));
	VERTEX = str > 0.001 ? (VIEW_MATRIX * vec4(wp, 1.0)).xyz : vec3(0.0, 0.0, 10.0);
	v_d = vec4(str, seed, layer, smoothstep(0.35, 1.0, dc / max(1.2, h * 0.9)));
	v_x = vec4(0.0);
	}
}

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
// a tileable-texture stand-in: value noise, contrast pushed so it spans 0..1 like the web noise texture
float tn(vec2 p) {
	float v = vn(p) * 0.65 + vn(p * 2.03 + 11.0) * 0.35;
	return clamp((v - 0.5) * 1.6 + 0.5, 0.0, 1.0);
}

// web uAmbient (fx/fx.js updateAmbientLight): roughly the light on the ground, hemi x .55 + sun x .32, floored
vec3 web_ambient() {
	return max(mv_hemi_sky / 0.92 * 0.55 + mv_sun_col * 0.32, vec3(0.1, 0.11, 0.16));
}

void fragment() {
	float heat = v_d.x;
	float seed = v_d.y;
	if (v_x.x > 9.5) {
		vec2 uv = v_x.zw;   // web vUv: x 0..1, y 0..1 up
		uv.x += 0.5;
		float ph = v_x.y;
		float night = mv_sky.x;
		if (v_x.x > 11.5) {   // firelight on the ground: light only
			float g = max(0.0, 1.0 - length(uv - 0.5) * 2.0);
			g *= g;
			float fl = 0.85 + 0.15 * sin(now * 11.0 + seed * 40.0);
			ALBEDO = vec3(1.0, 0.42, 0.1) * g * heat * (0.02 + 0.24 * night) * fl;   // web glowK: an HDR budget, pools overlap
			ALPHA = 0.0;
		} else if (v_x.x < 10.5) {   // ember: twinkles and cools as it rises
			float g = 1.0 - smoothstep(0.0, 1.0, length((uv - 0.5) * 2.0));
			g *= g;
			float tw = 0.6 + 0.4 * sin(now * 17.0 + seed * 50.0);
			float fade = smoothstep(0.0, 0.08, ph) * (1.0 - smoothstep(0.5, 1.0, ph));
			vec3 col = mix(vec3(1.5, 0.36, 0.05), vec3(1.7, 0.9, 0.32), g * (1.0 - ph)) * heat * (1.0 - 0.25 * night);
			ALBEDO = col * g * tw * fade;
			ALPHA = 0.0;
		} else {   // smoke: a soft rolling puff lit like the ground, warm underneath while it is near the flames
			float n = tn((uv * 0.55 + vec2(seed * 3.7, seed * 1.3 - ph * 0.25)) * 4.0);
			float m2 = tn((uv * 1.2 + vec2(seed * 1.9, -ph * 0.6)) * 8.0 + 23.0);
			float d = length(uv - 0.5) * 2.0 + (n - 0.5) * 0.8 + (m2 - 0.5) * 0.3;
			float m = 1.0 - smoothstep(0.4, 1.0, d);
			float env = smoothstep(0.0, 0.18, ph) * pow(1.0 - ph, 1.4);
			float a = m * env * heat * v_d.w;
			if (a < 0.004) {
				discard;
			}
			vec3 col = mix(vec3(0.1, 0.094, 0.092), vec3(0.36, 0.34, 0.335), clamp(n * 0.8 + uv.y * 0.45 - 0.15, 0.0, 1.0)) * web_ambient();
			col += vec3(0.3, 0.07, 0.008) * pow(1.0 - ph, 3.0) * (1.0 - uv.y) * (0.4 + 0.8 * night);
			ALBEDO = col * a;
			ALPHA = a;
		}
	} else {
	float layer = v_d.z;
	float lm = min(layer, 1.0);
	float fr = max(layer - 1.0, 0.0);
	float x = UV.x - 0.5;
	float y = 1.0 - UV.y;
	float sp = 0.85 + 0.3 * h11(seed * 3.3);
	// two octaves of rising noise: the big one sways and splits the tongue, the fine one eats it from the top
	float n1 = tn(vec2(x * 0.7 + seed * 3.1, y * 0.5 - now * 0.8 * sp) * 4.0);
	float n2 = tn(vec2(x * 1.5 - seed * 1.7, y * 1.0 - now * 1.7 * sp) * 4.0 + 17.0);
	float n3 = tn(vec2(x * 2.6 + seed * 5.3, y * 0.9 - now * 2.3 * sp) * 4.0 + 41.0);
	float flick = 0.9 + 0.1 * sin(now * 9.0 + seed * 23.0) * sin(now * 4.1 + seed * 9.0);
	float xd = x + (n1 - 0.5) * 0.5 * y;
	float w = 0.47 * pow(max(1.0 - y, 0.0), 0.4) * smoothstep(-0.05, 0.25, y);   // round foot, broad shoulders
	float s = 1.0 - abs(xd) / max(w, 1e-3);
	float eat = (1.0 - n2) * (0.15 + 0.85 * y) * 0.95 + (1.0 - n3) * y * y * 0.75;
	float F = (s - eat - y * 0.08 + 0.08 * (layer - 1.0)) * flick;
	float a = smoothstep(0.0, 0.07, F);
	if (a < 0.004) {
		discard;
	}
	// the hot heart: small, low, its own flicker
	float yc = y / (0.46 + 0.1 * fr);
	float xc = x + (n1 - 0.5) * 0.3 * y;
	float wc = 0.19 * pow(max(1.0 - yc, 0.0), 0.5) * smoothstep(-0.05, 0.25, yc);
	float Fc = 1.0 - abs(xc) / max(wc, 1e-3) - (1.0 - n2) * 0.8 * yc;
	float core = smoothstep(0.05, 0.3, Fc) * clamp(heat * 1.2 - 0.15, 0.0, 1.0) * (0.35 + 0.65 * lm);
	float T = smoothstep(0.06, 0.4, F);
	vec3 c_edge = mix(vec3(0.13, 0.009, 0.001), vec3(0.25, 0.02, 0.002), lm);
	vec3 c_body = mix(vec3(0.3, 0.04, 0.002), vec3(0.5, 0.085, 0.002), lm);
	vec3 c_hot = vec3(0.8, 0.2, 0.004);
	vec3 c_core = vec3(0.95, 0.48, 0.02);
	vec3 col = mix(c_edge, c_body, smoothstep(0.0, 0.45, T));
	col = mix(col, c_hot, smoothstep(0.55, 1.0, T) * (0.3 + 0.7 * lm) * min(heat * 1.3, 1.0));
	col = mix(col, c_core, core);
	col *= (0.75 + 0.25 * min(heat, 1.0)) * (1.0 - 0.2 * mv_sky.x);
	float alpha = a * mix(0.5, 0.94, T) * mix(0.82, 0.95, lm) * clamp(heat * 1.6, 0.0, 1.0) * v_d.w;
	float a2 = alpha * (1.0 - 0.3 * core);
	ALBEDO = col * a2 + col * core * 0.3 * alpha;
	ALPHA = a2;
	}
}
