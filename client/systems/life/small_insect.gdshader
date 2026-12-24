// small life: the insect body (web life/meshes.js INSECT_V / INSECT_F). Unit: wing span ±1; CUSTOM0.a = part:
// 0 body, 1 fore-L, 2 fore-R, 3 hind-L, 4 hind-R. Wing shapes and patterns are cut / painted here from the wing UVs.
// Instance: COLOR = (body colour, wing colour (packed sRGB), rest dihedral (~1.45 closed upright), hind-wing lag)
//           INSTANCE_CUSTOM = (flap phase, flap amplitude, glow, kind + seed·0.98) — kind 0 butterfly, 1 moth,
//           2 dragonfly, 3 bee; body stretch by kind (1, 1, 2, 1.1)
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

#include "res://systems/life/small_lit.gdshaderinc"

varying vec4 v_k;     // kind, part, seed, glow
varying vec2 v_uv;

void vertex() {
	float part = CUSTOM0.a;
	vec4 an = INSTANCE_CUSTOM;
	vec4 ic = COLOR;
	float kind = floor(an.w + 1e-3);
	float seed = an.w - kind;
	vec3 p = VERTEX, n = NORMAL;
	if (part < 0.5) {
		p.z *= kind > 2.5 ? 1.1 : (kind > 1.5 ? 2.0 : 1.0);
	} else {
		float sg = (part < 1.5 || (part > 2.5 && part < 3.5)) ? 1.0 : -1.0;
		float hind = part > 2.5 ? 1.0 : 0.0;
		float a = ic.z + an.y * sin(an.x - hind * ic.w);
		p = sm_rot_z(p, sg * a);
		n = sm_rot_z(n, sg * a);
	}
	VERTEX = p;
	NORMAL = n;
	v_col = mix(sm_rgb(ic.x), sm_rgb(ic.y), CUSTOM0.r) * CUSTOM0.g;
	v_k = vec4(kind, part, seed, an.z);
	v_uv = UV;
	v_wp = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
}

// signed distance to a triangle with round corners (in wing spans, negative inside)
float sm_tri(vec2 p, vec2 a, vec2 b, vec2 c, float round_) {
	vec2 e0 = b - a, e1 = c - b, e2 = a - c, v0 = p - a, v1 = p - b, v2 = p - c;
	vec2 q0 = v0 - e0 * clamp(dot(v0, e0) / dot(e0, e0), 0.0, 1.0);
	vec2 q1 = v1 - e1 * clamp(dot(v1, e1) / dot(e1, e1), 0.0, 1.0);
	vec2 q2 = v2 - e2 * clamp(dot(v2, e2) / dot(e2, e2), 0.0, 1.0);
	float s = sign(e0.x * e2.y - e0.y * e2.x);
	vec2 d = min(min(vec2(dot(q0, q0), s * (v0.x * e0.y - v0.y * e0.x)), vec2(dot(q1, q1), s * (v1.x * e1.y - v1.y * e1.x))),
		vec2(dot(q2, q2), s * (v2.x * e2.y - v2.y * e2.x)));
	return -sqrt(d.x) * sign(d.y) - round_;
}

