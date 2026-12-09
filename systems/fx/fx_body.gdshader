// fx bodies (systems/fx/bodies.gd; web src/fx/shapes.js on its instanced grid, kinds fireVolume 9 (fireVolumes.js) and
// frostPrism 8 (air-frost.js)): the shaped bodies that ride a projectile. One MultiMesh of a (u around, v along) grid
// bent here; the instance basis is the body's frame (Y = its axis), the origin where it starts.
//   mantle (a fireball's flight, web combustion.flight): CUSTOM = width, flank, length, start angle; COLOR = twist,
//          heat, intensity, wobble (7 a rolled lobe, 11 hot fragments peeling off the trailing shear layer)
//   prism (an ice lance, web frostPrism): CUSTOM = radius, height, birth s, life s; COLOR = seed, -, intensity, -100
// The web's painted noise texture is made here (billows, cells). Output as the web's fxOut: premultiplied, the
// additive share on top.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float now = 0.0;
uniform vec3 prism_a = vec3(0.0307, 0.1946, 0.5089);   // web 0x317bbc (linear; bodies.gd sets it)
uniform vec3 prism_b = vec3(0.8148, 1.0, 1.0);         // 0xe9ffff

varying vec4 v_q;      // u, v, prism life t, kind (8 | 9)
varying vec4 v_p;      // twist / seed, heat, intensity, fresnel
varying vec2 v_tex;

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// value noise periodic in (px, py) lattice cells (web makeNoiseTexture vnoise)
float vnp(vec2 p, vec2 per) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 i0 = mod(i, per), i1 = mod(i + 1.0, per);
	return mix(mix(h21(i0), h21(vec2(i1.x, i0.y)), f.x), mix(h21(vec2(i0.x, i1.y)), h21(i1), f.x), f.y);
}

float fbm(vec2 uv, float fr, int oct) {
	vec2 per = vec2(fr);
	vec2 p = fract(uv) * per;
	float s = 0.0, a = 0.5, nrm = 0.0;
	for (int o = 0; o < oct; o++) {
		s += a * vnp(p, per);
		nrm += a;
		a *= 0.5;
		p *= 2.0;
		per *= 2.0;
	}
	return s / nrm;
}

// web texture R: billows, fbm(u, v, 4, 4) sharpened, broken by a finer fbm
float billows(vec2 uv) {
	float r = fbm(uv, 4.0, 4);
	return smoothstep(0.28, 0.78, r + 0.18 * (fbm(uv + 0.37, 8.0, 2) - 0.5));
}

// web texture B: cells, periodic 7 x 7 Worley: bright bodies, dark seams
float cells(vec2 uv) {
	vec2 p = fract(uv) * 7.0;
	vec2 c = floor(p);
	float f1 = 9.0, f2 = 9.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 q = c + vec2(float(i), float(j));
			vec2 w = mod(q, 7.0);
			vec2 pt = q + 0.15 + 0.7 * vec2(h21(w + 91.0), h21(w + 92.0));
			float d = length(p - pt);
			if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
		}
	}
	return smoothstep(0.0, 0.28, f2 - f1) * (0.75 + 0.25 * vnp(fract(uv) * 8.0, vec2(8.0)));
}

void vertex() {
	vec4 cu = INSTANCE_CUSTOM;
	float u = UV.x, v = UV.y;
	vec3 X = vec3(1.0, 0.0, 0.0), Y = vec3(0.0, 1.0, 0.0), Z = vec3(0.0, 0.0, 1.0);
	vec3 p, n;
	v_p = vec4(COLOR.r, COLOR.g, COLOR.b, 0.0);
	if (COLOR.a < -50.0) {
		// prism: a pointed foot, straight barrel, eight planar faces and a broken tip (web air-frost.js kind 8)
		float age = now - cu.z;
		float t = clamp(age / max(cu.w, 1e-3), 0.0, 1.0);
		float seg = u * 8.0;
		float a0 = floor(seg) * 0.78539816, a1 = a0 + 0.78539816;
		vec3 lo = X * cos(a0) + Z * sin(a0), hi = X * cos(a1) + Z * sin(a1);
		vec3 facet = mix(lo, hi, fract(seg));
		float barrel = min(min(v / 0.19, 1.0), (1.0 - v) / 0.34);
		float rise = min(1.0, t * 5.0);
		p = facet * (cu.x * barrel) + Y * (v * cu.y * rise) + X * (cu.x * 0.38 * v * v);
		n = normalize(lo + hi + Y * (v > 0.65 ? 0.9 : v < 0.2 ? -0.7 : 0.0));
		v_q = vec4(u, v, t, 8.0);
		v_tex = vec2(u, v) + COLOR.r * 7.13;
	} else {
		// mantle: a closed, tapered, coiling flame lobe trailing the flight (web fireVolumes.js kind 9)
		float start = cu.w;
		float phase = start + now * 8.2;
		float around = u * 6.2831853;
		float coil = start + v * COLOR.r + 0.54 * sin(6.2 * v - phase) + 0.26 * v * sin(11.0 * v - phase * 0.78);
		float flank = cu.y * (0.49 + 0.56 * sin(v * 3.14159) + 0.28 * v * sin(phase + 5.0 * v));
		float bend = v * v * (0.27 * sin(7.1 * v - phase) + 0.33 * sin(3.6 * v + start));
		float profile = pow(max(0.0, sin(3.14159 * pow(v, 0.68))), 0.7) * (1.0 - 0.58 * v);
		float fold = 1.0 + 0.15 * sin(around * 3.0 + 7.1 * v - phase) + 0.1 * sin(around * 2.0 - 9.5 * v + phase);
		vec3 radial = X * cos(around) + Z * sin(around);
		vec3 center = (X * cos(coil) + Z * sin(coil)) * flank + (X * sin(coil) - Z * cos(coil)) * (bend * cu.x);
		float stretch = 1.0 + 0.13 * v * sin(phase + v * 7.0);
		p = center + radial * (cu.x * profile * fold) + Y * v * cu.z * stretch;
		if (COLOR.a > 9.0) {
			// detached hot fragments peel out of the trailing shear layer and burn away
			float cycle = fract(now * (1.34 + fract(start) * 0.65) + start);
			float lift = sin(3.14159 * cycle);
			p *= 0.14 + 0.80 * lift;
			p += Y * cu.z * (0.9 + 3.2 * cycle);
			p += X * cos(coil) * cu.z * (0.18 + 0.75 * cycle) + Z * sin(coil) * cu.z * (0.12 + 0.55 * cycle);
		}
		n = normalize(radial + Y * (v - 0.36) * 1.6);
		v_q = vec4(u, v, 0.0, 9.0);
		v_tex = vec2(u * 2.0 + start, v * 1.1 - 6.4 * now + start);
	}
	VERTEX = p;
	vec3 wp = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	v_p.w = 1.0 - abs(dot(wn, normalize(CAMERA_POSITION_WORLD - wp)));
}

