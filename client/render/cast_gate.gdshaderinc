// Which baked flora instances cast sun shadows (web src/world/flora.js repack): the web packs only the 32 m flora
// chunks whose crown-padded box is in the camera's view, nearest first, and a prefix of them casts: trees out to the
// impostor shadow reach (high 170 m), rocks out to the near-model reach (high 52 m), plants never (World turns their
// blocks' casting off). Godot draws a whole 256 m instance block into every cascade it reaches, so at a low sun the
// trees behind the camera laid long shade over a meadow the web leaves lit (golden hour, the R2 sweep item).
// In a shadow pass (orthographic projection) an instance outside that set collapses to one point: no raster.
// Globals (World._cast_view): mv_cast = camera x, camera z, tree reach, rock reach (m; reach < 0 = everything casts);
// mv_cast_planes = the camera's four side planes, one per column (inward normal xyz, w); mv_cast_near = its near plane.
global uniform vec4 mv_cast;
global uniform mat4 mv_cast_planes;
global uniform vec4 mv_cast_near;
uniform float mv_cast_kind = 0.0;   // World (a material per kind): 0 casts as before, 1 tree, 2 rock

// The same transform drives the close caster and the streamed, opaque
// crown. Stagger the hand-off by tree so an entire grove never switches
// in one frame. XZ is intentional: a rider looking down still needs the
// foliage underneath, including on the approach to a landing.
uniform bool mv_paired_caster = false;
bool mv_crown_cast(vec2 origin) {
	float n = fract(dot(floor(origin * 4.0), vec2(0.1031, 0.0913)));
	float r = 28.0 + n * 18.0;
	vec2 d = origin - mv_cast.xy;
	return dot(d, d) > r * r;
}

#define MV_CAST_CHUNK 32.0
#define MV_CAST_ORG 2560.0   // the web's chunk grid starts at -ATLAS_HALF
#define MV_CAST_PAD 6.0      // the web's crown pad (4 m and up to the widest crown in the chunk)

// true = this instance (model = its MODEL_MATRIX) casts nothing in this pass
bool mv_cast_skip(mat4 model, mat4 proj) {
	if (mv_cast_kind < 0.5 || proj[3][3] < 0.5 || mv_cast.z < 0.0) return false;
	vec3 o = model[3].xyz;
	if (mv_paired_caster && mv_crown_cast(o.xz)) return true;
	vec2 c0 = floor((o.xz + MV_CAST_ORG) / MV_CAST_CHUNK) * MV_CAST_CHUNK - MV_CAST_ORG;
	vec2 c1 = c0 + MV_CAST_CHUNK;
	vec2 dd = max(max(c0 - mv_cast.xy, mv_cast.xy - c1), vec2(0.0));
	if (length(dd) >= (mv_cast_kind < 1.5 ? mv_cast.z : mv_cast.w)) return true;
	// the chunk's box (its xz, padded; height from this instance's foot to well over a crown) against the view
	vec3 lo = vec3(c0.x - MV_CAST_PAD, o.y - 1.0, c0.y - MV_CAST_PAD);
	vec3 hi = vec3(c1.x + MV_CAST_PAD, o.y + 28.0, c1.y + MV_CAST_PAD);
	for (int i = 0; i < 4; i++) {
		vec4 p = mv_cast_planes[i];
		if (dot(p.xyz, mix(lo, hi, step(0.0, p.xyz))) + p.w < 0.0) return true;
	}
	return dot(mv_cast_near.xyz, mix(lo, hi, step(0.0, mv_cast_near.xyz))) + mv_cast_near.w < 0.0;
}
