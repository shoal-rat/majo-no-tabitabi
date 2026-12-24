shader_type spatial;
// What goes up with warm air (systems/winds/signs.gd): seeds, petals, leaves, chaff, ash or dust in a slow spiral, and the
// long pale lines the wind draws among them (lines). One MultiMesh serves every column in sight; which one a copy belongs to
// follows from its number, where that stands comes in the uniforms, so nothing is written per copy. A copy goes round and up
// with the clock; near the lens only the part of the column about her height is filled, so that she flies among them.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix, fog_disabled, skip_vertex_transform;
#include "res://render/look.gdshaderinc"

uniform int each = 90;                 // copies a column
uniform bool lines = false;
uniform vec4 foot[4];                  // xyz the middle of its foot, w radius
uniform vec4 body[4];                  // x height, y how strong 0..1, z what drifts, w a number of its own
uniform vec4 tint[4];                  // rgb, linear; w how much a copy shines by itself
varying flat vec4 v_seed;
varying flat vec4 v_col;
varying vec2 v_q;
varying float v_a;

float hash(float n) { return fract(sin(n * 12.9898 + 4.1) * 43758.5453); }

// Where the spiral is at height y (m over the foot) for a copy that keeps `far` (0..1) of the radius: drawn in along the
// ground, narrow where it is fast, opening under the cloud.
vec3 spiral(vec4 f, float h, float far, float a, float y) {
	float u = y / h;
	float wide = mix(1.35, 0.86, smoothstep(0.0, 0.16, u)) + 0.45 * smoothstep(0.80, 1.0, u);
	float r = f.w * far * wide;
	return f.xyz + vec3(cos(a) * r, y, sin(a) * r);
}

