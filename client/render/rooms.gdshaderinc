// What is seen through a window: a room with its paper, shelves and lamp, curtains, something on the sill, a shop's goods, and
// the sky the pane mirrors. For the City's fronts (render/facade.gdshader) and for the panes of the baked houses
// (render/window_room.gdshader). Needs look.gdshaderinc. All rooms are found along the view ray: nothing is modelled.
uniform float hour = 12.0;
uniform bool rich = true;          // rooms, things on the sill, leaves one by one (off on the low tier)

// How much of its light a room burns at this hour: each family has its own evening.
float mv_lamp_lit(float r, float r2) {
	float h = hour < 12.0 ? hour + 24.0 : hour;
	float dark = smoothstep(0.10, 0.62, mv_sky.x + 0.42 * mv_sky.y + 0.10 * mv_sky.z);
	float bed = r2 > 0.86 ? 31.0 : 21.8 + 5.2 * r2;
	return dark * step(0.16, r) * smoothstep(16.6 + 2.6 * r, 16.9 + 2.6 * r, h) * (1.0 - smoothstep(bed, bed + 0.25, h));
}

// What a shop shows in its window, on the sill and on a shelf over it: jars and flasks, loaves, books, hats or orbs by its
// trade. k = metres from the sill's left end, up from the sill.
vec4 mv_goods(vec2 k, float trade, float id) {
	float shelf = step(0.66, k.y), y = k.y - 0.66 * shelf;
	int sort = int(trade * 4.99);
	float cell = sort == 0 ? 0.165 : sort == 1 ? 0.27 : sort == 2 ? 0.062 : sort == 3 ? 0.40 : 0.24;
	float n = floor(k.x / cell), r = mv_hash2(vec2(n + 11.0 * shelf, id)), r2 = fract(r * 7.31), x = (fract(k.x / cell) - 0.5) * cell;
	vec3 c = vec3(0.13, 0.065, 0.035);
	float a = step(abs(k.y - 0.645), 0.016);                       // the shelf itself
	if (sort == 0) {
		float high = 0.17 + 0.13 * r, fat = 0.048 + 0.022 * r2;
		float body = max(abs(x) - fat, abs(y - high * 0.36) - high * 0.36), neck = max(abs(x) - 0.017, abs(y - high * 0.80) - high * 0.20);
		vec3 glass = r < 0.25 ? vec3(0.10, 0.52, 0.42) : r < 0.5 ? vec3(0.58, 0.16, 0.44) : r < 0.75 ? vec3(0.80, 0.42, 0.08) : vec3(0.14, 0.30, 0.68);
		float on = step(min(body, neck), 0.0);
		c = mix(c, glass * (0.72 + 0.7 * smoothstep(0.02, -0.03, x)) + 0.5 * step(abs(x + 0.55 * fat), 0.007) * step(body, 0.0), on);
		c = mix(c, vec3(0.40, 0.24, 0.12), step(neck, 0.0) * step(high * 0.92, y));
		a = max(a, on);
	} else if (sort == 1) {
		vec2 d = vec2(x / (0.10 + 0.025 * r), (y - 0.055) / 0.062);
		float on = step(length(d), 1.0) * step(-0.75, d.y);
		c = mix(c, mix(vec3(0.42, 0.20, 0.07), vec3(0.86, 0.55, 0.22), 0.5 + 0.5 * d.y) * (1.0 - 0.35 * step(abs(fract(d.x * 1.6 + d.y * 0.4) - 0.5), 0.07) * step(0.1, d.y)), on);
		a = max(a, on);
	} else if (sort == 2) {
		float high = 0.22 + 0.13 * r, on = step(y, high) * step(abs(x), 0.029) * step(0.08, r2);
		vec3 spine = r < 0.3 ? vec3(0.46, 0.08, 0.07) : r < 0.55 ? vec3(0.07, 0.22, 0.30) : r < 0.8 ? vec3(0.16, 0.26, 0.09) : vec3(0.52, 0.34, 0.10);
		c = mix(c, mix(spine, vec3(0.78, 0.55, 0.20), step(abs(abs(y - high * 0.5) - high * 0.36), 0.008)) * (0.75 + 0.5 * smoothstep(0.029, -0.02, x)), on);
		a = max(a, on);
	} else if (sort == 3) {
		float t = (y - 0.045) / 0.34, bend = 0.05 * (r - 0.5) * t * t * 4.0;
		float cone = max(abs(x - bend) - 0.105 * (1.0 - t), max(-t, t - 1.0)), brim = length(vec2(x / 0.175, (y - 0.040) / 0.026)) - 1.0;
		vec3 felt = r2 < 0.4 ? vec3(0.055, 0.045, 0.075) : r2 < 0.7 ? vec3(0.22, 0.07, 0.24) : vec3(0.06, 0.15, 0.22);
		float on = step(min(cone, brim), 0.0);
		c = mix(c, mix(felt * (1.0 + 1.6 * smoothstep(0.04, -0.06, x)), vec3(0.80, 0.52, 0.14), step(abs(t - 0.10), 0.055) * step(cone, 0.0)), on);
		a = max(a, on);
	} else {
		float rad = 0.075 + 0.025 * r, d = length(vec2(x, y - rad - 0.035)) - rad, foot = max(abs(x) - 0.05, abs(y - 0.02) - 0.02);
		vec3 orb = r2 < 0.5 ? vec3(0.22, 0.56, 0.86) : r2 < 0.8 ? vec3(0.62, 0.36, 0.86) : vec3(0.92, 0.66, 0.26);
		c = mix(c, vec3(0.62, 0.40, 0.14), step(foot, 0.0));
		c = mix(c, orb * (0.62 + 1.1 * smoothstep(0.05, 0.0, length(vec2(x + 0.35 * rad, y - 1.35 * rad - 0.035)))), step(d, 0.0));
		a = max(a, step(min(d, foot), 0.0));
	}
	return vec4(c, a);
}

