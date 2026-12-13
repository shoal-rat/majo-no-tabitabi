// tools/map/bake.gd: paints one tile of the map from the baked world. One output pixel = tile.w metres.
// Soft relief lit from the north-west, painted ground patches, cliffs as darker bands with a light lip, water by depth
// with broad pale shallows along every shore, cream roads with a faint dark edge, forests as puffy clumps (lighter
// tops, darker rims and creases, a shadow to the south-east), ground cover tints (fields, heather, flowers),
// buildings from the straight-down render with an ink outline and a drop shadow.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D data_tex : filter_linear, repeat_disable;     // r ground height (m), g path distance, b river distance, a wall shade
uniform sampler2D wood_tex : filter_linear, repeat_disable;     // forest floor under established crowns
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable; // rgb fbm at three periods, a ridged veins
uniform sampler2D canopy_tex : filter_linear, repeat_disable;   // trees: rgb = Σ leaf tint · w, a = Σ w
uniform sampler2D cover_tex : filter_linear, repeat_disable;    // ground cover: rgb = Σ tint · w, a = Σ w
uniform sampler2D near_tex : filter_linear, repeat_disable;     // the land mask blurred (~50 m): nearness to land
uniform sampler2D static_tex : filter_linear, repeat_disable;   // buildings straight down (premultiplied, a = cover)
uniform vec4 tile = vec4(-2560.0, -2560.0, 5120.0, 2.5);       // x0, z0, size (m), metres per pixel
uniform vec4 static_rect = vec4(-2560.0, -2560.0, 5120.0, 0.0); // x0, z0, size (m)
uniform bool has_static = false;
uniform float half_ext = 2560.0;
uniform vec4 snow_zone = vec4(0.0, 0.0, 1.0, 1e6); // centre, radius, snow line (m)

const vec3 SUN = vec3(-0.55, 0.72, -0.42);
const float PUFF = 26.0;       // forest puff cell (m): big lumps; small ones at PUFF * 0.4 on top

vec2 wuv(vec2 p) { return (p + half_ext) / (2.0 * half_ext); }
float hgt(vec2 p) { return texture(data_tex, wuv(p)).r; }
vec4 nz(vec2 p, float period) { return texture(noise_tex, p / period); }
vec4 can(vec2 p) { return texture(canopy_tex, wuv(p)); }

vec2 grad(vec2 p, float e) {
	return vec2(hgt(p + vec2(e, 0.0)) - hgt(p - vec2(e, 0.0)), hgt(p + vec2(0.0, e)) - hgt(p - vec2(0.0, e))) / (2.0 * e);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// Puffs: one soft dome per jittered cell, the highest wins. xyz = the dome's normal-ish slope (dx, dz) and its height
// (0 at a rim, 1 at a top): the cloud-like tops of a forest, with creases where two puffs meet.
vec3 puffs(vec2 p, float cell) {
	vec2 g = floor(p / cell);
	vec2 f = p / cell - g;
	float best = 0.0;
	vec2 slope = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j));
			vec2 c = o + 0.1 + 0.8 * hash22(g + o);
			float r = 0.55 + 0.5 * hash12(g + o + 17.0);
			vec2 q = (f - c) / r;
			float d2 = dot(q, q);
			if (d2 < 1.0) {
				float hh = sqrt(1.0 - d2) * r;
				if (hh > best) {
					best = hh;
					slope = -q / max(sqrt(1.0 - d2), 0.12);
				}
			}
		}
	}
	return vec3(slope, best);
}

vec3 to_srgb(vec3 c) { return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)); }
float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
vec3 sat(vec3 c, float k) { return mix(vec3(luma(c)), c, k); }

