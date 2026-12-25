// The map as she draws it (docs/systems/ui.md "Map"): one pass over the whole window. TEXTURE is the baked aerial
// painting of the part in view (menu/map_bake.gd, drawn into a viewport of the same size); this turns it into a sheet
// of her sketchbook: thin watercolour on paper, sepia outlines and hatching of a constant width in the hand, coast lines,
// a pencil grid, folds. Where she has not been yet the sheet is bare: a pencil coast and the grid, and the wash has
// dried darker along its edge. Lengths: u (design units) and m (world metres).
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D relief : filter_linear, repeat_disable, hint_default_black;          // r ground height (m), g footpath distance (m, cap 30)
uniform sampler2D closed : filter_linear, repeat_disable, hint_default_black;          // 80 × 80 cells over the baked square: 1 = not explored
uniform sampler2D pigment : filter_linear_mipmap, repeat_enable;   // r blooms, g grains, b wobble
uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform vec2 win = vec2(794.0, 460.0);      // the window (u)
uniform vec2 corner;                        // m at the window's top left
uniform float mpu = 6.67;                   // m per u
uniform float grid = 500.0;                 // m between the pencil lines
uniform bool fine = true;                   // off on phones: no brush filter, no hatching, no wide sea wash
uniform bool ground = true;                 // a relief texture is there

const float HALF = 2560.0;
const vec3 PAPER = vec3(0.972, 0.922, 0.808);
const vec3 SEPIA = vec3(0.225, 0.135, 0.085);
const vec3 PENCIL = vec3(0.40, 0.335, 0.29);
const vec3 SEA = vec3(0.37, 0.64, 0.77);

float lum(vec3 c) {
	return dot(c, vec3(0.3, 0.59, 0.11));
}

vec2 land(vec2 w) {
	return ground ? texture(relief, w / (2.0 * HALF) + 0.5).rg : vec2(4.0, 30.0);
}

// the pigment tile lies on the map but keeps its size in the hand: two octaves, blended by the zoom
vec3 tile(vec2 w, float size) {
	float lg = log2(1.0 / mpu);
	float o = floor(lg);
	vec2 q = w * exp2(o) / size;
	return mix(texture(pigment, q).rgb, texture(pigment, q * 2.0 + 0.37).rgb, lg - o);
}

// pen strokes 3 u apart that lie on the map in the same way
float hatch(vec2 w, vec2 n, float shake, float weight, float aa) {
	float lg = log2(1.0 / mpu);
	float o = floor(lg);
	float k = lg - o;
	float s = dot(w, n) * exp2(o) / 3.1 + shake;
	float d0 = abs(fract(s) - 0.5) * 3.1 * exp2(k);
	float d1 = abs(fract(s * 2.0) - 0.5) * 3.1 * exp2(k - 1.0);
	float a = 1.0 - smoothstep(weight - aa, weight + aa, d0);
	float b = 1.0 - smoothstep(weight - aa, weight + aa, d1);
	return mix(a, b, smoothstep(0.35, 0.95, k));
}

float pen(float d, float w, float aa) {
	return 1.0 - smoothstep(w * 0.5 - aa, w * 0.5 + aa, d);
}

