// The view's rays through the cumulus (docs/systems/sky.md "Clouds"): walk to the surface, land on it, note how it is lit by
// the way it faces and by what stands between it and the light. Included by cloud_view.gdshader, which draws the clouds'
// picture; cloud_look.gdshaderinc turns that into colour. Needs systems/weather/cloud_density.gdshaderinc.

uniform int cloud_steps = 8;

const float CLOUD_FAR = 9000.0;

// Where their light comes from: the sun, the last of it from under the skyline, and in full night the Moon. The two change
// over in the dimmest quarter of the dusk.
vec3 cloud_key() {
	vec3 s = normalize(vec3(mv_sun_dir.x, max(-0.03, mv_sun_dir.y), mv_sun_dir.z));
	return normalize(mix(s, normalize(vec3(mv_moon.x, max(0.15, mv_moon.y), mv_moon.z)), smoothstep(0.80, 1.0, mv_moon_k())));
}

// How much of the finer growth on the lobes shows at t metres.
float cloud_fine(float t) {
#ifdef CLOUD_BANKS
	return 0.0;
#else
	return 1.0 - smoothstep(900.0, 2600.0, t);
#endif
}

// how far a bag hangs down from a cloud's foot 0..1: some three hundred metres from one to the next
float cloud_bag(vec2 xz) {
	vec3 uv = cloud_billow_uv(vec3(xz.x, 0.0, xz.y)) * 0.42;
	return smoothstep(0.34, 0.86, textureLod(cloud_billow, vec3(uv.x, 0.31, uv.z), 0.0).r);
}

