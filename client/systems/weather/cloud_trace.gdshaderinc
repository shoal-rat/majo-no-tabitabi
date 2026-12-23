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
// sky it sees 0..1. thin 0..1 = how little cloud the ray meets there.
vec2 cloud_tone(vec3 p, vec3 dir, float t, float lod, vec3 key, float thin) {
	vec3 g, g2;
	float h, q, h2, q2;
	cloud_mass(p, max(lod - 1.2, 0.0), g, h, q);
	vec3 uv = cloud_billow_uv(p);
	float r = cloud_ruffle(h), s = clamp(mv_cloud_depth / 420.0, 0.25, 1.0), y = p.y - mv_cloud.y;
	vec3 gb = (textureLod(cloud_billow, uv, lod).gba * 2.0 - 1.0) * (BILLOW_GRAD / BILLOW_M);
	// a second, finer growth of lobes close by
	float near = 1.0 - smoothstep(900.0, 2600.0, t);
	if (near > 0.0) gb += (textureLod(cloud_billow, uv * 4.3 + 0.37, lod + 2.1).gba * 2.0 - 1.0) * (BILLOW_GRAD / BILLOW_M * 4.3 * 0.16 * near);
	gb.xz = vec2(gb.x * BILLOW_TURN.x + gb.z * BILLOW_TURN.y, -gb.x * BILLOW_TURN.y + gb.z * BILLOW_TURN.x);
	vec3 n = normalize(g - gb * r);
	// the way to the light: how much of a widening cone the cloud itself fills, lobe by lobe and tower by tower
	float open = 1.0, wide = 1.0;
	const vec3 REACH = vec3(34.0, 95.0, 260.0);
	for (int i = 0; i < 3; i++) {
		float d = REACH[i] * s, o = 1.0 - smoothstep(-0.62, 0.30, cloud_body(p + key * d, lod + float(i)) / d);
		open = min(open, o);
		wide *= mix(1.0, o, 0.62);
	}
	float crease = smoothstep(0.40, 0.76, textureLod(cloud_billow, uv, max(lod, 1.4) + 0.5).r);
	float up = 1.0 - smoothstep(-0.7, 0.25, cloud_mass(p + vec3(0.0, 120.0 * s, 0.0), 0.0, g2, h2, q2) / (120.0 * s));
	float sun = (0.5 * open + 0.5 * wide) * mix(0.56, 1.0, smoothstep(-0.25, 0.65, dot(n, key))) * mix(0.60, 1.0, crease);
	sun *= mix(0.40, 1.0, smoothstep(0.0, 130.0 * s, y)) * smoothstep(-0.8, -0.1, n.y);   // the light goes out toward the foot
	float sky = smoothstep(-0.9, 0.8, n.y) * mix(0.55, 1.0, crease) * mix(0.45, 1.0, up);
	sky = max(sky, 0.75 * exp(-max(q, 0.0) * 14.0));   // a thin edge lets the sky through
	float behind = max(dot(dir, key), 0.0);            // a silver lining on the thin edges round the sun
	return vec2(sun + thin * open * behind * behind * behind, sky);
}

