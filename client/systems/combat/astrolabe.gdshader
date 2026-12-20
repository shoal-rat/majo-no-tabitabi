shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "res://render/local.gdshaderinc"
MV_LOCAL float gather = 0.0;
MV_LOCAL vec4 tint : source_color = vec4(1.0);
MV_LOCAL vec3 head = vec3(0.0);
varying vec3 portrait;
varying float flare;

void vertex() {
	portrait = (VIEW_MATRIX * vec4(head,1.0)).xyz;
	float t = gather;
	float rotor = UV.y;
	float a = rotor * (1.85 * t + 0.48 * t * t);
	float s = sin(a), c = cos(a);
	float unfurl = smoothstep(0.0,0.22,t);
	vec2 p = mat2(vec2(c,s), vec2(-s,c)) * VERTEX.xy;
	flare = smoothstep(0.65, 1.0, sin(p.y * 1.81 - p.x * 2.45 + 7.5*t));
	VERTEX.xy = p * mix(0.64,1.0,unfurl) * (1.0 + rotor * 0.31 * (1.0 - t) * (1.0 - t));
	VERTEX.z += 0.06 * rotor * sin(3.14*t);
}

void fragment() {
	float ink = abs(UV.x);
	float body = 1.0 - smoothstep(0.12, 0.77, ink);
	vec3 dye = mix(tint.rgb, vec3(1.0,0.68,0.275), max(0.0,UV.y) * 0.55);
	vec3 base = dye * dye * 0.11 + vec3(0.009,0.005,0.029);
	vec3 line = mix(base, 1.58 * dye, body);
	ALBEDO = mix(line, vec3(2.42,2.52,2.54), (0.32 + 0.61 * flare) * body * body);
	// A soft cutout in view space follows the face, including side views.
	vec2 d = portrait.xy - VERTEX.xy * (portrait.z / min(-0.02, VERTEX.z));
	float clear = smoothstep(0.19, 0.36, length(d));
	ALPHA = mix(1.0,0.84,abs(UV.y)) * smoothstep(0.0,0.09,gather) * clear;
}
