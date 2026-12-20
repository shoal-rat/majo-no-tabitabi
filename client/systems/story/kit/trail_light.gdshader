shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://render/colour_space.gdshaderinc"

// x follows travelled metres, y falls off by leg, z marks a waypoint.
// Phase stays attached to the path when the next leg becomes current.
varying vec4 dye;

void vertex() {
	vec4 mark = INSTANCE_CUSTOM;
	float phase = TIME * 0.57 - mark.x;
	float pulse = pow(max(0.0,cos(TAU * phase)),4.0);
	float range_m = length(MODELVIEW_MATRIX[3].xyz);
	vec3 rgb = COLOR.rgb;
	if (UV.x < 0.5) {
		VERTEX.x *= mark.w * 2.0 - 1.0;
		rgb = mix(rgb, vec3(0.95,0.66,0.35), 0.19 * pulse);
		dye = vec4(rgb,0.78);
	} else {
		float beat = sin(TAU * phase);
		float key = mark.z * mark.y;
		float fade = smoothstep(2.5, 6.8, range_m);
		float fold = clamp(abs(VERTEX.x) * 2.78, 0.0, 1.0);
		VERTEX.y += fold * fold * (0.058 * beat + 0.06 * pulse);
		VERTEX *= mix(0.5,1.0,fade) * (1.0 + 0.87 * smoothstep(10.0,45.0,range_m));
		VERTEX.y += 0.046 * beat;
		float pearl = step(1.5,UV.x);
		if (pearl > 0.5) {
			VERTEX.y *= 1.0 + 0.52 * pulse;
			rgb *= 1.0 + 0.6 * key + pulse;
		} else {
			vec3 gold = mix(vec3(0.33,0.096,0.01),vec3(1.08,0.88,0.45),rgb.g);
			rgb = mix(rgb,gold,key * 0.88);
			rgb *= 0.90 + 0.55 * pulse;
		}
		float opacity = clamp(0.50 + mark.y * 0.31 + key * 0.2 + 0.16 * pulse,0.0,1.0);
		dye = vec4(rgb,opacity * fade);
	}
}

void fragment() {
	ALBEDO = mv_surface_out(dye.rgb);
	ALPHA = dye.a;
}
