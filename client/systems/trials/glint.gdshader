shader_type spatial;
// The far glint of an unread page site (web wilds-pages glintMaterial): a camera-facing sprite of constant screen size,
// gone up close (the stone shows), strongest 80..700 m, faded by 1300 m; twinkles. One MultiMesh (one draw) for all
// sites: INSTANCE_CUSTOM.rgb = colour, .a = on (1) / off (0).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://render/additive.gdshaderinc"
uniform float px = 22.0;      // sprite size in pixels at tw = 1 (web 18 + 8 tw at pixel ratio 1)
varying float v_a;
varying vec3 v_c;

void vertex() {
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec4 mv = VIEW_MATRIX * vec4(centre, 1.0);
	float d = -mv.z;
	float near_k = smoothstep(30.0, 80.0, d);
	float far_k = 1.0 - smoothstep(700.0, 1300.0, d);
	float tw = 0.72 + 0.28 * sin(TIME * 1.7 + centre.x * 0.01);
	v_a = INSTANCE_CUSTOM.a * near_k * far_k * tw;
	v_c = INSTANCE_CUSTOM.rgb;
	// constant pixel size: world size = px × d × 2 tan(fov/2) / viewport height
	float k = (px * (0.8 + 0.4 * tw)) * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y) * 2.0;   // abs: negative y scale in the HDR view
	mv.xy += VERTEX.xy * k;
	POSITION = PROJECTION_MATRIX * mv;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ring = smoothstep(0.62, 0.7, r) * (1.0 - smoothstep(0.78, 0.9, r));
	float core = exp(-r * r * 10.0);
	float ray = max(1.0 - abs(p.x) * 9.0, 0.0) * (1.0 - abs(p.y));
	float a = (core * 0.9 + ring * 0.55 + ray * 0.6) * v_a;
	MV_ADD(mix(v_c, vec3(1.0), core * 0.5) * a * 1.3)
}
