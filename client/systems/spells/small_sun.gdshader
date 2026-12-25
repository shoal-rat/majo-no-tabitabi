// The ball of the light she hangs up (entities.gd): grains of light wander over it as over the big one, and it goes
// orange towards its edge, so that it is a ball and not a hole in the picture. Unit sphere.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "res://render/colour_space.gdshaderinc"

varying vec3 v_p;

void vertex() {
	v_p = VERTEX;
}

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 p = v_p * 3.4;
	p += 0.5 * sin(p.zxy * 2.1 + TIME * vec3(0.7, -0.5, 0.6));
	float cell = sin(p.x * 2.3 + TIME * 0.35) * sin(p.y * 2.6 - TIME * 0.28) * sin(p.z * 2.4 + 1.7);
	float grain = smoothstep(-0.28, 0.36, cell);
	vec3 col = mix(vec3(1.05, 0.26, 0.012), vec3(1.30, 0.60, 0.050), smoothstep(0.08, 0.50, face));
	col = mix(col, vec3(1.55, 1.02, 0.25), smoothstep(0.25, 0.95, face) * mix(0.15, 1.0, grain));
	ALBEDO = mv_surface_out(col);
}
