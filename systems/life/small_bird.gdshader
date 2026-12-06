// small life: the bird body (web life/meshes.js BIRD_V). Unit body ~1 long facing +z; CUSTOM0.a = part:
// 0 body / tail, 1 left wing, 2 right wing, 3 head + beak + eyes, 4 legs, 5 neck.
// Instance: COLOR = (colour A, colour B (packed sRGB), head pitch (peck), legs + neck·4096 (12 bits each, 0..1))
//           INSTANCE_CUSTOM = (flap phase (rad), flap amplitude (rad), fold (0 open … 1 on the flanks), dark-beak 0..1)
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

#include "res://systems/life/small_lit.gdshaderinc"

void vertex() {
	float part = CUSTOM0.a;
	vec4 an = INSTANCE_CUSTOM;
	vec4 ic = COLOR;
	float legs = mod(ic.w, 4096.0) / 4095.0;
	float neck = floor(ic.w / 4096.0 + 1e-4) / 4095.0;
	vec3 p = VERTEX, n = NORMAL;
	if (part > 0.5 && part < 2.5) {
		float sg = part < 1.5 ? 1.0 : -1.0;
		float span = max(abs(p.x) - 0.06, 0.0);
		float a = an.y * sin(an.x) + 0.1;
		vec3 q = sm_rot_z(p - vec3(sg * 0.06, 0.0, 0.0), sg * a);
		q.y += an.y * 0.45 * sin(an.x - 1.2) * span * span;          // the hand lags behind the arm
		vec3 open = q + vec3(sg * 0.06, 0.0, 0.0);
		vec3 n_open = sm_rot_z(n, sg * a);
		// folded: the span runs back along the flank (shoulder to tail), the chord stands up against the body
		vec3 fold = vec3(sg * (0.128 - 0.05 * span), 0.04 + p.z * 0.4, 0.13 - span * 0.5);
		p = mix(open, fold, an.z);
		n = normalize(mix(n_open, vec3(sg, 0.35, 0.0), an.z) + vec3(0.0, 1e-4, 0.0));
	} else if (part > 2.5 && part < 3.5) {
		vec3 pv = vec3(0.0, 0.05, 0.27);
		p = sm_rot_x(p - pv, ic.z) + pv + vec3(0.0, neck * 0.62, neck * 0.1);
		n = sm_rot_x(n, ic.z);
	} else if (part > 3.5 && part < 4.5) {
		p.y = -0.08 + (p.y + 0.08) * legs;
	} else if (part > 4.5) {
		float h = clamp(p.y, 0.0, 1.0);
		p = vec3(p.x, 0.05 + h * neck * 0.62, p.z + h * neck * 0.1);
	}
	VERTEX = p;
	NORMAL = n;
	vec3 c = mix(sm_rgb(ic.x), sm_rgb(ic.y), CUSTOM0.r);
	v_col = mix(c, mix(vec3(0.95, 0.62, 0.22), vec3(0.12, 0.1, 0.12), an.w), CUSTOM0.b) * CUSTOM0.g;
	v_wp = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
}

void fragment() {
	ALBEDO = v_col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
