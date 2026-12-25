shader_type spatial;
// Columns of basalt (systems/regions/columns.gd): black rock that cooled into prisms. Joints cross each column at its own
// pace, its edges are worn a little round, the face between them carries fine chisel marks. What lives on it lies in bands
// as on any shore: weed and barnacles in the tide, a tarry black over them, then orange and grey lichen, turf and thrift on
// the tops high up. A group can ring (organ_shore.gd): light runs up in the joints of its columns.
// UV: a side: -1..1 across the face, metres along the column; a top: x 0 in its middle, 1 at its rim.
// UV2.x: 0 side, 1 top, 2 inside a hollow, + the column's own number 0..1; UV2.y where the column ends (m along it).
// COLOR: r how worn by feet, g how much sky it sees, b which group it rings with (n / 16), a where birds sit.
render_mode depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 rock = vec3(0.196, 0.194, 0.212);
uniform vec3 turf = vec3(0.096, 0.224, 0.088);
uniform vec3 thrift = vec3(0.700, 0.230, 0.410);
uniform float ring[16];                        // how loud each group sounds just now
uniform vec3 glow = vec3(0.30, 1.0, 0.82);

varying vec3 v_wp;
varying vec3 v_n;
varying float v_sky;

float h1(float x) { return fract(sin(x * 91.17) * 43758.5453); }

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_sky = COLOR.g;
}

