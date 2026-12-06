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

void fragment() {
	vec3 c = v_col;
	if (v_k.y > 0.5) {
		float kind = v_k.x;
		float hind = v_k.y > 2.5 ? 1.0 : 0.0;
		vec2 uv = v_uv;
		float d;
		if (kind < 0.5) {        // butterfly: broad rounded fore wing, smaller hind wing
			vec2 cc = hind > 0.5 ? vec2(0.45, 0.5) : vec2(0.5, 0.52);
			vec2 r = hind > 0.5 ? vec2(0.55, 0.52) : vec2(0.56, 0.5);
			d = length((uv - cc) / r);
		} else if (kind < 1.5) { // moth: triangular fore wing
			d = length((uv - vec2(0.42, 0.5)) / vec2(0.6, 0.48 - 0.18 * uv.x));
		} else if (kind < 2.5) { // dragonfly: long narrow panes
			d = length((uv - vec2(0.5, 0.5)) / vec2(0.55, 0.2));
		} else {                 // bee: small ovals
			d = length((uv - vec2(0.32, 0.5)) / vec2(0.34, 0.3));
		}
		if (d > 1.0) discard;
		float seed = v_k.z;
		if (kind < 0.5) {
			float border = smoothstep(0.72, 0.8, d);
			float spot = 1.0 - smoothstep(0.08, 0.13, length(uv - vec2(0.68, 0.62 - 0.2 * hind)));
			float vein = (1.0 - smoothstep(0.0, 0.06, abs(fract(uv.x * 3.0 + uv.y * 0.6 + seed) - 0.5) - 0.44)) * 0.25;
			c = mix(c, vec3(0.08, 0.06, 0.1), max(border, vein));
			c = mix(c, vec3(1.0, 0.98, 0.92), spot * (1.0 - border) * 0.85);
			c *= 0.86 + 0.14 * uv.x;
		} else if (kind < 1.5) {
			float mott = 0.5 + 0.5 * sin(uv.x * 17.0 + seed * 6.0) * sin(uv.y * 13.0 + uv.x * 5.0);
			float eye = 1.0 - smoothstep(0.06, 0.1, length(uv - vec2(0.55, 0.5)));
			c *= 0.78 + 0.22 * mott;
			c = mix(c, vec3(1.0), eye * 0.6);
		} else if (kind < 2.5) {
			float vein = (1.0 - smoothstep(0.0, 0.06, abs(uv.y - 0.72))) + (1.0 - smoothstep(0.0, 0.08, abs(fract(uv.x * 9.0) - 0.5) - 0.42)) * 0.4;
			c = mix(vec3(0.84, 0.94, 1.0), vec3(0.3, 0.42, 0.5), clamp(vein, 0.0, 1.0) * 0.6);
			c *= 0.9 + 0.1 * (1.0 - smoothstep(0.6, 1.0, d));
		} else {
			c = vec3(0.86, 0.9, 0.95);
		}
	} else if (v_k.x > 2.5) {
		c *= 0.55 + 0.45 * step(0.5, fract(v_uv.y * 4.0));   // bee stripes
	}
	ALBEDO = c;
	EMISSION = c * v_k.w;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
