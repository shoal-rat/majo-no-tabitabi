// small life: lantern-jellies (web life/meshes.js jellyMaterial): unlit, additive, HDR, pulsing bell + drifting
// tentacles. CUSTOM0.a = part (0 bell, 1 tentacles), CUSTOM0.r toward the rim colour, CUSTOM0.g brightness.
// Instance: COLOR = (rim colour (linear HDR), brightness)  INSTANCE_CUSTOM = (pulse phase, core colour (linear HDR))
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

varying vec3 v_c;

void vertex() {
	vec4 an = INSTANCE_CUSTOM;
	float pulse = sin(an.x);
	vec3 p0 = VERTEX;
	vec3 p = p0;
	if (CUSTOM0.a < 0.5) {
		float k = 1.0 - clamp(p0.y / 0.42, 0.0, 1.0);
		p.xz *= 1.0 + 0.16 * pulse * k;
		p.y *= 1.0 - 0.1 * pulse;
	} else {
		float d = -p0.y;
		p.x += sin(an.x * 0.5 + d * 3.0 + p0.z * 4.0) * 0.09 * d;
		p.z += cos(an.x * 0.4 + d * 2.6 + p0.x * 4.0) * 0.07 * d;
		p.y *= 1.0 + 0.08 * pulse;
	}
	VERTEX = p;
	v_c = mix(an.yzw, COLOR.rgb, CUSTOM0.r) * COLOR.a * CUSTOM0.g;
}

void fragment() {
	ALBEDO = v_c;
	ALPHA = 1.0;
}
