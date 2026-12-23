// The view's rays through the cumulus (docs/systems/sky.md "Clouds"): walk to the surface, land on it, note how it is lit by
// the way it faces and by what stands between it and the light. Included by cloud_view.gdshader, which draws the clouds'
// picture; cloud_look.gdshaderinc turns that into colour. Needs systems/weather/cloud_density.gdshaderinc.

uniform sampler2D cloud_near : filter_nearest, repeat_enable;   // the tallest of the plan within CLOUD_JUMP of a point
uniform int cloud_steps = 8;

const float CLOUD_FAR = 9000.0;
const vec3 CLOUD_JUMP = vec3(120.0, 360.0, 1000.0);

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
// sky it sees 0..1. The light is what comes through the cloud between p and the sun or Moon: a few metres on a lit crown,
// some tens where a lobe leans before another, hundreds on the far side. So towers, shoulders and lobes shade one another
// at once, each edge as soft as the lobe that makes it.
const float LIGHT_STEP[7] = float[](0.0, 15.0, 42.0, 92.0, 185.0, 350.0, 660.0);   // m
vec2 cloud_tone(vec3 p, vec3 dir, float t, float lod, vec3 key, float thin, out float q) {
	vec3 g;
	vec2 fg;
	float s = cloud_scale(), y = p.y - CLOUD_Y, foot, h, top = cloud_crown(p, max(lod - 1.2, 0.0), g, foot, fg, h, q);
	float through = 0.0;
	for (int i = 0; i < 6; i++) {
		float go = (LIGHT_STEP[i + 1] - LIGHT_STEP[i]) * s;
		vec3 at = p + key * (0.5 * (LIGHT_STEP[i] + LIGHT_STEP[i + 1]) * s);
		through += go * clamp(0.5 + (i < 3 ? cloud_body(at, lod + 0.4 * float(i), 0.0) : cloud_mass(at, 1.0)) / go, 0.0, 1.0);
	}
	through /= s;
	// which way the surface faces
	cloud_shoulder(p, max(lod - 1.2, 0.0), top, g);
	float r = cloud_lobes(q), k = cloud_meet(foot, top).y;
	vec3 uv = cloud_billow_uv(p + g * clamp(top, -r, 0.6 * r));
	vec4 b = textureLod(cloud_billow, uv, max(lod, 1.0));
	vec3 gb = (b.gba * 2.0 - 1.0) * (BILLOW_GRAD / BILLOW_M);
	float fine = cloud_fine(t);
	if (fine > 0.0) gb += (textureLod(cloud_billow, uv * 4.3 + 0.37, lod + 2.1).gba * 2.0 - 1.0) * (BILLOW_GRAD / BILLOW_M * 4.3 * FINE * fine);
	gb.xz = vec2(gb.x * BILLOW_TURN.x + gb.z * BILLOW_TURN.y, -gb.x * BILLOW_TURN.y + gb.z * BILLOW_TURN.x);
	vec3 n = normalize(mix(normalize(vec3(fg.x, -1.0, fg.y)) - gb * RIPPLE * s, g - r * (gb - g * dot(gb, g)), k));
	float crest = smoothstep(0.18, 0.80, b.r);                       // 0 in a crease .. 1 on a lobe's crest
	float sun = 0.86 * exp(-through / 40.0) + 0.24 * exp(-through / 190.0);
	sun *= mix(0.44, 1.0, smoothstep(-0.10, 0.95, dot(n, key))) * mix(0.66, 1.0, crest);
	sun *= mix(1.0, 0.68, (1.0 - smoothstep(0.0, 330.0 * s, y)) * smoothstep(0.10, 0.45, key.y));   // a high sun leaves the lower flanks to the sky
	// the sky: from above on the crests, hardly any in the creases, less and less toward the foot
	float up = clamp(0.5 - cloud_body(p + vec3(0.0, 60.0 * s, 0.0), lod + 1.0, 0.0) / (80.0 * s), 0.0, 1.0);
	float sky = (0.42 + 0.58 * n.y) * mix(0.45, 1.0, crest) * mix(0.45, 1.0, up);
	sky = clamp(sky, 0.0, 1.0) * mix(0.55, 1.0, smoothstep(0.0, 330.0 * s, y));
	sky = max(sky, 0.80 * exp(-max(q, 0.0) * 16.0));                // a thin edge lets the sky through
#ifdef CLOUD_ROLLS
	if (mv_sky.z > 0.01) {
		// a grey deck from below: slate where a roll hangs thick, pale along the seams the day comes through and on the
		// flanks turned to the open horizon
		float under = mv_sky.z * (1.0 - smoothstep(0.45, 0.80, h)), seam = 1.0 - cloud_roll(p.xz, lod).x;
		float day = 0.10 + 0.50 * seam * seam + 0.42 * (1.0 + min(n.y, 0.0)) + 0.16 * dot(n.xz, key.xz) + 0.30 * exp(-max(q, 0.0) * 5.0) - 0.10 * (1.0 - crest);
		sky = mix(sky, clamp(day * 1.5, 0.0, 1.0), under);
		sun = mix(sun, 0.46 * smoothstep(0.50, 1.05, day), under);
	}
#endif
	// a silver lining: against the light the thin edges glow
	float behind = max(dot(dir, key), 0.0);
	behind *= behind;
	return vec2(sun + exp(-through / 16.0) * behind * thin * smoothstep(0.0, 90.0 * s, y), sky);
}

