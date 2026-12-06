// fx beams: a straight energy beam between two points (web src/fx/bolts.js beams): a white-hot core, the element's glow,
// energy flowing along it, a bright mouth at the source. One quad per beam; ends and look by instance uniforms.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, skip_vertex_transform;
#include "res://systems/fx/fx_ribbon.gdshaderinc"

uniform float now = 0.0;
instance uniform vec3 a = vec3(0.0);
instance uniform vec3 b = vec3(0.0, 1.0, 0.0);
instance uniform vec4 color = vec4(1.0, 0.8, 0.4, 1.0);   // rgb linear, a = alpha
instance uniform vec4 prm = vec4(0.7, 2.0, 0.0, 0.0);     // half width, intensity, style, seed
varying vec4 v_c;
varying vec4 v_p;

void vertex() {
	vec3 loc;
	VERTEX = fx_span(a, b, prm.x * 1.6, VERTEX, VIEW_MATRIX, loc);
	v_loc = loc;
	v_c = color;
	v_p = prm;
}

// smoothstep that also takes reversed edges (GLSL leaves edge0 >= edge1 undefined; Metal returns garbage)
float sst(float e0, float e1, float x) {
	return e0 < e1 ? smoothstep(e0, e1, x) : 1.0 - smoothstep(e1, e0, x);
}

float h11(float x) { return fract(sin(x * 127.1) * 43758.5453); }
float n1(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(h11(i), h11(i + 1.0), f); }

void fragment() {
	float w = v_p.x * 1.6;
	float d = fx_capsule(v_loc, w);
	float u = v_loc.x;
	float flow = n1(u * 1.3 - now * 14.0 + v_p.w * 9.0) * 0.6 + n1(u * 3.1 - now * 23.0) * 0.4;
	float wob = 0.85 + 0.3 * flow;
	float core = exp(-d * d * 30.0 / (wob * wob));
	float glow = exp(-d * d * 5.5 / wob) * (1.0 - sst(0.8, 1.0, d));
	float strands = 0.0;
	if (v_p.z > 0.5) { // spiralling strands (style 1)
		float s1 = abs(v_loc.y / w - 0.55 * sin(u * 2.2 - now * 18.0));
		float s2 = abs(v_loc.y / w + 0.55 * sin(u * 2.2 - now * 18.0 + 1.3));
		strands = exp(-s1 * s1 * 120.0) + exp(-s2 * s2 * 120.0);
	}
	float mouth = exp(-(u * u) / (w * w * 2.5)) * exp(-d * d * 2.0);
	vec3 c = v_c.rgb * (glow * (0.6 + 0.6 * flow) + strands * 0.8 + mouth * 1.5) + vec3(1.0, 0.98, 0.94) * core * (1.0 + mouth);
	ALBEDO = c * v_p.y * v_c.a;
}
