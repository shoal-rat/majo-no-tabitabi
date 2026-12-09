// The broom's wake memory (systems/wake/wake.gd; web world/flora/wake-field.js plantWakeAt / laidTone). Globals:
//   mv_wake       RGBA8 (linear): r, g lean of the blades (signed, 128 = 0), b laid over, a petals stripped (land) |
//                 foam freshness (water), all as stamped. A window round her flight, addressed toroidally: sample at
//                 xz / window span with repeat, valid inside the window only.
//   mv_wake_t     RGBA8 (nearest): r laid time, b strip / foam time (0.5 s steps, mod 128 s), g laid fade (0.25 s
//                 steps), a strip fade (0.5 s steps; 0 = foam, exp(-age / 9 s) for 45 s)
//   mv_wake_rect  window x0, z0 (m), span (m; 0 = nothing laid anywhere: no texture read), texel (m)
//   mv_wake_info  x the wake clock mod 128 s, y the water's foam lattice (m; web pressure-field.js foamCell by tier),
//                 z 1 while any foam may show, w 1 while any laid / stripped meadow may (0: that reader skips the map)
global uniform sampler2D mv_wake : filter_linear, repeat_enable;
global uniform sampler2D mv_wake_t : filter_nearest, repeat_enable;
global uniform vec4 mv_wake_rect;
global uniform vec4 mv_wake_info;

// what is left of each part at a world point: xy lean, z laid over (web laidLeft), w petals stripped (stripLeft; 0 on
// water) when land, else the foam's freshness (foamLeft; 0 on land) when foam = true
vec4 mv_wake_read(vec2 wk_xz, bool wk_foam) {
	if (mv_wake_rect.z <= 0.0 || (wk_foam ? mv_wake_info.z : mv_wake_info.w) <= 0.0) return vec4(0.0);
	vec2 wk_q = wk_xz - mv_wake_rect.xy;
	float wk_edge = min(min(wk_q.x, wk_q.y), mv_wake_rect.z - max(wk_q.x, wk_q.y));
	if (wk_edge < mv_wake_rect.w) return vec4(0.0);
	vec2 wk_uv = wk_xz / mv_wake_rect.z;
	vec4 wk_m = textureLod(mv_wake, wk_uv, 0.0);
	if (wk_m.b + wk_m.a < 0.002) return vec4(0.0);
	vec4 wk_c = floor(textureLod(mv_wake_t, wk_uv, 0.0) * 255.0 + 0.5);
	float wk_la = mod(mv_wake_info.x - wk_c.r * 0.5, 128.0);
	float wk_ld = wk_c.g * 0.25;
	float wk_e = wk_la < wk_ld ? 1.0 - smoothstep(0.12 * wk_ld, wk_ld, wk_la) : 0.0;
	float wk_aa = mod(mv_wake_info.x - wk_c.b * 0.5, 128.0);
	float wk_ad = wk_c.a * 0.5;
	float wk_k = wk_foam ? (wk_ad > 0.0 || wk_aa > 45.0 ? 0.0 : exp(-wk_aa / 9.0))
		: (wk_aa < wk_ad ? 1.0 - smoothstep(0.2 * wk_ad, wk_ad, wk_aa) : 0.0);
	return vec4((wk_m.rg * 255.0 - 128.0) / 127.0 * wk_e, wk_m.b * wk_e, wk_m.a * wk_k)
		* smoothstep(mv_wake_rect.w, 6.0 * mv_wake_rect.w, wk_edge);
}

// the trail's foam freshness as the web's water carries it (world/water/pressure-field.js paintFoam): the map read on a
// world lattice foamCell m apart (1.6 / 1.9 / 2.2 m) and blended between its points, so the narrow churned core comes
// and goes between lattice points (lace and flecks) instead of running as one creamy band
float mv_wake_foam(vec2 wk_xz) {
	if (mv_wake_rect.z <= 0.0 || mv_wake_info.z <= 0.0) return 0.0;
	float wk_fc = mv_wake_info.y;
	vec2 wk_g = wk_xz / wk_fc - 0.5;
	vec2 wk_i = floor(wk_g);
	vec2 wk_f = wk_g - wk_i;
	vec2 wk_p = (wk_i + 0.5) * wk_fc;
	float wk_a = mv_wake_read(wk_p, true).w;
	float wk_b = mv_wake_read(wk_p + vec2(wk_fc, 0.0), true).w;
	float wk_c = mv_wake_read(wk_p + vec2(0.0, wk_fc), true).w;
	float wk_d = mv_wake_read(wk_p + vec2(wk_fc), true).w;
	return mix(mix(wk_a, wk_b, wk_f.x), mix(wk_c, wk_d, wk_f.x), wk_f.y);
}

// colour of laid grass (web laidTone): lay = the blades' lean (xy of mv_wake_read), from_eye = ground point - eye (xz).
// Blades lying away from the eye show their lit upper sides (lighter, a little silvery), blades lying toward it the
// shaded undersides (darker, greener); a lay across the view sits between, still darker than the upright carpet.
vec3 mv_wake_laid_tone(vec3 wk_col, vec2 wk_lay, vec2 wk_from_eye) {
	float wk_away = dot(wk_lay / max(length(wk_lay), 0.05), normalize(wk_from_eye + vec2(1e-3)));
	vec3 wk_across = wk_col * vec3(0.72, 0.85, 0.68);
	vec3 wk_shade = wk_col * vec3(0.50, 0.66, 0.48);
	vec3 wk_silver = mix(wk_col, vec3(dot(wk_col, vec3(0.30, 0.59, 0.11))), 0.3) * 1.34 + vec3(0.022, 0.03, 0.022);
	return wk_away < 0.0 ? mix(wk_across, wk_shade, -wk_away) : mix(wk_across, wk_silver, wk_away);
}
