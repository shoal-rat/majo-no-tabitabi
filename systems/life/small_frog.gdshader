// small life: frogs and leaping fish in one body (web life/meshes.js FROG_V + LEAP_V; the web draws the leaper as a
// sixth mesh). CUSTOM0.a = part: 0 frog body, 1 frog hind legs (stretch on a hop), 2 leaper body, 3 leaper tail.
// The parts of the other kind collapse to a point.
// Instance: COLOR = (colour A, colour B (packed sRGB), kind (0 frog, 1 leaper), glow)
//           INSTANCE_CUSTOM = frog (-, leg stretch 0..1, throat, -) · leaper (tail phase, tail amplitude, -, -)
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

#include "res://systems/life/small_lit.gdshaderinc"

varying float v_glow;

void vertex() {
	float part = CUSTOM0.a;
	vec4 an = INSTANCE_CUSTOM;
	vec4 ic = COLOR;
	bool leap = ic.z > 0.5;
	vec3 p = VERTEX;
	if ((part > 1.5) != leap) {
		p = vec3(0.0);
	} else if (leap) {
		float k = (1.0 - smoothstep(-0.5, 0.1, p.z)) * an.y;
		p.x += sin(an.x - p.z * 4.0) * k * 0.18;
	} else if (part > 0.5) {
		float k = an.y;
		p.z -= k * 0.55 * (1.0 - smoothstep(-0.5, 0.1, p.z));
		p.y -= k * 0.12;
	} else if (an.z > 0.0 && p.y < 0.0 && p.z > 0.15) {
		p.y -= an.z * 0.08;
	}
	VERTEX = p;
	vec3 c = mix(sm_rgb(ic.x), sm_rgb(ic.y), CUSTOM0.r);
	v_col = mix(c, leap ? vec3(0.9, 0.85, 0.6) : vec3(0.93, 0.9, 0.7), CUSTOM0.b) * CUSTOM0.g;
	v_glow = ic.w;
	v_wp = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
}

void fragment() {
	ALBEDO = v_col;
	EMISSION = v_col * v_glow;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
