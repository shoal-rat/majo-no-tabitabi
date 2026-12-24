// Water terraces (systems/regions/terraces.gd, docs/systems/regions.md): paddies that hold the sky, the banks between
// them, dry-stone walls, and the water that falls from one to the next. One opaque material for a whole hill.
//   UV.x   0 water, 1 wall, 2 fall, 3 bank          UV.y   wall: m over the lower paddy; fall: 0..1; bank: 0..2 across
//   UV2.x  the paddy's level                         UV2.y  a random number of the piece
// What grows in a field stands in `fields` (a row per level, a column per field round the hill): 0 open water, 1 young
// rice, 2 iris, 3 grown rice, 4 red duckweed. `full` is how full the five water courses are: an empty one shows its mud,
// a full one is a mirror and spills.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/drystone.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D sky_tex : filter_linear, repeat_disable;     // the sky alone (systems/water/sky_probe.gd)
uniform mat4 sky_vp;
uniform float sky_k = 0.0;
uniform float scene_gain = 1.0;
uniform sampler2D fields : filter_nearest, repeat_disable;
uniform vec4 hub = vec4(0.0);          // the hill's middle x, z, metres a step
uniform vec2 course = vec2(0.0, 6.0);  // the first level, levels to a course
uniform float full[5];
uniform vec4 her = vec4(0.0);          // where she wades: xyz, how much she stirs it
uniform vec4 star = vec4(0.0);         // the evening star: direction, brightness
uniform vec4 stair = vec4(0.0);        // the stair's line up the hill, x z to x z: nothing of the hill shows within stair_half of it
uniform float stair_half = 1.7;

varying vec3 wp;
varying float kind;
varying float fill;

const vec3 MUD = vec3(0.105, 0.088, 0.066);
const vec3 JADE = vec3(0.080, 0.170, 0.150);
const vec3 YOUNG = vec3(0.500, 0.640, 0.095);
const vec3 GROWN = vec3(0.330, 0.560, 0.065);
const vec3 IRIS = vec3(0.330, 0.200, 0.720);
const vec3 IRIS_LEAF = vec3(0.090, 0.270, 0.160);
const vec3 WEED = vec3(0.560, 0.150, 0.165);
const vec3 STONE = vec3(0.430, 0.365, 0.295);
const vec3 TURF = vec3(0.285, 0.410, 0.088);

// No two banks are one green: sunburnt here, deep and lush there, a swath that was mown last week.
vec3 turf_at(vec2 p, float level) {
	vec4 a = texture(look_noise, p * 0.0137 + level * 0.11), b = texture(look_noise, p * 0.071 + level * 0.37);
	vec3 c = mix(TURF, vec3(0.170, 0.330, 0.082), smoothstep(0.50, 0.66, 0.6 * a.r + 0.4 * b.g));
	c = mix(c, vec3(0.455, 0.440, 0.135), smoothstep(0.52, 0.70, 0.65 * a.b + 0.35 * b.r) * 0.75);
	return c * (0.86 + 0.28 * b.b);
}