// The light in the mist inside a cloud and the sky's share of it, brighter toward the light and upward, in wisps.
vec2 cloud_mist(vec3 p, float to, float lod, out float wisp) {
	wisp = textureLod(cloud_billow, cloud_billow_uv(p) * 4.0, lod).r;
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

// Far off the clouds wear away (m off their body), so that the last ones are small and whole, never see-through.
float cloud_worn(float t) {
#ifdef CLOUD_BANKS
	return 0.0;
#else
	return 330.0 * smoothstep(0.70 * CLOUD_FAR, CLOUD_FAR, t);
#endif
}

// The clouds from lo to hi along the ray, premultiplied: light, sky, distance (CLOUD_CODE), cover. px = a pixel's width (rad).
vec4 cloud_trace(vec3 cam, vec3 dir, float lo, float hi, float px) {
#ifdef CLOUD_BANKS
	float k = 0.10 / float(max(cloud_steps, 2));   // a strip a frame: there is time to look closely
#else
	float k = 0.24 / float(max(cloud_steps, 2));
#endif
	float scale = cloud_scale();
	vec3 key = cloud_key(), acc = vec3(0.0);
	vec3 jump = CLOUD_JUMP / max(length(dir.xz), 0.08), drop = min(dir.y, 0.0) * jump - CLOUD_Y - 62.0 * scale;
	float tr = 1.0, graze = 0.0;   // graze: the most any piece has covered since the ray last stood clear of all
	float ta = lo, tb = lo, sa = -1e4, sb = -1e4, t = lo;   // the two points walked last and how deep they lay
	float to = 0.5 + 0.5 * dot(dir, key), here = lo <= 0.0 ? cloud_body(cam, 1.0, 0.0) : -1.0;
	if (here > 0.0) {
		// the eye is in a cloud: a white-out near its rim, deeper in a bright haze with wisps drifting through it, so that a
		// rider soon sees out again. What lies beyond some hundred metres of cloud is never seen.
		float go = 9.0;
		bool inside = true;
		vec3 tone = vec3(0.0);
		for (int j = 0; j < 9 && inside; j++) {
			float s = cloud_body(cam + dir * (t + go), 1.0, 0.0), part = 1.0;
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
#ifndef CLOUD_BANKS
		if (sb < -60.0) {
			// open sky: how far off is anything tall enough to stand in the ray's way
			vec3 need = cloud_shape.x + cloud_full() * (1.0 - sqrt(clamp(1.0 - (p.y + drop) / (CLOUD_H * CROWN), 0.0, 1.0)));
			vec3 top = textureLod(cloud_near, (p.xz + CLOUD_FLOW) / CLOUD_TILE, 0.0).rgb * PLAN_TOP;
			float go = top.z < need.z ? jump.z : (top.y < need.y ? jump.y : (top.x < need.x ? jump.x : 0.0));
			if (go > 0.0) {
				t += go;
				ta = tb = t; sa = sb = -1e4;
				continue;
			}
			stride = min(stride, 0.9 * CLOUD_JUMP.x);   // a tower stands near: its wall may start abruptly
		}
#endif
		float lod = max(log2(t * px * 96.0 / BILLOW_M), 0.0), fine = cloud_fine(t), s = cloud_body(p, lod, fine) - cloud_worn(t);
		// crowns stand crisp, but for one before one's face; the foot frays, a grey deck frays most of all
		float edge = px * t * 1.1 + 0.01 + 7.0 * exp(-t / 90.0) + (4.0 + 18.0 * mv_sky.z) * exp(-max(p.y - CLOUD_Y, 0.0) / ((0.06 + 0.29 * mv_sky.z) * CLOUD_H));
		float at = -1.0, deep = s;
		if (s > 0.0) {                                       // in: the crossing between tb and here
			float a = tb, fa = min(sb, -0.01), c = t, fc = s;
			if (sb < -9e3) a = c;                            // (it began inside)
			for (int j = 0; j < 4 && c > a; j++) {
				float m = mix(a, c, clamp(-fa / (fc - fa), 0.08, 0.92));
				float fm = cloud_body(cam + dir * m, lod, fine) - cloud_worn(m);
				if (fm > 0.0) { c = m; fc = fm; fa *= 0.6; } else { a = m; fa = fm; fc *= 0.6; }
			}
			at = mix(a, c, clamp(-fa / (fc - fa), 0.0, 1.0));
			float on = at + clamp(at * 0.02, 12.0, 60.0);
			deep = max(max(s, cloud_body(cam + dir * on, lod, fine) - cloud_worn(on)), 0.0);
			t = max(t, on);
		} else if (sb > sa && sb >= s && sb <= 0.0 && sb > -4.0 * edge) {   // past the nearest it came to a crown it misses
			float d1 = tb - ta, d2 = t - tb, k1 = (sb - sa) / d1, k2 = (s - sb) / d2;
			float near = tb + clamp(-0.5 * (k1 * d2 + k2 * d1) / min(k2 - k1, -1e-6), -0.7 * d1, 0.7 * d2);
			deep = max(sb, cloud_body(cam + dir * near, lod, fine) - cloud_worn(near));
			if (deep > -edge) at = deep > sb ? near : tb;
		}
		if (s < -3.0 * edge) graze = 0.0;
		if (at >= 0.0) {
			float q;
			vec2 tone = cloud_tone(cam + dir * at, dir, at, lod, key, 1.0 - smoothstep(0.0, 75.0, deep), q) * vec2(0.5, 1.0);
			float cover = smoothstep(-edge, edge, deep) * mix(1.0, smoothstep(-0.03, 0.10, q), mv_sky.z);   // a deck wears thin before it opens
			float more = tr * max(cover - graze, 0.0) / (1.001 - graze);   // a ray along a ragged edge meets it many times: the most counts
			graze = max(graze, cover);
#ifndef CLOUD_BANKS
			if (at < 90.0) {   // before one's face a wall turns into the mist it is
				float wisp;
				tone = mix(cloud_mist(cam + dir * at, to, 1.0, wisp), tone, smoothstep(12.0, 90.0, at));
			}
#endif
			acc += more * vec3(tone, cloud_code(cloud_depth_of(cam + dir * at, at)));
			tr -= more;
		}
		ta = tb; sa = sb; tb = t; sb = s;
		t += clamp(abs(s) * 0.8, stride * 0.10, stride);
	}
	return vec4(acc, 1.0 - tr);
}