void fragment() {
	float kind = floor(UV2.x + 1e-4), id = fract(UV2.x + 1e-4), dist = length(VERTEX);
	vec3 n = normalize(v_n);
	bool top = kind == 1.0;
	float r1 = h1(id + 0.11), r2 = h1(id + 0.37), r3 = h1(id + 0.73);
	vec2 wall = vec2(v_wp.x + v_wp.z * 0.7, v_wp.y);
	// patches keep their shape while they are bigger than a few pixels, then they melt into the colour they add up to
	float near_ = 1.0 - smoothstep(26.0, 95.0, dist), mid_ = 1.0 - smoothstep(90.0, 260.0, dist);
	float broad = texture(look_noise, v_wp.xz / 47.0 + v_wp.y / 90.0).r, mid = texture(look_noise, (top ? v_wp.xz : wall) / 9.0).g, fine = texture(look_noise, (top ? v_wp.xz : wall * vec2(1.0, 0.6)) / 1.7).b;
	float grain = texture(look_noise, (top ? v_wp.xz : wall * vec2(1.0, 0.35)) / 0.62).a;
	vec3 c = rock * (0.70 + 0.62 * r1) * mix(vec3(0.86, 0.96, 1.16), vec3(1.20, 1.04, 0.90), smoothstep(0.35, 0.68, broad * 0.55 + r2 * 0.45));
	c *= 1.0 + 0.30 * (mid - 0.5) * mid_ + 0.16 * (grain - 0.5) * near_;
	float joint = 0.0, edge = 0.0, y = v_wp.y, down = UV2.y - UV.y;                          // down: m below the column's end
	if (top) {
		edge = smoothstep(0.76, 0.97, UV.x + 0.06 * (fine - 0.5));                         // a shallow cup, its rim worn pale
		c *= mix(1.02, 1.36, edge) * (0.92 + 0.18 * fine);
		c *= mix(1.0, 0.50, smoothstep(0.965, 1.0, UV.x) * (1.0 - smoothstep(14.0, 40.0, dist)));
	} else {
		float x = UV.x, across = fwidth(x) + 1e-5, soft = 1.0 - smoothstep(0.14, 0.60, across);
		float a = abs(x);
		edge = smoothstep(0.76, 0.98, a) * soft;
		vec3 along = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(1e-5, 0.0, 0.0));
		n = normalize(n + along * sign(x) * edge * 0.55);
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		float seam = smoothstep(1.0 - max(0.030, across * 0.8), 1.0, a);
		c *= mix(1.0, 1.26, edge) * mix(1.0, 0.42, seam * smoothstep(0.9, 0.2, across));
		// joints: every column breaks at its own heights, no two of them alike
		float step_ = 1.9 + 2.3 * r2, u = UV.y / step_ + r3 * 7.0, wy = fwidth(u) + 1e-5, cell = floor(u), f = u - cell;
		float at = abs(f - 0.5 - 0.34 * (h1(cell * 0.713 + id) - 0.5) - 0.018 * (fine - 0.5) - 0.03 * x * (r1 - 0.5));
		joint = (1.0 - smoothstep(0.008, 0.010 + max(0.012, wy * 1.1), at)) * (1.0 - smoothstep(0.03, 0.13, wy)) * mix(0.25, 1.0, smoothstep(0.36, 0.56, mid));
		c *= mix(1.0, 0.60, joint);
		c *= 1.0 + 0.09 * (sin(UV.y * 61.0 + fine * 6.0) * 0.5) * (1.0 - smoothstep(6.0, 16.0, dist));                  // chisel marks
		c *= mix(0.80, 1.0, smoothstep(0.0, 1.0, UV.x * 0.5 + 0.5 + 0.35 * (r3 - 0.5)));                                 // a wash of tone over each face
	}
	if (kind == 2.0) c *= 0.34;
	float mouth = 0.0, lip = 0.0, face_in = 0.0;
	if (kind == 0.0 && COLOR.b > 0.01) {   // a pipe's mouth, on the side that looks to the islet: a low arch with a lip under it
		vec3 in_ = vec3(1936.0 - v_wp.x, 0.0, -903.0 - v_wp.z);
		face_in = smoothstep(0.66, 0.78, dot(n.xz, normalize(in_.xz)));
		vec2 q = vec2(UV.x / 0.50, (y - 3.75) / 0.78);
		float arch = q.y < 0.0 ? max(abs(q.x), -q.y * 3.2) : length(q), ww = fwidth(arch) + 1e-4;
		mouth = (1.0 - smoothstep(1.0 - ww, 1.0 + ww, arch)) * face_in;
		lip = (1.0 - smoothstep(1.0, 1.30, arch)) * (1.0 - mouth) * face_in;
		c *= mix(1.0, 1.45, lip) * mix(1.0, 0.14, mouth);
	}
	// what lives on it
	float dry = smoothstep(1.3, 2.9, y + (broad - 0.5) * 1.6);
	c *= mix(0.50, 1.0, dry);
	float weed = (1.0 - smoothstep(0.25, 1.1, y + (fine - 0.5) * 0.7)) * smoothstep(0.32, 0.60, mid * 0.55 + fine * 0.25 + broad * 0.20);
	c = mix(c, vec3(0.105, 0.128, 0.030) * (0.7 + 0.8 * fine), weed * 0.72);
	float shells = smoothstep(0.66, 0.80, grain) * smoothstep(0.35, 0.9, y) * (1.0 - smoothstep(1.0, 1.7, y));
	c = mix(c, vec3(0.34, 0.35, 0.33), shells * 0.45 * near_);
	// a golden crust on the crown of one column in four: a powder that thins out downward, thicker along the edges
	float has = smoothstep(0.66, 0.80, r3 + 0.35 * (broad - 0.5)), band = smoothstep(2.6, 4.6, y) * (1.0 - smoothstep(12.0, 27.0, y));
	float crust = smoothstep(0.44, 0.80, fine * 0.42 + grain * 0.58 + (top ? 0.16 * edge - 0.06 : 0.13 * edge + 0.10 - 0.22 * min(down, 2.0)));
	c = mix(c, mix(vec3(0.360, 0.225, 0.075), vec3(0.500, 0.350, 0.130), grain), mix(top ? 0.12 : 0.04, crust, near_) * has * band * 0.62);
	// pale crusts higher up, run out in streaks on the sides
	float pale = smoothstep(0.46, 0.72, top ? fine * 0.6 + mid * 0.4 : texture(look_noise, vec2(wall.x / 2.1, wall.y / 13.0) + 0.4).r) * smoothstep(6.0, 18.0, y);
	c = mix(c, vec3(0.235, 0.265, 0.245) * (0.85 + 0.3 * grain), mix(0.35, pale, mid_) * (top ? 0.24 : 0.32) * smoothstep(6.0, 18.0, y));
	float worn = COLOR.r * (top ? 1.0 : 0.35);
	if (worn > 0.01) c = mix(c, vec3(0.245, 0.240, 0.236) * (0.80 + 0.36 * fine) * mix(1.0, 1.16, edge), worn * smoothstep(0.22, 0.62, worn + 0.5 * (mid - 0.5)) * 0.84 * dry);
	if (COLOR.a > 0.01) {   // where birds sit it is white, and white runs down from there
		float run = top ? smoothstep(0.35, 0.6, fine) : smoothstep(0.44, 0.78, texture(look_noise, vec2(wall.x / 2.6 + id, UV.y / 31.0)).r) * (1.0 - smoothstep(0.1, 0.8 + 3.2 * r1, down + 0.8 * (fine - 0.5)));
		c = mix(c, vec3(0.46, 0.47, 0.46), run * COLOR.a * mix(0.22, 0.46, near_));
	}
	float green = 0.0;
	if (kind == 0.0 && down < 0.5 && dist < 120.0) {         // the turf of the top hangs a hand's breadth over the edge
		green = smoothstep(26.0, 50.0, y) * smoothstep(0.30, 0.46, broad * 0.55 + r1 * 0.42) * (1.0 - smoothstep(0.15, 0.55, COLOR.r));
		green *= 1.0 - smoothstep(-0.03, 0.04, down - 0.05 - 0.30 * texture(look_noise, vec2(wall.x / 1.1, 0.3)).b * grain * 1.6);
		c = mix(c, turf * mix(vec3(0.70, 0.80, 0.92), vec3(1.22, 1.16, 0.84), grain) * (1.10 - 1.2 * down), green);
	}
	if (top) {
		// short turf on what lies level, high up and off the way, with cushions of thrift
		green = smoothstep(26.0, 50.0, y) * smoothstep(0.34, 0.50, broad * 0.40 + mid * 0.30 + r1 * 0.42 - 0.22 * edge) * smoothstep(0.86, 0.96, n.y) * (1.0 - smoothstep(0.15, 0.55, COLOR.r));
		vec3 g = turf * mix(vec3(0.70, 0.80, 0.92), vec3(1.22, 1.16, 0.84), fine) * (0.86 + 0.30 * grain);
		float cushion = smoothstep(0.54, 0.66, mid * 0.6 + fine * 0.4);
		vec2 tile = v_wp.xz / 0.105, ti = floor(tile), tf = tile - ti - 0.5;
		float pick = h1(ti.x * 0.137 + ti.y * 0.291), close_ = 1.0 - smoothstep(7.0, 17.0, dist);
		float head = step(0.62, pick) * (1.0 - smoothstep(0.24, 0.40, length(tf + 0.24 * vec2(pick - 0.8, fract(pick * 7.0) - 0.5))));
		g = mix(g, thrift * mix(vec3(0.86, 0.80, 1.05), vec3(1.10, 1.25, 1.10), fract(pick * 13.0)), cushion * mix(0.26, head * 0.92, close_));
		c = mix(c, g, green);
		// rain and spray stand in a few of the cups: a dark floor, and the sky or the cliff lying on it
		float pool = step(0.915, r3) * (1.0 - smoothstep(0.50, 0.57, UV.x + 0.16 * (mid - 0.5))) * step(0.9, n.y) * (1.0 - smoothstep(9.0, 14.0, y)) * smoothstep(0.4, 1.0, y);
		if (pool > 0.01) {
			vec3 v = normalize(CAMERA_POSITION_WORLD - v_wp);
			float up = clamp(v.y, 0.0, 1.0), fres = 0.05 + 0.95 * pow(1.0 - up, 4.0);
			float land = smoothstep(0.30, -0.10, v.z) * smoothstep(0.75, 0.25, up);           // looking inland the wall lies in it
			vec3 seen = mix(mv_zen, mv_hor, pow(1.0 - up, 1.6) * 0.85);
			c = mix(c, vec3(0.030, 0.052, 0.058) * (0.8 + 0.5 * fine), pool);
			EMISSION = seen * mix(1.0, 0.30, land) * fres * pool * 0.62;
		}
	}
	ALBEDO = c;
	// a group that sounds: breath stands bright in the mouths and climbs the seams between the pipes, thinner the higher it gets
	int g = int(COLOR.b * 16.0 + 0.5);
	if (g > 0) {
		float loud = ring[min(g, 15)], climb = exp(-max(0.0, y - 3.4) / (3.0 + 9.0 * loud)), beat = 0.62 + 0.38 * sin(y * 1.1 - mv_wind.w * 6.0 + id * 6.0);
		float seams = top ? 0.0 : smoothstep(0.86, 1.0, abs(UV.x)) * climb * beat * smoothstep(1.6, 3.2, y);
		float deep = mouth * (0.16 + 0.84 * smoothstep(4.7, 3.2, y));
		EMISSION += glow * loud * (seams * 0.62 + deep * 0.85 + lip * 0.22 + (kind == 2.0 ? 0.5 : 0.0)) * mix(0.62, 1.0, mv_sky.x);
	}
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	AO_LIGHT_AFFECT = mv_ao_affect(ALBEDO, dist);
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float form = smoothstep(-0.10, 0.82, ndl), plane = 0.62 * smoothstep(0.02, 0.16, ndl) + 0.38 * smoothstep(0.42, 0.64, ndl);
		float sun = mix(form, plane, 0.42) * sh;
		vec3 light = LIGHT_COLOR * sun;
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0) * clamp(ndl * 0.7 + 0.45, 0.0, 1.0);
		light += LIGHT_COLOR * rim * 0.34 * sh;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 shade = mv_ambient_at(nw, sun, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz) * mix(0.60, 1.12, v_sky);
		light += mix(vec3(dot(shade, vec3(0.30, 0.52, 0.18))) * vec3(0.98, 1.0, 1.10), shade, 0.42);      // cool, not navy
		// this coast looks north: what lights its walls is the sea before them
		light += LIGHT_COLOR * vec3(0.125, 0.190, 0.205) * smoothstep(-0.35, 0.75, -nw.z) * (1.0 - smoothstep(6.0, 58.0, v_wp.y)) * mix(0.55, 1.0, v_sky) * mv_light.y;
		DIFFUSE_LIGHT += light / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
