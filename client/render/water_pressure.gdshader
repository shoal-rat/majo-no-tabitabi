// The broom's pressure waves: one step of the web's wave field (src/world/water/pressure-field.js press + step) on a
// fixed world grid of n x n nodes `cell` m apart, round the brush. Ping-pong between two SubViewports
// (systems/water/pressure.gd): `state` is the other buffer, R height (m), G the height one step before, B breaking
// froth 0..1. The window follows the brush by whole cells (`shift`: new origin - old, in cells), so the waves stay put
// on the water. The brush's press (a trough under it, a shoulder each side, a rebound shoulder at planing speed and
// the whitewater right behind the bristles) is added before the step, at the node and at its four neighbours.
// Not ported: the web's wet mask (shore loss, the press skipping cells across a tongue of land); the water masks the
// field by its own depth instead.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

uniform sampler2D state : filter_nearest, repeat_disable;
uniform int n = 112;
uniform float cell = 0.64;
uniform ivec2 shift = ivec2(0);
uniform bool clear_all = false;
uniform vec2 origin = vec2(0.0);   // world xz of node (0, 0)
uniform vec4 src = vec4(0.0);      // brush x, z and unit direction dx, dz (relative to the current)
uniform vec4 src_k = vec4(0.0);    // speed (m/s), drive 0..1 (0: no press), turn -1..1, time (s)

const float STEP = 0.025;                 // web STEP = 1 / 40
const float WAVE_SPEED = 6.7;
const float DECAY = 0.9740915;            // exp(-1.05 * STEP)
const float FOAM_DECAY = 0.9417645;       // exp(-2.4 * STEP): the arms drag a fringe of froth 2-3 m wide behind them

vec3 old_at(ivec2 c) {
	ivec2 o = c + shift;
	if (clear_all || o.x < 0 || o.y < 0 || o.x >= n || o.y >= n) return vec3(0.0);
	return texelFetch(state, o, 0).rgb;
}

// the brush's push at node c: x height added (to both time levels), y froth added, z whitewater floor
vec3 press(ivec2 c) {
	float drive = src_k.y;
	if (drive <= 0.0 || c.x < 1 || c.y < 1 || c.x > n - 2 || c.y > n - 2) return vec3(0.0);
	vec2 o = origin + vec2(c) * cell - src.xy;
	float dx = src.z, dz = src.w, speed = src_k.x, turn = src_k.z, time = src_k.w;
	float width = 0.87 + 0.73 * drive, len = 1.24 + 1.15 * drive;
	float fast = smoothstep(28.0, 34.0, speed);
	float turning = smoothstep(18.0, 28.0, speed) * abs(turn);
	float reach = width * 2.8 + len + 2.2 * fast + 0.65 * turning + cell;
	if (abs(o.x) > reach || abs(o.y) > reach) return vec3(0.0);
	float push = speed * STEP * drive / (1.77245 * len);
	float pulse = sin(11.0 * time) * 0.13 + sin(17.7 * time) * 0.09;
	float across = o.y * dx - o.x * dz, along = o.x * dx + o.y * dz;
	float side = across < 0.0 ? -1.0 : 1.0, bank = side * turn;
	float outer = max(0.0, bank);
	// at planing speed the water thrown outboard rebounds in a second shoulder; a turn feeds the outside arc first
	float split = 0.57 * fast + 0.32 * turning * outer * (1.0 - 0.55 * fast);
	float ridge_x = width * (1.44 + 0.31 * bank + side * 0.07 * pulse) + outer * 0.27 * turning;
	float u = across / width, v = (abs(across) - ridge_x) / (0.50 + 0.29 * drive + 0.12 * bank);
	float tip = along / len, aft = (along + 0.62 * abs(across)) / len;
	float trough = -1.04 * exp(-u * u - tip * tip);
	float load = 0.88 + 0.46 * bank + side * pulse;
	float ridge = load * (1.0 - 0.44 * split) * exp(-v * v - aft * aft);
	float ret = 0.0;
	if (split > 0.002) {
		float gap = 2.0 + 0.88 * fast + 0.62 * outer;
		float dist = abs(across) - ridge_x;
		float crest = (dist - gap) / (0.65 + 0.14 * outer);
		float hollow = (dist - 0.54 * gap) / (0.66 + 0.10 * outer);
		float delayed = (along + 0.46 * abs(across) + 1.55 + 1.45 * fast) / (len * 1.16);
		ret = load * split * exp(-delayed * delayed) * (0.98 * exp(-crest * crest) - 0.83 * exp(-hollow * hollow));
	}
	float white = (along < 0.4 && along > -2.5) ? min(1.0, 1.5 * drive) * exp(-u * u * 1.4) : 0.0;
	return vec3(push * (trough + ridge + ret), max(0.0, ridge * push - 0.021) * 0.62, white);
}

float h_at(ivec2 c) {
	return old_at(c).r + press(c).x;
}

void fragment() {
	ivec2 c = ivec2(FRAGCOORD.xy);
	vec3 s = old_at(c);
	vec3 pc = press(c);
	float a = s.r + pc.x;
	float prev = s.g + pc.x;
	float froth = max(min(1.0, s.b + pc.y), pc.z);
	if (c.x < 1 || c.y < 1 || c.x > n - 2 || c.y > n - 2) {
		COLOR = vec4(0.0, a, 0.0, 1.0);
	} else {
		float lap = h_at(c - ivec2(1, 0)) + h_at(c + ivec2(1, 0)) + h_at(c - ivec2(0, 1)) + h_at(c + ivec2(0, 1)) - 4.0 * a;
		// the outer band absorbs the waves leaving the window, so they do not reflect from its square edge
		float border = float(min(min(min(c.x, c.y), min(n - 1 - c.x, n - 1 - c.y)), 5)) * 0.2;
		float loss = 0.70 + 0.30 * border;
		float k_wave = pow(WAVE_SPEED * STEP / cell, 2.0);
		float d = (a - prev) * DECAY + k_wave * lap;
		float next = (a + d * loss) * (0.985 + 0.015 * loss);
		froth = max(froth * FOAM_DECAY, 0.8 * smoothstep(0.012, 0.112, -lap));   // every sharp crest breaks white
		COLOR = vec4(next, a, froth, 1.0);
	}
}
