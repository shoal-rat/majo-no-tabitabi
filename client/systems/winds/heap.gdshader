shader_type spatial;
// A cloud one can fly up to (systems/winds/heap.gd): a heap of round lobes. Every copy is a card that turns to the lens; the
// ray through each of its pixels is followed to the ball the card stands for, swollen into cauliflower by the volume the
// sky's own clouds are worn by (it has one skin in every direction from its middle: nothing floats loose), and coloured with
// the sky's own cloud colours of that hour. So it has a cloud's outline from anywhere for two triangles a lobe, and it writes
// the ball's depth: lobes grow out of one another.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://render/look.gdshaderinc"

uniform sampler3D cloud_billow : filter_linear_mipmap, repeat_enable;
uniform vec3 cloud_lit = vec3(4.4, 4.2, 3.6);        // as in systems/weather/cloud_look.gdshaderinc
uniform vec3 cloud_mid = vec3(1.5, 1.95, 2.85);
uniform vec3 cloud_sh = vec3(0.47, 0.66, 1.14);
uniform vec3 cloud_belly = vec3(0.24, 0.35, 0.68);
uniform float grain = 0.02;            // of the volume a metre
uniform float worn = 0.30;             // of a ball's radius: how deep the creases go
uniform int steps = 6;                 // towards the skin
uniform float wrath = 0.0;             // a storm: slate from its foot up, only the crown in the sun
uniform vec3 from = vec3(0.0);         // the place its grain hangs on: it goes with the cloud
uniform vec4 flash = vec4(0.0);        // xyz where the lightning stands in it, w how bright
varying flat vec3 v_mid;
varying flat float v_r;
varying flat vec4 v_out;               // xyz the way out of the heap's middle, w how high in it, 0 foot .. 1 crown
varying vec3 v_p;

void vertex() {
	v_mid = MODEL_MATRIX[3].xyz;
	v_r = length(MODEL_MATRIX[0].xyz);
	v_out = INSTANCE_CUSTOM;
	vec3 to = CAMERA_POSITION_WORLD - v_mid;
	float d = max(length(to), 1e-3);
	to /= d;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to) + vec3(1e-5, 0.0, 0.0)), up = cross(to, right);
	// the card stands through the ball's middle, so much larger that it hides the whole ball
	float wide = v_r * 1.03 / sqrt(max(1.0 - v_r * v_r / (d * d), 0.10));
	v_p = v_mid + (right * (UV.x * 2.0 - 1.0) + up * (UV.y * 2.0 - 1.0)) * wide;
	if (d < v_r * 1.06) v_p = CAMERA_POSITION_WORLD - to * 1e4;      // one cannot stand in it: it has made way before
	VERTEX = (VIEW_MATRIX * vec4(v_p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

// How far the lobes stand out at p, 0 a crease .. 1 a crest: large ones, and small ones on their crests.
float lobes(vec3 p) {
	vec3 q = (p - from) * grain;
	vec3 b = textureLod(cloud_billow, q, 0.0).rgb;
	return 0.44 * b.r + 0.34 * b.g * (0.4 + 0.8 * b.r) + 0.22 * b.b * (0.3 + b.g);
}

// How far the skin is from the ball's middle that way; flat and smoother below.
float reach(vec3 way) {
	float under = smoothstep(0.0, 0.9, -way.y);
	return v_r * (1.0 - worn * 1.7 * (1.0 - 0.6 * under) * (0.92 - lobes(v_mid + way * v_r))) * (1.0 - 0.36 * under);
}

void fragment() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz, dir = normalize(v_p - eye), m = eye - v_mid;
	float mid = -dot(m, dir), off = dot(m, m) - mid * mid;       // where the ray is nearest to the middle, and how near (squared)
	if (off > v_r * v_r) discard;
	// a few steps from the ball's rim towards what is always inside of it, then once back to the skin between two of them
	float half_ = sqrt(v_r * v_r - off), core = v_r * (1.0 - worn * 1.6) * 0.64;
	float a = mid - half_, z = off < core * core ? mid - sqrt(core * core - off) : mid + half_ * 0.7;
	float t = a, was = v_r - reach(normalize(m + dir * a)), gap = was;
	for (int i = 1; i <= steps; i++) {
		float next = mix(a, z, float(i) / float(steps));
		vec3 q = m + dir * next;
		gap = length(q) - reach(normalize(q));
		if (gap <= 0.0) {
			t = mix(t, next, was / max(was - gap, 1e-4));
			break;
		}
		t = next;
		was = gap;
	}
	if (gap > 0.0) discard;
	vec3 n0 = m + dir * t;
	t += (length(n0) - reach(normalize(n0))) * 0.6;
	vec3 p = eye + dir * t;
	n0 = normalize(p - v_mid);
	// it thins out before the lens instead of filling it
	float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (smoothstep(v_r * 0.35, v_r * 1.3, t) <= ign) discard;
	float e = v_r * 0.09;
	vec3 on = v_mid + n0 * v_r, a1 = normalize(cross(n0, vec3(0.31, 0.12, 0.94))), a2 = cross(n0, a1);
	float l = lobes(on);
	vec3 n = normalize(n0 - (a1 * (lobes(on + a1 * e) - l) + a2 * (lobes(on + a2 * e) - l)) * (worn * 1.7 * v_r / e) * 0.75);
	vec3 key = mv_fog.xyz;
	float up = clamp(v_out.w + 0.30 * n0.y * (1.0 - v_out.w), 0.0, 1.0);
	// broad light first, then the lobes': as soft as the sky's own; and its foot lies in its own shade
	float sun = smoothstep(-0.28, 0.92, 0.32 * dot(n, key) + 0.34 * dot(n0, key) + 0.34 * dot(v_out.xyz, key) + 0.55 * (l - 0.55)) * smoothstep(0.0, 0.40, up);
	float open = clamp(0.10 + 0.64 * up + 0.16 * n.y + 0.18 * n0.y + 0.6 * (l - 0.55), 0.0, 1.0);
	sun *= 1.0 - 0.94 * mv_sky.z * (1.0 - wrath);      // (no sun finds it under a closed deck: a rag of the deck itself)
	vec3 low = cloud_belly, shade = cloud_sh;
	if (wrath > 0.0) {
		float grey = mv_lum(cloud_sh);
		low = mix(low, grey * vec3(0.30, 0.37, 0.55), wrath);
		shade = mix(shade, grey * vec3(0.72, 0.80, 1.06), wrath);
		sun *= mix(1.0, smoothstep(0.46, 0.92, up), wrath);
	}
	vec3 c = mix(low, shade, open);
	c = mix(c, cloud_mid, smoothstep(0.10, 0.52, sun));
	c = mix(c, cloud_lit, smoothstep(0.46, 0.90, sun));
	vec3 bolt = p - flash.xyz;
	c += vec3(2.4, 2.7, 4.0) * flash.w * exp(-dot(bolt, bolt) / 2600.0) * (0.3 + 0.9 * l);
	c = min(c, vec3(5.9));
	c = mix(c, mv_dome(dir), 1.0 - exp(-pow(t / mix(9500.0, 4500.0, mv_sky.z), 1.5)));
	ALBEDO = mv_surface_out(c);
	vec4 clip = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	DEPTH = clip.z / clip.w * 0.5 + 0.5;
#else
	DEPTH = clip.z / clip.w;
#endif
}