// How point p of the surface is lit: x the light on it 0..1, over 1 where it shines through a thin edge, y how much of the
// sky it sees 0..1. The great heads throw soft-edged shade on one another; the lobes only turn toward the light or from it.
vec2 cloud_tone(vec3 p, vec3 dir, float t, float lod, float px, vec3 key, float thin) {
	const vec3 K[4] = vec3[](vec3(1.0, -1.0, -1.0), vec3(-1.0, -1.0, 1.0), vec3(-1.0, 1.0, -1.0), vec3(1.0, 1.0, 1.0));
	float s = cloud_scale(), y = p.y - CLOUD_Y, fine = cloud_fine(t), foot, grow, top = cloud_smooth(p, foot, grow);
	float side = max(cloud_meet(foot, top).y, smoothstep(0.02, -0.06, dir.y));   // the crowns' side or the foot, which shows from below only
#ifdef CLOUD_BANKS
	float far = 0.8;
#else
	float far = smoothstep(1500.0, 6000.0, t);
#endif
	float reach = SOLID_SLICE * (1.0 + 1.6 * far);   // far off only the large shapes tell
	// which way it faces: big the heads or the foot alone, n with the lobes on them
	vec3 a = vec3(0.0, 1e-3, 0.0), b = vec3(0.0);
	float close = max(4.0, t * px), f, g;
	for (int i = 0; i < 4; i++) {
		a -= K[i] * cloud_smooth(p + K[i] * reach, f, g);
		b -= K[i] * cloud_lobes(p + K[i] * close, lod, fine);
	}
	b *= grow / (4.0 * close);
	vec3 big = normalize(mix(vec3(0.0, -1.0, 0.0), normalize(a), side)), n = normalize(big + b * mix(RIPPLE, 1.0, side));
	float crest = clamp(0.80 + min(2.0 * grow, 1.0) * cloud_lobes(p, lod, 0.0) / 62.0, 0.0, 1.0);   // 0 in a crease .. 1 on a lobe's crest
	float crease = mix(0.66, 0.86, far);
	float under = 0.0;                                                               // on the underside of a grey deck
#ifndef CLOUD_BANKS
	under = mv_sky.z * (1.0 - smoothstep(0.45, 0.80, y / CLOUD_H));
#endif
	float free = 1.0, go = 16.0 * s * (1.0 + far);
	for (int i = 0; i < 6 && under < 0.95; i++) {
		free = min(free, 0.5 - 0.5 * cloud_mass(p + big * (8.0 * s) + key * go) / (0.28 * go + 5.0));
		go *= 2.0;
	}
	free = smoothstep(0.0, 1.0, free);
	float face = mix(dot(big, key), dot(n, key), mix(0.15, mix(0.50, 0.28, far), side));
	float open = cloud_heads(p + big * (20.0 * s)).y;                                  // how much sky the place sees
	float sun = smoothstep(-0.20, 1.16, face) * free * mix(crease, 1.0, crest) * mix(0.72, 1.0, open);
	float sky = open * (0.62 + 0.38 * n.y) * mix(crease, 1.0, crest);
	if (side < 0.95) {
		// the foot sees the bright skyline only: paler toward the cloud's edge, where it is thin, dark in its heart; broad bags
		// hang from it, each with a flank to the light, and on them soft ripples; a low sun glows in under the edge turned to it
		vec3 way = normalize(vec3(key.x, 0.0, key.z)) * (150.0 * s);
		float lead = cloud_heads(p + way).y - cloud_heads(p - way).y;
		float bag = cloud_bag(p.xz), flank = bag - cloud_bag(p.xz + 0.5 * way.xz);
		float rim = exp(-max(top, 0.0) / (75.0 * s)), low = 1.10 * open * (1.12 - 0.62 * bag) + 0.75 * flank + 0.30 * (crest - 0.62);
		sky = mix(clamp(mix(low, 1.15, 0.65 * rim), 0.0, 1.0), sky, side);
		sun += (1.0 - side) * (0.36 * smoothstep(0.18, 0.85, lead * (0.55 + 0.8 * crest)) * (1.0 - smoothstep(0.10, 0.35, key.y)) + 0.10 * rim + 0.12 * max(flank, 0.0));
	}
#ifndef CLOUD_BANKS
	if (under > 0.01) {
		// a grey deck from below: slate where a roll hangs thick, pale along the seams the day comes through and on the
		// flanks turned to the open horizon
		float seam = 1.0 - cloud_roll(p.xz), q = max(cloud_deck(p).y, 0.0);
		float day = 0.10 + 0.50 * seam * seam + 0.42 * (1.0 + min(n.y, 0.0)) + 0.16 * dot(n.xz, key.xz) + 0.30 * exp(-q * 5.0) - 0.10 * (1.0 - crest);
		sky = mix(sky, clamp(day * 1.5, 0.0, 1.0), under);
		sun = mix(sun, 0.46 * smoothstep(0.50, 1.05, day), under);
	}
#endif
	// a silver lining: against the light the thin edges glow
	float behind = max(dot(dir, key), 0.0), through = max(cloud_mass(p + key * 24.0 * s), 0.0) + max(cloud_mass(p + key * 70.0 * s), 0.0);
	behind *= behind;
	return vec2(sun + exp(-through / (26.0 * s)) * behind * thin * smoothstep(0.0, 90.0 * s, y), sky);
}

// The light in the mist inside a cloud and the sky's share of it, brighter toward the light and upward; wisp: how thick the
// swathes drift there.
vec2 cloud_mist(vec3 p, float to, float lod, out float wisp) {
	vec3 uv = cloud_billow_uv(p);
	wisp = smoothstep(0.30, 0.70, 0.65 * textureLod(cloud_billow, uv * 2.0 + 0.19, lod).r + 0.35 * textureLod(cloud_billow, uv * 5.0, lod).a);
	return vec2(0.5 * mix(0.24, 0.62, smoothstep(0.0, 0.6, (p.y - CLOUD_Y) / CLOUD_H)) * (0.72 + 0.62 * to * to) * mix(0.35, 1.65, wisp), 0.9);
}

// how far off it looks (m), for the haze: near the skyline the giants' feet melt into it, their crowns stand clear
float cloud_depth_of(vec3 p, float t) {
#ifdef CLOUD_BANKS
	return mix(7000.0, 3100.0, smoothstep(-30.0, 330.0, p.y)) * t / 2000.0;
#else
	return t;
#endif
}

