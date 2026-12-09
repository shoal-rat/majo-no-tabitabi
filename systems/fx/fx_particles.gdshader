// fx particles, process pass: one shader for every spec in systems/fx/specs.gd (web src/fx/particles.js, the analytic
// particle pool, re-done as a GPUParticles3D process shader). Emission shapes, cone / outward launches, world gravity and
// drag, wind, turbulence, swirl and pull (tornado, charge), size growth, colour and intensity envelopes, and the share
// of additive light that turns into soft alpha over life (fire born as light, dies as soot).
//
// Particles live in world space (local_coords off). The node's transform aims the launch (+Y = aim) and scales the
// whole effect (positions, speeds, gravity, sizes), so one pooled node serves any burst size.
// CUSTOM: x angle (rad), y age 0..1, z additive share, w = life in ms (integer part) + a per-particle random (fraction).
shader_type particles;
render_mode disable_force;

uniform vec4 col_a = vec4(1.0);        // start colour (linear); each particle picks between a and b
uniform vec4 col_b = vec4(1.0);
uniform vec4 col_end = vec4(0.0);      // rgb end colour; a = how far toward it by the end of life
uniform vec4 tint = vec4(0.0);         // the caller's colour; a = amount (specs that take a colour)
uniform vec2 life = vec2(1.0, 1.0);    // seconds, random between
uniform vec2 size = vec2(0.2, 0.2);    // metres at scale 1
uniform float grow = 1.0;              // size multiplier at the end of life (eased)
uniform vec2 speed = vec2(0.0);        // launch speed m/s
uniform float cone = 3.1416;           // launch half-angle around +Y (radians; PI = any direction)
uniform vec2 up = vec2(0.0);           // extra world-up speed m/s
uniform float outward = 0.0;           // 0..1 bend the launch toward "away from the centre"
uniform float gravity = 0.0;           // m/s² down (world), negative rises
uniform float drag = 0.0;              // 1/s
uniform vec2 spin = vec2(0.0);         // rad/s, random sign
uniform float radius = 0.0;            // emission radius (m, before the node scale)
uniform float height = 0.0;            // column height, or the y offset of the other shapes
uniform int shape = 0;                 // 0 ball, 1 ring, 2 disc, 3 column, 4 shell
uniform vec2 intensity = vec2(1.0);    // brightness at birth / death
uniform float cc = 1.0;                // colour curve: the end colour and the additive share follow age^cc (web cc)
uniform vec2 fade = vec2(0.04, 0.45);  // web fadeIn / fadeOut: fade-in share of life, life fraction where the fade-out starts
uniform vec2 addv = vec2(1.0);         // additive share at birth / death (1 = light, 0 = soft alpha)
uniform vec2 turb = vec2(0.0);         // amplitude (m/s²), spatial frequency
uniform float wind = 0.0;              // how fast it takes the wind (1/s)
uniform float swirl = 0.0;             // rad/s around the emitter's Y axis
uniform float pull = 0.0;              // 1/s² toward the emitter centre
uniform float flicker = 0.0;           // 0..1
uniform float funnel = 0.0;            // column: radius at the foot = (1 - funnel) x radius

global uniform vec4 mv_wind;

uint hash_u(uint x) {
	x = ((x >> 16u) ^ x) * 73244475u;
	x = ((x >> 16u) ^ x) * 73244475u;
	return (x >> 16u) ^ x;
}

float rnd(inout uint s) {
	s = hash_u(s);
	return float(s & 65535u) / 65535.0;
}

vec3 rnd_dir(inout uint s) {
	float z = rnd(s) * 2.0 - 1.0;
	float a = rnd(s) * TAU;
	float r = sqrt(max(0.0, 1.0 - z * z));
	return vec3(r * cos(a), z, r * sin(a));
}

float ease_out(float t) {
	return 1.0 - (1.0 - t) * (1.0 - t);
}

// look at age t: size (m), colour x intensity, envelope alpha
float look_size(float t, float r_size, float sc) {
	return mix(size.x, size.y, r_size) * sc * mix(1.0, grow, ease_out(clamp(t, 0.0, 1.0)));
}

vec4 look_color(float t, float r_col, float r_fl, float l) {
	vec3 c = mix(col_a.rgb, col_b.rgb, r_col);
	c = mix(c, tint.rgb, tint.a);
	c = mix(c, col_end.rgb, col_end.a * pow(clamp(t, 0.0, 1.0), cc));
	float i = mix(intensity.x, intensity.y, t);
	if (flicker > 0.0) {
		i *= 1.0 - flicker * (0.5 + 0.5 * sin(t * l * 47.0 + r_fl * TAU));
	}
	// web particles.js env: a linear fade-in, then the fade-out from fade.y of the life to its end
	float a = clamp(t / max(fade.x, 1e-4), 0.0, 1.0) * (1.0 - smoothstep(min(fade.y, 0.999), 1.0, t));
	return vec4(c * i, a);
}

