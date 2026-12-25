shader_type spatial;
// What a door in a field shows (systems/regions/places/season_door.gd): the very view behind it, in another season. The
// finished picture is read back and repainted where it is green: by where it stands in the world, so the colours stay on
// their trees when she walks past. Petals, seeds, leaves or snow fall in the depth behind the frame.
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_opaque, shadows_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/depth.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform int season = 0;          // 0 spring, 1 summer, 2 autumn, 3 winter
uniform float floor_y = 0.0;     // the ground at the sill (m)
uniform float open_ = 1.0;       // 0 shut … 1 the season is there
varying vec3 world_pos;
varying vec3 side_x;             // the frame's own axes in the world
varying vec3 side_z;

float cell1(vec2 p) { return fract(52.9829 * fract(p.x * 0.06711 + p.y * 0.00584)); }
float cell2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float value(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cell2(i), cell2(i + vec2(1.0, 0.0)), f.x), mix(cell2(i + vec2(0.0, 1.0)), cell2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	side_x = normalize(MODEL_MATRIX[0].xyz);
	side_z = normalize(MODEL_MATRIX[2].xyz);
}

// one layer of falling things `deep` metres behind the frame, pix: a pixel's angle: rgb colour, a cover
vec4 falling(vec3 eye, vec3 ray, float deep, float cellm, float seed, float pix) {
	float along = dot(ray, side_z);
	float to = (dot(world_pos - eye, side_z) + sign(along) * deep) / along;
	vec3 at = eye + ray * to;
	vec2 p = vec2(dot(at, side_x), at.y);
	float t = mv_wind.w;
	float fall = season == 1 ? -0.16 : (season == 3 ? 0.62 : 0.78);
	p.x -= t * (season == 3 ? 0.18 : 0.42) + 0.25 * sin(t * 0.7 + p.y * 0.9 + seed);
	p.y += t * fall;
	vec2 i = floor(p / cellm), f = fract(p / cellm) - 0.5;
	float r = cell2(i + seed);
	if (r > (season == 3 ? 0.85 : 0.42)) return vec4(0.0);
	float r2 = cell2(i + seed + 17.0), r3 = cell2(i + seed + 41.0);
	f -= (vec2(r2, r3) - 0.5) * 0.55;
	float a = t * (0.8 + 1.6 * r2) * (r3 > 0.5 ? 1.0 : -1.0) + r * 40.0;
	f = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * f;
	float size = 0.050 / cellm * (0.75 + 0.6 * r3);
	float turn = 0.35 + 0.65 * abs(sin(t * 1.9 * (0.6 + r2) + r * 30.0));       // it flutters: now edge-on, now flat
	vec2 q = f / size;
	float soft = pix * to / (size * cellm) + 0.03;
	if (season == 3) return vec4(vec3(1.0), (1.0 - smoothstep(0.25, 0.62 + soft, length(q))) * 0.92);
	if (season == 1) return vec4(vec3(1.0, 0.94, 0.66), (1.0 - smoothstep(0.08, 0.40 + soft, length(q))) * 0.9);
	q.y /= turn;
	float shape = season == 0 ? length(vec2(q.x, q.y * (1.35 + 0.5 * q.x))) - 0.80 : max(abs(q.x) * 0.62 + abs(q.y) * 0.95, length(q) * 0.8) - 0.78;
	vec3 col = season == 0 ? mix(vec3(1.0, 0.58, 0.72), vec3(1.0, 0.86, 0.91), r2) : mix(mix(vec3(0.92, 0.30, 0.07), vec3(0.98, 0.62, 0.10), r2), vec3(0.78, 0.13, 0.09), step(0.72, r3));
	return vec4(col, 1.0 - smoothstep(-soft, soft, shape));
}

// the colour k with the light that lies on c
vec3 dye(float l, vec3 k) { return k * (l / mv_lum(k)); }

