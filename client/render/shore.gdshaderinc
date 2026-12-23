// The sea's edge, shared by the water (render/water.gdshader) and the ground it runs over (render/terrain.gdshader): where
// each wave stands at a time, how much foam it carries and how far up the sand its film reaches. Both sides ask the same
// question of the same place, so the foam runs from the water onto the beach and back without a seam.
//   s      metres to seaward of the still waterline (negative: up the beach)
//   slope  the beach's slope there (mv_beach): a steep foot is washed by height, a flat beach by metres
//   power  1 on the open coast, 0 on rivers and lakes
const float MV_SURF_PERIOD = 7.0;      // s from one wave to the next
const float MV_SURF_OUT = 15.0;        // m off the waterline where a wave first shows
const float MV_SURF_IN = 1.75;         // periods it takes to come in
const float MV_SURF_WASH = 1.15;       // periods it runs up and slides back
const float MV_SURF_RISE = 0.40;       // m above the still water the highest waves reach

// The beach from the world's height field, 3 m to each side (e = 3 m in its uv): xy the way out to sea, z the slope, w
// the ground's height with its small bumps taken out.
vec4 mv_beach_bed(sampler2D field, vec2 uv, float e) {
	vec4 h = vec4(textureLod(field, uv - vec2(e, 0.0), 0.0).r, textureLod(field, uv + vec2(e, 0.0), 0.0).r,
		textureLod(field, uv - vec2(0.0, e), 0.0).r, textureLod(field, uv + vec2(0.0, e), 0.0).r);
	vec2 d = vec2(h.x - h.y, h.z - h.w);
	float l = length(d);
	return vec4(d / max(l, 1e-3), clamp(l / 6.0, 0.08, 2.0), dot(h, vec4(0.25)));
}
vec3 mv_beach(sampler2D field, vec2 uv, float e) { return mv_beach_bed(field, uv, e).xyz; }

// Foam of a cover, laid as lace: the walls of its bubbles stand first and the holes close as it thickens (tile =
// systems/water/sea_tiles.png, layer 1). dx, dy = a pixel's step on the ground, foot = metres it covers there: farther off
// the lace is drawn wider, so its holes keep their size on the screen up to where its share of white is enough.
// x the foam's alpha, y how high it is heaped, 0..1 (mv_foam_tone)
vec2 mv_lace(sampler2DArray tile, vec2 q, float cover, vec2 dx, vec2 dy, float foot) {
	float l = clamp(log2(max(foot / 0.014, 1.0)), 0.0, 2.999), k = 1.0 / (1.9 * exp2(floor(l)));
	vec4 a = textureGrad(tile, vec3(q * k + 0.21, 1.0), dx * k, dy * k);
	a = mix(a, textureGrad(tile, vec3(q * k * 0.5 + 0.21, 1.0), dx * k * 0.5, dy * k * 0.5), smoothstep(0.5, 1.0, fract(l)));
	float web = a.r * 0.72 + a.g * 0.28, w = max(mix(0.10, 0.40, smoothstep(0.10, 0.30, foot)), 0.75 * fwidth(web));
	float f = smoothstep(1.0 - cover - w, 1.0 - cover + w, web) * smoothstep(0.02, 0.20, cover);
	return vec2(f, clamp(cover * 1.1 + (web - 0.62) * 0.7 + (a.b - 0.5) * 0.5 - 0.12, 0.0, 1.0));
}

// thin foam lets the water's blue through, a heap of bubbles is white
vec3 mv_foam_tone(float heap) { return mix(vec3(0.62, 0.90, 0.98), vec3(1.42, 1.46, 1.46), smoothstep(0.05, 0.85, heap)); }