void fragment() {
	vec2 p = tile.xy + UV * tile.z;
	float mpp = tile.w;
	vec4 d = texture(data_tex, wuv(p));
	float h = d.r;
	vec3 L = normalize(SUN);
	// relief: a fine gradient and a broad one (soft painted forms)
	float e = max(2.0, mpp);
	vec2 g = grad(p, e);
	vec2 gb = grad(p, max(16.0, 3.0 * mpp));
	float slope = length(g);
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	vec3 nb = normalize(vec3(-gb.x * 1.4, 1.0, -gb.y * 1.4));
	float lit = mix(dot(n, L), dot(nb, L), 0.7) - L.y;     // 0 on flat ground, + facing the light
	vec4 n1 = nz(p, 1300.0);
	vec4 n2 = nz(p, 380.0);
	vec4 n3 = nz(p, 110.0);
	vec4 n4 = nz(p, 26.0);

	// ---- land -----------------------------------------------------------------------------------------------
	vec3 meadow = vec3(0.545, 0.605, 0.330);
	vec3 olive = vec3(0.470, 0.545, 0.290);
	vec3 upland = vec3(0.545, 0.555, 0.375);
	vec3 rock = vec3(0.800, 0.770, 0.680);
	vec3 snow = vec3(0.940, 0.955, 0.950);
	float hv = h + (n1.r - 0.5) * 50.0 + (n2.g - 0.5) * 20.0;
	vec3 land = mix(meadow, olive, smoothstep(8.0, 70.0, hv));
	land = mix(land, upland, smoothstep(115.0, 190.0, hv));
	// painted patches, lighter and darker, in broad soft shapes
	float blot = (n1.g - 0.5) * 1.4 + (n2.r - 0.5) * 0.9 + (n3.g - 0.5) * 0.25;
	land = mix(land, land * vec3(1.07, 1.06, 0.99) + vec3(0.025, 0.025, 0.005), smoothstep(0.1, 0.5, blot));
	land = mix(land, land * vec3(0.88, 0.92, 0.92), smoothstep(-0.1, -0.5, blot));
	// forest floor (mostly under the canopy)
	float wood = texture(wood_tex, wuv(p)).r;
	land = mix(land, land * vec3(0.82, 0.88, 0.82), wood * 0.5);
	// ground cover: fields, heather, lavender, flowers
	vec4 cv = texture(cover_tex, wuv(p));
	if (cv.a > 0.02) {
		vec3 tint = sat(to_srgb(cv.rgb / cv.a), 1.05) * 0.96;
		float k = smoothstep(0.25, 1.6, cv.a) * 0.55;
		tint *= 0.93 + 0.14 * n4.r;
		land = mix(land, tint, k);
	}
	// The table is a warm plateau even though it rises above the alpine snow line.
	float alpine = 1.0 - smoothstep(snow_zone.z * 0.8, snow_zone.z, distance(p, snow_zone.xy));
	float rocky = smoothstep(0.7, 1.25, slope + (n3.b - 0.5) * 0.3) * 0.8 + smoothstep(220.0, 275.0, hv) * 0.75 * alpine;
	land = mix(land, mix(rock, rock * vec3(0.92, 0.91, 0.88), n3.r), clamp(rocky, 0.0, 1.0));
	float high = h - snow_zone.w + (n2.b - 0.5) * 40.0;
	float snowy = alpine * smoothstep(-19.0, 32.0, high) * (1.0 - smoothstep(1.0, 4.7, slope));
	snowy = max(snowy, alpine * smoothstep(45.0, 422.0, high) * 0.71);
	land = mix(land, snow, snowy);
	// soft hillshade: low contrast, warm light, cool shade
	float lt = clamp(lit, -0.55, 0.35);
	land *= 1.0 + lt * mix(0.5, 0.3, clamp(rocky + snowy, 0.0, 1.0));
	land = mix(land, land * vec3(0.93, 0.96, 1.06), clamp(-lit * 2.0, 0.0, 1.0) * 0.45);
	// cliffs: steep faces darker, a light lip along the top, a darker foot
	float cliff = smoothstep(1.0, 1.75, slope);
	vec2 up = slope > 0.001 ? g / slope : vec2(0.0);
	float w_c = max(2.0, 1.2 * mpp);
	float below = smoothstep(1.0, 1.75, length(grad(p - up * w_c, e)));
	float above = smoothstep(1.0, 1.75, length(grad(p + up * w_c, e)));
	land = mix(land, land * vec3(0.70, 0.70, 0.66), cliff * 0.7);
	land = mix(land, land * 1.18 + vec3(0.05, 0.05, 0.03), below * (1.0 - cliff) * 0.8);
	land = mix(land, land * 0.84, above * (1.0 - cliff) * 0.45);
	land *= 1.0 - d.a * 0.22;                                // the bake's shade beside walls

	// ---- water ----------------------------------------------------------------------------------------------
	float depth = -h;
	float near = texture(near_tex, wuv(p)).r;                  // ~0.5 on the shore, ~0 a hundred metres out
	float shore = abs(h) / max(slope, 0.025);                  // metres to the shoreline, first order
	vec3 w_sh = vec3(0.46, 0.79, 0.76);
	vec3 w_mid = vec3(0.25, 0.63, 0.69);
	vec3 w_deep = vec3(0.17, 0.50, 0.63);
	vec3 w_open = vec3(0.145, 0.43, 0.575);
	float dv = depth + (n2.r - 0.5) * 2.0;
	vec3 water = mix(w_sh, w_mid, smoothstep(0.3, 3.0, dv));
	water = mix(water, w_deep, smoothstep(3.0, 9.0, dv));
	water = mix(water, w_open, smoothstep(10.0, 16.0, dv));
	water = mix(water, w_mid, smoothstep(0.02, 0.32, near) * 0.75);          // broad shallows near land
	water = mix(water, w_sh, smoothstep(0.18, 0.45, near) * 0.6);
	water *= 1.0 + clamp(lit, -0.3, 0.3) * 0.15 * (1.0 - smoothstep(4.0, 9.0, depth));
	water *= 0.985 + 0.03 * n3.r;
	float band = 1.0 - smoothstep(0.0, max(4.0, 2.4 * mpp), shore);
	water = mix(water, vec3(0.64, 0.88, 0.83), band * 0.55);
	float foam = 1.0 - smoothstep(0.0, max(1.2, 1.0 * mpp), shore);
	water = mix(water, vec3(0.88, 0.96, 0.91), foam * 0.45);

	// ---- shore: sand on gentle slopes, a darker rim elsewhere -----------------------------------------------------
	float on_shore = (1.0 - smoothstep(0.0, max(2.5, 1.6 * mpp), shore)) * step(0.0, h);
	float sandy = (1.0 - smoothstep(0.22, 0.5, slope)) * (1.0 - smoothstep(0.5, 1.6, h));
	land = mix(land, vec3(0.86, 0.82, 0.64), sandy * 0.8);
	land = mix(land, land * 0.76, on_shore * (1.0 - sandy) * 0.55);

	// land / water edge, antialiased over about a pixel
	float aa = max(slope * mpp, 0.02);
	float is_land = smoothstep(-0.5 * aa, 0.5 * aa, h);
	vec3 col = mix(water, land, is_land);

	// ---- roads: cream with a faint dark edge, a few pixels wide at every level --------------------------------------
	float pd = d.g;
	float rw = max(1.5, 1.2 * mpp);
	float re = rw + max(0.8, 0.8 * mpp);
	float road = 1.0 - smoothstep(rw - 0.5 * mpp, rw + 0.5 * mpp, pd);
	float redge = (1.0 - smoothstep(re - 0.5 * mpp, re + 0.5 * mpp, pd)) * (1.0 - road);
	float on_land = smoothstep(-0.2, 0.3, h);
	col = mix(col, col * vec3(0.58, 0.58, 0.46), redge * 0.5 * on_land);
	col = mix(col, vec3(0.925, 0.885, 0.745), road * 0.95 * on_land);

	// ---- forest: puffy clumps -----------------------------------------------------------------------------------
	vec4 c0 = can(p);
	// the leaf colour of the neighbourhood (a 12 m spread), pulled toward the map's greens
	float sp = 12.0;
	vec4 cs = c0 + can(p + vec2(sp, 0.0)) + can(p - vec2(sp, 0.0)) + can(p + vec2(0.0, sp)) + can(p - vec2(0.0, sp));
	vec3 leaf = cs.a > 0.01 ? to_srgb(cs.rgb / cs.a) : vec3(0.45, 0.58, 0.30);
	leaf = mix(vec3(0.34, 0.47, 0.235), sat(leaf, 0.75), 0.45);
	float dens = c0.a;
	vec3 pf = puffs(p, PUFF);
	vec3 pq = puffs(p + 7.3, PUFF * 0.4);
	leaf *= 0.95 + 0.1 * hash12(floor(p / PUFF) + 3.0);        // lump to lump, a little
	float inner = smoothstep(0.7, 1.6, dens);                  // inside a forest the puffs shape the edge
	float F = smoothstep(0.3, 0.55, dens + (pf.z - 0.45) * 0.45 * inner + (n3.b - 0.5) * 0.12);
	// shadow cast to the south-east, on the ground beside the clumps
	vec2 so = vec2(1.0, 0.85) * max(3.5, 1.6 * mpp);
	float Fs = smoothstep(0.3, 0.55, can(p - so).a);
	col = mix(col, col * vec3(0.66, 0.70, 0.71), Fs * (1.0 - F) * 0.5 * is_land);
	if (F > 0.001) {
		// lone trees: their own dome; inside forests: the puffs
		float ce = max(1.5, 0.8 * mpp);
		vec2 dg = vec2(can(p + vec2(ce, 0.0)).a - can(p - vec2(ce, 0.0)).a, can(p + vec2(0.0, ce)).a - can(p - vec2(0.0, ce)).a) / (2.0 * ce);
		vec2 sl = mix(dg * 5.0, pf.xy * 0.75 + pq.xy * 0.3, inner);
		vec3 cn = normalize(vec3(-sl.x, 1.0, -sl.y));
		float cl = dot(cn, L) - L.y;
		vec3 fc = leaf * (1.0 + clamp(cl, -0.6, 0.5) * 0.62);
		fc += vec3(0.045, 0.055, 0.015) * smoothstep(0.12, 0.42, cl);        // sunlit tops
		float crease = mix(1.0, smoothstep(0.0, 0.3, pf.z), inner);
		fc *= 0.86 + 0.14 * crease;                                       // darker where lumps meet
		float rim = 1.0 - smoothstep(0.3, 0.75, F);
		fc *= 1.0 - 0.22 * rim;                                           // darker rims
		fc *= 0.96 + 0.08 * n4.g;
		col = mix(col, fc, smoothstep(0.0, 0.45, F));
		float edge = 1.0 - smoothstep(0.0, 0.3, abs(F - 0.4) * 2.0);
		col = mix(col, col * vec3(0.64, 0.70, 0.60), edge * 0.3);
	}

	// ---- buildings ------------------------------------------------------------------------------------------------
	if (has_static) {
		vec2 suv = (p - static_rect.xy) / static_rect.z;
		float spx = mpp / static_rect.z;
		vec4 s = texture(static_tex, suv);
		vec2 dso = vec2(1.0, 0.85) * max(1.6, 1.3 * mpp) / static_rect.z;
		float sh = texture(static_tex, suv - dso).a;
		col = mix(col, col * vec3(0.60, 0.63, 0.67), sh * (1.0 - s.a) * 0.55);
		float amin = min(min(texture(static_tex, suv + vec2(spx, 0.0)).a, texture(static_tex, suv - vec2(spx, 0.0)).a),
			min(texture(static_tex, suv + vec2(0.0, spx)).a, texture(static_tex, suv - vec2(0.0, spx)).a));
		if (s.a > 0.002) {
			vec3 b = sat(s.rgb / s.a, 1.08);
			b = b * 0.9 + 0.07;
			col = mix(col, b, s.a);
		}
		float ink = clamp(s.a - amin, 0.0, 1.0);
		col = mix(col, col * vec3(0.45, 0.43, 0.40), ink * 0.65);
	}

	// ---- paint grain, the overall softness ------------------------------------------------------------------------
	col *= 0.98 + 0.04 * n4.b;
	col = sat(col, 0.95);
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), 1.0);
}
