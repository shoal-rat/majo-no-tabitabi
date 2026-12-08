// fx flame cards: every burning grass cell in one instanced draw. Port of the web's anime fire (src/elements/flames.js):
// a camera-turned card per cell; two octaves of rising noise run through a teardrop mask, so each tongue licks upward,
// splits into two or three tips and flickers on its own phase. Dark-red soft edge, orange-red body, orange heat and a
// golden heart that stays under the bloom threshold (never white). Cards come in three layers by seed (back: big, dim,
// red; front: small, hot) for depth. Premultiplied: mostly painted colour, a little light from the heart.
// Instance transform: origin = cell foot, basis scale = card size (m). Custom data: x strength 0..1 (0 hides), y seed,
// z layer + 1 (0: picked by seed), w height / width (0: the height follows the strength). A tongue with z and w set is
// the web's tongue(w, h, heat, layer): width = size, height = size x w, heat = strength.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, skip_vertex_transform;

uniform float now = 0.0;
global uniform vec4 mv_wind;
varying vec4 v_d;      // strength (heat), seed, layer, near fade

float h11(float n) { return fract(sin(n * 127.1 + 0.37) * 43758.5453); }

void vertex() {
	float sz = length(MODEL_MATRIX[0].xyz);
	vec3 o = MODEL_MATRIX[3].xyz;
	float str = INSTANCE_CUSTOM.x;
	float seed = INSTANCE_CUSTOM.y;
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

void fragment() {
	float heat = v_d.x;
	float seed = v_d.y;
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
	col *= 0.75 + 0.25 * min(heat, 1.0);
	float alpha = a * mix(0.5, 0.94, T) * mix(0.82, 0.95, lm) * clamp(heat * 1.6, 0.0, 1.0) * v_d.w;
	float a2 = alpha * (1.0 - 0.3 * core);
	ALBEDO = col * a2 + col * core * 0.3 * alpha;
	ALPHA = a2;
}
