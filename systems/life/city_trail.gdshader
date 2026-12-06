// Broom trails of the City of Magic flyers (web life/city-flyers.js makeTrails): one additive streak per fast flyer,
// all in ONE MultiMesh draw. Per instance: transform origin = the brush end, basis x = direction * length (m);
// INSTANCE_CUSTOM = trim colour (linear rgb), alpha. A camera-facing ribbon with a minimum on-screen width so far
// brooms still draw a fine line across the sky.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;

varying vec2 v_uv;
varying vec4 v_c;

void vertex() {
	vec3 p0 = MODEL_MATRIX[3].xyz;
	vec3 dl = MODEL_MATRIX[0].xyz;
	float len = length(dl);
	vec3 dir = dl / max(len, 1e-4);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 to_cam = normalize(cam - p0);
	vec3 side = normalize(cross(dir, to_cam));
	float u = VERTEX.x, v = VERTEX.y;
	float w = max(0.16 * (1.0 - u * 0.75), length(cam - p0) * 0.003 * (1.0 - u * 0.6));
	vec3 p = p0 + dir * (u * len) + side * (v * w);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_uv = vec2(u, v);
	v_c = INSTANCE_CUSTOM;
}

void fragment() {
	float a = v_c.a * (pow(1.0 - v_uv.x, 1.6) + 1.6 * exp(-v_uv.x * 18.0)) * (1.0 - v_uv.y * v_uv.y);
	ALBEDO = mix(vec3(1.0), v_c.rgb, 0.35) * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