// The surf at a place. x foam cover 0..1 (mv_lace thins it), y the sheet of water over the sand 0..1, z the wave's hump
// 0..1, w how far (m) the foam here has been carried out to sea (its lace moves with it); lip: x the front's edge, a pixel
// wide, y the hump's slope to seaward. px = metres a pixel covers in s: a far line keeps its breadth
vec4 mv_surf(sampler2D n, vec2 xz, float s, float slope, float t, float power, float px, out vec2 lip) {
	vec4 o = vec4(0.0);
	lip = vec2(0.0);
	if (s > MV_SURF_OUT + 4.0 || power < 0.02) return o;
	vec4 wide = textureLod(n, xz / 210.0 + 0.37, 0.0);
	float run = power * min(3.0, MV_SURF_RISE / slope) * (0.50 + 0.80 * wide.b);
	float u = t / MV_SURF_PERIOD + wide.r * 2.6 + wide.g * 0.8;     // the line reaches one stretch of beach after another
	float k = floor(u), f = u - k, lod = log2(max(px * 20.0, 1.0));   // 27 m over 256 texels
	for (int i = 0; i < 3; i++) {
		float age = f + float(i), id = fract((k - float(i)) * 0.618034);
		vec4 w = textureLod(n, xz / 27.0 + vec2(id, id * 1.7), lod);
		float ragged = (w.g - 0.5) * 1.3 + (w.r - 0.5) * 0.5;
		float x, on, tail;
		if (age < MV_SURF_IN) {
			float q = age / MV_SURF_IN;
			x = MV_SURF_OUT * (1.0 - q) * (1.0 - 0.58 * q);
			on = smoothstep(0.06, 0.62, q) * smoothstep(0.30, 0.52, w.b * 0.6 + w.r * 0.4 + 0.22 * q);
			tail = mix(0.35, 0.95, q);
		} else {
			float q = (age - MV_SURF_IN) / MV_SURF_WASH;
			if (q >= 1.0) continue;
			x = -run * 4.0 * q * (1.0 - q);
			on = 1.0 - smoothstep(0.30, 0.92, q);
			tail = mix(0.95, 1.7, q);
			o.y = max(o.y, smoothstep(-0.02, 0.06 + px, s - x + ragged * min(run, 1.0)) * (1.0 - smoothstep(0.80, 1.0, q)));
			// the line of froth left where the sheet turned
			float mark = smoothstep(0.42, 0.55, q) * (1.0 - smoothstep(0.70, 1.0, q)) * (1.0 - smoothstep(0.0, 0.07 + px * 1.5, abs(s + run + ragged * min(run, 1.0) - 0.04)));
			if (mark * 0.5 > o.x * lip.x) { o.x = 0.80; lip.x = mark * 0.65; o.w = 0.0; }
		}
		float d = s - x + ragged * mix(min(run, 1.0), 2.4, clamp(x / 8.0, 0.0, 1.0));
		float c = exp(-max(d, 0.0) / max(tail * (0.45 + 0.55 * power), px * 1.3)) * on, edge = smoothstep(-px, px + 0.02, d);
		if (c * edge > o.x * lip.x) { o.x = c; o.w = x; lip.x = edge; }
		float hump = exp(-(d - 0.3) * (d - 0.3) * 1.6) * on * step(0.0, x);
		if (hump > o.z) { o.z = hump; lip.y = -3.2 * (d - 0.3) * hump; }
	}
	o.x *= smoothstep(0.0, 0.25, power);
	return o;
}

// The ground beside the water: dark where the waves keep it wet, a clear sheet sliding over it. h = metres above the still
// water, beach = mv_beach there, eye = the view ray, nw = the ground's normal; c = its colour. Returns the sky in the wet
// ground, to be added as light; froth = the foam on it: x cover, y the front's edge, zw where its lace lies.
vec3 mv_shore_ground(sampler2D n, vec2 xz, float h, vec3 beach, float t, float power, float dist, vec3 eye, vec3 nw, inout vec3 c, out vec4 froth) {
	float rise = mix(0.07, MV_SURF_RISE, power), px = dist * 0.0011;
	float ragged = textureLod(n, xz / 6.3, 0.0).g - 0.5;
	float wet = 1.0 - smoothstep(rise * 0.85, rise * 1.35 + 0.05, h + ragged * mix(0.14, 0.21, power));
	froth = vec4(0.0);
	if (wet <= 0.0) return vec3(0.0);
	float s = -h / beach.z;
	vec2 lip;
	vec4 surf = mv_surf(n, xz, s, beach.z, t, power, clamp(fwidth(s) * 0.7, px, 0.6), lip);
	float under = smoothstep(-0.14, 0.0, h);         // the wet tone goes a hand under the line, then the water's own colour
	float sheet = surf.y * under, dry = 1.0 - smoothstep(0.0, 0.06, -h);    // the water fades in over the same 6 cm
	c *= mix(vec3(1.0), vec3(0.62, 0.59, 0.60), wet * under);
	c = mix(c, c * vec3(0.80, 0.96, 0.98), sheet);
	float f = pow(1.0 - clamp(dot(-eye, nw), 0.0, 1.0), 3.0);
	// on rock the wave leaves threads, on sand its whole lace
	froth = vec4(surf.x * mix(1.0, 0.42, smoothstep(0.45, 1.1, beach.z)), lip.x * (1.0 - smoothstep(0.045, 0.10, -h)), xz - beach.xy * surf.w);
	return mix(mv_hor, mv_zen, 0.35) * f * vec3(0.80, 0.96, 1.0) * (0.16 * wet * power + 0.34 * sheet) * (1.0 - smoothstep(0.35, 0.9, beach.z)) * dry;
}

