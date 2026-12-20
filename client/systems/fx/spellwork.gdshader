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
	if (COLOR.g > .18 && COLOR.g < .32) {
		// Pressure pushes the root out first. The tongue curls back,
		// with a different period and break time on each arm.
		float x = UV.x;
		float drift = beat.x * 13. + COLOR.b * 17. - x * 7.;
		VERTEX.xz += vec2(sin(drift),cos(drift * .74)) * (.043*x*x);
		VERTEX.y += .035*x*sin(drift-2.*x);
	}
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
	if (COLOR.g > .18 && COLOR.g < .32) {
		// A rolling yellow front leaves a red edge. Cavities travel
		// up through the sheet and the root dissolves first.
		float p = COLOR.b;
		float roll = age*16. - t*10. + p*13.;
		float fold = .16*sin(roll + UV.y*4.) + .087*cos(roll*1.77 - UV.y*5.7);
		float ember = 1.-smoothstep(.41,.84,t + .28*side + .22*age + fold);
		float heat = .72*ember + .23*(1.-side) + fold*.37;
		vec3 base = mix(vec3(.82,.018,.006), vec3(1.63,.196,.007), smoothstep(.16,.33,heat));
		col = mix(base,vec3(2.07,.75,.041),smoothstep(.54,.71,heat));
		col += vec3(.51,.68,.33) * smoothstep(.81,.95,heat) + vec3(.42,.12,.02)*shine;
		float open = 1.-smoothstep(.63,.98,side + fold + age*.29);
		float ragged = 1.-smoothstep(.51,.73,side*.42 + .43*age + fold + .15*cos(t*25. - p*3.1));
		float tail = smoothstep(-.05,.17,t - smoothstep(.27,.94,age)*.82 + fold);
		opacity = (.23+.71*open)*ragged * tail * smoothstep(-.03,.22,age*3.05 - t + (.13-p*.08));
	} else if (COLOR.g > 0.5) {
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
