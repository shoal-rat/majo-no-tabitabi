// The skimming broom's spray plume (systems/water/plume.gd; web src/world/water/wake-spray.js): soft camera-facing
// sprites drawn out along their flight relative to the camera, a few soft lobes each so the plume reads as torn water,
// not discs. Per instance: origin = position, the basis' diagonal = (size m, alpha, seed), custom = (velocity, stretch s).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 cam_vel = vec3(0.0);                       // the camera's own velocity (m/s)
uniform vec3 top_col = vec3(0.95, 0.97, 0.98);           // web DAY_TOP (linear)
uniform vec3 low_col = vec3(0.68, 0.79, 0.85);           // web DAY_LOW

varying vec2 v_uv;
varying float v_alpha;
varying float v_seed;

void vertex() {
	float size = MODEL_MATRIX[0].x;
	v_seed = MODEL_MATRIX[2].z;
	vec4 mv = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	// beads in a thrown sheet are drawn out along their flight as the eye sees it
	vec2 sv = (VIEW_MATRIX * vec4(INSTANCE_CUSTOM.xyz - cam_vel, 0.0)).xy;
	float sl = length(sv);
	vec2 dir = sl > 1e-3 ? sv / sl : vec2(0.0, 1.0);
	mv.xy += (vec2(dir.y, -dir.x) * VERTEX.x + dir * VERTEX.y * (1.0 + INSTANCE_CUSTOM.w * sl)) * size;
	// the plume streams right past the lens: thin it out there instead of filling the frame
	v_alpha = MODEL_MATRIX[1].y * smoothstep(1.2, 3.6, -mv.z);
	v_uv = VERTEX.xy;
	POSITION = PROJECTION_MATRIX * mv;
}

void fragment() {
	float r = length(v_uv);
	if (r > 1.0) discard;
	float a = atan(v_uv.y, v_uv.x);
	float lobes = 0.80 + 0.11 * sin(a * 3.0 + v_seed * 40.0) + 0.09 * sin(a * 5.0 - v_seed * 70.0);
	float al = (1.0 - smoothstep(lobes * 0.42, lobes, r)) * v_alpha;
	if (al < 0.008) discard;
	ALBEDO = mix(low_col, top_col, 0.5 + 0.5 * v_uv.y);
	ALPHA = al;
}