void fragment() {
	vec2 u = UV * win;
	vec2 w = corner + u * mpu;
	float aa = max(fwidth(u.x), 0.2) * 0.75;
	vec2 e = 1.0 / win;
	vec3 n = tile(w, 430.0);
	vec3 n2 = tile(w.yx + vec2(911.0, 377.0), 430.0);
	vec2 shake = (vec2(n.b, n2.b) - 0.5) * 5.6;          // the hand is no plotter: about ±1 u
	vec2 uv = UV + shake * e;
	vec2 sw = w + shake * mpu;

	// ---- what has been painted so far, its edge torn by the grain of the paper
	vec2 c = 1.0 / vec2(textureSize(closed, 0));
	vec2 cu = w / (2.0 * HALF) + 0.5;
	float v = texture(closed, cu).r * 0.28;
	for (int i = 0; i < 4; i++) {
		vec2 d = vec2(i % 2 == 0 ? 0.75 : -0.75, i < 2 ? 0.75 : -0.75);
		v += texture(closed, cu + d * c).r * 0.18;
	}
	v += (n.r - 0.5) * 0.62 + (n2.g - 0.5) * 0.20;
	float open = 1.0 - smoothstep(0.455, 0.495, v);
	float edge = smoothstep(0.27, 0.46, v) * open;       // the pigment gathers where the wash stopped

	// ---- the lie of the land
	vec2 hp = land(sw);
	float h = hp.x;
	float gs = max(mpu * 1.6, 3.0);
	vec2 sl = vec2(land(sw + vec2(gs, 0.0)).x - land(sw - vec2(gs, 0.0)).x, land(sw + vec2(0.0, gs)).x - land(sw - vec2(0.0, gs)).x) / (2.0 * gs);
	float per_u = max(length(sl) * mpu, 0.03);           // m of height per u on the sheet
	float dry = smoothstep(-0.8, 0.3, h);

	// ---- the aerial painting laid in with a broad brush (the calmest quarter round the point wins)
	vec3 p;
	if (fine) {
		vec3 sum = vec3(0.0);
		float all = 0.0;
		for (int k = 0; k < 4; k++) {
			vec2 d = vec2(k % 2 == 0 ? 1.0 : -1.0, k < 2 ? 1.0 : -1.0);
			vec3 m = vec3(0.0);
			vec3 s = vec3(0.0);
			for (int j = 0; j < 4; j++) {
				vec3 t = texture(TEXTURE, uv + d * vec2(j % 2 == 0 ? 0.3 : 1.35, j < 2 ? 0.3 : 1.35) * e).rgb;
				m += t;
				s += t * t;
			}
			m *= 0.25;
			s = abs(s * 0.25 - m * m);
			float q = 1.0 / (0.0006 + s.r + s.g + s.b);
			q *= q;
			sum += m * q;
			all += q;
		}
		p = sum / all;
	} else {
		p = texture(TEXTURE, uv).rgb;
	}
	float l = lum(p);
	float o = 0.55;
	vec2 sobel = vec2(lum(texture(TEXTURE, uv + vec2(o, o) * e).rgb) - lum(texture(TEXTURE, uv - vec2(o, o) * e).rgb),
		lum(texture(TEXTURE, uv + vec2(-o, o) * e).rgb) - lum(texture(TEXTURE, uv - vec2(-o, o) * e).rgb));

	// ---- the sheet
	vec3 sheet = PAPER * texture(paper, w * exp2(floor(log2(1.0 / mpu))) / 340.0).rgb;
	sheet *= 1.0 - 0.05 * smoothstep(0.55, 0.95, n2.r);

	// ---- watercolour
	float top = max(max(p.r, p.g), max(p.b, 0.05));
	vec3 pig = pow(p / top, vec3(1.25));
	float dens = clamp(0.56 + 0.75 * (0.46 - l) + 0.72 * (n.r - 0.5) + 0.34 * (n.g - 0.5), 0.2, 0.97);
	// blooms lean to blue where the water stood, to ochre where it dried first
	pig *= mix(vec3(0.94, 1.0, 1.05), vec3(1.05, 0.985, 0.88), smoothstep(0.2, 0.8, n2.r));
	vec3 ground_c = sheet * min(mix(vec3(1.0), pig, dens) * mix(1.0, 0.60 + 0.80 * l, 0.62), vec3(1.0));
	float near = 0.0;
	if (fine && dry < 1.0) {
		for (int i = 0; i < 10; i++) {
			float a = float(i) * 2.399963 + n.b;
			near += smoothstep(-16.5, -3.0, land(sw + vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / 10.0) * 330.0).x) * 0.1;
		}
	} else {
		near = smoothstep(-16.0, -2.0, h) * 0.5;
	}
	float deep = smoothstep(0.0, 0.42, near + (n.r - 0.5) * 0.22);
	float sd = clamp(mix(0.13, 0.62, deep) + 0.42 * (n.r - 0.5) * (0.35 + deep) + 0.20 * (n.g - 0.5), 0.0, 0.95);
	vec3 sea_c = sheet * mix(vec3(1.0), mix(SEA, vec3(0.36, 0.74, 0.76), deep), sd);
	vec3 painted = mix(sea_c, ground_c, dry);
	painted *= 1.0 - edge * vec3(0.10, 0.13, 0.19) * (0.7 + n.g * 0.6);

	// ---- bare paper: the island a tone darker than the sea around it
	vec3 bare = sheet * mix(vec3(1.0), vec3(0.965, 0.945, 0.905), dry);

	vec3 col = mix(bare, painted, open);

	// ---- pencil: the grid everywhere, the coast she has only heard of
	vec2 gd = abs(fract((w + shake * mpu * 0.3) / grid + 0.5) - 0.5) * grid / mpu;
	float line = max(pen(gd.x, 0.7, aa), pen(gd.y, 0.7, aa)) * 0.17 * (0.6 + 0.8 * n.g);
	float coast = abs(h + 0.3) / per_u;
	line = max(line, pen(coast, 1.05, aa) * smoothstep(0.40, 0.52, n2.g + 0.14) * 0.55 * (1.0 - open));
	col = mix(col, PENCIL, line);

	// ---- ink
	float ink = 0.0;
	if (ground) {
		float hand = 0.75 + 1.1 * (n2.b - 0.5) + 0.4 * (n.g - 0.5);
		ink = pen(coast, 1.25 * hand + 0.25, aa) * 0.9;
		ink = max(ink, pen(abs(h + 3.6) / per_u, 0.7, aa) * 0.42 * (1.0 - dry));
		ink = max(ink, pen(abs(h + 8.8) / per_u, 0.6, aa) * 0.24 * (1.0 - dry));
		if (fine) {
			float shade = dot(sl, vec2(-0.72, -0.69));
			float strokes = hatch(sw, vec2(0.80, 0.60), n.b * 0.9, 0.34, aa) * smoothstep(0.22, 0.62, shade);
			strokes = max(strokes, hatch(sw, vec2(0.28, 0.96), n2.b * 0.9, 0.30, aa) * smoothstep(0.62, 1.05, shade));
			ink = max(ink, strokes * 0.44 * dry);
		}
	}
	float form = smoothstep(0.075, 0.30, length(sobel)) * dry;
	ink = max(ink, form * mix(0.38, 0.72, smoothstep(9.0, 2.0, mpu)));
	col = mix(col, SEPIA, clamp(ink * open * (0.80 + 0.5 * (n.g - 0.5)), 0.0, 1.0));

	// ---- folds: the sheet has been in a pocket
	vec2 f = vec2(w.x + 850.0, w.y + 1000.0) / vec2(1700.0, 1000.0);
	vec2 fd = (fract(f + 0.5) - 0.5) * vec2(1700.0, 1000.0) / mpu;
	vec2 side = vec2(mod(floor(f.x + 0.5), 2.0), mod(floor(f.y + 0.5), 2.0)) * 2.0 - 1.0;
	vec2 slope = exp(-abs(fd) / 13.0) * sign(fd) * side;
	vec2 ridge = exp(-abs(fd) * 1.7);
	col *= 1.0 + 0.022 * (slope.x + slope.y) - 0.05 * (ridge.x + ridge.y);

	// ---- the margin: a neat line with the ground measured off along it, bare paper round it, the edge cut by hand
	vec2 q = min(u, win - u);
	float rim = min(q.x, q.y);
	float at = q.x < q.y ? w.y : w.x;
	col = mix(sheet, col, smoothstep(10.4 - aa, 10.4 + aa, rim));
	float block = step(0.5, fract(at / grid)) * step(6.0, max(q.x, q.y));
	float rule = max(pen(abs(rim - 5.4 - shake.x * 0.12), 1.15, aa), pen(abs(rim - 10.4 - shake.y * 0.12), 0.8, aa));
	rule *= step(4.4, min(q.x, q.y));
	rule = max(rule, block * smoothstep(6.4 - aa, 6.4 + aa, rim) * (1.0 - smoothstep(9.3 - aa, 9.3 + aa, rim)) * 0.86);
	col = mix(col, SEPIA, rule * (0.86 + 0.4 * (n.g - 0.5)));
	col *= mix(vec3(0.90, 0.845, 0.765), vec3(1.0), smoothstep(-8.0, 40.0, rim + (n.r - 0.5) * 30.0));
	COLOR = vec4(col, smoothstep(0.0, aa * 1.4, rim - 0.5 - 1.7 * n2.b));
}
