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

// How point p of the surface is lit: x the light on it 0..1, over 1 where it shines through a thin edge, y how much of the
// sky it sees 0..1. thin 0..1 = how little cloud the ray meets there. Large shapes first, as a painter blocks them in: the
// side of a tower that faces the light and what the next tower throws on it; the lobes only model that light, so no hollow
// on a sunlit wall is a dark hole.
vec2 cloud_tone(vec3 p, vec3 dir, float t, float lod, vec3 key, float thin) {
	vec3 g, g2;
	float h, q, h2, q2;
	cloud_mass(p, max(lod - 1.2, 0.0), g, h, q);
	vec3 uv = cloud_billow_uv(p);
	float r = cloud_ruffle(h), s = clamp(CLOUD_H / 420.0, 0.25, 1.0), y = p.y - CLOUD_Y;
	vec4 b = textureLod(cloud_billow, uv, max(lod, 1.0));
	vec3 gb = (b.gba * 2.0 - 1.0) * (BILLOW_GRAD / BILLOW_M);
	// a second, finer growth of lobes close by
#ifdef CLOUD_BANKS
	float near = 0.6;
#else
	float near = 1.0 - smoothstep(900.0, 2600.0, t);
#endif
	if (near > 0.0) gb += (textureLod(cloud_billow, uv * 4.3 + 0.37, lod + 2.1).gba * 2.0 - 1.0) * (BILLOW_GRAD / BILLOW_M * 4.3 * 0.16 * near);
	gb.xz = vec2(gb.x * BILLOW_TURN.x + gb.z * BILLOW_TURN.y, -gb.x * BILLOW_TURN.y + gb.z * BILLOW_TURN.x);
	vec3 n = normalize(g - gb * r);
	float d = 260.0 * s;
	float open = 1.0 - smoothstep(-0.55, 0.35, cloud_mass(p + key * d, 1.0, g2, h2, q2) / d);        // tower by tower
	float tower = open * smoothstep(-0.45, 0.50, dot(normalize(vec3(g.x, max(g.y, 0.05), g.z)), key));
	d = 80.0 * s;
	float cast = 1.0 - smoothstep(-0.55, 0.35, cloud_body(p + key * d, lod + 0.5) / d);              // lobe by lobe
	float crease = smoothstep(0.20, 0.90, textureLod(cloud_billow, uv, max(lod, 1.4) + 0.5).r);
	float lobe = 0.35 * cast + 0.20 + 0.20 * dot(n, key) + 0.25 * crease;
	float up = 1.0 - smoothstep(-0.7, 0.25, cloud_mass(p + vec3(0.0, 120.0 * s, 0.0), 0.0, g2, h2, q2) / (120.0 * s));
	float sun = tower * mix(0.34, 1.0, smoothstep(0.42, 0.98, lobe)) * mix(0.74, 1.0, up);
	float lift = smoothstep(0.0, 130.0 * s, y);                     // the light goes out toward the foot
	sun *= mix(0.30, 1.0, lift);
	sun *= mix(1.0, mix(0.42, 1.0, smoothstep(0.60, 1.0, h)), 1.0 - smoothstep(0.35, 0.75, s));   // a thin deck's top: its hollows
	float sky = (0.55 + 0.45 * n.y) * mix(0.5, 1.0, crease) * mix(0.5, 1.0, up);
	sky = smoothstep(0.0, 0.85, sky);
	sky = max(sky, 0.75 * exp(-max(q, 0.0) * 14.0));                // a thin edge lets the sky through
#ifdef CLOUD_ROLLS
	if (mv_sky.z > 0.01) {
		// a grey deck from below: slate where a roll hangs thick, pale along the seams the day comes through and on the
		// flanks turned to the open horizon
		float under = mv_sky.z * (1.0 - smoothstep(0.45, 0.80, h)), seam = 1.0 - cloud_roll(p.xz, lod).x;
		float day = 0.10 + 0.50 * seam * seam + 0.42 * (1.0 + min(n.y, 0.0)) + 0.16 * dot(n.xz, key.xz) + 0.30 * exp(-max(q, 0.0) * 5.0) - 0.10 * (1.0 - crease);
		sky = mix(sky, clamp(day * 1.5, 0.0, 1.0), under);
		sun = mix(sun, 0.46 * smoothstep(0.50, 1.05, day), under);
	}
#endif
	float behind = max(dot(dir, key), 0.0);                         // a silver lining on the thin edges round the sun
	return vec2(sun + thin * open * lift * behind * behind * behind, sky);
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
	float k = 0.24 / float(max(cloud_steps, 2)), scale = clamp(CLOUD_H / 420.0, 0.25, 1.0);
	vec3 key = cloud_key(), acc = vec3(0.0);
	vec3 jump = CLOUD_JUMP / max(length(dir.xz), 0.08), drop = min(dir.y, 0.0) * jump - CLOUD_Y - 46.0 * scale;
	float tr = 1.0;
	float ta = lo, tb = lo, sa = -1e4, sb = -1e4, t = lo;   // the two points walked last and how deep they lay
	if (lo <= 0.0 && cloud_body(cam, 1.0) > 0.0) {
		// the eye is in a cloud: a white-out near its rim; deeper in only a bright haze with wisps drifting through it, brighter
		// toward the light, so that a rider soon sees out again
		float go = 8.0, to = 0.5 + 0.5 * dot(dir, key), s = 1.0;
		vec3 tone = vec3(0.0);
		for (int j = 0; j < 8 && s > 0.0; j++) {
			vec3 p = cam + dir * (t + 0.5 * go);
			s = cloud_body(p, 1.0);
			if (s <= 0.0) break;
			float thick = smoothstep(0.0, 40.0, s) * mix(1.0, 0.07, smoothstep(45.0, 125.0, s));
			float wisp = textureLod(cloud_billow, cloud_billow_uv(p) * 4.0, 1.0 + 0.6 * float(j)).r;
			float light = mix(0.24, 0.62, smoothstep(0.0, 0.6, (p.y - CLOUD_Y) / CLOUD_H)) * (0.72 + 0.62 * to * to) * mix(0.45, 1.55, wisp);
			tone = vec3(0.5 * light, 0.9, 0.0);
			float w = tr * (1.0 - exp(-go * thick * mix(0.3, 1.7, wisp) / FOG_M));
			acc += w * tone;
			tr -= w;
			t += go;
			go *= 1.6;
		}
		if (s > 0.0) return vec4(acc + tr * tone, 1.0);
	}
	for (int i = 0; i < 110 && t < hi && tr > 0.03; i++) {
		vec3 p = cam + dir * t;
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
		}
#endif
		float lod = max(log2(t * px * 96.0 / BILLOW_M), 0.0), s = cloud_body(p, lod) - cloud_worn(t);
		// crowns stand crisp, the foot frays, a grey deck frays most of all
		float edge = px * t * 1.9 + 0.01 + (16.0 + 12.0 * mv_sky.z) * exp(-max(p.y - CLOUD_Y, 0.0) / ((0.10 + 0.25 * mv_sky.z) * CLOUD_H));
		float at = -1.0, deep = s;
		if (s > 0.0) {                                       // in: the crossing between tb and here
			float a = tb, fa = min(sb, -0.01), c = t, fc = s;
			if (sb < -9e3) a = c;                            // (it began inside)
			for (int j = 0; j < 3 && c > a; j++) {
				float m = mix(a, c, clamp(-fa / (fc - fa), 0.12, 0.88));
				float fm = cloud_body(cam + dir * m, lod) - cloud_worn(m);
				if (fm > 0.0) { c = m; fc = fm; } else { a = m; fa = fm; }
			}
			at = c;
			float on = at + clamp(at * 0.02, 12.0, 60.0);
			deep = max(max(s, cloud_body(cam + dir * on, lod) - cloud_worn(on)), 0.0);
			t = max(t, on);
		} else if (sb > sa && sb >= s && sb <= 0.0 && sb > -4.0 * edge) {   // past the nearest it came to a crown it misses
			float d1 = tb - ta, d2 = t - tb, k1 = (sb - sa) / d1, k2 = (s - sb) / d2;
			float near = tb + clamp(-0.5 * (k1 * d2 + k2 * d1) / min(k2 - k1, -1e-6), -0.7 * d1, 0.7 * d2);
			deep = max(sb, cloud_body(cam + dir * near, lod) - cloud_worn(near));
			if (deep > -edge) at = deep > sb ? near : tb;
		}
		if (at >= 0.0) {
			float cover = tr * smoothstep(-edge, edge, deep);
			vec2 tone = cloud_tone(cam + dir * at, dir, at, lod, key, 1.0 - smoothstep(0.0, 75.0, deep));
			acc += cover * vec3(tone * vec2(0.5, 1.0), cloud_code(cloud_depth_of(cam + dir * at, at)));
			tr -= cover;
		}
		ta = tb; sa = sb; tb = t; sb = s;
		float stride = (t + 400.0) * k;
		t += clamp(abs(s) * 0.8, stride * 0.10, stride);
	}
	return vec4(acc, 1.0 - tr);
}
