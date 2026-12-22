// The view's ray through the cumulus (docs/systems/sky.md "Clouds"): walk to the surface, land on it exactly, paint it by
// the way it faces. Used by render/sky.gdshader (over the sky) and cloud_veil.gdshader (over the land), so the two agree.
// Needs systems/weather/cloud_density.gdshaderinc.

uniform vec3 cloud_lit = vec3(4.4, 4.2, 3.6);     // the sunlit crown
uniform vec3 cloud_mid = vec3(1.5, 1.95, 2.85);   // the turn from light to shade
uniform vec3 cloud_sh = vec3(0.47, 0.66, 1.14);   // its shade under the open sky
uniform vec3 cloud_belly = vec3(0.24, 0.35, 0.68);   // the flat foot
uniform vec3 cloud_rim = vec3(3.2, 2.6, 1.9);     // light coming through a thin edge toward the sun
uniform int cloud_steps = 8;

const float CLOUD_FAR = 9000.0;

// The next stride along the ray from t, where the body reads b: in open air a share of the distance walked, or as far as
// the nearest cloud can be (the towers fall off by less than 1 / 260 m). Beside a cloud the stride shrinks with the way to
// its surface, down to what a pixel can tell: a lobe is never struck in one row of the picture and stepped over in the next.
float cloud_stride(float t, float b, float k) {
	float s = (t + 140.0) * k;
	return b > -0.13 ? clamp(-b * 330.0, 0.13 * s, s) : max(s, (-b - 0.06) * 260.0);
}

// Where their light comes from: the sun, the last of it from under the skyline, and in full night the Moon. The two change
// over in the dimmest quarter of the dusk.
vec3 cloud_key() {
	vec3 s = normalize(vec3(mv_sun_dir.x, max(-0.03, mv_sun_dir.y), mv_sun_dir.z));
	return normalize(mix(s, normalize(vec3(mv_moon.x, max(0.15, mv_moon.y), mv_moon.z)), smoothstep(0.80, 1.0, mv_moon_k())));
}

vec3 cloud_paint(vec3 p, vec3 dir, float t, float behind, float lod, vec3 key, out float slope) {
	float h = clamp((p.y - mv_cloud.y) / mv_cloud_depth, 0.0, 1.0);
	vec3 pl = cloud_plan_at(p.xz, max(lod - 1.8, 0.0));
	vec3 uv = cloud_billow_uv(p);
	vec4 b = textureLod(cloud_billow, uv, lod);
	float r = cloud_ruffle(h);
	vec3 g = (b.gba * 2.0 - 1.0) * (BILLOW_GRAD / BILLOW_M);
	// a second, finer growth of lobes close by
	float near = 1.0 - smoothstep(900.0, 2600.0, t);
	float cav = b.r;
	if (near > 0.0) {
		vec4 f = textureLod(cloud_billow, uv * 4.3 + 0.37, lod + 2.1);
		g += (f.gba * 2.0 - 1.0) * (BILLOW_GRAD / BILLOW_M) * (4.3 * 0.16 * near);
		cav += (f.r - BILLOW_MEAN) * 0.35 * near;
	}
	g.xz = vec2(g.x * BILLOW_TURN.x + g.z * BILLOW_TURN.y, -g.x * BILLOW_TURN.y + g.z * BILLOW_TURN.x);
	vec3 whole = vec3(pl.y, -cloud_rise_slope(h) / mv_cloud_depth, pl.z), grad = whole + g * r;
	slope = length(grad);
	vec3 n = -(whole + g * r * 0.8) / max(slope, 1e-6), nm = -whole / max(length(whole), 1e-6);
	// what stands between the point and the light
	float s = mv_cloud_depth / 420.0;
	float shade = 0.40 * smoothstep(-0.05, 0.12, cloud_mass(p + key * 90.0 * s, 0.0))
		+ 0.34 * smoothstep(-0.05, 0.14, cloud_mass(p + key * 210.0 * s, 0.0))
		+ 0.26 * smoothstep(-0.05, 0.16, cloud_mass(p + key * 420.0 * s, 1.0));
	// painted light: each tower turns from sun to shade as a whole, its lobes break the turn; the light sits a little
	// higher than the sun does, as a painter sets it, so the crowns carry it and the flanks fall off
	float low = 1.0 - smoothstep(0.06, 0.34, key.y);   // a low sun strikes the flanks and the underside's near edge
	vec3 from = normalize(key + vec3(0.0, mix(0.5, 0.10, low), 0.0));
	float sun = 0.5 + 0.5 * (0.45 * dot(nm, from) + 0.55 * dot(n, from));
	// blue gathers in the hollows, between two lobes and between two towers, whichever way the light falls
	float crest = smoothstep(-0.10, 0.10, pl.x - cloud_plan_at(p.xz, 5.0).x);
	sun *= (1.0 - 0.72 * shade) * mix(0.62, 1.04, smoothstep(0.36, 0.90, cav)) * mix(0.74, 1.0, crest) * mix(mix(0.62, 0.92, low), 1.0, smoothstep(0.04, 0.70, h));
	float up = clamp(0.5 + 0.5 * n.y, 0.0, 1.0);
	// the foot is darkest under the thick of the cloud and lets light in toward its edge
	float thick = smoothstep(0.01, 0.20, pl.x - cloud_shape.x);
	vec3 c = mix(cloud_belly, cloud_sh, smoothstep(0.05, 0.50, sun + 0.16 * up + 0.24 * (1.0 - thick) + 0.34 * (cav - 0.62)));
	// once the sun is down to the skyline it reaches the flat undersides, from the side
	float under = (1.0 - smoothstep(0.0, 0.10, key.y)) * smoothstep(0.1, 0.7, -n.y);
	sun = max(sun, under * (0.50 + 0.45 * dot(n.xz, normalize(key.xz)) + 0.34 * (cav - 0.6) + 0.18 * (1.0 - thick)));
	c = mix(c, cloud_mid, smoothstep(0.32, 0.62, sun));
	c = mix(c, cloud_lit, smoothstep(0.56, 0.94, sun));
	// a thin edge lets the light behind it through
	float toward = pow(max(dot(dir, key), 0.0), 5.0);
	c = mix(c, cloud_rim, toward * exp(-max(behind, 0.0) * 90.0) * (0.35 + 0.65 * smoothstep(0.40, 0.85, cav)));
	return c;
}

