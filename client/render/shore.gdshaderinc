// The sea's edge, shared by the water (render/water.gdshader) and the ground it runs over (render/terrain.gdshader): where
// each wave stands at a time, how much foam it carries and how far up the sand its film reaches. Both sides ask the same
// question of the same place, so the foam runs from the water onto the beach and back without a seam.
//   s      metres to seaward of the still waterline (negative: up the beach)
//   slope  the beach's slope there (tangent): a steep foot is washed by height, a flat beach by metres
//   power  1 on the open coast, near 0 on rivers and sheltered water
const float MV_SURF_PERIOD = 7.0;      // s from one wave to the next
const float MV_SURF_OUT = 15.0;        // m off the waterline where a wave first shows
const float MV_SURF_IN = 1.75;         // periods it takes to come in
const float MV_SURF_WASH = 1.2;        // periods it runs up and slides back
const float MV_SURF_RISE = 0.42;       // m above the still water the highest waves reach

// x foam cover 0..1 (1 = closed foam; the callers thin it into lace), y water film over the sand 0..1, z the wave's hump for
// the surface's slope 0..1
vec3 mv_surf(sampler2D n, vec2 xz, float s, float slope, float t, float power, float px) {
	vec3 out_v = vec3(0.0);
	if (s > MV_SURF_OUT + 4.0 || power < 0.02) return out_v;
	vec4 far_n = textureLod(n, xz / 210.0 + 0.37, 0.0);
	float run = power * min(2.8, MV_SURF_RISE / max(slope, 0.05)) * (0.55 + 0.75 * far_n.b);
	float u = t / MV_SURF_PERIOD + far_n.r * 2.6 + far_n.g * 0.8;   // the line reaches one stretch of beach after another
	float k = floor(u), f = u - k;
	for (int i = 0; i < 3; i++) {
		float age = f + float(i);
		float id = fract((k - float(i)) * 0.618034);
		vec4 w = textureLod(n, xz / 27.0 + vec2(id, id * 1.7), 0.0);
		float x, on, tail;
		if (age < MV_SURF_IN) {
			float q = 1.0 - age / MV_SURF_IN;
			x = MV_SURF_OUT * q * (0.42 + 0.58 * q);
			on = smoothstep(0.06, 0.62, 1.0 - q) * smoothstep(0.30, 0.52, w.b * 0.6 + w.r * 0.4 + 0.22 * (1.0 - q));
			tail = mix(0.5, 1.5, 1.0 - q);
		} else {
			float q = (age - MV_SURF_IN) / MV_SURF_WASH;
			if (q >= 1.0) continue;
			x = -run * 4.0 * q * (1.0 - q);
			on = 1.0 - smoothstep(0.38, 1.0, q);
			tail = mix(1.5, 3.2, q);
			float under = s - x - (w.g - 0.5) * 0.9 * (0.4 + 0.6 * power);
			out_v.y = max(out_v.y, smoothstep(-0.02, 0.05 + px, under) * (1.0 - smoothstep(0.82, 1.0, q)));
		}
		float d = s - x - (w.g - 0.5) * mix(0.9, 3.4, clamp(x / 8.0, 0.0, 1.0)) * (0.4 + 0.6 * power);
		float lead = smoothstep(-0.05 - px, 0.10 + px, d);
		tail *= 0.45 + 0.55 * power;
		out_v.x = max(out_v.x, lead * exp(-max(d, 0.0) / max(tail, px * 1.3)) * on);
		out_v.z = max(out_v.z, exp(-(d - 0.3) * (d - 0.3) * 1.6) * on * step(0.0, x));
	}
	out_v.x *= smoothstep(0.0, 0.25, power);
	return out_v;
}

// The ground beside the water: darker where the waves keep it wet, a sheet of water sliding over it with foam on its rim.
// h = metres above the still water, slope = the ground's own (tangent), sheen = the sky in the film, to be added as light.
void mv_shore_ground(sampler2D n, vec2 xz, float h, float slope, float t, float power, float dist, inout vec3 c, out vec3 sheen, vec3 eye, vec3 nw) {
	sheen = vec3(0.0);
	float px = dist * 0.0011;
	float rise = mix(0.10, MV_SURF_RISE, power);
	float ragged = textureLod(n, xz / 6.3, 0.0).g - 0.5;
	float wet = 1.0 - smoothstep(rise * 0.75, rise * 1.35 + 0.08, h + ragged * 0.16);
	if (wet <= 0.0) return;
	vec3 surf = mv_surf(n, xz, -h / max(slope, 0.05), slope, t, power, px);
	float film = surf.y * step(0.0, h);
	c *= mix(vec3(1.0), vec3(0.60, 0.585, 0.60), wet);
	c = mix(c, c * vec3(0.80, 0.93, 0.95), film);
	float f = pow(1.0 - clamp(dot(-eye, nw), 0.0, 1.0), 4.0);
	sheen = mix(mv_hor, mv_zen, 0.45) * f * (0.12 * wet + 0.42 * film) * smoothstep(0.55, 0.15, slope);
	float web = textureLod(n, xz / 1.9 + 0.21, 0.0).r;
	float web2 = textureLod(n, xz / 0.83 + 0.67, 0.0).g;
	float lace = 1.0 - abs(web * 0.62 + web2 * 0.38 - 0.5) * 5.0;
	float foam = smoothstep(1.0 - surf.x - 0.22, 1.0 - surf.x + 0.22, lace) * smoothstep(0.04, 0.3, surf.x);
	foam = mix(foam, surf.x, smoothstep(20.0, 60.0, dist));
	c = mix(c, vec3(0.90, 0.95, 0.97), foam * 0.92);
	sheen *= 1.0 - foam;
}
