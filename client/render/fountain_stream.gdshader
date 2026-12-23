// The fountain's water (systems/story/client/fountain.gd) in one opaque draw: a clear bowl that shows its stone floor,
// four jets, the froth where they land and their drops. The floor, the wall and the pillar's foot are found along the
// bent ray in the bowl's own space, so nothing is blended and the screen is not read.
// UV.x tells the part: 0 bowl, 1 jet (UV.y 0..1 along it), 2 froth, 3 flying drop (UV.y its seed).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform float landing = 1.02;           // m from the pillar to where a jet lands
uniform sampler2DArray wave_tex : filter_linear_mipmap_anisotropic, repeat_enable;     // the sea's tiles (systems/water/sea_tiles.png)

const float DEEP = 0.301;               // m of water over the floor
const float FLOOR_R = 1.152;            // the octagon floor's half width; the wall leans out from there
const float PILLAR_R = 0.36;

varying vec3 world_pos;
varying vec3 local;
varying flat vec3 eye_at;               // the camera in the bowl's space
varying vec3 net;                       // for light(): x the caustics' gain, y the glint's share, z how much light the water lets through its body

void vertex() {
	float t = mv_wind.w;
	if (UV.x > 2.5) {
		// a drop hops once per phase; the phase is the bead's own, never a vertex's
		float hop = fract(t * (1.89 + 1.3 * UV.y) + UV.y * 11.4);
		vec2 s = sign(VERTEX.xz);
		vec2 nozzle = abs(VERTEX.x) > abs(VERTEX.z) ? vec2(s.x * landing, 0.0) : vec2(0.0, s.y * landing);
		VERTEX.xz = mix(nozzle, VERTEX.xz, 0.19 + hop * 0.81);
		VERTEX.y += (0.214 + 0.38 * UV.y) * hop * (1.0 - hop) - 0.022;
	} else if (UV.x > 1.5) {
		VERTEX.y += 0.011 * sin(t * 11.0 + UV.y * 6.7);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local = VERTEX;
	eye_at = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;
}

float octagon(vec2 p) {
	p = abs(p);
	return max(max(p.x, p.y), dot(p, vec2(0.707107)));
}
float hash(vec2 c) { return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453); }

// The floor: courses of small stones round the pillar, a glazed one here and there, pale joints. px = m a pixel covers.
vec3 paving(vec2 q, float px) {
	float r = length(q) / 0.092, ring = floor(r), n = max(floor(6.2832 * ring * 0.86), 6.0);
	float a = (atan(q.y, q.x) / 6.2832 + 0.5) * n + 0.5 * mod(ring, 2.0);
	float id = hash(vec2(ring, floor(a)));
	vec2 e = min(vec2(fract(r), fract(a)), 1.0 - vec2(fract(r), fract(a))) * vec2(0.092, 6.2832 * length(q) / n);
	float joint = 1.0 - smoothstep(0.004, 0.007 + px * 1.2, min(e.x, e.y));
	vec3 stone = mix(vec3(0.500, 0.400, 0.290), vec3(0.730, 0.620, 0.470), id);
	vec3 glaze = mix(vec3(0.050, 0.330, 0.370), vec3(0.090, 0.480, 0.440), fract(id * 7.3));
	// a glazed band and a scatter of glazed stones
	float blue = max(step(abs(ring - 9.0), 0.5), step(0.86, fract(id * 3.7)));
	vec3 c = mix(stone, glaze, blue * 0.85);
	return mix(c, vec3(0.330, 0.270, 0.210), joint * 0.65 * (1.0 - smoothstep(0.02, 0.06, px)));
}