// Premultiplied colour and cover of the clouds from lo to hi along the ray. px = a pixel's width (rad).
vec4 cloud_trace(vec3 cam, vec3 dir, float lo, float hi, float px) {
	float k = 0.45 / float(max(cloud_steps, 2));
	vec3 key = cloud_key(), haze = mv_dome(dir), acc = vec3(0.0);
	float tr = 1.0, lod = 0.0;
	float ta = lo, tb = lo, ba = -1.0, bb = lo > 0.0 ? -0.1 : cloud_body(cam, 0.0), t = lo;
	int left = 150;
	for (int hit = 0; hit < 12; hit++) {
		int found = 0;
		float b = bb;
		for (; left > 0; left--) {
			if (tb >= hi) break;
			t = min(tb + cloud_stride(tb, bb, k), hi);
			lod = log2(max(max(t * 0.0009, t * px * 0.15), 1.0));   // the lobes a pixel can show
			b = cloud_body(cam + dir * t, lod);
			if (b > 0.0) { found = 1; break; }
			if (bb > ba && bb >= b && bb > -0.05 - 0.00001 * t) { found = 2; break; }
			ta = tb; ba = bb; tb = t; bb = b;
		}
		if (found == 0) break;
		float at = t, deep = b, behind = 0.0;   // behind: the body a little past the surface, how thick it is there
		if (found == 1) {
			// the crossing between tb (outside) and t
			float a = tb, fa = min(bb, -1e-4), c = t, fc = b;
			for (int j = 0; j < 3; j++) {
				float m = mix(a, c, clamp(-fa / (fc - fa), 0.12, 0.88));
				float fm = cloud_body(cam + dir * m, lod);
				if (fm > 0.0) { c = m; fc = fm; } else { a = m; fa = fm; }
			}
			at = c;
			behind = cloud_body(cam + dir * (at + clamp(at * 0.025, 10.0, 60.0)), lod);
			deep = max(b, behind);
		} else {
			// the nearest it comes to a crown it misses
			float d1 = (bb - ba) * (t - tb), d2 = (bb - b) * (tb - ta);
			at = clamp(tb + 0.5 * (d1 * (t - tb) - d2 * (tb - ta)) / max(d1 + d2, 1e-7), ta, t);
			deep = cloud_body(cam + dir * at, lod);
			if (bb > deep) { deep = bb; at = tb; }
			for (int j = 0; j < 2; j++) {
				float w = (t - ta) * (j == 0 ? 0.14 : 0.06);
				float l = cloud_body(cam + dir * (at - w), lod), r = cloud_body(cam + dir * (at + w), lod);
				if (l > deep) { deep = l; at -= w; }
				if (r > deep) { deep = r; at += w; }
			}
			if (deep < -0.007 * px * at) {                   // too far off to touch this pixel
				ta = t; ba = b; tb = t; bb = b;
				continue;
			}
		}
		float slope;
		vec3 c = cloud_paint(cam + dir * at, dir, at, behind, lod, key, slope);
		float edge = slope * px * at * 1.7 + 1e-5;
		// on past this one; a crown that runs on into the body behind it is no thin edge
		if (found == 1) {
			for (; left > 0; left--) {
				if (b <= 0.0 || t >= hi || deep > edge) break;
				t = min(t + (t + 140.0) * k * 0.7, hi);
				b = cloud_body(cam + dir * t, lod);
				deep = max(deep, b);
			}
		}
		float cover = clamp(0.5 + 0.5 * deep / edge, 0.0, 1.0);
		c = mix(c, haze, 1.0 - exp(-pow(at / 5600.0, 1.6)));
		cover *= 1.0 - smoothstep(0.75 * CLOUD_FAR, CLOUD_FAR, at);
		acc += tr * cover * c;
		tr *= 1.0 - cover;
		if (tr < 0.03) break;
		ta = t; ba = b; tb = t; bb = b;
	}
	return vec4(acc, 1.0 - tr);
}
