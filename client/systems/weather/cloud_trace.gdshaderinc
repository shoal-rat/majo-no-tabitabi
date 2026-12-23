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

// How point p of the surface is lit: x the light on it 0..1, over 1 where it shines through a thin edge, y how much of the
// sky it sees 0..1. The great heads throw soft-edged shade on one another; the lobes only turn toward the light or from it.
vec2 cloud_tone(vec3 p, vec3 dir, float t, float lod, float px, vec3 key, float thin) {
	const vec3 K[4] = vec3[](vec3(1.0, -1.0, -1.0), vec3(-1.0, -1.0, 1.0), vec3(-1.0, 1.0, -1.0), vec3(1.0, 1.0, 1.0));
	float s = cloud_scale(), y = p.y - CLOUD_Y, fine = cloud_fine(t), foot, grow, top = cloud_smooth(p, foot, grow), side = cloud_meet(foot, top).y;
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
	float crest = clamp(0.80 + cloud_lobes(p, lod, 0.0) / 62.0, 0.0, 1.0);          // 0 in a crease .. 1 on a lobe's crest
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
	float sun = smoothstep(-0.25, 1.05, face) * free * mix(crease, 1.0, crest) * mix(0.72, 1.0, open);
	float sky = open * (0.62 + 0.38 * n.y) * mix(crease, 1.0, crest);
	if (side < 0.95) {
		// the foot sees the bright skyline only: paler toward the cloud's edge, in soft ripples; a low sun glows in under the
		// edge that is turned to it
		vec3 way = normalize(vec3(key.x, 0.0, key.z)) * (150.0 * s);
		float lead = cloud_heads(p + way).y - cloud_heads(p - way).y;
		sky = mix(clamp(0.95 * open + 0.55 * (crest - 0.62), 0.0, 1.0), sky, side);
		sun += (1.0 - side) * 0.36 * smoothstep(0.18, 0.85, lead * (0.55 + 0.8 * crest)) * (1.0 - smoothstep(0.10, 0.35, key.y));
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

// The light in the mist inside a cloud and the sky's share of it, brighter toward the light and upward, in wisps.
vec2 cloud_mist(vec3 p, float to, float lod, out float wisp) {
	wisp = textureLod(cloud_billow, cloud_billow_uv(p) * 4.0, lod).a;
	return vec2(0.5 * mix(0.24, 0.62, smoothstep(0.0, 0.6, (p.y - CLOUD_Y) / CLOUD_H)) * (0.72 + 0.62 * to * to) * mix(0.45, 1.55, wisp), 0.9);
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
	float scale = cloud_scale(), fray = 4.0 + 18.0 * mv_sky.z * smoothstep(-0.20, 0.0, dir.y);   // a grey deck frays, seen from below
	vec3 key = cloud_key(), acc = vec3(0.0);
	float tr = 1.0, graze = 0.0;   // graze: the most any piece has covered since the ray last stood clear of all
	vec3 tone = vec3(0.0);         // the light where the ray last met one
	float ta = lo, tb = lo, sa = -1e4, sb = -1e4, t = lo;   // the two points walked last and how deep they lay
	float to = 0.5 + 0.5 * dot(dir, key), here = lo <= 0.0 ? cloud_mass(cam) : -1.0;
	if (here > 0.0) {
		// the eye is in a cloud: a white-out near its rim, deeper in a bright haze with wisps drifting through it, so that a
		// rider soon sees out again. What lies beyond some hundred metres of cloud is never seen.
		float go = 9.0;
		bool inside = true;
		for (int j = 0; j < 9 && inside; j++) {
			float s = cloud_mass(cam + dir * (t + go)), part = 1.0;
			if (s <= 0.0) {
				part = here / (here - s);   // it leaves the cloud on the way
				inside = false;
			}
			float deep = 0.5 * (here + max(s, 0.0)), wisp;
			tone = vec3(cloud_mist(cam + dir * (t + 0.5 * go), to, 1.0 + 0.6 * float(j), wisp), 0.0);
			float thick = smoothstep(0.0, 40.0, deep) * mix(1.0, 0.07, smoothstep(45.0, 125.0, deep)) + 1.4 * smoothstep(80.0, 420.0, t + go);
			float w = tr * (1.0 - exp(-go * part * thick * mix(0.4, 1.6, wisp) / FOG_M));
			acc += w * tone;
			tr -= w;
			t += go * part;
			here = s;
			go *= 1.5;
		}
		if (inside) return vec4(acc + tr * tone, 1.0);
	}
	for (int i = 0; i < 160 && t < hi && tr > 0.03; i++) {
		vec3 p = cam + dir * t;
		float stride = (t + 400.0) * k;
		float lod = max(log2(t * px * 200.0 / BILLOW_M), 0.0), fine = cloud_fine(t), s = cloud_at(p, t, lod, fine);
		// crowns stand crisp, but for one before one's face; the foot frays, a grey deck frays most of all
		float edge = px * t * 1.1 + 0.01 + 7.0 * exp(-t / 90.0) + fray * exp(-max(p.y - CLOUD_Y, 0.0) / ((0.06 + 0.29 * mv_sky.z) * CLOUD_H));
		float at = -1.0, deep = s;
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
			deep = max(cloud_at(cam + dir * on, on, lod, fine), 0.0);
#ifndef CLOUD_BANKS
			if (mv_sky.z > 0.01) deep = max(deep, max(cloud_at(cam + dir * mix(at, on, 0.2), at, lod, fine), cloud_at(cam + dir * mix(at, on, 0.5), at, lod, fine)));   // it may be thin there
			else
#endif
			deep = max(deep, s);
			t = max(t, on);
		} else if (sb > sa && sb >= s && sb <= 0.0 && sb > -4.0 * edge) {   // past the nearest it came to a crown it misses
			float d1 = tb - ta, d2 = t - tb, k1 = (sb - sa) / d1, k2 = (s - sb) / d2;
			float near = tb + clamp(-0.5 * (k1 * d2 + k2 * d1) / min(k2 - k1, -1e-6), -0.7 * d1, 0.7 * d2);
			deep = max(sb, cloud_at(cam + dir * near, near, lod, fine));
			if (deep > -edge) at = deep > sb ? near : tb;
		}
		if (s < -3.0 * edge) graze = 0.0;
		float cover = at >= 0.0 ? smoothstep(-edge, edge, deep) : 0.0;
		if (cover > graze + 0.015) {
			float more = tr * (cover - graze) / (1.001 - graze);   // a ray along a ragged edge meets it many times: the most counts
			if (more > 0.06 || tr > 0.99) {                        // too little to see: the last look at the light will do
				tone = vec3(cloud_tone(cloud_place(cam + dir * at, cloud_low(at)), dir, at, lod, px, key, 1.0 - smoothstep(0.0, 75.0, deep)) * vec2(0.5, 1.0), cloud_code(cloud_depth_of(cam + dir * at, at)));
#ifndef CLOUD_BANKS
				if (at < 90.0) {   // before one's face a wall turns into the mist it is
					float wisp;
					tone.xy = mix(cloud_mist(cam + dir * at, to, 1.0, wisp), tone.xy, smoothstep(12.0, 90.0, at));
				}
#endif
			}
			graze = cover;
			acc += more * tone;
			tr -= more;
		}
		ta = tb; sa = sb; tb = t; sb = s;
		t += s < -70.0 * scale ? -s * 0.85 : clamp(abs(s) * 0.6, stride * 0.10, stride);
	}
	return vec4(acc, 1.0 - tr);
}