void fragment() {
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.z)) discard;
	float t = mv_wind.w, day = 1.0 - mv_sky.x;
	float px = -VERTEX.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	vec3 white = vec3(0.800, 0.900, 0.930);
	vec3 ray = normalize(local - eye_at);
	mat3 turn = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	net = vec3(1.0, 0.0, 0.0);
	if (UV.x < 0.5) {
		vec2 p = local.xz;
		// each jet sends its rings out; the far wall throws a faint copy back
		vec2 g = vec2(0.0);
		float froth = 0.0, ring = 0.0, fine = 1.0 - smoothstep(0.010, 0.045, px);
		for (int i = 0; i < 4; i++) {
			vec2 at = (i < 2 ? vec2(1.0, 0.0) : vec2(0.0, 1.0)) * (i % 2 == 0 ? landing : -landing);
			vec2 d = p - at;
			float r = max(length(d), 1e-3), beat = 0.75 + 0.25 * sin(t * 2.3 + float(i) * 1.9);
			float ph = 44.0 * r - 12.5 * t + float(i), near = exp(-r * 2.4) * smoothstep(0.05, 0.16, r) * beat;
			g += d / r * (0.260 * near * cos(ph) + 0.050 * exp(-r * 1.1) * cos(27.0 * r - 9.8 * t + float(i) * 2.0));
			ring += near * smoothstep(0.72, 1.0, sin(ph));
			froth = max(froth, 1.0 - smoothstep(0.02, 0.200, r + 0.03 * (beat - 0.75)));
		}
		vec4 w1 = texture(wave_tex, vec3(p / 1.7 + vec2(0.05, 0.09) * t, 0.0));
		vec4 w2 = texture(wave_tex, vec3(vec2(-p.y, p.x) / 1.1 + vec2(-0.08, 0.06) * t, 0.0));
		g = g * fine + ((w1.rg - 0.5) + (w2.rg - 0.5)) * (0.10 + 0.25 * mv_weather.x);
		vec3 n = normalize(vec3(-g.x, 1.0, -g.y));

		// down the bent ray: the floor, the leaning wall or the pillar's foot, whichever comes first
		vec3 d = refract(ray, n, 0.752);
		float run = DEEP / max(-d.y, 0.05);
		vec2 q = p + d.xz * run;
		float o0 = octagon(p), o1 = octagon(q), rise = 0.0;
		vec3 bed;
		float a = dot(d.xz, d.xz), b = dot(p, d.xz), c = dot(p, p) - PILLAR_R * PILLAR_R, disc = b * b - a * c;
		float hit = disc > 0.0 && a > 1e-5 ? (-b - sqrt(disc)) / a : -1.0;
		if (hit > 0.0 && hit < run) {
			bed = vec3(0.150, 0.098, 0.110);
			rise = 1.0 - hit / run;
		} else {
			// the wall leans out by 0.13 m over the water's depth
			rise = clamp((o1 - FLOOR_R) / max(o1 - o0 + 0.13, 0.02), 0.0, 1.0);
			bed = mix(paving(q, px), vec3(0.300, 0.205, 0.170), smoothstep(0.0, 0.04, rise));
			// the corner under the wall and the pillar's foot keep their shade
			bed *= mix(0.62, 1.0, smoothstep(0.0, 0.16, abs(o1 - FLOOR_R) + rise * 0.3)) * smoothstep(PILLAR_R - 0.10, PILLAR_R + 0.22, length(q));
		}
		float path = run * (1.0 - rise);
		vec2 on = mix(p, q, 1.0 - rise);
		vec4 c1 = texture(wave_tex, vec3(on / 1.13 + g * 0.6 + vec2(0.06, -0.04) * t, 0.0));
		vec4 c2 = texture(wave_tex, vec3(vec2(on.y, -on.x) / 0.83 + vec2(-0.05, 0.07) * t, 0.0));
		net.x = 1.0 + (min(c1.a, c2.a) * 2.6 - 0.32) * fine * smoothstep(0.02, 0.14, path);
		vec3 see = exp(-vec3(1.45, 0.26, 0.20) * (path + DEEP * (1.0 - rise) * 0.8));
		ALBEDO = bed * see + vec3(0.006, 0.070, 0.075) * (1.0 - see.r) * 1.6;

		// the sky by angle; low rays meet the houses round the square
		float F = 0.02 + 0.98 * pow(1.0 - clamp(dot(-ray, n), 0.0, 1.0), 4.6);
		vec3 up = reflect(ray, n);
		float roofs = 0.34 + 0.10 * (texture(wave_tex, vec3(atan(up.z, up.x) * 0.9, 0.3, 1.0)).b - 0.5);
		vec3 sky = mix(mv_hor, mv_zen, pow(clamp(up.y, 0.0, 1.0), 0.6));
		sky = mix(mv_hemi_gnd * 0.34 + mv_hemi_sky * 0.10, sky, smoothstep(roofs - 0.05, roofs + 0.05, up.y));
		float ra = max(dot(up.xz, up.xz), 1e-5), rb = dot(p, up.xz), rc = rb * rb - ra * (dot(p, p) - 0.09);
		float tall = rc > 0.0 && rb < 0.0 ? up.y * (-rb - sqrt(rc)) / ra : 9.0;
		sky = mix(mv_hemi_gnd * 0.30 + mv_hemi_sky * 0.05, sky, smoothstep(1.30, 1.42, tall));
		// froth where a jet lands, opening into bubbles that drift off
		vec4 l1 = texture(wave_tex, vec3(p / 0.62 + vec2(0.03, -0.05) * t, 1.0));
		vec4 l2 = texture(wave_tex, vec3(vec2(-p.y, p.x) / 0.31 + vec2(-0.09, 0.07) * t, 1.0));
		float lace = mix(l1.r, l2.g, 0.5), aa = max(0.10, 0.8 * fwidth(lace + froth));
		float foam = smoothstep(1.0 - aa, 1.0 + aa, lace * 0.95 + froth * 0.80) * smoothstep(0.02, 0.15, froth);
		// the water's skin climbs the stone: a thin bright rim
		float rim = 1.0 - smoothstep(0.004, 0.012 + px, abs(o0 - 1.284));
		ALBEDO = mix(ALBEDO, white, max(foam * 0.92, max(rim * 0.30, clamp(ring * fine, 0.0, 1.0) * 0.55)));
		EMISSION = sky * F * (1.0 - foam);
		net.y = (1.0 - foam) * fine;
		net.x = mix(net.x, 1.0, foam);
		NORMAL = normalize(turn * n);
	} else if (UV.x < 1.5) {
		// a jet: glass that takes the sky on its flanks, streaks running down it, torn into beads toward its end
		vec3 n = normalize(NORMAL);
		float flank = 1.0 - abs(dot(VIEW, n));
		float fall = UV.y * UV.y * 0.55 + UV.y * 0.75;                      // evenly spaced in time: the water speeds up as it falls
		float across = dot(n, normalize(cross(VIEW, vec3(0.0, 1.0, 0.0)) + vec3(1e-4)));
		vec4 s = texture(wave_tex, vec3(across * 0.21 + local.x * 0.9, fall * 1.15 - t * 1.35, 1.0));
		float streak = smoothstep(0.45, 0.80, s.r * 0.6 + s.g * 0.5);
		float torn = smoothstep(0.62, 1.0, UV.y);
		if (torn > 0.0 && s.b + 0.25 * s.g < torn * 0.62) discard;
		vec3 up = reflect(-VIEW, n) * mat3(VIEW_MATRIX);
		vec3 sky = mix(mv_hor, mv_zen, pow(clamp(up.y, 0.0, 1.0), 0.6)) * smoothstep(-0.7, 0.3, up.y);
		ALBEDO = mix(vec3(0.120, 0.330, 0.370), white, clamp(0.18 + 0.62 * streak + 0.35 * torn, 0.0, 1.0));
		EMISSION = sky * (0.10 + 0.55 * flank * flank);
		net = vec3(1.0, 0.35, 0.45);
	} else {
		ALBEDO = white;
		EMISSION = mv_hor * 0.12;
		net = vec3(1.0, 0.5, 0.35);
	}
	ROUGHNESS = 0.18;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		float front = max(0.0, dot(NORMAL, LIGHT)), through = net.z * pow(max(dot(-VIEW, LIGHT), 0.0), 3.0);
		DIFFUSE_LIGHT += (mv_ambient_at(n, front * ATTENUATION, 0.95, world_pos, INV_VIEW_MATRIX[3].xyz)
			+ LIGHT_COLOR * (0.30 + 0.70 * front) * net.x * ATTENUATION + LIGHT_COLOR * through * ATTENUATION) / PI;
		float hot = smoothstep(0.9955, 0.9992, dot(NORMAL, normalize(VIEW + LIGHT)));
		SPECULAR_LIGHT += LIGHT_COLOR * hot * net.y * ATTENUATION * 2.4 / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0, dot(NORMAL, LIGHT)) / PI;
	}
}
