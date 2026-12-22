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

// The beach from the world's height field, 3 m to each side (e = 3 m in its uv): xy the way out to sea, z the slope.
vec3 mv_beach(sampler2D field, vec2 uv, float e) {
	float x = textureLod(field, uv - vec2(e, 0.0), 0.0).r - textureLod(field, uv + vec2(e, 0.0), 0.0).r;
	float z = textureLod(field, uv - vec2(0.0, e), 0.0).r - textureLod(field, uv + vec2(0.0, e), 0.0).r;
	float l = length(vec2(x, z));
	return vec3(vec2(x, z) / max(l, 1e-3), clamp(l / 6.0, 0.08, 2.0));
}

// Foam as a net of bubbles, 1 on its threads: what is left of it as it thins.
float mv_net(sampler2D n, vec2 q) {
	float a = textureLod(n, q / 1.43 + 0.21, 0.0).r, b = textureLod(n, q / 0.57 + 0.67, 0.0).g;
	return 1.0 - abs(a * 0.58 + b * 0.42 - 0.5) * 4.8;
}

// x foam cover 0..1 (1 = closed foam; the callers thin it into lace), y the sheet of water over the sand 0..1, z the
// wave's hump 0..1, w how far (m) the foam here has been carried out to sea (its net moves with it); px = metres a pixel
// covers, so a far line keeps its breadth
vec4 mv_surf(sampler2D n, vec2 xz, float s, float slope, float t, float power, float px) {
	vec4 o = vec4(0.0);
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
			float mark = 1.0 - smoothstep(0.02, 0.08 + px, abs(s + run + ragged * min(run, 1.0) - 0.04));
			o.x = max(o.x, mark * smoothstep(0.42, 0.55, q) * (1.0 - smoothstep(0.70, 1.0, q)) * 0.55);
		}
		float d = s - x + ragged * mix(min(run, 1.0), 2.4, clamp(x / 8.0, 0.0, 1.0));
		float c = smoothstep(-0.04 - px, 0.08 + px, d) * exp(-max(d, 0.0) / max(tail * (0.45 + 0.55 * power), px * 1.3)) * on;
		if (c > o.x) { o.x = c; o.w = x; }
		o.z = max(o.z, exp(-(d - 0.3) * (d - 0.3) * 1.6) * on * step(0.0, x));
	}
	o.x *= smoothstep(0.0, 0.25, power);
	return o;
}

// The ground beside the water: dark where the waves keep it wet, a clear sheet sliding over it with foam on its rim.
// h = metres above the still water, beach = mv_beach there, eye = the view ray, nw = the ground's normal; c = its colour.
// Returns the sky in the wet ground, to be added as light.
vec3 mv_shore_ground(sampler2D n, vec2 xz, float h, vec3 beach, float t, float power, float dist, vec3 eye, vec3 nw, inout vec3 c) {
	float rise = mix(0.07, MV_SURF_RISE, power), px = dist * 0.0011;
	float ragged = textureLod(n, xz / 6.3, 0.0).g - 0.5;
	float wet = 1.0 - smoothstep(rise * 0.85, rise * 1.35 + 0.05, h + ragged * 0.16 * (0.3 + power));
	if (wet <= 0.0) return vec3(0.0);
	vec4 surf = mv_surf(n, xz, -h / beach.z, beach.z, t, power, px);
	float under = smoothstep(-0.38, -0.02, h);       // the wet tone goes on a hand's depth under the line, then the water's own colour
	float sheet = surf.y * under;
	c *= mix(vec3(1.0), vec3(0.62, 0.59, 0.60), wet * under);
	c = mix(c, c * vec3(0.80, 0.96, 0.98), sheet);
	float f = pow(1.0 - clamp(dot(-eye, nw), 0.0, 1.0), 3.0);
	vec3 sky = mix(mv_hor, mv_zen, 0.35) * f * (0.16 * wet + 0.50 * sheet) * (1.0 - smoothstep(0.35, 0.9, beach.z)) * step(0.0, h);
	float foam = smoothstep(0.86 - surf.x, 1.16 - surf.x, mv_net(n, xz - beach.xy * surf.w)) * smoothstep(0.04, 0.3, surf.x);
	foam = mix(foam, surf.x * 0.8, smoothstep(18.0, 60.0, dist)) * step(-0.05, h);
	c = mix(c, vec3(1.16, 1.21, 1.24), foam * 0.94);
	return sky * (1.0 - foam);
}
