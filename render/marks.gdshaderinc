// Magic's marks on the land (systems/marks/marks.gd; web world/terrain/textures.js ScorchLayer + world/flora/grass.js
// gBlast). Include after render/look.gdshaderinc (mv_sky). Globals:
//   mv_marks       RGBA8, 2 m texels on the web's grid: r burn, g wet, b frost (0..1, fading). A window round the camera
//                  addressed toroidally: sample at xz / window size with repeat, valid inside the window only.
//   mv_marks_rect  window x0, z0 (m), size (m; 0 = no marks anywhere: no texture read), game time (s)
//   mv_blast_a/b   8 blasts, one per column: x, z, birth (s, game time), strength (0 = off)
global uniform sampler2D mv_marks : filter_linear, repeat_enable;
global uniform vec4 mv_marks_rect;
global uniform mat4 mv_blast_a;
global uniform mat4 mv_blast_b;

// burn / wet / frost at a world point (0 outside the window, fading out over its last 16 m)
vec4 mv_marks_at(vec2 mk_xz) {
	if (mv_marks_rect.z <= 0.0) return vec4(0.0);
	vec2 mk_q = mk_xz - mv_marks_rect.xy;
	float mk_edge = min(min(mk_q.x, mk_q.y), mv_marks_rect.z - max(mk_q.x, mk_q.y));
	if (mk_edge < 4.0) return vec4(0.0);
	return textureLod(mv_marks, mk_xz / mv_marks_rect.z, 0.0) * smoothstep(4.0, 16.0, mk_edge);
}

// ---- grass (web grass.js gGround / gBend / vGCol) ----------------------------------------------------------------------
// blades over a burn: none until it has faded below 0.58 (~2.5 min), then they grow back from its edge (~6 min)
float mv_marks_keep(vec4 mk_m) {
	return 1.0 - smoothstep(0.0, 0.58, mk_m.r);
}

// wet ground: the grass's ground colour darker and cooler
vec3 mv_marks_wet(vec3 mk_col, vec4 mk_m) {
	return mk_col * mix(vec3(1.0), vec3(0.62, 0.68, 0.78), mk_m.g);
}

// frost whitens the blades (web 0xe8f4ff)
vec3 mv_marks_frost(vec3 mk_col, vec4 mk_m) {
	return mix(mk_col, vec3(0.807, 0.905, 1.0), smoothstep(0.0, 0.6, mk_m.b) * 0.8);
}

// one blast: an outward shock ring running at 16 m/s, then a flattened disc (3k..6k m) rising again over ~3 s
vec2 mv_blast_one(vec4 mk_b, vec2 mk_root, inout float mk_flat_k) {
	float mk_age = mv_marks_rect.w - mk_b.z;
	if (mk_b.w <= 0.0 || mk_age < 0.0 || mk_age > 3.0) return vec2(0.0);
	vec2 mk_bp = mk_root - mk_b.xy;
	float mk_bd = length(mk_bp);
	float mk_front = mk_age * 16.0;
	float mk_fr = (mk_bd - mk_front) / 2.5;
	float mk_ring = exp(-mk_fr * mk_fr) * mk_b.w * (1.0 - mk_age / 3.0);
	float mk_disc = (1.0 - smoothstep(mk_b.w * 3.0, mk_b.w * 6.0, mk_bd)) * exp(-mk_age * 1.2) * 0.8;
	mk_flat_k = max(mk_flat_k, mk_disc * 0.6);
	return mk_bp / max(mk_bd, 0.01) * (mk_ring * 1.6 + mk_disc);
}

// the blasts' bend at a blade root (add to the blade's bend); flat_k: how far the blades lie down (scale the height)
vec2 mv_marks_bend(vec2 mk_root, inout float mk_flat_k) {
	vec2 mk_bend = mv_blast_one(mv_blast_a[0], mk_root, mk_flat_k) + mv_blast_one(mv_blast_a[1], mk_root, mk_flat_k)
		+ mv_blast_one(mv_blast_a[2], mk_root, mk_flat_k) + mv_blast_one(mv_blast_a[3], mk_root, mk_flat_k);
	mk_bend += mv_blast_one(mv_blast_b[0], mk_root, mk_flat_k) + mv_blast_one(mv_blast_b[1], mk_root, mk_flat_k)
		+ mv_blast_one(mv_blast_b[2], mk_root, mk_flat_k) + mv_blast_one(mv_blast_b[3], mk_root, mk_flat_k);
	return mk_bend;
}

// ---- terrain (web terrain/shader.js "scorch layer: burn / wet / frost") --------------------------------------------------
// char that thins out in patches as the burn fades (n: a 0..1 ground noise), a wet sheen (muddy on char), white frost;
// under: 1 below the water line
vec3 mv_marks_ground(vec3 mk_c, vec2 mk_xz, float mk_n, float mk_under) {
	vec4 mk_m = mv_marks_at(mk_xz);
	if (mk_m.r + mk_m.g + mk_m.b < 0.002) return mk_c;
	float mk_burn = smoothstep(0.3, 0.8, mk_m.r * (0.85 + 0.3 * mk_n));
	mk_c = mix(mk_c, mix(vec3(0.0273, 0.0194, 0.0159), vec3(0.0612, 0.0423, 0.0319), mk_n), mk_burn * 0.92);   // 2e2622 → 463a32
	mk_c *= mix(vec3(1.0), vec3(0.62, 0.5, 0.42), mk_m.g * mk_burn * 0.7 * (1.0 - mk_under));
	mk_c *= mix(vec3(1.0), vec3(0.58, 0.64, 0.74), mk_m.g * (1.0 - mk_under));
	return mix(mk_c, vec3(0.776, 0.888, 1.0) * (1.0 - 0.5 * mv_sky.x), smoothstep(0.0, 0.6, mk_m.b) * 0.85);   // e4f2ff
}
