// A feather of light that waits in the air (feathers.gd), as tall as an arm, with a halo that always faces the lens, and
// the motes that drift from one feather to the next and show the way down. Seen from far off they keep a size the eye
// can find against grass and sky.
// COLOR: r = 1 on the halo quad, g = 1 on a mote. UV: along and across. CUSTOM0 of a mote: the way it drifts (xyz), its
// place on that way (w); UV2.x: which feather it leads to.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://render/local.gdshaderinc"
#include "res://render/colour_space.gdshaderinc"
MV_LOCAL vec4 look = vec4(1.0, 0.0, 0.0, 0.0);   // feather: strength, own phase, caught 0..1, the next to take 0..1; motes: strength, first feather left

varying flat float kind;       // 0 feather, 1 halo, 2 mote
varying float glow;

void vertex() {
	kind = COLOR.r > 0.5 ? 1.0 : (COLOR.g > 0.5 ? 2.0 : 0.0);
	float ph = look.y;
	vec3 r = INV_VIEW_MATRIX[0].xyz, u = INV_VIEW_MATRIX[1].xyz;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	glow = 1.0;
	if (kind > 1.5) {
		float s = fract(CUSTOM0.w + TIME * 0.16);
		vec3 c = VERTEX + CUSTOM0.xyz * s;
		c += (r * sin(TIME * 1.1 + CUSTOM0.w * 31.0) + u * cos(TIME * 0.9 + CUSTOM0.w * 17.0)) * 0.16;
		float d = distance(eye, c);
		glow = smoothstep(0.0, 0.12, s) * smoothstep(1.0, 0.86, s) * step(look.y - 0.5, UV2.x) * smoothstep(1.2, 3.0, d);
		float k = (0.045 + 0.035 * fract(CUSTOM0.w * 7.3)) * pow(max(d / 6.0, 1.0), 0.62);
		vec2 q = (UV - 0.5) * 2.0;
		VERTEX = c + (r * q.x + u * q.y) * k;
	} else {
		vec3 c = MODEL_MATRIX[3].xyz;
		float far = pow(max(distance(eye, c) / 14.0, 1.0), 0.55);
		if (kind > 0.5) {
			float k = (1.05 + 0.08 * sin(TIME * 2.2 + ph)) * far + look.z * 2.4;
			VERTEX = (inverse(MODEL_MATRIX) * vec4(c + (r * VERTEX.x + u * VERTEX.y) * k, 1.0)).xyz;
		} else {
			VERTEX.x += sin(UV.x * 2.6 + TIME * 1.7 + ph) * 0.045 * UV.x;
			VERTEX.z += cos(UV.x * 2.2 + TIME * 1.3 + ph) * 0.060 * UV.x;
			VERTEX *= far;
		}
	}
}

void fragment() {
	if (kind > 1.5) {
		float r = length(UV * 2.0 - 1.0);
		ALBEDO = mv_surface_out(mix(vec3(1.70, 0.92, 0.22), vec3(1.90, 1.62, 1.05), smoothstep(0.55, 0.1, r)));
		ALPHA = smoothstep(1.0, 0.35, r) * 0.85 * glow * look.x;
	} else if (kind > 0.5) {
		vec2 q = UV * 2.0 - 1.0;
		float r = length(q);
		float a = atan(q.y, q.x);
		float ring = smoothstep(0.045, 0.012, abs(r - 0.80)) * (0.62 + 0.38 * sin(a * 3.0 + TIME * 0.9 + look.y)) * max(look.w, look.z);
		float body = pow(max(0.0, 1.0 - r / 0.78), 1.7) * 0.55;
		ALBEDO = mv_surface_out(mix(vec3(1.55, 0.74, 0.16), vec3(1.85, 1.20, 0.42), ring));
		ALPHA = clamp(body + ring * 0.9, 0.0, 1.0) * look.x * (1.0 - look.z);
	} else {
		float ac = abs(UV.y);
		vec3 col = mix(vec3(1.55, 0.86, 0.24), vec3(1.80, 1.52, 0.98), smoothstep(0.05, 0.8, UV.x));
		col = mix(col, vec3(1.92, 1.82, 1.50), 0.8 * (1.0 - smoothstep(0.05, 0.12, ac)));
		col = mix(col, vec3(0.86, 0.36, 0.08), 0.85 * smoothstep(0.70, 0.95, ac));
		ALBEDO = mv_surface_out(col);
		ALPHA = look.x * (1.0 - smoothstep(0.2, 1.0, look.z));
	}
}
