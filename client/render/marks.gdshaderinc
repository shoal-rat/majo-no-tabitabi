// Magic's marks on the land (systems/marks/marks.gd; web world/terrain/textures.js ScorchLayer + world/flora/grass.js
// gBlast). Include after render/look.gdshaderinc (mv_sky). Globals:
//   mv_marks       RGBA8, 2 m texels on the web's grid: r burn, g wet, b frost (0..1, fading), a bare earth of craters
//                  and thrown soil (0.6 x soil + 0.4 x depth; no fade). A window round the camera addressed
//                  toroidally: sample at xz / window size with repeat, valid inside the window only.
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
	// The dry grass lattice can only root on the old ground. A restored
	// burn can regrow, but bare crater soil must first be levelled.
	return (1.0 - smoothstep(0.0, 0.58, mk_m.r)) * (1.0 - smoothstep(.036,.16,mk_m.a));
}

// wet ground: the grass's ground colour darker and cooler
vec3 mv_marks_wet(vec3 mk_col, vec4 mk_m) {
	return mk_col * mix(vec3(1.0), vec3(0.62, 0.68, 0.78), mk_m.g);
}

// frost whitens the blades (web 0xe8f4ff x .8; t: 0 root .. 1 tip; h: a 0..1 blade hash; d: m from the camera). The
// web's frosted carpet is white tips over dark slate only within a few metres of the eye (its shadow map's finest
// reach; further off it is an even pale grey): there the frost greys down the blade and two blades in five stand in
// a neighbour's shade, gone by 5 m (round 15: round 14 kept it to 16 m and greyed the whole field); the ground under
// them takes FROST_SHADE (render/terrain.gdshader)
vec3 mv_marks_frost(vec3 mk_col, vec4 mk_m, float mk_t, float mk_h, float mk_d) {
	float mk_k = smoothstep(0.0, 0.6, mk_m.b) * 0.8;
	if (mk_k <= 0.0) return mk_col;
	float mk_near = (1.0 - smoothstep(2.5, 5.0, mk_d)) * smoothstep(0.2, 0.7, mk_m.b);
	vec3 mk_depth = mix(vec3(0.14, 0.17, 0.25), vec3(1.0), smoothstep(0.0, 1.0, mk_t)) * mix(1.0, 0.3, step(0.6, mk_h));
	return mix(mk_col, vec3(0.807, 0.905, 1.0) * mix(vec3(1.0), mk_depth, mk_near), mk_k);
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
	// Superposed pressure fronts fold the blades over without stretching
	// them metres out of their roots. Leave the low-amplitude wind alone.
	float energy = dot(mk_bend, mk_bend);
	mk_flat_k = max(mk_flat_k, 0.66 * smoothstep(0.16, 3.8, energy));
	return mk_bend * inversesqrt(1.0 + energy * 1.27);
}

// ---- terrain (web terrain/shader.js "craters" + "scorch layer: burn / wet / frost") -------------------------------------
// bare earth in magic's craters and on their thrown soil (darker in a deep pit), char that thins out in patches as the
// burn fades (n: a 0..1 ground noise) and only browns the bare earth, a wet sheen (mud on earth and char), white frost;
// under: 1 below the water line. bare: the earth's cover (0..1), the lawn's root shade and relief stay off it.
vec3 mv_marks_ground(vec3 mk_c, vec2 mk_xz, float mk_n, float mk_under, out float mk_bare, out float mk_frost) {
	mk_bare = 0.0;
	mk_frost = 0.0;
	vec4 mk_m = mv_marks_at(mk_xz);
	if (mk_m.r + mk_m.g + mk_m.b + mk_m.a < 0.002) return mk_c;
	if (mk_m.a > 0.004) {
		float mk_soil = clamp(mk_m.a / 0.6, 0.0, 1.0);
		mk_bare = smoothstep(0.08, 0.72, mk_soil + (mk_n - 0.5) * 0.24);
		vec3 mk_ce = mix(vec3(0.107, 0.054, 0.032), vec3(0.195, 0.102, 0.054), mk_n)   // 5c4232 → 7a5a42
			* mix(1.0, 0.7, clamp((mk_m.a - 0.6) / 0.4, 0.0, 1.0)) * mix(vec3(1.0), vec3(0.33, 0.37, 0.5), mv_sky.x);
		mk_c = mix(mk_c, mk_ce, mk_bare);
	}
	// Brush-shaped flecks anchored to the soil, never to the camera.
	// Break up the two-metre simulation grid, with warm ochre at the fringe,
	// cool ash at the centre. Water quenches the ochre and lifts the blue.
	float mk_g = dot(mk_xz, vec2(3.74, 4.92)) + 6.2 * mk_n;
	float mk_w = sin(mk_g + sin(mk_xz.y * 5.1)) * sin(mk_xz.x * 4.3 - mk_g * 0.48);
	float mk_grain = smoothstep(0.24, 0.82, mk_n + mk_w * 0.21);
	float mk_burn = smoothstep(0.19, 0.84, mk_m.r * (0.71 + 0.5 * mk_grain));
	vec3 ash = mix(vec3(0.067,0.046,0.058), vec3(0.23,0.154,0.113), mk_grain);
	float dry = 1.0 - max(mk_m.g, mk_m.b);
	vec3 edge = vec3(0.34,0.156,0.055) * dry * (1.0-mk_burn) * (1.0-mv_sky.x*0.86);
	mk_c = mix(mk_c, ash + edge, mk_burn * (0.86 - 0.4 * mk_bare));
	float wet = mk_m.g * (1.0 - mk_under);
	mk_c *= mix(vec3(1.0), vec3(0.54,0.65,0.78), wet);
	mk_c += vec3(0.022,0.056,0.084) * wet * mk_grain * (1.0 - 0.8*mv_sky.x);
	mk_frost = smoothstep(0.02, 0.68, mk_m.b * (0.81 + 0.38*mk_grain));
	vec3 snow = mix(vec3(0.39,0.66,0.9),vec3(0.86,0.97,1.0),mk_grain);
	return mix(mk_c, snow * (1.0 - 0.5 * mv_sky.x), mk_frost * 0.85);   // e4f2ff
}
