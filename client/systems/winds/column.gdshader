shader_type spatial;
// What goes up with warm air (systems/winds/signs.gd): seeds, petals, leaves, chaff, ash or dust, most of them in two loose
// ribbons that wind up from the foot, and the long pale strokes the wind draws beside them (lines). One MultiMesh serves every
// column in sight; which one a copy belongs to follows from its number, where that stands comes in the uniforms, so nothing
// is written per copy. A copy goes round and up with the clock; near the lens only the part of the column about her height
// is filled, so that she flies among them.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix, fog_disabled, skip_vertex_transform;
#include "res://render/look.gdshaderinc"

const float STRANDS = 2.0;
const float WIND = 0.056;              // rad the ribbons turn a metre up
const float SPUN = 96.0;               // m: so high they hold together; higher up are the birds and the strokes

uniform int each = 90;                 // copies a column
uniform bool lines = false;
uniform vec4 foot[3];                  // xyz the middle of its foot, w radius
uniform vec4 body[3];                  // x height, y how strong 0..1, z what drifts, w a number of its own
uniform vec4 tint[3];                  // rgb, linear; w how much a copy shines by itself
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

// A stroke's way: at (0..1) along a stretch that begins at height y0 and angle a0. It goes up and down a little (wave: x how
// many m, y how quickly), for an arc round somebody at its own height is a straight line, some turn over once (curl: x where,
// y how large), and it hangs higher on one side of the column (bow, m).
vec3 stroke(vec4 f, float h, float far, float a0, float y0, float turn, float up, float at, vec2 curl, vec2 wave, vec2 bow) {
	float a = a0 + turn * at, ph = 6.2832 * smoothstep(curl.x - 0.075, curl.x + 0.075, at);
	vec3 p = spiral(f, h, far, a, y0 + up * at + wave.x * sin(at * wave.y + a0 * 3.0) + dot(vec2(cos(a), sin(a)), bow));
	return p + curl.y * (vec3(-sin(a), 0.0, cos(a)) * sin(ph) + vec3(0.0, 1.0 - cos(ph), 0.0));
}