// w where the pixel stands in the world, up how level its face is, far its distance (m)
vec3 repaint(vec3 c, vec3 w, float up, float far) {
	float l = mv_lum(c);
	float peak = max(c.r, max(c.g, c.b)) + 1e-4;
	float green = smoothstep(0.01, 0.13, (c.g - max(c.r * 0.90, c.b * 1.02)) / peak);
	float sky = smoothstep(1500.0, 3200.0, far);
	green *= 1.0 - sky;
	float flat_ = smoothstep(0.35, 0.85, up);
	float tree = smoothstep(1.3, 3.2, w.y - floor_y) * (1.0 - 0.75 * flat_);
	float broad = value(w.xz * 0.055) * 0.62 + value(w.xz * 0.17 + 9.0) * 0.38;
	float leaf = value(w.xz * 1.9 + w.y * 1.3);
	float near_ = 1.0 - smoothstep(20.0, 75.0, far);
	float missing = 1.0 - step(1e-6, l);                             // a crown: it is drawn after the picture this reads was taken
	if (missing > 0.5) {
		float mass = value(w.xz * 0.55 + w.y * 0.37) * 0.55 + value(w.xz * 1.6 - w.y * 0.9) * 0.45;
		l = (0.045 + 0.30 * smoothstep(0.25, 0.80, mass) * (0.35 + 0.65 * flat_)) * (0.30 + 0.95 * mv_light.y) * (0.75 + 0.5 * leaf);
		green = 1.0;
		tree = 1.0;
		sky = 0.0;
		c = dye(l, vec3(0.42, 1.0, 0.26));
	}
	vec3 o = c;
	if (season == 0) {
		// carpets of moss phlox in bands between fresh grass, cherries in full flower
		float band = value(vec2(dot(w.xz, vec2(0.92, 0.39)) * 0.16, dot(w.xz, vec2(-0.39, 0.92)) * 0.045) + 2.0) + 0.16 * (leaf - 0.5);
		vec3 turf = dye(l, vec3(0.60, 1.00, 0.24));
		vec3 rose = dye(l * 1.55, mix(vec3(1.0, 0.40, 0.66), vec3(1.0, 0.66, 0.84), smoothstep(0.52, 0.62, broad)));
		turf = mix(turf, rose, smoothstep(0.52, 0.57, band));
		turf = mix(turf, dye(l * 2.3, vec3(1.0, 0.95, 0.97)), smoothstep(0.80, 0.84, band));
		float specks = step(0.90, cell2(floor(w.xz * 6.0))) * near_ * (1.0 - smoothstep(0.48, 0.54, band));
		turf = mix(turf, l * vec3(3.0, 2.5, 0.8), specks);
		vec3 crown = dye(l * 1.35, mix(vec3(1.0, 0.56, 0.74), vec3(1.0, 0.82, 0.90), smoothstep(0.35, 0.65, leaf)));
		o = mix(c, mix(turf, crown, tree), green);
		o = mix(o, c * vec3(1.05, 0.99, 1.03), sky);
	} else if (season == 1) {
		float rows = 0.92 + 0.16 * smoothstep(0.3, 0.7, value(vec2(dot(w.xz, vec2(0.8, 0.6)) * 1.1, dot(w.xz, vec2(-0.6, 0.8)) * 0.13)));
		vec3 wheat = dye(l * 1.16, vec3(1.0, 0.66, 0.16)) * rows * (0.90 + 0.25 * leaf);
		float poppy = step(0.925, cell2(floor(w.xz * 4.5))) * near_ * smoothstep(0.40, 0.60, value(w.xz * 0.22 + 4.0));
		wheat = mix(wheat, l * vec3(3.4, 0.42, 0.22), poppy);
		o = mix(c, mix(wheat, dye(l * 0.9, vec3(0.36, 1.0, 0.26)), tree), green);
		o = mix(o, c * vec3(0.66, 0.95, 1.18), sky * 0.8);
	} else if (season == 2) {
		vec3 crown = mix(mix(dye(l * 1.05, vec3(1.0, 0.50, 0.06)), dye(l * 0.95, vec3(1.0, 0.30, 0.05)), smoothstep(0.40, 0.50, broad)), dye(l * 0.80, vec3(1.0, 0.14, 0.07)), smoothstep(0.60, 0.68, broad + 0.1 * (leaf - 0.5)));
		vec3 turf = dye(l, vec3(1.0, 0.62, 0.20));
		turf = mix(turf, dye(l * 0.86, vec3(1.0, 0.24, 0.12)), smoothstep(0.50, 0.60, broad + 0.14 * (leaf - 0.5)));      // grass turned red in drifts
		turf = mix(turf, dye(l * 1.1, vec3(1.0, 0.60, 0.08)), smoothstep(0.72, 0.84, leaf) * near_ * 0.7);
		o = mix(c, mix(turf, crown, tree), green);
		o = mix(o, c * vec3(1.10, 1.0, 0.88), sky * 0.8);
	} else {
		vec3 snow = dye(min(l * 2.3 + 0.03, 1.05), vec3(0.80, 0.90, 1.0));
		float cover = mix(smoothstep(0.10, 0.34, flat_ + 0.30 * leaf), smoothstep(0.36, 0.60, leaf * 0.6 + broad * 0.3 + 0.35 * flat_), tree);
		vec3 bare = l * vec3(0.94, 0.96, 1.10);
		o = mix(mix(c, bare, green * 0.9), snow, cover * max(green, 0.75 * flat_) * (1.0 - sky));
		o = mix(o, mix(vec3(l), vec3(0.78, 0.88, 1.02) * max(l, 0.25), 0.7), 0.60 * sky + 0.25 * smoothstep(60.0, 400.0, far) * (1.0 - sky));
	}
	if (missing > 0.5) o = mix(o, mv_fog_col.rgb, 0.75 * (1.0 - exp(-far / 700.0)));
	return o;
}

