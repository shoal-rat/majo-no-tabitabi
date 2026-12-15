// Pigmented edge, warm spine, a travelling glint. A stroke remains readable
// against sunlit grass as well as night sky. Age is simulation time, never TIME.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://render/local.gdshaderinc"
#include "res://render/colour_space.gdshaderinc"
MV_LOCAL vec4 ink;
MV_LOCAL vec4 foil;
MV_LOCAL vec4 beat;  // travel, opacity, reverse, held
varying vec4 pulse;
varying vec3 hue;

void vertex() {
	hue = mix(ink.rgb, foil.rgb, COLOR.r);
	pulse = beat;
}

void fragment() {
	float side = abs(UV.y);
	float t = mix(UV.x, 1.0 - UV.x, pulse.z);
	float ridge = 1.0 - smoothstep(0.0, 0.52, side);
	float age = pulse.x;
	float cursor = mix(age * 1.38, fract(age), pulse.w);
	float shine = 1.0 - smoothstep(0.0, 0.21, abs(cursor-t));
	float trim = smoothstep(0.72, 0.91, side);
	float reveal = mix(1.0-smoothstep(cursor*2.2 + 0.18, cursor*2.2 + 0.54, t), 1.0, pulse.w);
	float taper = mix(0.7 + 0.3*reveal, 1.0, pulse.w);
	// Keep a pigmented bevel on either side of the hot core. A very
	// thin stroke still has a coloured silhouette over sunlit grass.
	vec3 paper = mix(vec3(1.02,0.91,0.68), vec3(.83,.99,1.), clamp(hue.b - hue.r + .33, 0., 1.));
	vec3 col = hue * (1.16 + ridge * 0.66 + shine * 0.62 - trim * 0.68)
		+ paper * (ridge * (0.45 + shine * 1.16) + trim * 0.034);
	float opacity = taper * (1.0 - smoothstep(0.86,1.0,side) * 0.60);
	if (COLOR.g > 0.5) {
		// The underside of the water sheet transmits the ground colour.
		// Narrow bands of reflected sky travel through a thinning lip.
		float x = COLOR.b;
		float ribbon = smoothstep(.58,.93,cos(19.0 * side - age * 10.0 + x * 4.0));
		float froth = smoothstep(.76,1.,side) * (.48 + .52 * x);
		float holes = smoothstep(.18,.84,age) * smoothstep(.38,.89,1.-x) * side;
		col = hue * (.65 + ribbon * .48 + side * .43) + vec3(.68,1.,1.) * (froth * 1.53 + ribbon * .14);
		opacity = smoothstep(.0,.3,side) * (1. - holes);
	}
	ALBEDO = mv_surface_out(col);
	ALPHA = smoothstep(0.38,1.34,-VERTEX.z) * COLOR.a * pulse.y * opacity;
}
