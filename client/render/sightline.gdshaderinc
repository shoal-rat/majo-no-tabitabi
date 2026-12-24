// The camera may orbit through a branch even when every solid misses
// the swept arm. Feather only leaf fragments between the lens and the
// rider. The tapered aperture follows the actual shoulder offset, height
// and bank using one view-space point. Solid bark and the mirror remain.
global uniform vec4 mv_follow_focus;   // centre in view metres, width (+ follow, - dialogue, 0 off)

// A corner can compress the arm to zero. A per-fragment distance test
// alone leaves the far side of the brim and a floating ink silhouette.
// Fade the complete rig from its origin. Other actors use the usual
// near cut. Both passes use the same noise and keep the mirror and
// orthographic shadow cameras independent of the follow lens.
bool mv_cast_cut(vec3 view_pos, vec2 frag, vec3 base, mat4 inv_view, uint layers, float ortho, bool carried_) {
	if (ortho > 0.5 || (layers & MV_MIRROR_LAYERS) == 0u) return false;
	// A seated neighbour's brim can enclose the lens as the player
	// crosses behind them. Only soften the very near foreground.
	bool behind = mv_follow_focus.w > 0.0 && -mv_follow_focus.z > 2.25;
	if (mv_near_band(view_pos, frag, behind ? 1.31 : mv_near.w, 0.35)) return true;
	if (mv_follow_focus.w <= 0.0 || behind) return false;
	vec3 offset = mat3(inv_view) * mv_follow_focus.xyz;
	vec3 relative = (base - inv_view[3].xyz) - offset;
	// A hand or a pin on her collar has its own moving origin. Use
	// the owner's coverage, including the last glint as the wand folds.
	if (carried_) {
		if (dot(relative, relative) > 2.89) return false;
	} else if (dot(relative.xz, relative.xz) > 0.10 || abs(relative.y + 0.82) > 0.64) return false;
	offset.y += mv_follow_focus.w > 0.9 ? 0.18 : 0.41;
	float d = length(offset);
	if (d >= 1.64) return false;
	// Looking up over an unobstructed shoulder is intentionally close.
	// Keep her opaque at the side of the frame. Against a wall the
	// centre still fades out before the lens reaches the face or hat.
	float flank = smoothstep(0.40, 0.58, abs(mv_follow_focus.x))
		* smoothstep(0.27, 0.51, offset.y) * (1.0 - step(0.9, mv_follow_focus.w));
	float ign = fract(52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715))));
	return smoothstep(0.90, mix(1.64, 1.10, flank), d) <= ign;
}

// How much of the leaves at a point has to give way 0..1; wide: how far a whole branch reaches round that point (m).
float mv_leaf_fade(vec3 view_pos, uint layers, float wide) {
	float front = -mv_follow_focus.z;
	float depth = -view_pos.z;
	if (mv_follow_focus.w == 0.0 || depth > front + 0.32 || depth < 0.0 || (layers & MV_MIRROR_LAYERS) == 0u) return 0.0;
	float k = depth / max(front, 0.35);
	vec2 delta = view_pos.xy - mv_follow_focus.xy * k;
	vec2 radius = vec2(0.125) + vec2(abs(mv_follow_focus.w), 1.10) * k + wide;
	vec2 oval = delta / radius;
	float r2 = dot(oval, oval);
	if (r2 > 1.75) return 0.0;
	return (1.0 - smoothstep(0.40, 1.75, r2)) * (1.0 - smoothstep(front - 0.22, front + 0.32, depth));
}

bool mv_leaf_cut(vec3 view_pos, vec2 frag, uint layers) {
	float fade = mv_leaf_fade(view_pos, layers, 0.0);
	return fade > 0.0 && fade > 1.0 - fract(52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715))));
}