void start() {
	uint s = hash_u(NUMBER + 1u + RANDOM_SEED);
	float r_life = rnd(s);
	float r_ang = rnd(s);
	float r_keep = rnd(s);
	float l = mix(life.x, life.y, r_life);
	CUSTOM = vec4(r_ang * TAU, 0.0, addv.x, floor(l * 1000.0) + r_keep * 0.999);
	float sc = length(EMISSION_TRANSFORM[0].xyz);
	if (RESTART_POSITION) {
		float a = rnd(s) * TAU;
		float u = rnd(s);
		float v = rnd(s);
		vec3 p = vec3(0.0);
		if (shape == 0) {
			p = rnd_dir(s) * radius * pow(u, 0.3333);
		} else if (shape == 1) {
			p = vec3(cos(a), 0.0, sin(a)) * radius;
		} else if (shape == 2) {
			p = vec3(cos(a), 0.0, sin(a)) * radius * sqrt(u);
		} else if (shape == 3) {
			float rr = radius * mix(1.0 - funnel, 1.0, u) * mix(0.55, 1.0, sqrt(v));
			p = vec3(cos(a) * rr, u * height, sin(a) * rr);
		} else {
			p = rnd_dir(s) * radius;
		}
		if (shape != 3) {
			p.y += height;
		}
		float ct = mix(1.0, cos(cone), rnd(s));
		float st = sqrt(max(0.0, 1.0 - ct * ct));
		float ph = rnd(s) * TAU;
		vec3 d = vec3(st * cos(ph), ct, st * sin(ph));
		vec3 o = shape == 0 || shape == 4 ? p : vec3(p.x, 0.0, p.z);
		if (outward > 0.0 && length(o) > 1e-4) {
			d = normalize(mix(d, normalize(o), outward));
		}
		vec3 v0 = d * mix(speed.x, speed.y, rnd(s));
		TRANSFORM = EMISSION_TRANSFORM * mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(p, 1.0));
		VELOCITY = (EMISSION_TRANSFORM * vec4(v0, 0.0)).xyz + vec3(0.0, mix(up.x, up.y, rnd(s)) * sc, 0.0);
	}
	uint k = uint(r_keep * 16777215.0) + 17u;
	float r_size = rnd(k);
	float r_spin = rnd(k);
	float r_col = rnd(k);
	float r_fl = rnd(k);
	float sz = look_size(0.0, r_size, sc);
	TRANSFORM[0].xyz = vec3(sz, 0.0, 0.0);
	TRANSFORM[1].xyz = vec3(0.0, sz, 0.0);
	TRANSFORM[2].xyz = vec3(0.0, 0.0, sz);
	COLOR = look_color(0.0, r_col, r_fl, l);
}

void process() {
	float l = max(floor(CUSTOM.w) * 0.001, 0.02);
	uint k = uint(fract(CUSTOM.w) * 16777215.0) + 17u;
	float r_size = rnd(k);
	float r_spin = rnd(k);
	float r_col = rnd(k);
	float r_fl = rnd(k);
	float t = CUSTOM.y + DELTA / l;
	CUSTOM.y = t;
	if (t >= 1.0) {
		ACTIVE = false;
	}
	float sc = length(EMISSION_TRANSFORM[0].xyz);
	vec3 pos = TRANSFORM[3].xyz;
	vec3 vel = VELOCITY;
	vel.y -= gravity * sc * DELTA;
	if (wind > 0.0) {
		vec2 wv = mv_wind.xy * (0.8 + 1.6 * mv_wind.z);
		vel.xz += (wv - vel.xz) * min(1.0, wind * DELTA);
	}
	if (turb.x > 0.0) {
		vec3 q = pos * turb.y + vec3(0.0, t * 3.0, 0.0) + r_fl * 9.0;
		vel += vec3(sin(q.y * 1.7 + q.z), sin(q.z * 1.3 + q.x * 0.7 + 2.0), sin(q.x * 1.1 + q.y * 1.9 + 4.0)) * turb.x * sc * DELTA;
	}
	vec3 rel = pos - EMISSION_TRANSFORM[3].xyz;
	if (swirl != 0.0) {
		vec2 h = rel.xz;
		float hl = max(length(h), 0.05);
		vec2 tg = vec2(-h.y, h.x) / hl;
		vec2 want = tg * swirl * hl - h / hl * 0.4 * sc;
		vel.xz = mix(vel.xz, want, min(1.0, 5.0 * DELTA));
	}
	if (pull != 0.0) {
		vel += -rel * pull * DELTA;
		vel *= 1.0 / (1.0 + 3.0 * DELTA);
	}
	vel *= 1.0 / (1.0 + drag * DELTA);
	VELOCITY = vel;
	float sz = look_size(t, r_size, sc);
	TRANSFORM[0].xyz = vec3(sz, 0.0, 0.0);
	TRANSFORM[1].xyz = vec3(0.0, sz, 0.0);
	TRANSFORM[2].xyz = vec3(0.0, 0.0, sz);
	COLOR = look_color(t, r_col, r_fl, l);
	CUSTOM.x += mix(spin.x, spin.y, r_spin) * (r_fl > 0.5 ? 1.0 : -1.0) * DELTA;
	CUSTOM.z = mix(addv.x, addv.y, pow(clamp(t, 0.0, 1.0), cc));
}
