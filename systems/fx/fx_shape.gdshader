// fx shapes: soft additive meshes (web src/fx/shapes.js + kit.js): shock domes, painted fireballs, the moon bubble
// shell, tornado funnels, light pillars, flat rings and discs. A rising billow noise paints the surface and eats it away
// over the shape's life (web "erode"), so domes read as pushed air and fireballs burn out from the rim, not as glass.
// Bands drift around the shape; it fades softly where it meets the ground.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform float now = 0.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
instance uniform vec4 color = vec4(1.0);              // rgb linear x intensity, a = alpha
instance uniform vec4 prm = vec4(2.0, 0.0, 0.0, 0.0); // fresnel power (< 0: a hot core instead of a rim; a ring: its band width / radius), kind (0 sphere 1 dome 2 cone 3 column 4 ring 5 disc), spin rad/s, seed
instance uniform float age = 0.0;                     // 0..1 over a timed shape's life (0 while held)

varying vec3 v_obj;

void vertex() {
	v_obj = VERTEX;
}

// smoothstep that also takes reversed edges (GLSL leaves edge0 >= edge1 undefined; Metal returns garbage)
float sst(float e0, float e1, float x) {
	return e0 < e1 ? smoothstep(e0, e1, x) : 1.0 - smoothstep(e1, e0, x);
}

float h31(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float vn3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h31(i), h31(i + vec3(1.0, 0.0, 0.0)), f.x), mix(h31(i + vec3(0.0, 1.0, 0.0)), h31(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
	float b = mix(mix(h31(i + vec3(0.0, 0.0, 1.0)), h31(i + vec3(1.0, 0.0, 1.0)), f.x), mix(h31(i + vec3(0.0, 1.0, 1.0)), h31(i + vec3(1.0, 1.0, 1.0)), f.x), f.y);
	return mix(a, b, f.z);
}

float billow(vec3 p) {
	return vn3(p) * 0.6 + vn3(p * 2.1 + 5.3) * 0.3 + vn3(p * 4.3 + 1.7) * 0.1;
}

void fragment() {
	float kind = prm.y;
	float seed = prm.w * 10.0;
	float a = 0.0;
	vec3 col = color.rgb;
	if (kind > 3.5) { // flat ring / disc on a quad
		vec2 q = UV * 2.0 - 1.0;
		float r = length(q);
		float ang = atan(q.y, q.x);
		float ripple = 0.8 + 0.2 * sin(ang * 7.0 + now * prm.z + prm.w * 10.0);
		if (kind < 4.5) {
			float w = clamp(prm.x, 0.02, 1.0);
			float d = (r - (1.0 - 0.5 * w)) / (0.28 * w);
			a = exp(-d * d) * ripple + 0.08 * sst(0.9, 0.3, r);
		} else {
			a = pow(max(0.0, 1.0 - r), 1.4) * ripple;
		}
	} else {
		float f = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
		float n = billow(v_obj * 2.2 + vec3(seed, -now * 0.7, seed * 0.7));
		if (prm.x < 0.0) {
			// painted fireball: gold heart, orange body, red rim; it burns out from the rim as it ages
			float body = pow(max(0.0, 1.0 - f), -prm.x) * (0.5 + 0.7 * n);
			float erode = -0.1 + 0.95 * age;
			float keep = sst(erode, erode + 0.25, body * 0.7 + n * 0.3);
			float mx = max(col.r, max(col.g, col.b));
			vec3 hot = mix(col, vec3(mx) * vec3(1.0, 0.82, 0.55), 0.6);
			col = mix(col * vec3(1.0, 0.4, 0.22), col, sst(0.08, 0.45, body));
			col = mix(col, hot, sst(0.55, 1.0, body));
			a = body * keep * 1.1;
		} else {
			float fres = pow(f, prm.x);
			float band = 0.7 + 0.3 * sin(UV.x * TAU * 3.0 + now * prm.z + UV.y * 7.0 + prm.w * 10.0);
			float edge = 1.0;
			float erode = -0.05 + 0.8 * age;
			if (kind > 1.5) { // cone / column: soft top and foot, streaks spiralling up
				edge = sst(1.0, 0.82, UV.y) * sst(0.0, 0.2, UV.y);
				band = 0.55 + 0.45 * sin(UV.x * TAU * 4.0 + UV.y * 9.0 - now * prm.z * 1.5 + prm.w * 10.0);
				band *= 0.6 + 0.6 * n;
				erode = -0.2 + 0.6 * age;
				a = (fres * 0.95 + 0.05) * band * edge * sst(erode, erode + 0.3, n);
			} else {
				// billowed shell: patches of pushed air with a soft rim, not glass; the patches thin out as it ages
				float patch = sst(erode + 0.25, erode + 0.6, n);
				a = (fres * 0.6 + 0.12) * patch * (0.6 + 0.4 * band) * 1.5;
			}
		}
	}
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float soft = clamp((-vp.z / vp.w + VERTEX.z) / 0.6, 0.0, 1.0);
	ALBEDO = col * a * color.a * soft;
}
