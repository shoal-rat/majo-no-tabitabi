// A pair of twisting, soft-edged ribbons. Shearing their upper
// portion lets the wind lift an existing trail out of the doorway.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://render/look.gdshaderinc"
uniform float elapsed = 0.0;
uniform float strength = 1.0;
uniform float lift = 0.0;
uniform float length_scale = 1.0;
uniform int plume = 0;

void vertex() {
	float t = UV.y;
	float a = 9.0*t - 3.25*elapsed;
	VERTEX.xz += vec2(0.058*sin(a+1.3*t), 0.042*cos(a*1.41)) * t;
	if (plume == 1) {
		// In the lee of the lintel it curls toward the bench. Raise
		// the column from the bowl up before it leaves the eaves.
		float ease = smoothstep(0.0,0.64,lift - 0.34*t);
		float billow = sin(6.6*t - 2.4*elapsed);
		VERTEX *= vec3(3.9,1.3,3.8);
		VERTEX.x += t*(0.058*billow + ease*0.52);
		VERTEX.z += t*mix(-1.91,0.35,ease);
		VERTEX.y += t*(0.34 + 0.14*billow + 1.7*ease);
	} else if (plume == 2) {
		float roundness = sin(3.14159*t);
		float w = 0.65 + 1.65 * roundness;
		VERTEX *= vec3(w,0.113,w*0.6);
		VERTEX.z += t*0.4*length_scale;
		VERTEX.y += t*t*0.124 + (UV.x-0.5)*roundness*(0.075 + 0.033*sin(a));
	}
}

void fragment() {
	float t = UV.y;
	float v = sin(8.5*t - 3.25*elapsed + 1.1*(UV.x - 0.5));
	float edge = smoothstep(0.0, 0.93, 1.0 - abs(UV.x*2.0 - 1.0));
	vec3 tint = vec3(0.83,0.934,1.0) * (1.0 - 0.62*mv_sky.x - 0.18*mv_sky.w);
	float opacity = 0.25 + 0.11*v;
	if (plume == 1) {
		tint = mix(tint,vec3(0.185,0.165,0.19),0.51 + 0.14*v);
		opacity = 0.42 + 0.15*v;
	} else if (plume == 2) {
		opacity = 0.37 + 0.098*v;
	}
	ALBEDO = OUTPUT_IS_SRGB ? pow(tint, vec3(1.0 / 2.2)) : tint;
	ALPHA = strength * opacity * edge * smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.36,1.0,t));
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
}