// Far off the clouds lie lower and lower, as long flat banks over the skyline, and the last of them wear away.
float cloud_low(float t) {
#ifdef CLOUD_BANKS
	return 1.0;
#else
	return mix(1.0, 0.34, smoothstep(0.50 * CLOUD_FAR, CLOUD_FAR, t));
#endif
}
float cloud_worn(float t) { return 220.0 * smoothstep(0.86 * CLOUD_FAR, CLOUD_FAR, t); }
vec3 cloud_place(vec3 p, float low) { return vec3(p.x, CLOUD_Y + (p.y - CLOUD_Y) / low, p.z); }
float cloud_at(vec3 p, float t, float lod, float fine) {
	float low = cloud_low(t);
	return cloud_body(cloud_place(p, low), lod, fine) * low - cloud_worn(t);
}

// The clouds from lo to hi along the ray, premultiplied: light, sky, distance (CLOUD_CODE), cover. px = a pixel's width (rad).
vec4 cloud_trace(vec3 cam, vec3 dir, float lo, float hi, float px) {
#ifdef CLOUD_BANKS
	float k = 0.10 / float(max(cloud_steps, 2));   // a strip a frame: there is time to look closely
#else
	float k = 0.24 / float(max(cloud_steps, 2));
#endif
	float scale = cloud_scale(), tatters = mv_sky.z * smoothstep(-0.20, 0.0, dir.y);   // a grey deck hangs in tatters, seen from below
	vec3 key = cloud_key(), acc = vec3(0.0);
	float tr = 1.0, graze = 0.0;                 // graze: the most the piece at hand has covered
	vec3 tone = vec3(0.0), lit = vec3(0.0);      // the light where the ray last met one; that of the piece at hand
	float ta = lo, tb = lo, sa = -1e4, sb = -1e4, t = lo;   // the two points walked last and how deep they lay
	float to = 0.5 + 0.5 * dot(dir, key);
	float here = lo <= 0.0 ? cloud_at(cam, 0.0, 0.0, 0.0) : -1.0, go = 7.0;   // over 0: in the mist, how deep; its next step
	for (int i = 0; i < 160 && t < hi && tr * (1.0 - graze) > 0.03; i++) {
		if (here > 0.0) {
			// a cloud before one's face is mist: a white-out near its rim, deeper a bright haze with swathes drifting through
			// it, so that a rider soon sees out again. What lies beyond some hundred metres of it is never seen.
			float s = cloud_at(cam + dir * (t + go), t + go, log2(go / 7.0), 0.0), part = s > 0.0 ? 1.0 : here / (here - s), wisp;
			float deep = 0.5 * (here + max(s, 0.0)) + 0.3 * max(t - 40.0, 0.0);
			tone = vec3(cloud_mist(cam + dir * (t + 0.5 * go), to, log2(go / 7.0), wisp), 0.0);
			float thick = mix(1.0, 0.07, smoothstep(45.0, 125.0, deep)) + 1.4 * smoothstep(80.0, 420.0, t + go);
			float w = tr * (1.0 - exp(-go * part * smoothstep(0.0, 30.0, deep) * thick * mix(0.2, 1.9, wisp) / FOG_M));
			acc += w * tone;
			tr -= w;
			t += max(go * part, 2.0);
			here = s;
			go *= 1.45;
			sa = -1e4;
			sb = -2e4;
			continue;
		}
		vec3 p = cam + dir * t;
		float stride = (t + 400.0) * k;
		float lod = max(log2(t * px * 200.0 / BILLOW_M), 0.0), fine = cloud_fine(t), s = cloud_at(p, t, lod, fine);
		if (s > 0.0 && sb < -1.5e4) {   // the mist goes on after all
			here = s;
			go = 7.0;
			continue;
		}
		// crowns stand crisp, but for one before one's face; the foot frays, a grey deck frays most of all
		float hang = exp(-max(p.y - CLOUD_Y, 0.0) / ((0.06 + 0.29 * mv_sky.z) * CLOUD_H)), edge = px * t * 1.1 + 0.01 + 3.0 * exp(-t / 90.0) + (4.0 + 18.0 * tatters) * hang;
		float at = -1.0, deep = s, past = s;   // where the ray meets a cloud, how deep it goes there, and some way on
		if (s > 0.0 && sb > 0.0) {                           // still in the edge of the one it met
			at = t;
		} else if (s > 0.0) {                                // in: the crossing between tb and here
			float a = tb, fa = min(sb, -0.01), c = t, fc = s;
			if (sb < -9e3) a = c;                            // (it began inside)
			for (int j = 0; j < 4 && c > a; j++) {
				float m = mix(a, c, clamp(-fa / (fc - fa), 0.08, 0.92));
				float fm = cloud_at(cam + dir * m, m, lod, fine);
				if (fm > 0.0) { c = m; fc = fm; fa *= 0.6; } else { a = m; fa = fm; fc *= 0.6; }
			}
			at = mix(a, c, clamp(-fa / (fc - fa), 0.0, 1.0));
			float on = at + mix(clamp(at * 0.02, 12.0, 60.0), clamp(at * 0.08, 30.0, 220.0), mv_sky.z);   // a soft deck takes a longer way to close
			past = cloud_at(cam + dir * on, on, lod, fine);
			if (s < edge) {   // it may be thin there: as deep as it gets before it comes out again
				on = mix(at, on, 0.2);
				float v = cloud_at(cam + dir * on, at, lod, fine);
				if (v > 0.0) {
					deep = max(deep, v);
					on = mix(at, on, 2.5);
					v = cloud_at(cam + dir * on, at, lod, fine);
					if (v > 0.0) {
						deep = max(deep, max(v, past));
						on = mix(at, on, 2.0);
					}
				}
				if (v <= 0.0) {
					s = v;
					t = on;
				}
			}
			t = max(t, on);
		} else if (sb > sa && sa > -9e3 && sb >= s && sb <= 0.0 && sb > -4.0 * edge) {   // past the nearest it came to a crown it misses
			float d1 = tb - ta, d2 = t - tb, k1 = (sb - sa) / d1, k2 = (s - sb) / d2;
			float near = tb + clamp(-0.5 * (k1 * d2 + k2 * d1) / min(k2 - k1, -1e-6), -0.7 * d1, 0.7 * d2);
			deep = max(sb, cloud_at(cam + dir * near, near, lod, fine));
			if (deep > -edge) at = deep > sb ? near : tb;
		}
		float cover = at >= 0.0 ? smoothstep(-edge, edge, deep) : 0.0;
		if (at < 90.0 && at >= 0.0) {   // close by a wall turns into the mist it is
			cover *= smoothstep(12.0, 90.0, at);
			here = s;
			go = 7.0;
		}
		if (cover > graze + 0.015) {   // a ray along a ragged edge meets it many times: the most counts, and its light
			float more = 1.0 - smoothstep(0.35, 1.0, graze / cover);
			if (tr * cover * more > 0.05)   // too little to see: the last look at the light will do
				tone = vec3(cloud_tone(cloud_place(cam + dir * at, cloud_low(at)), dir, at, lod, px, key, 1.0 - smoothstep(0.0, 75.0, max(deep, past))) * vec2(0.5, 1.0), cloud_code(cloud_depth_of(cam + dir * at, at)));
			lit = mix(lit, tone, more);
			graze = cover;
		}
		if (s < -3.0 * edge || here > 0.0) {   // clear of that piece, or in the mist behind its rim
			acc += tr * graze * lit;
			tr *= 1.0 - graze;
			graze = 0.0;
		}
		ta = tb; sa = sb; tb = t; sb = s;
		if (here > 0.0) t = at;
		else t += s < -70.0 * scale ? -s * 0.85 : clamp(abs(s) * 0.6, stride * 0.10, stride);
	}
	return vec4(acc + tr * graze * lit, 1.0 - tr * (1.0 - graze));
}