float hash(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

vec3 light_of(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return pow(c, vec3(2.2)) * scene_gain;
#else
	return c;
#endif
}

vec3 sky_at(vec3 r) {
	vec3 c = mix(mv_hor, mv_zen, pow(clamp(r.y, 0.0, 1.0), 0.6));
	if (sky_k > 0.0) {
		vec4 pc = sky_vp * vec4(r, 0.0);
		if (pc.w > 1e-4) {
			vec2 pu = pc.xy / pc.w * vec2(0.5, -0.5) + 0.5, pe = min(pu, 1.0 - pu);
			c = mix(c, light_of(textureLod(sky_tex, clamp(pu, 0.002, 0.998), 0.0).rgb), sky_k * smoothstep(0.0, 0.05, min(pe.x, pe.y)));
		}
	}
	return c;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	kind = UV.x;
	float c = clamp(floor((UV2.x - course.x) / course.y), 0.0, 4.0);
	fill = full[int(c)];
	if (kind < 0.5) VERTEX.y -= 0.16 * (1.0 - fill);          // an empty paddy's water has sunk into the mud
	else if (kind > 1.5 && kind < 2.5 && fill < 0.5) VERTEX = vec3(0.0);
}

void fragment() {
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 cam = INV_VIEW_MATRIX[3].xyz, view = normalize(wp - cam);
	float dist = length(VERTEX);
	float px = max(length(dFdx(wp.xz)), length(dFdy(wp.xz)));
	vec3 col = MUD, glow = vec3(0.0);
	if (stair.y != stair.w) {
		float u = (wp.z - stair.y) / (stair.w - stair.y);
		if (u > 0.0 && u < 1.0 && abs(wp.x - mix(stair.x, stair.z, u)) < stair_half) discard;
	}
	if (kind < 0.5) {
		vec2 p = wp.xz, d = p - hub.xy;
		float r = length(d), turn = atan(d.y, d.x) / TAU + 0.5;
		int row = int(UV2.x + 0.5);
		vec4 plan = texelFetch(fields, ivec2(31, row), 0);
		float cnt = max(floor(plan.r * 255.0 + 0.5), 1.0);
		float sector = floor(fract(turn + plan.g) * cnt);
		vec4 cell = texelFetch(fields, ivec2(int(sector), row), 0);
		float crop = floor(cell.r * 255.0 + 0.5);
		vec4 broad = texture(look_noise, p * 0.021);
		// ---- the bed: mud with a skin of water, greener where it is deep
		col = mix(MUD, JADE, 0.25 + 0.55 * fill) * (0.75 + 0.5 * broad.g);
		float mud = (1.0 - fill) * smoothstep(0.42, 0.62, broad.r + 0.2 * (cell.g - 0.5));
		col = mix(col, MUD * (1.25 + 0.6 * broad.b), mud);
		// ---- wind on the water: cat's paws that wander over a mirror
		float paw = smoothstep(0.50, 0.74, texture(look_noise, p * 0.0062 - mv_wind.xy * mv_wind.w * 0.011).r) * clamp(0.35 + mv_wind.z * 0.6, 0.0, 1.0);
		vec2 g = (texture(look_noise, p * 0.31 - mv_wind.xy * mv_wind.w * 0.10).rg + texture(look_noise, p.yx * 0.83 + mv_wind.w * 0.05).gr - 1.0);
		g *= mix(0.012, 0.115, paw) * (1.0 - smoothstep(0.10, 0.9, px)) + mv_weather.x * 0.05;
		if (her.w > 0.0) {
			vec2 q = p - her.xz;
			float a = length(q);
			if (a < 9.0 && abs(wp.y - her.y) < 1.2) g += q / max(a, 0.05) * sin(a * 7.0 - mv_look.w * 9.0) * exp(-a * 0.55) * 0.16 * her.w;
		}
		vec3 nw = normalize(vec3(-g.x, 1.0, -g.y));
		vec3 R = reflect(view, nw);
		R.y = sqrt(R.y * R.y + 0.0016);
		R = normalize(R);
		vec3 refl = sky_at(R);
		// the stars stand in still water, and the evening star before them all
		float still = (1.0 - paw) * (1.0 - mv_sky.z) * fill;
		if (mv_sky.x > 0.02 && still > 0.05) {
			vec2 s = R.xz / (1.0 + R.y) * 74.0;
			vec2 si = floor(s), sf = fract(s) - 0.5;
			float h = hash(si + 11.0);
			vec2 at = (vec2(hash(si + 3.0), hash(si + 29.0)) - 0.5) * 0.7;
			float aa = max(length(fwidth(s)), 0.02);
			refl += vec3(0.85, 0.92, 1.0) * step(0.80, h) * (1.0 - smoothstep(0.03, 0.05 + aa, length(sf - at))) * min(1.0, 0.09 / aa)
				* (0.5 + 0.5 * sin(mv_look.w * (1.0 + 2.0 * h) + h * 60.0)) * mv_sky.x * still * 1.4;
		}
		if (star.w > 0.0) {
			float m = max(dot(R, star.xyz), 0.0);
			refl += vec3(1.0, 0.88, 0.62) * (pow(m, 60000.0) * 9.0 + pow(m, 5000.0) * 0.8 + pow(m, 260.0) * 0.07) * star.w * fill;
		}
		// ---- what grows here: rows that run with the bank; from afar the rows close to a tint
		float cover = 0.0;
		vec3 plant = GROWN;
		if (crop > 0.5) {
			float gap = crop > 2.5 ? 0.44 : 0.62;
			float line = floor(r / gap), across = fract(r / gap) - 0.5;
			float along = turn * TAU * (line + 0.5) * gap / 0.42 + hash(vec2(line, 2.0));
			float hh = hash(vec2(floor(along), line));
			vec2 q = vec2(fract(along) - 0.5, across) * vec2(0.42, gap) + (hh - 0.5) * 0.10;
			// seen from above a seedling is a star of blades; near her the plants themselves stand here (sky_stair.gd), so
			// the marks are only their dim likeness in the water
			float star_r = 0.045 + 0.13 * pow(abs(cos(atan(q.y, q.x) * 2.5 + hh * 31.0)), 2.5);
			float tuft = (1.0 - smoothstep(0.75, 1.1 + px * 8.0, length(q) / star_r)) * mix(0.55, 1.0, smoothstep(16.0, 52.0, dist));
			float close = 1.0 - smoothstep(0.05, 0.17, px);
			if (crop < 1.5) { cover = mix(0.46, tuft * 0.9, close); plant = YOUNG; }
			else if (crop < 2.5) {
				cover = mix(0.62, 0.25 + 0.75 * tuft, close);
				plant = mix(IRIS_LEAF, IRIS, mix(0.55, tuft * step(0.35, hh), close));
			}
			else if (crop < 3.5) { cover = mix(0.88, 0.66 + 0.34 * tuft, close); plant = mix(GROWN, YOUNG, 0.35 * hh * close + 0.25 * broad.b); }
			else {
				// the weed drifts together at one side of the field and leaves lanes of open water
				float lane = texture(look_noise, p * vec2(0.013, 0.017) + cell.g).g + 0.22 * (texture(look_noise, p * 0.11).b - 0.5) + 0.12 * (texture(look_noise, p * 0.7).r - 0.5);
				cover = smoothstep(0.40, 0.50, lane) * 0.93;
				plant = mix(WEED, vec3(0.74, 0.34, 0.20), 0.7 * texture(look_noise, p * 0.31).r) * (0.85 + 0.3 * broad.g);
			}
			plant *= 0.80 + 0.42 * broad.g;
		}
		// ---- together
		float flat_k = 1.0 - clamp(-view.y, 0.0, 1.0);
		float mirror = mix(0.30, 1.0, pow(flat_k, 1.5)) * mix(0.32, 1.0, fill) * (1.0 - 0.7 * mud) * (1.0 - cover * mix(0.92, 0.62, smoothstep(0.82, 0.99, flat_k)));
		vec3 bed = mix(col, plant, cover);
		col = bed * (1.0 - mirror);
		glow = refl * mirror;
		n = normalize(mix(vec3(0.0, 1.0, 0.0), nw, 0.6));
	} else if (kind < 1.5) {
		// ---- the wall: dry stone, damp at its foot, turf hanging over its lip
		vec2 side = normalize(vec2(-n.z, n.x) + vec2(1e-4, 0.0));
		float along = abs(n.x) > abs(n.z) ? wp.z * sign(n.x) : -wp.x * sign(n.z);
		vec4 s = mv_stones(vec2(along, wp.y));
		vec3 plain = n;
		float show = 1.0 - smoothstep(0.05, 0.24, px);
		float joint = 1.0 - smoothstep(0.004, 0.030 + px, s.x);
		vec4 nb = texture(look_noise, vec2(along, wp.y) * 0.11), nf = texture(look_noise, vec2(along, wp.y) * 0.9);
		col = STONE * mix(vec3(0.84, 0.94, 1.08), vec3(1.18, 1.03, 0.84), s.y) * mix(1.0, 0.78 + 0.44 * fract(s.y * 7.3), show);
		col *= (0.86 + 0.28 * nf.g) * (1.0 - 0.52 * joint * show);
		n = normalize(n + (vec3(side.x, 0.0, side.y) * s.z * 0.42 + vec3(0.0, s.w * 0.42, 0.0)) * show);
		float moss = smoothstep(0.50, 0.72, nb.r + 0.30 * (1.0 - smoothstep(0.0, 0.8, UV.y)) + 0.10 * joint * show);
		col = mix(col, vec3(0.170, 0.250, 0.070) * (0.8 + 0.5 * nf.b), moss * 0.70);
		// the turf hangs over the lip, longer here and shorter there, with flowers in it
		float lip = hub.z + 0.20 - UV.y;
		float hang = 0.46 + 1.25 * smoothstep(0.33, 0.72, texture(look_noise, vec2(along * 0.052, UV2.x * 0.37)).r) + 0.22 * texture(look_noise, vec2(along * 1.9, 0.7)).g * show;
		float grass = 1.0 - smoothstep(hang - 0.06 - px, hang + 0.06 + px, lip);
		float blade = texture(look_noise, vec2(along * 2.6, lip * 0.35)).b;
		// (light on the lip, deep and cool where it hangs in its own shade; its tussocks lie over one another)
		float tuss = texture(look_noise, vec2(along * 0.37, lip * 0.30 + UV2.x * 0.13)).r + 0.35 * (texture(look_noise, vec2(along * 1.3, lip * 0.55)).g - 0.5);
		vec3 turf = turf_at(wp.xz, UV2.x) * mix(vec3(0.46, 0.60, 0.68), vec3(1.24, 1.12, 0.88), clamp(1.02 - lip / 0.95 + (blade - 0.5) * 0.9 * show + 0.55 * (smoothstep(0.40, 0.60, tuss) - 0.5), 0.0, 1.0));
		col = mix(col * (1.0 - 0.28 * smoothstep(hang + 0.45, hang, lip)), turf, grass);
		float bloom = texture(look_noise, vec2(along * 0.031, UV2.x * 0.59 + 0.2)).g;
		// five petals round a yellow eye, no two alike in place, size and turn
		vec2 fc = vec2(along, lip) * 4.6, fi = floor(fc);
		float fh = hash(fi + UV2.x), fr = 0.15 + 0.17 * fract(fh * 17.3);
		vec2 fq = fract(fc) - 0.5 - (vec2(fract(fh * 31.7), fract(fh * 57.1)) - 0.5) * 0.44;
		float fl = length(fq) / (fr * (0.76 + 0.24 * cos(atan(fq.y, fq.x) * 5.0 + fh * 40.0)));
		float petals = step(0.58, fh) * (1.0 - smoothstep(0.82, 1.05 + px * 14.0, fl));
		float flowers = smoothstep(0.50, 0.62, bloom) * grass * smoothstep(0.80, 0.25, lip);
		float fine = 1.0 - smoothstep(0.02, 0.07, px);
		vec3 petal = mix(mix(IRIS * 1.35, vec3(0.90, 0.80, 0.93), fract(fh * 91.0)), vec3(0.93, 0.70, 0.16), step(length(fq), fr * 0.26));
		col = mix(col, mix(vec3(0.52, 0.44, 0.72), petal, fine), flowers * mix(0.30, petals, fine));
		n = normalize(mix(n, plain + vec3(0.0, 0.7, 0.0), grass));
	} else if (kind < 2.5) {
		// ---- a fall: a thin sheet drawn out into threads, then the foam it makes on the lower paddy
		float seed = floor(UV2.y * 0.5), x = (UV2.y - seed * 2.0) * 2.0 - 1.0, t = mv_look.w;
		float thread = texture(look_noise, vec2(x * 0.30 + seed * 0.173, UV.y * 0.16 - t * 0.55)).r;
		float fine = texture(look_noise, vec2(x * 1.1 + seed * 0.091, UV.y * 0.30 - t * 0.95)).g;
		float edge = x * x;
		float body = thread * 0.65 + fine * 0.45 - 0.42 * edge * edge - 0.10 * smoothstep(0.4, 1.0, UV.y);
		if (UV.y > 1.0) {
			float far = (UV.y - 1.0) * 3.0;
			vec4 fz = texture(look_noise, vec2(wp.x, wp.z) * 0.42 + vec2(0.0, -t * 0.06));
			body = 0.30 + 0.62 * fz.r + 0.30 * (texture(look_noise, wp.xz * 1.3 + t * 0.08).b - 0.5) - 0.42 * far - 0.35 * edge;
		}
		if (body < 0.40) discard;
		col = mix(vec3(0.30, 0.56, 0.62), vec3(0.90, 0.96, 0.99), smoothstep(0.42, 0.62, body));
		glow = sky_at(normalize(reflect(view, n) + vec3(0.0, 0.4, 0.0))) * 0.22;
		n = normalize(n + vec3(0.0, 0.6, 0.0));
	} else {
		// ---- the bank: trodden earth in the middle, turf on both sides
		vec4 nb = texture(look_noise, wp.xz * 0.22);
		float path = smoothstep(0.25, 0.75, UV.y) * (1.0 - smoothstep(1.35, 1.85, UV.y)) * smoothstep(0.36, 0.60, nb.r);
		col = mix(turf_at(wp.xz, UV2.x) * (0.80 + 0.50 * nb.g), vec3(0.330, 0.245, 0.150) * (0.8 + 0.4 * nb.b), path * 0.8);
		float wetness = 1.0 - smoothstep(0.0, 0.5, UV.y);
		col = mix(col, MUD * 1.1, wetness * 0.7);
	}
	// seasons and rain
	float snow = mv_season_at(wp.xz).x * mv_season.x;
	if (snow > 0.0) {
		col = mix(col, MV_SNOW, snow * smoothstep(0.35, 0.8, n.y) * (kind < 0.5 ? 0.55 : 0.92));
		glow *= 1.0 - 0.5 * snow;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mv_surface_out(col);
	EMISSION = glow;
	ROUGHNESS = 1.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float front = dot(NORMAL, LIGHT);
		float key = smoothstep(-0.12, 0.20, front);
		float band = 0.07 + 0.45 * key + 0.48 * smoothstep(0.32, 0.95, front);
		vec3 nw = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		DIFFUSE_LIGHT += (mv_ambient_at(nw, key * ATTENUATION, 0.95, wp, INV_VIEW_MATRIX[3].xyz) + LIGHT_COLOR * band * ATTENUATION) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0, dot(NORMAL, LIGHT)) / PI;
	}
}