// The clouds from lo to hi along the ray, premultiplied: light, sky, distance (CLOUD_CODE), cover. px = a pixel's width (rad).
vec4 cloud_trace(vec3 cam, vec3 dir, float lo, float hi, float px) {
	float k = 0.24 / float(max(cloud_steps, 2)), scale = clamp(mv_cloud_depth / 420.0, 0.25, 1.0);
	vec3 key = cloud_key(), acc = vec3(0.0);
	vec3 jump = CLOUD_JUMP / max(length(dir.xz), 0.08), drop = min(dir.y, 0.0) * jump - mv_cloud.y - 46.0 * scale;
	float tr = 1.0;
	float ta = lo, tb = lo, sa = -1e4, sb = -1e4, t = lo;   // the two points walked last and how deep they lay
	if (lo <= 0.0 && cloud_body(cam, 1.0) > 0.0) {
		// the eye is in a cloud: white fog, thinner toward its rim
		float fog = 0.0, go = 9.0;
		for (int j = 0; j < 7; j++) {
			float s = cloud_body(cam + dir * (t + 0.5 * go), 1.0);
			if (s < 0.0) break;
			fog += go * clamp(s / 40.0, 0.2, 1.0) / FOG_M;
			t += go;
			go *= 1.6;
		}
		float h = clamp((cam.y + dir.y * 40.0 - mv_cloud.y) / mv_cloud_depth, 0.0, 1.0);
		tr = exp(-fog);
		acc = (1.0 - tr) * vec3(mix(0.34, 0.80, smoothstep(0.0, 0.7, h)), 0.9, 0.0);
	}
	for (int i = 0; i < 110 && t < hi && tr > 0.03; i++) {
		vec3 p = cam + dir * t;
		if (sb < -60.0) {
			// open sky: how far off is anything tall enough to stand in the ray's way
			vec3 need = cloud_shape.x + cloud_full() * (1.0 - sqrt(clamp(1.0 - (p.y + drop) / (mv_cloud_depth * CROWN), 0.0, 1.0)));
			vec3 top = textureLod(cloud_near, (p.xz + mv_cloud_flow.xy) / CLOUD_TILE, 0.0).rgb * PLAN_TOP;
			float go = top.z < need.z ? jump.z : (top.y < need.y ? jump.y : (top.x < need.x ? jump.x : 0.0));
			if (go > 0.0) {
				t += go;
				ta = tb = t; sa = sb = -1e4;
				continue;
			}
		}
		float lod = max(log2(t * px / 6.7), 0.0), s = cloud_body(p, lod);
		// crowns stand crisp, the foot frays
		float edge = px * t * 1.2 + 0.01 + 16.0 * exp(-max(p.y - mv_cloud.y, 0.0) / (0.10 * mv_cloud_depth));
		float at = -1.0, deep = s;
		if (s > 0.0) {                                       // in: the crossing between tb and here
			float a = tb, fa = min(sb, -0.01), c = t, fc = s;
			if (sb < -9e3) a = c;                            // (it began inside)
			for (int j = 0; j < 3 && c > a; j++) {
				float m = mix(a, c, clamp(-fa / (fc - fa), 0.12, 0.88));
				float fm = cloud_body(cam + dir * m, lod);
				if (fm > 0.0) { c = m; fc = fm; } else { a = m; fa = fm; }
			}
			at = c;
			float on = at + clamp(at * 0.02, 12.0, 60.0);
			deep = max(max(s, cloud_body(cam + dir * on, lod)), 0.0);
			t = max(t, on);
		} else if (sb > sa && sb >= s && sb <= 0.0 && sb > -4.0 * edge) {   // past the nearest it came to a crown it misses
			float d1 = tb - ta, d2 = t - tb, k1 = (sb - sa) / d1, k2 = (s - sb) / d2;
			float near = tb + clamp(-0.5 * (k1 * d2 + k2 * d1) / min(k2 - k1, -1e-6), -0.7 * d1, 0.7 * d2);
			deep = max(sb, cloud_body(cam + dir * near, lod));
			if (deep > -edge) at = deep > sb ? near : tb;
		}
		if (at >= 0.0) {
			float cover = tr * smoothstep(-edge, edge, deep) * (1.0 - smoothstep(0.75 * CLOUD_FAR, CLOUD_FAR, at));
			vec2 tone = cloud_tone(cam + dir * at, dir, at, lod, key, 1.0 - smoothstep(0.0, 50.0, deep));
			acc += cover * vec3(tone * vec2(0.5, 1.0), cloud_code(at));
			tr -= cover;
		}
		ta = tb; sa = sb; tb = t; sb = s;
		float stride = (t + 400.0) * k;
		t += clamp(abs(s) * 0.8, stride * 0.10, stride);
	}
	return vec4(acc, 1.0 - tr);
}