void vertex() {
	int i = INSTANCE_ID / each;
	float id = float(INSTANCE_ID);
	vec4 s = vec4(hash(id), hash(id + 0.37), hash(id + 0.71), hash(id + 1.93));
	vec4 f = foot[i];
	float h = body[i].x, t = mv_wind.w, power = body[i].y;
	vec3 eye = CAMERA_POSITION_WORLD;
	float off = length(eye.xz - f.xz);
	float far = 0.22 + 0.74 * sqrt(s.z);
	float speed = mix(2.6, 5.2, s.y) * (1.25 - 0.5 * far);
	vec3 p;
	float u;
	v_seed = s;
	v_q = UV * 2.0 - 1.0;
	if (lines) {
		// a stroke: it runs up a stretch of the spiral, longer than it is high, and thins out behind
		float life = 6.0 + 4.0 * s.y, k = fract(t / life + s.x);
		float round_ = floor(t / life + s.x);
		float y0 = h * 0.72 * hash(id + round_ * 7.7) + 4.0;
		float near_y = clamp(eye.y - f.y - 30.0 + 50.0 * hash(id + round_ * 3.1), 3.0, h * 0.74);
		y0 = mix(near_y, y0, smoothstep(50.0, 170.0, off));
		float x = UV.x;                                           // 0 its tail .. 1 its head
		float at = k * 1.5 - 0.5 + x * 0.5;                       // how far along the stroke this point is by now
		float turn = 2.6 + 1.6 * s.z;
		float a0 = s.w * 6.2832 + turn * at, y = y0 + 34.0 * at + 3.0 * sin(at * 5.0 + s.x * 9.0);
		p = spiral(f, h, 0.45 + 0.5 * s.z, a0, y);
		vec3 q = spiral(f, h, 0.45 + 0.5 * s.z, a0 + turn * 0.02, y + 0.68);
		vec3 to = p - eye;
		float d = length(to);
		float wide = max(0.20, d * 0.0011);
		p += normalize(cross(q - p, to) + vec3(0.0, 1e-4, 0.0)) * v_q.y * wide;
		u = y / h;
		v_a = smoothstep(0.0, 0.18, at) * (1.0 - smoothstep(0.62, 1.0, at)) * smoothstep(0.0, 0.55, x) * (1.0 - smoothstep(0.90, 1.0, x));
		v_a *= 0.42 * smoothstep(4.0, 14.0, d) * (1.0 - smoothstep(420.0, 700.0, d));
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	} else {
		float tall = mix(min(h, 76.0), h, smoothstep(60.0, 220.0, off));
		float y0 = clamp(eye.y - f.y - tall * 0.5, 0.0, h - tall);
		float y = y0 + mod(s.x * tall + t * speed - y0, tall);
		u = y / h;
		float a = s.w * 6.2832 + t * (0.62 - 0.30 * far) + 0.4 * sin(t * 0.31 + s.x * 20.0);
		p = spiral(f, h, far, a, y);
		p += vec3(sin(t * 0.9 + s.x * 40.0), 0.5 * sin(t * 1.3 + s.y * 30.0), cos(t * 0.8 + s.z * 40.0)) * 0.8;
		float d = distance(p, eye);
		float edge = 1.0 - smoothstep(0.42, 0.50, abs(y - y0 - tall * 0.5) / tall);
		float size = (int(body[i].z) == 0 ? 0.17 : int(body[i].z) == 3 ? 0.20 : int(body[i].z) >= 4 ? 0.10 : 0.15) * (0.7 + 0.7 * s.y);
		size = max(size, d * 0.00135);
		v_a = edge * smoothstep(1.2, 4.0, d) * (1.0 - smoothstep(360.0, 620.0, d)) * mix(1.0, 0.75, smoothstep(80.0, 300.0, d));
		float spin = t * (0.7 + 1.6 * s.y) + s.z * 40.0;
		vec2 q = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * vec2(v_q.x, v_q.y * (int(body[i].z) == 0 ? 1.0 : 0.35 + 0.65 * abs(sin(spin * 1.7))));
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(q * size, 0.0);
	}
	v_a *= smoothstep(0.0, 0.05, u) * (1.0 - smoothstep(0.90, 1.0, u)) * smoothstep(0.05, 0.45, power);
	float lit = 0.34 + 0.80 * mv_light.y * clamp(mv_lum(mv_sun_col) * 0.32, 0.0, 1.0) + 0.14 * mv_sky.y;
	vec3 c = lines ? mix(vec3(1.0), mv_hor, 0.35) : tint[i].rgb * (0.80 + 0.40 * s.w);
	v_col = vec4(mix(c * mix(lit, 1.0, tint[i].w * step(0.7, s.z)), mv_hor, 1.0 - exp(-length(VERTEX) * 0.0007)), body[i].z);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float a = v_a;
	if (lines) {
		a *= pow(1.0 - v_q.y * v_q.y, 1.5);
	} else {
		vec2 q = v_q;
		float r = length(q);
		int kind = int(v_col.w + 0.5);
		if (kind == 0) {                       // a seed on its parachute: a tuft of fine rays, the seed below
			float ray = 0.55 + 0.45 * cos(atan(q.y, q.x) * 9.0 + v_seed.x * 6.0);
			a *= max((1.0 - smoothstep(0.25, 1.0, r)) * mix(ray, 1.0, 0.45 + 0.4 * smoothstep(0.5, 0.0, r)), 1.0 - smoothstep(0.10, 0.22, r));
		} else if (kind == 1) {                // a petal
			a *= 1.0 - smoothstep(0.80, 0.98, length(vec2(q.x, q.y * (1.25 + 0.45 * q.x))));
		} else if (kind == 2) {                // a leaf, its tip and its stalk
			a *= 1.0 - smoothstep(0.80, 0.98, max(abs(q.x) * 0.62 + abs(q.y) * 1.25, r * 0.8) * 1.12);
		} else if (kind == 3) {                // a straw
			a *= (1.0 - smoothstep(0.10, 0.20, abs(q.y + 0.12 * q.x * q.x))) * (1.0 - smoothstep(0.85, 1.0, abs(q.x)));
		} else {                               // ash, dust
			a *= 1.0 - smoothstep(0.30, 0.95, r);
		}
	}
	ALBEDO = mv_surface_out(v_col.rgb);
	ALPHA = clamp(a, 0.0, 1.0);
}
