// The camera may orbit through a branch even when every solid misses
// the swept arm. Feather only leaf fragments between the lens and the
// rider. The tapered aperture follows the actual shoulder offset, height
// and bank using one view-space point. Solid bark and the mirror remain.
global uniform vec4 mv_follow_focus;   // centre in view metres, width (0 = off)

bool mv_leaf_cut(vec3 view_pos, vec2 frag, uint layers) {
	float front = -mv_follow_focus.z;
	float depth = -view_pos.z;
	if (mv_follow_focus.w <= 0.0 || depth > front + 0.32 || depth < 0.0 || (layers & MV_MIRROR_LAYERS) == 0u) return false;
	float k = depth / max(front, 0.35);
	vec2 delta = view_pos.xy - mv_follow_focus.xy * k;
	vec2 radius = vec2(0.125) + vec2(mv_follow_focus.w, 1.10) * k;
	vec2 oval = delta / radius;
	float r2 = dot(oval, oval);
	if (r2 > 1.75) return false;
	float fade = (1.0 - smoothstep(0.40, 1.75, r2)) * (1.0 - smoothstep(front - 0.22, front + 0.32, depth));
	float ign = fract(52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715))));
	return fade > 1.0 - ign;
}