void vertex() {
	int i = INSTANCE_ID / each;
	float id = float(INSTANCE_ID);
	vec4 s = vec4(hash(id), hash(id + 0.37), hash(id + 0.71), hash(id + 1.93));
	vec4 f = foot[i];
	float h = body[i].x, t = mv_wind.w, power = body[i].y;
	vec3 eye = CAMERA_POSITION_WORLD;
	float off = length(eye.xz - f.xz);
	float round_ = t * 0.34;                                      // the whole of it turns
	vec3 p;
	float u;
	v_seed = s;
	v_q = UV * 2.0 - 1.0;
	int kind = int(body[i].z + 0.5);
	if (lines) {
		// a stroke of the brush: it runs along a stretch of the spiral, thick in its middle, and thins out behind. All of them go
		// round more than up, for a line that only climbs is a scratch on the lens; round her they are shorter and turn over
		float life = 5.0 + 4.0 * s.y, k = fract(t / life + s.x), n = floor(t / life + s.x);
		float y0 = h * mix(0.04, 0.70, (float(INSTANCE_ID % each) + hash(id + n * 7.7)) / float(each));
		float near_y = clamp(eye.y - f.y - 26.0 + 40.0 * hash(id + n * 3.1), 3.0, h * 0.74);
		y0 = mix(near_y, y0, smoothstep(50.0, 170.0, off));
		float x = UV.x;                                           // 0 its tail .. 1 its head
		float at = k * 1.6 - 0.6 + x * 0.6;                       // how far along the stroke this point is by now
		float away = smoothstep(45.0, 130.0, off);
		float up = mix(11.0, 17.0, away), turn = mix(1.9, 3.3, away);
		float own = mix(s.w * 6.2832, floor(s.w * STRANDS) * 6.2832 / STRANDS + (s.z - 0.5) * 0.7 + y0 * WIND, smoothstep(40.0, 130.0, off));
		float a0 = own + round_, y = y0 + up * at;
		float far = 0.62 + 0.40 * s.z;
		float loops = step(0.4, hash(id + n * 9.1));              // those that turn over are for her who is among them
		vec2 curl = vec2(0.36 + 0.24 * hash(id + n * 5.3), loops * 2.0);
		// from outside each bows towards the one who looks, up when it is over her and down when she is over it: a wave of its own
		// may just undo the bend of the arc, and that is a straight line again
		float above = clamp((f.y + y0 + 0.5 * up - eye.y) / 25.0, -1.0, 1.0);
		vec2 bow = (eye.xz - f.xz) / max(off, 1.0) * 6.0 * above * away;
		vec2 wave = mix(vec2(1.5, 9.0), vec2(3.0 * (1.0 - abs(above)), 5.0), away);
		p = stroke(f, h, far, a0, y0, turn, up, at, curl, wave, bow);
		vec3 q = stroke(f, h, far, a0, y0, turn, up, at + 0.004, curl, wave, bow);
		vec3 to = p - eye;
		float d = length(to);
		float wide = max(0.03, d * mix(0.0034, 0.0022, smoothstep(90.0, 260.0, d))) * (0.35 + 1.30 * x * (1.0 - x) + 0.45 * smoothstep(0.55, 0.85, x)) * (0.8 + 0.5 * s.z);
		// from afar only those that pass before the column: on its other side they run the other way, and crossed strokes are hatching
		float before = dot(p.xz - f.xz, eye.xz - f.xz) / max(length(p.xz - f.xz) * off, 0.01);
		p += normalize(cross(q - p, to) + vec3(0.0, 1e-4, 0.0)) * v_q.y * wide;
		u = y / h;
		v_a = smoothstep(0.0, 0.18, at) * (1.0 - smoothstep(0.62, 1.0, at)) * smoothstep(0.0, 0.45, x) * (1.0 - smoothstep(0.94, 1.0, x));
		v_a *= mix(0.46, 0.76, smoothstep(30.0, 110.0, d)) * smoothstep(7.0, 20.0, d) * mix(1.0, smoothstep(-0.60, 0.15, before), away);
		v_a *= 1.0 - loops * smoothstep(0.0, 0.5, away);           // faded, not made smaller: half a loop is a hat
		v_a *= (1.0 - 0.6 * smoothstep(60.0, 240.0, d)) * (1.0 - smoothstep(260.0, 380.0, d));      // two hills away the birds are sign enough
	} else {
		float tall = mix(min(h, 44.0), min(h, SPUN), smoothstep(60.0, 170.0, off));
		float y0 = mix(clamp(eye.y - f.y - tall * 0.5, 0.0, h - tall), 0.0, smoothstep(60.0, 170.0, off));
		float y = y0 + mod(s.x * tall + t * mix(2.6, 4.2, s.y) - y0, tall);
		u = y / h;
		float lone = step(0.80, s.w);                             // a few keep to no ribbon
		float loose = (s.z + hash(id + 3.3) - 1.0) * (0.10 + 0.20 * y / SPUN);
		float a = mix(floor(s.w / 0.80 * STRANDS) * 6.2832 / STRANDS + loose, s.z * 6.2832, lone) + y * WIND + round_;
		float far = mix(0.62 + 0.20 * (hash(id + 5.1) - 0.5), 0.15 + 0.85 * sqrt(hash(id + 5.1)), lone);
		p = spiral(f, h, far, a, y);
		p += vec3(sin(t * 0.9 + s.x * 40.0), 0.5 * sin(t * 1.3 + s.y * 30.0), cos(t * 0.8 + s.z * 40.0)) * 0.8;
		float d = distance(p, eye);
		float edge = 1.0 - smoothstep(0.42, 0.50, abs(y - y0 - tall * 0.5) / tall);
		float size = (kind == 0 ? 0.19 : kind == 3 ? 0.22 : kind == 4 ? 0.12 : 0.17) * (0.7 + 0.7 * s.y);
		size = max(size, min(d, 420.0) * (0.0030 + 0.0022 * s.y));
		v_a = edge * smoothstep(1.2, 4.0, d) * (1.0 - smoothstep(430.0, 720.0, d));
		float spin = t * (0.7 + 1.6 * s.y) + s.z * 40.0;
		vec2 q = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * vec2(v_q.x, v_q.y * (kind == 0 ? 1.0 : 0.35 + 0.65 * abs(sin(spin * 1.7))));
		p += (INV_VIEW_MATRIX * vec4(q * size, 0.0, 0.0)).xyz;
	}
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	v_a *= smoothstep(0.0, 0.05, u) * (1.0 - smoothstep(0.90, 1.0, u)) * smoothstep(0.05, 0.45, power);
	float lit = 0.34 + 0.80 * mv_light.y * clamp(mv_lum(mv_sun_col) * 0.32, 0.0, 1.0) + 0.14 * mv_sky.y;
	// one in three is of a warmer, darker sort: the pale ones show against the woods, these against a cloud
	vec3 c = lines ? mix(vec3(1.0), mv_hor, 0.20) : tint[i].rgb * (0.80 + 0.40 * s.w) * mix(vec3(1.0), vec3(0.88, 0.50, 0.16), step(0.66, s.z));
	v_col = vec4(mix(c * mix(lit, 1.0, tint[i].w * step(0.7, s.z)), mv_hor, 1.0 - exp(-length(VERTEX) * 0.0007)), body[i].z);
	NORMAL = vec3(0.0, 0.0, 1.0);
	if (power < 0.04) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	}
}

void fragment() {
	float a = v_a;
	if (lines) {
		a *= pow(1.0 - v_q.y * v_q.y, 1.2);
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
