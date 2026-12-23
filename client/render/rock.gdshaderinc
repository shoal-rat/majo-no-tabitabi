// The painted rock every wall, crag and landform wears (render/terrain.gdshader; docs/systems/look.md, map-design.md §6):
// big calm planes with straight edges, bevels knocked off them, a few open joints that end, worn light edges.
// Two tiles by tools/look/gen-facets.mjs (what their channels hold: there): 0 the blocks, 1 the chips, what has broken off
// them, in the same layout. They are read on the face's own plane, never blended between planes: where a wall turns from
// one plane to the next there is an edge, as on real rock.
uniform sampler2DArray rock_tiles : filter_linear_mipmap_anisotropic, repeat_enable;

const float FACET_TILE = 11.0;      // blocks across the tile
const float FACET_TEXEL = 0.0103;   // 1.2 texels, in blocks
const float FACET_REACH = 0.35;     // a = 1 at this many blocks from a joint
const vec3 FACET_REST = vec3(0.509, 0.554, 0.497);   // what the tiles average to
const vec3 CHIP_REST = vec3(0.498, 0.508, 0.508);
const vec2 FACET_TILT = vec2(1.7, 1.2);              // rad: turn, tip over the whole range

// q: metres along and up the face, aa: a pixel (m), size: one block (m), shear: how the blocks lean
vec4 rock_cut(float tile, vec2 q, float aa, vec2 size, float shear, float shift) {
	vec2 k = 1.0 / (FACET_TILE * size);
	q *= k;
	return textureGrad(rock_tiles, vec3(q.x + shear * q.y + shift, q.y + shift * 0.6, tile), vec2(aa * k.x, 0.0), vec2(0.0, aa * k.y));
}
// an open joint of width w (m), never narrower than a texel of its tile nor than the pixel aa, and thinned there, so it
// never breaks into dots
float rock_joint(float a, float size, float w, float aa) {
	float seam = max(w, FACET_TEXEL * size);
	return (1.0 - smoothstep(seam * 0.6, seam * 1.3 + aa * 1.1, a * FACET_REACH * size)) * min(1.0, seam * 1.6 / (seam + aa));
}

struct MvRock {
	vec2 tilt;      // the facet's plane against the wall: turn (rad), tip
	float tone;     // -1..1 about the rock's own
	float joint;    // 0..1 open joints
	float face;     // one number per block, 0..1
	float rim;      // 1 at the edge of a face, 0 on its middle
	float part;     // one number per buttress, and how far the wall is read by them (0 near by .. 1)
	float far;
};

// Blocks of 15 x 44 m. Within ~150 m the chips broken off them (5 x 15 m) lie over them, within ~70 m a finer break
// (2 x 3 m); from afar the wall's own buttresses (54 x 110 m) take over and the blocks sink into them. big = the size of
// the blocks here (1 = 15 m). q: the place in this tier's own break, whole: in the wall's, which the buttresses keep
// through all its tiers, or a far wall would read as masonry.
MvRock mv_rock(vec2 q, vec2 whole, float aa, float big) {
	float s = aa / big;
	vec2 size = vec2(15.0, 44.0) * big;
	vec4 a = rock_cut(0.0, q, aa, size, 0.2, 0.0);
	float ka = 1.0 - 0.7 * smoothstep(0.12, 0.7, s);
	MvRock r;
	r.tilt = (a.rg - FACET_REST.xy) * FACET_TILT * ka;
	r.tone = 2.0 * (a.b - FACET_REST.z) * ka;
	r.joint = rock_joint(a.a, size.x, 0.07, aa) * 0.75;
	r.face = a.r;
	r.rim = 1.0 - smoothstep(0.0, 0.8, a.a);
	r.part = 0.0;
	r.far = 0.0;
	float kc = 1.0 - smoothstep(0.04, 0.1, s);
	if (kc > 0.0) {
		vec4 c = rock_cut(1.0, q, aa, size, 0.2, 0.0);
		r.tilt += (c.rg - CHIP_REST.xy) * FACET_TILT * kc;
		r.tone += 2.0 * (c.b - CHIP_REST.z) * kc;
		r.joint = max(r.joint, rock_joint(c.a, size.x, 0.05, aa) * 0.5 * kc * smoothstep(0.5, 0.62, c.b));
	}
	float kf = 1.0 - smoothstep(0.05, 0.11, aa), kb = smoothstep(0.08, 0.35, s);
	if (kf > 0.0) {
		vec4 f = rock_cut(0.0, q, aa, vec2(2.2, 3.1), 0.25, 0.71);
		r.tilt += (f.rg - FACET_REST.xy) * FACET_TILT * 0.42 * kf;
		r.tone += 2.0 * (f.b - FACET_REST.z) * 0.4 * kf;
		r.joint = max(r.joint, rock_joint(f.a, 2.2, 0.018, aa) * 0.4 * kf * smoothstep(0.6, 0.7, f.b));
		r.rim = mix(r.rim, 1.0 - smoothstep(0.0, 0.7, f.a), 0.5 * kf);
	} else if (kb > 0.0) {
		vec4 b = rock_cut(0.0, whole, aa, vec2(54.0, 110.0) * big, -0.12, 0.71);
		r.tilt += (b.rg - FACET_REST.xy) * FACET_TILT * kb;
		r.tone += 2.0 * (b.b - FACET_REST.z) * 0.7 * kb;
		r.part = b.r;
		r.far = kb;
	}
	return r;
}
