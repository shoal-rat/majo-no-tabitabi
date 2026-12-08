// The stray stars' far glint (web src/gameplay/wilds.js glintMaterial): one camera-facing quad per star, sized in
// screen pixels (12–21 px at 720 lines, scaled with the viewport height), invisible up close (the star itself shows),
// strongest 40–420 m, gone by 900 m, twinkling. INSTANCE_CUSTOM: r = phase, g = on (0 once collected).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

varying float vA;

void vertex() {
	vec4 mv = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float d = -mv.z;
	float near_k = smoothstep(14.0, 40.0, d);
	float far_k = 1.0 - smoothstep(420.0, 900.0, d);
	float ph = INSTANCE_CUSTOM.r;
	float tw = 0.62 + 0.38 * sin(TIME * 2.3 + ph) * sin(TIME * 0.71 + ph * 1.7);
	vA = INSTANCE_CUSTOM.g * near_k * far_k * tw;
	float px = (12.0 + 9.0 * tw) * (VIEWPORT_SIZE.y / 720.0) * step(0.001, vA);
	float wpp = 2.0 * max(d, 0.01) / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));   // abs: negative y scale in the HDR view
	mv.xy += VERTEX.xy * px * wpp;
	POSITION = PROJECTION_MATRIX * mv;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float crs = max(1.0 - abs(p.x) * 7.0, 0.0) * (1.0 - abs(p.y)) + max(1.0 - abs(p.y) * 7.0, 0.0) * (1.0 - abs(p.x));
	float core = exp(-r * r * 9.0);
	float a = (core * 0.9 + crs * 0.75) * vA;
	if (a < 0.01) {
		discard;
	}
	ALBEDO = vec3(0.85, 0.92, 1.0) * a * 1.25;
	ALPHA = a;
}