void fragment() {
	float u = v_q.x, v = v_q.y;
	float I = v_p.z;
	if (v_q.w > 8.5) {
		if (!FRONT_FACING) {
			discard;
		}
		// the rolled flame sheet: a hot interior, a cooler thin skin; the pattern wraps round and runs down the flight
		float t1 = billows(v_tex);
		float theta = u * 6.2831853;
		float flow = 5.3 * v + v_tex.y;
		float fine = sin(3.0 * theta + flow * 1.7 + 1.5 * sin(2.0 * theta - 7.6 * v + v_tex.y));
		float fold = 0.5 + 0.5 * sin(2.0 * theta - flow + 1.7 * sin(theta + 4.8 * v + 0.45 * v_tex.y) + 0.45 * fine);
		float second = 0.5 + 0.5 * cos(3.0 * theta + 4.1 * v - flow * 0.55);
		float heat = clamp(0.20 + 0.34 * fold + 0.10 * second + 0.085 * fine + (v_p.y - 0.47) * 0.50
			+ 0.24 * (1.0 - v) - 0.24 * v_p.w + 0.12 * (t1 - 0.5), 0.0, 1.0);
		vec3 body = mix(vec3(0.37, 0.004, 0.001), vec3(1.15, 0.070, 0.002), smoothstep(0.17, 0.48, heat));
		body = mix(body, vec3(1.72, 0.55, 0.028), smoothstep(0.42, 0.66, heat));
		body = mix(body, vec3(2.05, 1.40, 0.32), smoothstep(0.62, 0.85, heat));
		float breakup = smoothstep(0.0, 0.32, 0.24 + fold * 0.49 + second * 0.24 + 0.10 * fine - smoothstep(0.29, 0.98, v) * 0.57);
		float cover = clamp((0.96 - 0.21 * v_p.w) * breakup, 0.0, 1.0) * min(I, 1.0);
		if (cover < 0.004) {
			discard;
		}
		ALBEDO = body * cover * (I + 0.06);
		ALPHA = cover;
	} else {
		float c1 = cells(v_tex), c2 = cells(v_tex * vec2(2.03, 1.97) + vec2(0.37, 0.61));
		float n = c1 * 0.68 + c2 * 0.32;
		float fa = floor(min(0.99999, u) * 8.0);
		float face = 0.04 + 0.31 * (0.5 + 0.5 * cos(fa * 0.785398 + 1.45)) + 0.09 * step(0.65, v);
		float fu = fract(u * 8.0);
		float edge = 1.0 - smoothstep(0.015, 0.085, min(fu, 1.0 - fu));
		float seam = 1.0 - smoothstep(0.0, 0.025, min(abs(v - 0.20), abs(v - 0.66)));
		float fracture = pow(max(0.0, 1.0 - c1), 5.0) * 0.40;
		vec3 col = mix(prism_a, prism_b, clamp(face + 0.35 * edge + 0.18 * seam + fracture, 0.0, 1.0));
		// held (web erode -.3): the cells never eat it away; body .94, the facet edges a little brighter
		float alpha = clamp(smoothstep(-0.3, -0.2, 0.27 + 0.56 * n + 0.22 * (1.0 - v)) * (0.94 + 0.12 * edge), 0.0, 1.0);
		alpha *= min(I / 1.15, 1.0);
		if (alpha < 0.004) {
			discard;
		}
		ALBEDO = col * I * alpha;
		ALPHA = alpha * 0.92;   // web add .08: that share is light
	}
}