// A butterfly's wing: rgb and, in a, the distance to its outline. Fore wing: a long front edge to a pointed tip, the outer
// margin drawn in; hind wing round and scalloped, on two of five kinds with a tail. Veins run out from the root into a
// dark hem with pale dots.
vec4 sm_butterfly(vec2 uv, float hind, float seed, vec3 c) {
	vec2 p = hind > 0.5 ? uv * vec2(0.8, 0.6) : uv * vec2(1.0, 0.64);
	vec2 root = hind > 0.5 ? vec2(0.0, 0.52) : vec2(0.0, 0.20);
	float far = length(p - root), turn = atan(p.y - root.y, p.x - root.x);
	float d;
	if (hind > 0.5) {
		d = sm_tri(p, vec2(0.10, 0.45), vec2(0.60, 0.43), vec2(0.35, 0.18), 0.12) + 0.010 * cos(turn * 21.0);
		if (seed < 0.4) {
			vec2 q = p - vec2(0.43, 0.12), e = vec2(0.09, -0.11);
			d = min(d, length(q - e * clamp(dot(q, e) / dot(e, e), 0.0, 1.0)) - 0.022);
		}
	} else {
		d = max(sm_tri(p, vec2(0.05, 0.17), vec2(0.86, 0.54), vec2(0.60, 0.09), 0.08), 0.45 - length(p - vec2(1.25, 0.19)));
	}
	float hem = (seed > 0.62 ? 0.030 : 0.062) + (hind > 0.5 ? 0.0 : 0.11 * smoothstep(0.62, 0.92, p.x));
	float border = smoothstep(-hem - 0.012, -hem + 0.006, d);
	float vein = (0.5 - abs(fract(turn * 2.6 + 0.3) - 0.5)) / 2.6 * far;       // m from the nearest vein
	float dots = (1.0 - smoothstep(0.010, 0.016, length(vec2((abs(fract(turn * 5.2) - 0.5)) / 5.2 * far, d + hem * 0.5)))) * step(seed, 0.62) * (hind > 0.5 ? smoothstep(0.44, 0.38, p.y) : smoothstep(0.66, 0.72, p.x));
	c *= mix(0.62, 1.05, smoothstep(0.02, 0.42, far));
	if (hind > 0.5) {                                                             // a ringed eye on the hind wing
		float eye = length(p - vec2(0.50, 0.36));
		c = mix(c, vec3(0.95, 0.42, 0.12), (1.0 - smoothstep(0.050, 0.058, eye)) * step(seed, 0.4));
		c = mix(c, vec3(0.05, 0.10, 0.30), (1.0 - smoothstep(0.030, 0.036, eye)) * step(seed, 0.4));
	}
	c = mix(c, vec3(0.045, 0.030, 0.040), max(border, (1.0 - smoothstep(0.004, 0.011, vein)) * 0.55));
	return vec4(mix(c, vec3(1.0, 0.97, 0.88), dots * border), d);
}

void fragment() {
	vec3 c = v_col;
	if (v_k.y > 0.5) {
		float kind = v_k.x;
		float hind = v_k.y > 2.5 ? 1.0 : 0.0;
		vec2 uv = v_uv;
		float d;
		if (kind < 0.5) {
			vec4 wing = sm_butterfly(uv, hind, v_k.z, c);
			c = wing.rgb;
			d = wing.a + 1.0;
		} else if (kind < 1.5) { // moth: triangular fore wing
			d = length((uv - vec2(0.42, 0.5)) / vec2(0.6, 0.48 - 0.18 * uv.x));
		} else if (kind < 2.5) { // dragonfly: long narrow panes
			d = length((uv - vec2(0.5, 0.5)) / vec2(0.55, 0.2));
		} else {                 // bee: small ovals
			d = length((uv - vec2(0.32, 0.5)) / vec2(0.34, 0.3));
		}
		if (d > 1.0) discard;
		float seed = v_k.z;
		if (kind > 0.5 && kind < 1.5) {
			float mott = 0.5 + 0.5 * sin(uv.x * 17.0 + seed * 6.0) * sin(uv.y * 13.0 + uv.x * 5.0);
			float eye = 1.0 - smoothstep(0.06, 0.1, length(uv - vec2(0.55, 0.5)));
			c *= 0.78 + 0.22 * mott;
			c = mix(c, vec3(1.0), eye * 0.6);
		} else if (kind > 1.5 && kind < 2.5) {
			float vein = (1.0 - smoothstep(0.0, 0.06, abs(uv.y - 0.72))) + (1.0 - smoothstep(0.0, 0.08, abs(fract(uv.x * 9.0) - 0.5) - 0.42)) * 0.4;
			c = mix(vec3(0.84, 0.94, 1.0), vec3(0.3, 0.42, 0.5), clamp(vein, 0.0, 1.0) * 0.6);
			c *= 0.9 + 0.1 * (1.0 - smoothstep(0.6, 1.0, d));
		} else if (kind > 2.5) {
			c = vec3(0.86, 0.9, 0.95);
		}
	} else if (v_k.x > 2.5) {
		c *= 0.55 + 0.45 * step(0.5, fract(v_uv.y * 4.0));   // bee stripes
	}
	ALBEDO = mv_surface_out(c);
	EMISSION = mv_surface_out(c * v_k.w);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
