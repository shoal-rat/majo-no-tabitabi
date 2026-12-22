// The painted rock every wall, crag and landform wears (render/terrain.gdshader; docs/systems/look.md, map-design.md §6):
// big broken faces with straight edges, each one plane with its own tone, a few open joints that end, worn light edges.
// rock_facets = render/tex/rock_facets.png (tools/look/gen-facets.mjs): r turn about the vertical, g tip, b tone and
// worn edges, a distance to the nearest open joint. It is read at three sizes on the face's own plane, never blended
// between planes: where a wall turns from one plane to the next there is an edge, as on real rock.
uniform sampler2D rock_facets : filter_linear_mipmap_anisotropic, repeat_enable;

const float FACET_TILE = 11.0;      // blocks across the tile
const float FACET_REACH = 0.35;     // a = 1 at this many blocks from a joint

// q: metres along and up the face, dx dy its screen derivatives, size: one block (m), shear: how the blocks lean
vec4 rock_cut(vec2 q, vec2 dx, vec2 dy, vec2 size, float shear, float shift) {
	vec2 k = 1.0 / (FACET_TILE * size);
	q *= k; dx *= k; dy *= k;
	return textureGrad(rock_facets, vec2(q.x + shear * q.y + shift, q.y + shift * 0.6),
		vec2(dx.x + shear * dx.y, dx.y), vec2(dy.x + shear * dy.y, dy.y));
}
// an open joint of width w (m), widened to the pixel aa and thinned there, so it never breaks into dots
float rock_joint(float a, float size, float w, float aa) {
	return (1.0 - smoothstep(w * 0.4, w + aa * 1.2, a * FACET_REACH * size)) * min(1.0, w * 2.2 / (w + aa));
}

struct MvRock {
	vec2 tilt;      // the facet's plane against the wall: turn (rad), tip
	float tone;     // -1..1 about the rock's own
	float joint;    // 0..1 open joints
	float face;     // one number per big facet, 0..1
};

// The broken faces: blocks of 15 x 24 m and 5 x 8 m; within ~90 m their chips (1.5 x 2 m), beyond ~200 m the wall's own
// buttresses (52 x 86 m) instead, from the same third read. big = the region's block size (1 = 15 m).
MvRock mv_rock(vec2 q, vec2 dx, vec2 dy, float aa, float big) {
	float s = aa / big;
	bool far = s > 0.22;
	vec4 a = rock_cut(q, dx, dy, vec2(15.0, 24.0) * big, 0.16, 0.0);
	vec4 b = rock_cut(q, dx, dy, vec2(4.9, 7.6) * big, -0.22, 0.37);
	vec4 c = rock_cut(q, dx, dy, (far ? vec2(52.0, 86.0) : vec2(1.5, 2.1)) * big, far ? -0.12 : 0.25, 0.71);
	float kb = 1.0 - 0.6 * smoothstep(0.06, 0.22, s) - 0.4 * smoothstep(0.45, 1.1, s), kc = far ? smoothstep(0.22, 0.5, s) : 1.0 - smoothstep(0.1, 0.22, s);
	MvRock r;
	const vec2 REST = vec2(0.5, 0.46);
	r.tilt = (a.rg - REST) * vec2(1.05, 0.56) + (b.rg - REST) * vec2(0.46, 0.36) * kb
		+ (c.rg - REST) * (far ? vec2(1.3, 0.5) : vec2(0.38, 0.34)) * kc;
	r.tone = (a.b - 0.5) * 0.46 + (b.b - 0.5) * 0.2 * kb + (c.b - 0.5) * (far ? 0.44 : 0.22) * kc;
	r.joint = max(rock_joint(a.a, 15.0 * big, 0.09, aa) * 0.62, rock_joint(b.a, 4.9 * big, 0.035, aa) * 0.42 * kb);
	if (!far) r.joint = max(r.joint, rock_joint(c.a, 1.5 * big, 0.02, aa) * 0.3 * kc);
	r.face = a.r;
	return r;
}
