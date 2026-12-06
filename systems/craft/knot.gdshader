shader_type spatial;
// Star knot glint (web knots.js starTexture): four long points, four short ones and a warm core, additive, facing the
// camera. Instance colour = brightness × gold.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

varying vec3 tint;

void vertex() {
	tint = COLOR.rgb;
	// billboard: keep the instance origin, face the camera
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	// star outline radius by angle: 4 long points (1.0), 4 short (0.43), valleys (0.2)
	float c4 = abs(cos(a * 2.0));
	float c8 = abs(cos(a * 4.0));
	float edge = mix(0.2, 1.0, pow(c4, 12.0)) + 0.23 * pow(c8, 10.0) * (1.0 - pow(c4, 12.0));
	float star = smoothstep(edge, edge * 0.55, r);
	float core = exp(-r * r * 18.0);
	float glow = exp(-r * r * 4.0) * 0.35;
	vec3 col = vec3(1.0, 0.98, 0.91) * core + vec3(1.0, 0.886, 0.59) * star * 0.85 + vec3(1.0, 0.78, 0.43) * glow;
	ALBEDO = col * tint * 1.6;
}
