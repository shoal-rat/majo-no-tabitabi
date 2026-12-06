// Grass: port of the web flora/grass.js blades. Rings of MultiMesh PATCHES on world-fixed grids (Look.grass builds
// them): each instance is an S x S m cell holding B curved blades (verts carry the blade root in the cell, UV =
// (side, t), UV2 = (height hash, clump hash), COLOR = (yaw, lean, keep hash, width hash)). Instances must be
// translation-only. The blade stands on the ground height of the baked field (r height, g path m, b river m), so
// one patch mesh fits any terrain; rings hand over by a dithered band around the camera, the last ring shrinks
// away into the terrain's painted grass (same palette, x GRASS_TOP far). Dark cool roots -> light warm tips,
// near tips borrow the turf tone, dusk golds, wind gusts in bands ~140 m apart. Saturation stays at 100 %.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

#include "res://render/look.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;
uniform bool has_field = false;
uniform vec4 field_rect = vec4(-2560.0, -2560.0, 5120.0, 5120.0);
uniform float ground_y = 0.0;
uniform vec3 grass_col : source_color = vec3(0.549, 0.812, 0.353);
uniform vec3 grass_dark : source_color = vec3(0.373, 0.682, 0.282);
uniform vec4 ring = vec4(0.0, 13.0, 0.0, 0.0);    // inner m, outer m, inner hand-over band, outer band
uniform float last_ring = 0.0;
uniform float cell = 0.8;                         // patch size m (each cell turns / mirrors the patch by its hash)
uniform float width_k = 1.0;
uniform float height_k = 1.0;
uniform float sway = 1.0;
uniform float water_y = 0.3;                      // no blades on ground below this (sea, ponds)
uniform float path_clear = 1.3;
uniform vec3 land = vec3(1.0, 0.0, 0.0);   // the place's sun / dusk / night weights (web Veil zones), set by the world
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;
varying float v_t;
varying vec3 v_col;

