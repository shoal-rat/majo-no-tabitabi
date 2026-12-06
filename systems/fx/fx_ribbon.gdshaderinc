// fx: camera-facing capsule between two world points (web src/fx/bolts.js segments, ribbons.js). The mesh is one quad
// with VERTEX.x = 0..1 along and VERTEX.y = -1..1 across; the vertex shader spans it from A to B in view space, the ends
// pushed out by the half width so the fragment can draw round caps. Needs render_mode skip_vertex_transform.
varying vec3 v_loc;   // x along (m, 0 at A), y across (m), z length (m)

vec3 fx_span(vec3 A, vec3 B, float w, vec3 vtx, mat4 view, out vec3 loc) {
	vec3 va = (view * vec4(A, 1.0)).xyz;
	vec3 vb = (view * vec4(B, 1.0)).xyz;
	vec3 ab = vb - va;
	float L = length(ab);
	vec3 dir = L > 1e-5 ? ab / L : vec3(0.0, 1.0, 0.0);
	vec3 mid = (va + vb) * 0.5;
	vec3 side = cross(dir, normalize(mid));
	float sl = length(side);
	side = sl > 1e-4 ? side / sl : vec3(1.0, 0.0, 0.0);
	float along = mix(-w, L + w, vtx.x);
	loc = vec3(along, w * vtx.y, L);
	return va + dir * along + side * w * vtx.y;
}

// distance from the centre line in half widths (0 centre, 1 edge), round caps; loc = v_loc
float fx_capsule(vec3 loc, float w) {
	float dx = max(0.0, max(-loc.x, loc.x - loc.z));
	return length(vec2(dx, loc.y)) / max(w, 1e-4);
}