// The room behind the glass: g = point on the glass (x from the window's middle, y over the floor), d = the view ray
// into it (z < 0). lit = its lamp.
vec3 mv_room(vec2 g, vec3 d, float wide, vec4 r, float lit, vec3 sky) {
	vec3 lo = vec3(-wide, 0.04, -2.7), hi = vec3(wide, 2.92, 0.0);
	vec3 o = vec3(g, 0.0), t = (mix(lo, hi, step(0.0, d)) - o) / (d + vec3(1e-4) * sign(d));
	float k = min(t.x, min(t.y, t.z));
	vec3 h = o + d * k;
	vec3 paper = mix(mix(vec3(0.50, 0.30, 0.18), vec3(0.24, 0.34, 0.30), step(0.35, r.x)), vec3(0.46, 0.20, 0.17), step(0.7, r.x));
	vec3 c = paper;
	if (k == t.y) {
		c = d.y > 0.0 ? vec3(0.52, 0.42, 0.30) * (0.72 + 0.28 * step(0.18, abs(fract(h.x * 1.6) - 0.5))) : vec3(0.26, 0.13, 0.07);
	} else if (k == t.z) {
		// a shelf of books or a framed picture on the far wall
		vec2 b = vec2(h.x * 11.0, h.y * 2.6);
		float shelf = step(0.42, r.y) * step(abs(h.x - (r.z - 0.5) * wide), 0.62) * step(0.5, h.y) * step(h.y, 2.3);
		float book = mv_hash2(floor(b) + r.x * 40.0);
		vec3 spine = mix(vec3(0.42, 0.10, 0.07), mix(vec3(0.08, 0.20, 0.26), vec3(0.55, 0.40, 0.14), step(0.66, book)), step(0.33, book));
		c = mix(c, spine * step(0.12, fract(b.y)) * (0.5 + 0.5 * step(fract(b.y), 0.62 + 0.3 * book)), shelf);
		float art = (1.0 - shelf) * step(abs(h.x + 0.4 * wide), 0.3) * step(abs(h.y - 1.75), 0.24);
		c = mix(c, mix(vec3(0.62, 0.44, 0.16), vec3(0.16, 0.30, 0.38), step(abs(h.x + 0.4 * wide), 0.24) * step(abs(h.y - 1.75), 0.18)), art);
	} else {
		c *= 0.86;
	}
	vec3 lamp = vec3((r.w - 0.5) * 1.3 * wide, 1.95, -1.25), to = lamp - h;
	vec3 glow = mix(vec3(1.0, 0.53, 0.17), vec3(1.0, 0.70, 0.35), r.y);
	glow = mix(glow, vec3(0.42, 0.62, 1.0), step(0.965, r.z));      // a mage at work
	glow = mix(glow, vec3(1.0, 0.36, 0.30), step(r.z, 0.05));
	vec3 e = mix(c, vec3(mv_lum(c)) * 1.25, 0.35) * glow * (0.45 + 5.2 / (0.85 + dot(to, to)));
	float ray = max(dot(lamp - o, normalize(d)), 0.0), off = length(o + normalize(d) * ray - lamp);
	e += glow * (1.7 * smoothstep(0.16, 0.06, off) + 0.30 * exp(-off * off * 5.0)) * step(ray, k * length(d) + 0.2);
	return mix(c * sky * (0.10 + 0.24 * exp(h.z * 1.1)), e, lit);
}

