// Where the corner of a crown's card stands: for the crowns the eye sees (crown_body.gdshaderinc) and for their shades, which only
// the sun does (crown_shade.gdshaderinc). Vertex data as in crown_body.gdshaderinc. solid: 0 leaf card, 1 fruit, 2 stem.

float crown_hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

// How bare a crown is in winter, 0 .. 1: w = the season's weight there, th = the tree's own number.
float crown_bare(int kind, float w, float th) {
	return kind == 2 ? clamp((w - th * 0.35) * 3.0, 0.0, 1.0) : kind == 3 ? w : 0.0;
}

// A broadleaf crown is bare once the zone weight passes the tree's own number: half its cards become bare twigs, a few keep
// dry leaves; shrubs thin a little under the snow. 0: the card stays, 1: it is gone, 2: it shows twigs.
int crown_winter(int kind, int solid, float number, float bare) {
	if (solid == 2 || number >= bare * (kind == 2 ? 0.93 : 0.3)) return 0;
	return solid == 1 || kind == 3 || fract(number * 13.7) > 0.5 ? 1 : 2;
}

// The sun falls into a wood through wells: columns along its rays, a stride or three across, where no clump of leaves
// throws a shade. Every tree keeps the same ones free, so they reach the ground as pools of light and touch the leaves on
// their way. The large clumps of a tall tree keep off them by their own breadth.
bool sun_well(vec3 wp, float size, sampler2D noise) {
	vec2 at = wp.xz - mv_fog.xz * (wp.y / max(mv_fog.y, 0.2));
	return textureLod(noise, at / 41.0, 0.0).g + 0.45 * (textureLod(noise, at / 190.0, 0.0).r - 0.5) > 0.655 - 0.066 * min(size, 2.0);
}

// keep: how much of the card is grown. top: the crown's upper edge (model). at: the card's foot in the model, side: across a
// bough (both for the light's form).
vec3 crown_corner(vec3 vertex, vec3 axis, vec2 corner, vec4 root, float number, int solid, float keep, float top, int kind,
		mat4 model, float sc, mat4 inv_view, vec3 eye, bool ortho, out vec3 at, out vec3 side) {
	at = vertex;
	side = vec3(0.0);
	bool axial = root.w > 3.5;
	if (axial) at = mix(root.xyz, vertex, min(keep, 1.12));   // a bough grows out of its root
	else if (solid == 1) at = mix(root.xyz, vertex, step(0.5, keep));
	else if (solid == 2) at = vertex * smoothstep(0.0, 0.3, keep);
	vec3 wc = (model * vec4(at, 1.0)).xyz;
	if (!axial && dot(corner, corner) < 1e-8) return wc;
	// turned to the eye by position, not by the camera's own heading: a crown never swims when the view turns
	vec3 f = ortho ? normalize(inv_view[2].xyz) : normalize(eye - wc);
	if (axial) {
		side = normalize(cross(mat3(model) * axis, f) + vec3(1e-5, 0.0, 0.0));
		return wc + side * corner.x * keep * sc;
	}
	if (root.w < 0.0) f = normalize(vec3(f.x, 0.0, f.z) + vec3(1e-4, 0.0, 0.0));
	vec3 r = cross(vec3(0.0, 1.0, 0.0), f);
	r = normalize(mix(r, inv_view[0].xyz, smoothstep(0.90, 0.995, abs(f.y))) + vec3(1e-5, 0.0, 0.0));
	vec3 u = cross(f, r);
	float flick = 0.05 * mv_wind.z * sin(mv_wind.w * 2.1 + number * 37.0 + dot(model[3].xz, vec2(0.7, 0.4)));
	vec2 o = corner * (ortho ? keep * 0.88 : keep);   // the shadow keeps gaps between the leaf clumps: light pools under the crowns
	o = vec2(o.x - o.y * flick, o.y + o.x * flick);
	if (root.w < 0.0) {   // a strand swings from its tie
		float low = max(0.0, top - vertex.y);
		wc += (vec3(mv_wind.x, 0.0, mv_wind.y) * 0.9 + r * sin(mv_wind.w * 1.3 + number * 21.0) * 0.5) * mv_wind.z * low * low * 0.012 * sc * float(kind == 2);
	}
	return wc + (r * o.x + u * o.y) * sc;
}