const vec3 GRASS_TOP = vec3(1.07, 1.1, 0.98);

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	// one patch mesh, eight layouts: the cell's hash turns it by quarter turns and mirrors it (no visible rows)
	float ch = fract(sin(dot(floor(origin.xz / cell + 0.5), vec2(12.9898, 78.233))) * 43758.5453);
	float turn = floor(ch * 4.0), flip = step(0.5, fract(ch * 7.13));
	vec2 lr = VERTEX.xz - cell * 0.5;
	lr.x = mix(lr.x, -lr.x, flip);
	lr = turn < 0.5 ? lr : turn < 1.5 ? vec2(-lr.y, lr.x) : turn < 2.5 ? -lr : vec2(lr.y, -lr.x);
	vec2 root = origin.xz + lr + cell * 0.5;
	float t = UV.y, side = UV.x;
	float yaw = COLOR.r * TAU;
	yaw = mix(yaw, PI - yaw, flip) + turn * PI * 0.5;
	float lean_h = COLOR.g, keep_h = fract(COLOR.b + ch * 0.618), width_h = COLOR.a;
	float height_h = fract(UV2.x + ch * 0.37), clump_h = UV2.y > 0.0 ? 0.1 + 0.9 * fract(UV2.y + ch * 0.53) : 0.0;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float d = length(root - cam.xz);
	float keep = step(ring.x + (keep_h - 0.5) * ring.z, d) * step(d, ring.y + (keep_h - 0.5) * ring.w);
	float gh = ground_y, path = 99.0, river = 99.0;
	if (has_field) {
		vec4 f = textureLod(field, (root - field_rect.xy) / field_rect.zw, 0.0);
		gh = f.r; path = f.g; river = f.b;
	}
	float amt = step(water_y, gh) * smoothstep(path_clear * 0.5, path_clear * 1.5, path + (keep_h - 0.5) * 0.8);
	// meadow ribbons of longer leaves over low turf, taller sedges near water (web reach / lane / bh)
	float tall = smoothstep(0.34, 0.7, mv_fbm4(look_noise, root / 37.0 + 0.19));
	float wet = 1.0 - smoothstep(18.0, 33.0, river);
	float reach = mix(0.48, 1.23, tall) + 0.18 * wet + 0.09 * land.y;
	float lane = mix(0.2, 1.0, smoothstep(path_clear, path_clear + 2.5, path));
	float bh = (0.6 + 0.42 * height_h * height_h) * (0.78 + 0.44 * clump_h);
	float shrink = last_ring > 0.5 ? 1.0 - smoothstep(ring.y * 0.55, ring.y, d) : 1.0;
	float len = reach * lane * bh * (1.0 - 0.3 * land.z) * height_k * amt * keep * shrink * smoothstep(0.2, 0.8, d);
	float w = (0.016 + 0.015 * width_h) * width_k;
	vec2 fwd = vec2(cos(yaw), sin(yaw));
	vec2 sidev = vec2(-fwd.y, fwd.x);
	vec2 wd = mv_wind.xy;
	float along = dot(root, wd);
	float gust = 0.5 + 0.5 * sin(along / 140.0 * TAU - TIME * 1.3);
	float flutter = sin(TIME * 2.3 + along * 0.35 + root.x * 0.7) * 0.35 + sin(TIME * 3.7 + root.y * 1.3) * 0.15;
	vec2 bend = wd * (0.35 + 0.65 * gust + flutter) * mv_wind.z * 0.22 * sway;
	float lean = 0.12 + 0.38 * lean_h + 0.3 * clump_h * step(0.02, clump_h);
	vec2 dsp = (fwd * lean + bend) * len * t * t;
	float dl = length(dsp) / max(len, 0.01);
	vec3 p = vec3(root.x, gh - 0.06, root.y);
	p.xz += sidev * side * w * (1.0 - 0.8 * t) + dsp;
	p.y += t * len * (1.0 - min(0.6, dl * dl * 0.45));
	VERTEX = p - origin;
	v_wp = p;
	v_t = t;
	float far = smoothstep(14.0, 60.0, d);
	NORMAL = normalize(vec3(0.0, 1.0, 0.0) + vec3(fwd.x, 0.0, fwd.y) * 0.35 * t * (1.0 - far) + vec3(bend.x, 0.0, bend.y) * 0.12 * t);
	// colours (web vGCol): the terrain's own grass colour at the root point, cool dark roots, light warm tips
	float n1 = mv_fbm4(look_noise, root / 23.0), nb = mv_fbm4(look_noise, root / 97.0 + 0.71);
	vec3 col = mix(grass_dark, grass_col, smoothstep(0.3, 0.7, n1 * 0.7 + nb * 0.5 - 0.1));
	float w_sun = land.x, w_dusk = land.y;
	vec3 tip = col * mix(vec3(1.04, 1.11, 1.03), vec3(1.31, 1.34, 1.18), clump_h);
	tip *= mix(vec3(1.04, 1.0, 0.92), vec3(0.95, 1.0, 1.06), fract(clump_h * 5.3));
	float cam_dy = cam.y - gh;
	float near_g = (1.0 - smoothstep(25.0, 484.0, d * d + cam_dy * cam_dy)) * w_sun;
	tip = mix(tip, mix(col, vec3(mv_lum(col)), 0.28), 0.64 * near_g);
	float dry = fract(keep_h * 13.7);
	vec3 dusk_tip = dry < 0.45 ? vec3(0.745, 0.456, 0.080) : dry < 0.75 ? vec3(0.631, 0.188, 0.069) : vec3(0.807, 0.631, 0.254);
	tip = mix(tip, dusk_tip, w_dusk * 0.85);
	vec3 root0 = mix(col * mix(vec3(0.44, 0.57, 0.63), vec3(0.64, 0.72, 0.84), w_sun), col * vec3(0.66, 0.54, 0.44), w_dusk);
	vec3 c = mix(root0, tip, smoothstep(0.0, 1.0, t)) * (0.94 + 0.12 * width_h);
	v_col = mix(c, col * GRASS_TOP * mix(0.98, 1.12, t), far * 0.9);
}

void fragment() {
	ALBEDO = v_col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
	float ndl = dot(N, L);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float lit = smoothstep(-0.03, 0.09, ndl) * sh;
		float inc = clamp(ndl, 0.0, 1.0);
		DIFFUSE_LIGHT += LIGHT_COLOR * lit * (0.3 + 0.7 * inc) * (0.55 + 0.45 * v_t) / PI;
		float bt = clamp(dot(-V, L), 0.0, 1.0); bt *= bt * bt;
		DIFFUSE_LIGHT += LIGHT_COLOR * 0.3 * (0.25 + bt) * (0.4 + 0.6 * sh) * v_t / PI;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		// web grass: x0.85 on the indirect in cast shadow, darker toward the root
		DIFFUSE_LIGHT += mv_ambient(nw, lit, 1.0) * mix(0.85, 1.0, sh) * (0.6 + 0.4 * v_t) / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.6 / PI;
	}
}