// The ray a flooded rice bed mirrors, off a hand of still water with the wind's cat's paws wandering over it (the same as
// the water terraces', render/paddy.gdshader). px = m a pixel covers
vec3 mv_paddy_ray(sampler2D n, vec2 p, vec3 eye, float px) {
	vec2 blow = mv_wind.xy * mv_wind.w;
	float paw = smoothstep(0.50, 0.74, textureLod(n, p * 0.0062 - blow * 0.011, 0.0).r) * clamp(0.35 + mv_wind.z * 0.6, 0.0, 1.0);
	vec2 g = textureLod(n, p * 0.31 - blow * 0.10, log2(max(px * 79.0, 1.0))).rg + textureLod(n, p.yx * 0.83 + mv_wind.w * 0.05, log2(max(px * 212.0, 1.0))).gr - 1.0;
	g *= mix(0.012, 0.115, paw) * (1.0 - smoothstep(0.10, 0.9, px)) + mv_weather.x * 0.05;
	vec3 R = reflect(eye, normalize(vec3(-g.x, 1.0, -g.y)));
	R.y = sqrt(R.y * R.y + 0.0016);
	return normalize(R);
}

// A flooded rice bed: level whatever the ground does. Where the ground leans it lies in terraces, each step held by an
// earth bund along the contour. eye = the view ray, up = the ground's normal, rows = the rice in its rows 0..1, sky = the
// sky along mv_paddy_ray; c takes the bed's colour. Returns the sky the water mirrors, to be added as light, and in w the
// bund.
const float MV_TERRACE = 0.34;         // m from one step to the next
vec4 mv_paddy(sampler2D n, vec3 wp, vec3 eye, vec3 up, float rows, float px, vec3 sky, inout vec3 c) {
	float lean = length(up.xz) / max(up.y, 0.2);
	vec4 broad = textureLod(n, wp.xz * 0.021, 0.0);
	float st = wp.y / MV_TERRACE + textureLod(n, wp.xz / 61.0, 2.0).r * 1.3;           // the bunds wander a little off the contour
	float bund = min(fract(st), 1.0 - fract(st)) * MV_TERRACE / max(lean, 0.004);      // m from the bund's ridge
	bund = (1.0 - smoothstep(0.15, 0.24 + px, bund)) * smoothstep(0.012, 0.030, lean) * (1.0 - smoothstep(0.5, 2.0, px) * 0.6);
	float level = 1.0 - clamp(-eye.y, 0.0, 1.0);
	// a paddy holds the sky even from above, less where the rice stands before it
	float mirror = mix(0.30, 1.0, pow(level, 1.5)) * (1.0 - rows * mix(0.92, 0.62, smoothstep(0.82, 0.99, level)));
	c = mix(mix(vec3(0.105, 0.088, 0.066), vec3(0.080, 0.170, 0.150), 0.45 + 0.7 * (broad.r - 0.5)) * (0.75 + 0.5 * broad.g), vec3(0.500, 0.640, 0.095) * (0.8 + 0.42 * broad.g), rows);
	c *= 1.0 - mirror;
	vec3 R = reflect(eye, vec3(0.0, 1.0, 0.0));
	return vec4((sky * vec3(0.80, 0.90, 0.94) + mv_sun_col * smoothstep(0.9975, 0.9997, dot(R, mv_sun_dir)) * 1.2) * mirror * (1.0 - bund), bund);
}