// Everything behind the pane, unlit colour (emission). g = point on the glass (x from the window's middle, y over the floor),
// V = to the eye in the wall's frame, w = half width, sill, head, r = the window's own four numbers, burns = its lamp,
// bare = no curtains, shop = a number for its goods or -1.
vec3 mv_behind_glass(vec2 g, vec3 V, vec4 w, vec4 r, float burns, vec2 fw, bool bare, float shop) {
	float px = max(fw.x, fw.y), fine = 1.0 - smoothstep(0.012, 0.045, px), mid = 1.0 - smoothstep(0.05, 0.16, px);
	vec3 sky = mv_hemi_sky * (1.0 - 0.75 * mv_sky.x);
	vec3 back = rich ? mv_room(g, -V, max(w.x + 0.55, 1.15), r.yzwx, burns, sky) : mix(vec3(0.05) * sky, vec3(1.30, 0.68, 0.24), burns);
	// curtains hang a hand behind the glass
	float drawn = r.w < 0.22 ? 1.0 : 0.30 + 0.34 * fract(r.w * 7.0);
	vec2 cq = g - V.xy / V.z * 0.05;
	float cloth = smoothstep(1.0 - drawn - 0.02, 1.0 - drawn + 0.02 + fw.x, abs(cq.x) / w.x + 0.07 * sin(cq.y * 2.6 + r.x * 6.0) * step(drawn, 0.9));
	cloth *= step(0.24, r.z) * (bare || shop >= 0.0 ? 0.0 : 1.0);
	float fold = 0.5 + 0.5 * sin(cq.x * (44.0 + 20.0 * r.y) + 1.3 * sin(cq.y * 1.7));
	vec3 lace = mix(mix(vec3(0.72, 0.66, 0.54), vec3(0.62, 0.30, 0.26), step(0.45, r.y)), vec3(0.34, 0.46, 0.52), step(0.75, r.y));
	vec3 cl = lace * (0.62 + 0.38 * mix(0.5, fold, fine));
	back = mix(back, mix(cl * sky * 0.52, cl * vec3(1.75, 0.98, 0.40) * (0.65 + 0.75 * exp(-2.0 * abs(cq.y - 1.7))), burns), cloth);
	if (shop >= 0.0 && rich && mid > 0.0) {
		vec4 ware = mv_goods(vec2(g.x + w.x, g.y - w.y - 0.02), r.x, shop + 7.0 * r.y);
		back = mix(back, ware.rgb * mix(sky * 0.62, vec3(1.50, 0.98, 0.56), burns), ware.a * mid);
	} else if (rich && mid > 0.0 && w.y > 0.3 && w.y < 1.4) {          // on the sill inside: a plant, bottles, a cat
		vec2 k = vec2(g.x - (r.x - 0.5) * w.x, g.y - w.y);
		float thing = 0.0;
		vec3 tc = vec3(0.10, 0.22, 0.07);
		if (r.z < 0.30) {
			thing = step(abs(k.x), 0.075 - 0.02 * k.y / 0.14) * step(k.y, 0.14);
			tc = mix(tc, vec3(0.42, 0.16, 0.08), thing);
			thing = max(thing, smoothstep(0.17, 0.13, length(vec2(k.x * 0.9, k.y - 0.28)) + 0.05 * sin(k.x * 60.0) * sin(k.y * 53.0)));
		} else if (r.z < 0.52) {
			float b = floor(k.x / 0.10), bh = 0.16 + 0.14 * mv_hash1(b + r.x * 9.0), n = abs(fract(k.x / 0.10) - 0.5);
			thing = step(abs(b), 2.0) * step(k.y, bh) * step(n, k.y > bh * 0.68 ? 0.14 : 0.36);
			tc = mix(vec3(0.05, 0.26, 0.24), mix(vec3(0.42, 0.12, 0.10), vec3(0.46, 0.30, 0.06), step(0.6, mv_hash1(b * 3.0))), step(0.35, mv_hash1(b * 3.0)));
		} else if (r.z < 0.60) {
			float body = length(k - vec2(0.0, 0.12)) - 0.12, hd2 = length(k - vec2(0.05, 0.27)) - 0.07;
			float ear = max(abs(abs(k.x - 0.05) - 0.045) - 0.36 * (0.37 - k.y), max(k.y - 0.37, 0.30 - k.y));
			thing = smoothstep(0.01, 0.0, min(min(body, hd2), ear));
			tc = vec3(0.022, 0.018, 0.02);
		}
		back = mix(back, tc * mix(sky * 0.30, vec3(0.9, 0.5, 0.25), burns * 0.55), thing * mid * step(0.0, k.y));
	}
	return back;
}

// The pane mirrors sky and the houses across, broken by its uneven glass. fres: how much of what is behind it that hides.
vec3 mv_mirror(vec3 to_eye, vec3 n, vec2 g, vec4 r, float tone, out float fres) {
	vec3 R = reflect(-to_eye, n);
	float wob = 0.10 * (mv_hash2(floor(g / vec2(0.44, 0.5)) + r.xy * 50.0) - 0.5) + 0.05 * (tone - 0.5);
	float over = smoothstep(-0.02, 0.62, R.y + wob + 0.10 * sin(g.x * 5.0 + g.y * 3.0));
	fres = 0.10 + 0.90 * pow(1.0 - clamp(dot(to_eye, n), 0.0, 1.0), 4.0);
	vec3 seen = mix(mv_hemi_gnd * vec3(0.20, 0.22, 0.28), mix(mv_hor, mv_zen, over) * 0.85, over);
	return seen * mix(0.34, 1.0, fres) * (1.0 - 0.80 * mv_sky.x) + mv_sun_col * 0.35 * pow(max(dot(normalize(R + vec3(wob * 0.3)), mv_sun_dir), 0.0), 260.0);
}