void fragment() {
	vec2 rim2 = min(UV, 1.0 - UV) * vec2(1.25, 2.3);          // metres from the frame
	float rim = min(rim2.x, UV.y > 0.5 ? rim2.y + 0.4 : rim2.y);
	float t = mv_wind.w;
	vec2 bend = vec2(sin(t * 1.3 + UV.y * 9.0), cos(t * 1.1 + UV.x * 7.0)) * 0.0016 * (1.0 - smoothstep(0.0, 0.35, rim));
	vec2 su = clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999));
	float z = textureLod(depth_tex, su, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(su * 2.0 - 1.0, mv_clip_depth(z), 1.0);
	vec3 dir = normalize(v.xyz * (v.w < 0.0 ? -1.0 : 1.0));
	float far = abs(v.w) > 1e-6 ? min(length(v.xyz / v.w), 6000.0) : 6000.0;       // the sky lies at no distance: keep it finite
	vec3 w = (INV_VIEW_MATRIX * vec4(dir * far, 1.0)).xyz;
	vec3 g = cross(dFdy(w), dFdx(w));
	float gl = length(g), up = gl > 1e-8 && far < 3000.0 ? abs(g.y) / gl : 1.0;
	vec3 c = max(mv_linear_input(textureLod(screen_tex, su, 0.0).rgb), vec3(0.0));
	vec3 o = mix(c, repaint(c, w, up, far), open_);
	vec3 ray = normalize(world_pos - CAMERA_POSITION_WORLD);
	float pix = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float bright = 0.34 + 0.95 * mv_light.y * clamp(mv_lum(mv_sun_col) * 0.32, 0.0, 1.0) + 0.10 * mv_sky.y;
	for (int i = 0; i < 4; i++) {
		float deep = 0.35 + 1.1 * float(i) + 0.4 * float(i * i);
		if (deep > far - length(VERTEX) + 0.3) break;                    // not in front of what stands nearer
		vec4 q = falling(CAMERA_POSITION_WORLD, ray, deep, 0.42 + 0.16 * float(i), float(i) * 7.7, pix);
		o = mix(o, q.rgb * bright, q.a * open_ * (1.0 - 0.13 * float(i)));
	}
	vec3 glow = season == 0 ? vec3(1.0, 0.80, 0.86) : season == 1 ? vec3(1.0, 0.86, 0.50) : season == 2 ? vec3(1.0, 0.62, 0.28) : vec3(0.72, 0.88, 1.0);
	o += glow * (exp(-rim * 13.0) * (0.22 + 0.30 * mv_sky.x) + 0.035 * mv_sky.x) * open_;
	ALBEDO = mv_surface_out(o);
}
