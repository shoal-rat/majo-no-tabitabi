// World / prop toon shader: port of the web lighting hook's sun term (veilhook.js mvSun) + ambient block.
// Knobs (web material.userData.look): look_a = (rim, spec, wrap, shadowTint), look_b = (trans, specPower, band, -).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool use_vertex_color = false;
uniform float alpha_scissor = 0.0;
uniform vec4 look_a = vec4(0.3, 0.0, 0.4, 1.0);
uniform vec4 look_b = vec4(0.0, 24.0, 0.0, 0.0);
uniform vec3 emission_col : source_color = vec3(0.0);
uniform float emission_k = 0.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
// world surfaces (Look.world_material) take the story's winter snow on what faces the sky, not under a roof
// (systems/look/seasons.gd); hand-built props keep their own (the story stages its own snow)
#include "res://render/country_rock.gdshaderinc"
#include "res://render/field_stone.gdshaderinc"
#include "res://render/wall.gdshaderinc"
#include "res://render/old_roof.gdshaderinc"
uniform int field_layer = 0;
uniform float season_snow = 0.0;
uniform float season_bark = 0.0;   // a tree's trunk (the instanced site trees): its summer green cast goes grey in winter
// the countryside's painted crop fields (web flora/fields.js; Look.world_material on the bake's "flora-fields" mesh): the
// parcel under a fragment from a 16 m grid of up to four candidates (field_grid r..a = index + 1) and two texels of
// parameters per parcel (field_par: centre x, z, axis cos, sin | half width, depth, kind, seed)
uniform bool field_paint = false;
uniform bool hoodoo = false;
uniform sampler2D field_grid : filter_nearest, repeat_disable;
uniform sampler2D field_par : filter_nearest, repeat_disable;
uniform vec4 field_rect = vec4(0.0, 0.0, 1.0, 16.0);   // grid origin x, z, cells across, cell m
// the web's surface detail (look.gdshaderinc mv_surface; Look.set_world_surface from the bake row's / the manifest's
// surface kind, web veilhook surfaceOf): (layer (< 0: the colour drift alone), albedo amp (0: none), bump, metres per
// tile), the fine speckle's amp
uniform vec4 surf = vec4(-1.0, 0.0, 0.0, 1.0);
uniform float surf_fine = 0.0;
uniform sampler2DArray surf_tex : filter_linear_mipmap_anisotropic, repeat_enable;
// weathering of built things (Look._weather): the ground under a fragment from the bake's terrain data texture (r =
// ground height m, mapped by ground_rect: origin x, z, size x, z; size 0 = none) and what hangs over it from
// render/tex/wall_frames.png (tools/world/wall_frames.py). weather_k 0..1: the height gradient, the shade under the
// eave and at the foot, damp and rain on the walls. The low tier leaves it off
uniform sampler2D ground_field : filter_linear, repeat_disable;
uniform vec4 ground_rect = vec4(0.0);
uniform float weather_k = 0.0;
// 20 rows of index first, three texels a 256 m chunk: corner in the chunk, corner in the atlas, size, 12 bits each
uniform sampler2D frame_map : filter_linear, repeat_disable;
// window glass in the painted parts (r17, Look._weather on "paint"): the bake merges every painted part of a building
// into one vertex-coloured material, so the panes are found by colour (blue over red, at least as blue as green) on
// upright faces; they take a dark interior and the sky / street they face, by a soft Fresnel
uniform float glass_k = 0.0;
uniform vec3 paint_from = vec3(0.0);   // a piece cut out of one place and laid in another keeps the paint of the first: the way back there (m)

varying vec3 v_wp;
varying float v_det_h;   // the surface pattern's height at the fragment (0.5 flat): shifts the cel band in light()
varying vec2 v_wall;     // how much of the sky (x) and of the sun (y) eave, balcony and ground leave a wall, for light()
varying float v_low;     // 1 all over a face: a kerb of the City's streets, no higher than a finger: its side is paving too
// The painted normal, for light(). In NORMAL the pass before the picture would need it too (the occlusion reads normals),
// and every wall would be painted twice a frame. Only where indirect light goes by it (PAINTED_DEPTH, Look.wall_brush)
varying vec3 v_bent;

float fl_h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float fl_n(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(fl_h(i), fl_h(i + vec2(1.0, 0.0)), f.x), mix(fl_h(i + vec2(0.0, 1.0)), fl_h(i + vec2(1.0, 1.0)), f.x), f.y);
}
// web fields.js: lavender rows, wheat / barley combed, hay in mown stripes, poppies on green; w = the ragged rim's cover
vec4 field_colour(vec2 p, float px) {
	ivec2 gc = ivec2(floor((p - field_rect.xy) / field_rect.w));
	ivec2 gs = textureSize(field_grid, 0);
	if (gc.x < 0 || gc.y < 0 || gc.x >= gs.x || gc.y >= gs.y) return vec4(0.0);
	vec4 ids = texelFetch(field_grid, gc, 0) * 255.0;
	float best = -1e4;
	vec4 a = vec4(0.0), b = vec4(0.0);
	for (int k = 0; k < 4; k++) {
		int id = int(ids[k] + 0.5) - 1;
		if (id < 0) continue;
		vec4 pa = texelFetch(field_par, ivec2(id, 0), 0), pb = texelFetch(field_par, ivec2(id, 1), 0);
		vec2 d = p - pa.xy;
		vec2 uv = vec2(d.x * pa.z + d.y * pa.w, -d.x * pa.w + d.y * pa.z);
		float e = min(pb.x - abs(uv.x), pb.y - abs(uv.y));
		if (e > best) { best = e; a = vec4(uv, e, 0.0); b = pb; }
	}
	if (best < -1.5) return vec4(0.0);
	float kind = b.z, seed = b.w;
	float u = a.x, v = a.y;
	float n1 = fl_n(p * 0.09 + seed * 37.0), n2 = fl_n(p * 0.6 + seed * 11.0);
	vec3 col;
	if (kind < 0.5) {
		float row = 0.5 + 0.5 * cos(TAU * v / 1.6);
		// a row is a file of round cushions, dark between them and frayed with spikes, never a band
		float bush = fl_n(vec2(u * 1.5, floor(v / 1.6 + 0.5) * 7.0) + seed * 9.0), spike = fl_n(p * 8.0);
		vec3 lav = mix(vec3(0.34, 0.26, 0.56), vec3(0.50, 0.38, 0.74), 0.45 * n1 + 0.55 * row) * (0.70 + 0.36 * bush + 0.30 * spike);
		col = mix(vec3(0.22, 0.29, 0.17), lav, smoothstep(0.34, 0.66, row + 0.42 * (bush - 0.5) + 0.40 * (spike - 0.5)));
	} else if (kind < 1.5) {
		float comb = 0.5 + 0.5 * cos(TAU * v / 1.25 + n2);
		col = mix(vec3(0.66, 0.48, 0.17), vec3(0.80, 0.62, 0.26), 0.55 * n1 + 0.25 * comb);
	} else if (kind < 2.5) {
		float comb = 0.5 + 0.5 * cos(TAU * v / 1.25 + n2);
		col = mix(vec3(0.46, 0.50, 0.20), vec3(0.62, 0.60, 0.28), 0.6 * n1 + 0.2 * comb);
	} else if (kind < 3.5) {
		float stripe = step(0.5, fract(u / 7.0));
		col = mix(vec3(0.50, 0.58, 0.24), vec3(0.64, 0.66, 0.32), stripe * 0.8 + 0.2 * n1);
	} else {
		float sp = smoothstep(0.62, 0.7, fl_n(p * 1.4 + seed * 5.0) * 0.7 + n1 * 0.4);
		col = mix(vec3(0.24, 0.42, 0.16), vec3(0.78, 0.17, 0.10), sp);
		float single = 1.0 - smoothstep(0.02, 0.09, px);      // close by: heads a hand wide, each a red of its own round a dark eye
		if (single > 0.0) {
			vec2 q = p / 0.36, at = floor(q);
			float h = fl_h(at + seed * 91.0), k = fl_h(at + 37.3), off = length(q - at - 0.5 - 0.5 * (vec2(fl_h(at + 11.9), fl_h(at + 71.1)) - 0.5));
			vec3 one = vec3(0.20, 0.36, 0.13) * (0.72 + 0.56 * fl_n(p * 7.0));
			float head = step(h, mix(0.16, 0.80, sp)) * (1.0 - smoothstep(0.30, 0.30 + 3.0 * px + 0.03, off));
			one = mix(one, vec3(0.80, 0.19, 0.11) * (0.74 + 0.40 * k) * mix(0.42, 1.0, smoothstep(0.05, 0.13, off)), head);
			col = mix(col, one, single);
		}
	}
	return vec4(pow(col * (0.92 + 0.16 * n2), vec3(1.75)), smoothstep(0.0, 1.4, best + (n2 - 0.5) * 1.2));   // the plan's colours are the web's, brighter to the eye than to the light
}

// Staggered courses on the existing roofs only. Return a softly
// recessed joint, the bevel catching the sun, and the tone per stone.
vec3 courses(vec2 p, float seam) {
	p.x += step(1.0, mod(floor(p.y), 2.0)) * 0.5;
	vec2 fw = min(fwidth(p), vec2(0.5));
	vec2 local = fract(p);
	vec2 edge = min(local, 1.0 - local);
	vec2 cover = smoothstep(vec2(seam * 0.36), vec2(seam) + fw * 0.6, edge);
	float joint = 1.0 - cover.x * cover.y;
	float lip = 1.0 - smoothstep(seam, 2.2 * seam + fw.y, 1.0 - local.y);
	float stone = fract(52.982 * fract(dot(floor(p), vec2(0.06711, 0.005838))));
	float clear = 1.0 - smoothstep(0.12, 0.44, max(fw.x, fw.y));
	return vec3(joint, lip * (1.0 - joint), stone - 0.5) * clear;
}

// The settlement's frame under a point: x underside of the lowest cover and y of the roof, metres over the ground (99
// none), z metres to the next house wall (4 none near).
struct Frame { vec2 corner; ivec4 at; };
Frame frame_find(vec2 xz) {
	ivec2 ck = clamp(ivec2(floor((xz + 2560.0) / 256.0)), ivec2(0), ivec2(19)), t = ivec2(ck.x * 3, ck.y);
	ivec3 a = ivec3(texelFetch(frame_map, t, 0).rgb * 255.0 + 0.5);
	Frame f;
	f.at = ivec4(0);
	if (a.r == 255 || textureSize(frame_map, 0).x < 100) return f;
	ivec3 b = ivec3(texelFetch(frame_map, t + ivec2(1, 0), 0).rgb * 255.0 + 0.5), c = ivec3(texelFetch(frame_map, t + ivec2(2, 0), 0).rgb * 255.0 + 0.5);
	f.corner = vec2(ck) * 256.0 - 2564.0 + 0.5 * vec2(ivec2(a.r << 4 | a.g >> 4, (a.g & 15) << 8 | a.b));
	f.at = ivec4(b.r << 4 | b.g >> 4, (b.g & 15) << 8 | b.b, c.r << 4 | c.g >> 4, (c.g & 15) << 8 | c.b);
	return f;
}
// The nearest house's own number (0 none; from CITY on one of the City of Magic's, for its beams; LANDMARK: painted as the
// bake has it), + 128 indoors and in arcades.
const int CITY = 64, LANDMARK = 127;
int frame_house(Frame f, vec2 xz) {
	ivec2 t = ivec2((xz - f.corner) * 2.0);
	if (f.at.z == 0 || min(t.x, t.y) < 0 || t.x >= f.at.z || t.y >= f.at.w) return 0;
	return int(texelFetch(frame_map, f.at.xy + t, 0).a * 255.0 + 0.5);
}
// Metres to the next house wall, 4 none near.
float frame_wall(Frame f, vec2 xz) {
	vec2 t = (xz - f.corner) * 2.0;
	if (f.at.z == 0 || min(t.x, t.y) < 0.5 || t.x > float(f.at.z) - 0.5 || t.y > float(f.at.w) - 0.5) return 4.0;
	return textureLod(frame_map, (vec2(f.at.xy) + t) / vec2(textureSize(frame_map, 0)), 0.0).b * 4.0;
}
// What hangs over a point `above` metres up: x its shade (mv_eave), y metres to it. Four cells weighed one by one: their
// heights must not blend, an awning is not a slope up to the open sky.
vec2 frame_over(Frame f, vec2 xz, float above) {
	vec2 t = (xz - f.corner) * 2.0 - 0.5;
	ivec2 i = ivec2(floor(t));
	if (f.at.z == 0 || min(i.x, i.y) < 0 || i.x + 1 >= f.at.z || i.y + 1 >= f.at.w) return vec2(0.0, 99.0);
	vec2 k = t - vec2(i), a = texelFetch(frame_map, f.at.xy + i, 0).rg, b = texelFetch(frame_map, f.at.xy + i + ivec2(1, 0), 0).rg,
		c = texelFetch(frame_map, f.at.xy + i + ivec2(0, 1), 0).rg, d = texelFetch(frame_map, f.at.xy + i + ivec2(1, 1), 0).rg;
	vec4 low = vec4(a.x, b.x, c.x, d.x) * 25.5, roof = vec4(a.y, b.y, c.y, d.y) * 25.5;
	low += 99.0 * step(25.45, low);
	roof += 99.0 * step(25.45, roof);
	low -= above;
	roof -= above;
	vec4 w = vec4((1.0 - k.x) * (1.0 - k.y), k.x * (1.0 - k.y), (1.0 - k.x) * k.y, k.x * k.y);
	vec4 next = min(mix(vec4(9.0), low, step(vec4(-0.4), low)), mix(vec4(9.0), roof, step(vec4(-0.4), roof)));
	return vec2(dot(max(mv_eave4(low), mv_eave4(roof)), w), dot(clamp(next, vec4(0.0), vec4(9.0)), w));
}
// Along the wall at a point, for its pattern: the way baked for its house, as the wall's own normals waver from triangle
// to triangle (n = the face's normal).
vec2 frame_run(Frame f, vec2 xz, vec3 n) {
	vec2 own = normalize(vec2(n.z, -n.x) + vec2(1e-5));
	ivec2 t = ivec2((xz - f.corner) * 2.0);
	float a = atan(own.y, own.x), way = a;
	if (f.at.z > 0 && min(t.x, t.y) >= 0 && t.x < f.at.z && t.y < f.at.w) {
		int v = int(texelFetch(frame_map, f.at.xy + t + ivec2(0, textureSize(frame_map, 0).y / 2), 0).b * 255.0 + 0.5);
		way = float(v & 127) * PI / 128.0;
	}
	float turn = (a - way) / (0.5 * PI), q = floor(turn + 0.5);
	a = abs(turn - q) < 0.13 ? way + q * 0.5 * PI : floor(a * 32.0 / PI + 0.5) * PI / 32.0;
	return vec2(cos(a), sin(a));
}
// The roof over a point: x eave (world height), y rise to the ridge (0 no roof known), z the way the eave runs (radians),
// w metres to where something rises over it.
vec4 frame_roof(Frame f, vec2 xz) {
	vec2 t = (xz - f.corner) * 2.0;
	if (f.at.z == 0 || min(t.x, t.y) < 0.5 || t.x > float(f.at.z) - 0.5 || t.y > float(f.at.w) - 0.5) return vec4(0.0);
	ivec2 size = textureSize(frame_map, 0), at = f.at.xy + ivec2(0, size.y / 2);
	ivec3 v = ivec3(texelFetch(frame_map, at + ivec2(t), 0).rgb * 255.0 + 0.5);
	int e = v.r << 3 | v.g >> 5;
	if (e == 250) return vec4(0.0);                 // height 0: open ground
	return vec4(float(e) * 0.2 - 50.0, float((v.g & 31) << 1 | v.b >> 7) * 0.25, float(v.b & 127) * PI / 128.0,
		textureLod(frame_map, (vec2(at) + t) / vec2(size), 0.0).a * 4.0);
}

// The City's streets: thin bars the bake lays across the lanes as joints (their tops), and the star of eight rays let into
// the paving before the fountain, which is brass here.
const float JOINT_BARS = 30.091;
bool in_star(vec3 p) { return distance(p.xz, vec2(-2165.0, -516.0)) < 6.6; }

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (surf.x == 6.0 && weather_k > 0.0) VERTEX.y += mv_sag(v_wp);
	v_wp += paint_from;
	v_low = 0.0;
	if (surf.x == 3.0 && weather_k > 0.0 && v_wp.x < -1800.0) {
		v_low = step(v_wp.y, 30.12);
		if (abs(v_wp.y - JOINT_BARS) < 0.004) VERTEX.y -= 0.12;                     // the paving has its own joints
		else if (abs(v_wp.y - 30.18) < 0.004 && in_star(v_wp)) VERTEX.y -= 0.043;   // and nobody trips over the star
	}
}

void fragment() {
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.z) || mv_drowned(v_wp.y, CAMERA_VISIBLE_LAYERS)) discard;   // the follow camera's near fade (look.gdshaderinc)
	vec4 c = mv_colour_sample(albedo) * mv_colour_sample(texture(albedo_tex, UV));
	if (use_vertex_color) c *= COLOR;
	if (field_paint) {
		vec4 fc = field_colour(v_wp.xz, length(fwidth(v_wp.xz)));
		if (ground_rect.z > 0.0)      // a footpath goes through a field, not under it
			fc.w *= smoothstep(0.9, 1.6, textureLod(ground_field, (v_wp.xz - ground_rect.xy) / ground_rect.zw, 0.0).g + 0.6 * (fl_n(v_wp.xz * 2.3) - 0.5));
		if (fc.w < fl_h(FRAGCOORD.xy)) discard;   // ragged, dithered rim
		c = vec4(fc.rgb, 1.0);
	}
	// window glass (r17, glass_k): found on the part's own colour and face, before the painted pattern bends either
	float v_glass = 0.0;   // 0..1 how much of the fragment is a pane (its light is mostly the reflection)
	vec3 glass_refl = vec3(0.0);
	vec3 glass_c = c.rgb;
	vec3 glass_n = NORMAL, bent = NORMAL;
	if (glass_k > 0.0 && !field_paint) {
		float blue = smoothstep(1.2, 1.55, c.b / max(c.r, 0.01)) * smoothstep(0.95, 1.1, c.b / max(c.g, 0.01))
			* smoothstep(0.06, 0.14, c.b);   // not the near-black navy of iron lamp posts
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		v_glass = blue * (1.0 - smoothstep(0.3, 0.6, abs(wn.y))) * glass_k;
		if (v_glass > 0.0) {
			vec3 vd = normalize(v_wp - INV_VIEW_MATRIX[3].xyz);
			vec3 r = reflect(vd, wn);
			float ndv = clamp(dot(-vd, wn), 0.0, 1.0);
			float fres = 0.2 + 0.8 * pow(1.0 - ndv, 4.0);
			vec3 sky_r = mix(mv_fog_col * 1.15, mv_hemi_sky * vec3(0.55, 0.7, 1.0), smoothstep(0.05, 0.7, r.y));
			glass_refl = mix(mv_hemi_gnd * 0.35, sky_r, smoothstep(-0.08, 0.25, r.y)) * fres;
			glass_refl += mv_sun_col * 0.5 * pow(max(dot(r, mv_sun_dir), 0.0), 300.0);
			// A deeper reflection, a slant of sky through the leaded glass
			// and warm recessed rooms after sunset, stable under camera motion.
			float along = dot(v_wp.xz, vec2(wn.z, -wn.x));
			vec2 pane = vec2(along, v_wp.y);
			vec2 lozenge = vec2(along + v_wp.y * 0.72, along - v_wp.y * 0.72) / 0.46;
			vec2 line = abs(fract(lozenge) - 0.5);
			float lead = 1.0 - smoothstep(0.013, 0.035 + min(0.12, length(fwidth(lozenge)) * 0.3), min(line.x, line.y));
			float close = 1.0 - smoothstep(8.0, 31.0, length(VERTEX));
			float curtain = 0.5 + 0.5 * sin(13.5 * (along + 0.115 * r.x) + 0.32 * sin(pane.y * 2.7));
			float room = smoothstep(0.14, 0.34, 0.5 + 0.5 * sin(dot(floor(v_wp * vec3(0.23, 0.29, 0.23)), vec3(3.41, 5.32, 2.16))));
			float dusk = smoothstep(0.18, 0.88, mv_sky.x);
			glass_refl *= 1.0 - 0.75 * dusk;
			glass_refl += vec3(1.0, 0.44, 0.12) * (0.50 + 0.28 * curtain) * room * dusk;
			glass_c *= 1.0 - 0.85 * dusk;
			glass_refl += vec3(0.068, 0.135, 0.19) * (0.48 + 0.52 * smoothstep(0.36, 0.58, sin(along * 2.9 + pane.y * 3.8 + r.y))) * (1.0 - dusk);
			glass_refl *= 1.0 - lead * close * 0.38;
		}
	}
	// walls (docs/systems/look.md "Painted walls"): plaster, dressed stone and paving are painted by hand in metres on the
	// face, with what stands over them and how far the ground is; every other built kind takes the light and the dirt
	v_wall = vec2(1.0);
	bool hand = false;
	vec3 face_n = normalize(mat3(INV_VIEW_MATRIX) * glass_n);
	if (v_low > 0.999) {
		face_n = vec3(0.0, 1.0, 0.0);
		bent = mat3(VIEW_MATRIX) * face_n;
	}
	if (surf.x == 3.0 && weather_k > 0.0 && v_wp.x < -1800.0 && abs(v_wp.y - JOINT_BARS + 0.0055) < 0.0072 && face_n.y < 0.5) discard;
	vec2 floor_fw = fwidth(v_wp.xz);
	float rise_fw = fwidth(v_wp.y);
	// a round wall (tower, drum, well): its radius is the way along it over the turn of its normal, in steps of a third of
	// an octave so that the whole tower agrees on one
	vec2 facing = normalize(face_n.xz + vec2(1e-5));
	float slide = abs(dot(dFdx(v_wp.xz), vec2(facing.y, -facing.x))) + abs(dot(dFdy(v_wp.xz), vec2(facing.y, -facing.x)));
	float round_r = slide / max(length(dFdx(facing)) + length(dFdy(facing)), 1e-5);
	if (weather_k > 0.0 && ground_rect.z > 0.0 && !field_paint) {
		float gh = textureLod(ground_field, (v_wp.xz - ground_rect.xy) / ground_rect.zw, 0.0).r;
		float above = v_wp.y - gh, side = 1.0 - smoothstep(0.35, 0.70, abs(face_n.y));
		if (side > 0.0 && above > -0.8) {
			Frame fr = frame_find(v_wp.xz);
			vec2 out_ = facing;
			vec2 over = frame_over(fr, v_wp.xz + out_ * 0.35, above);
			int own = frame_house(fr, v_wp.xz + out_ * 0.6);
			float dry = float(own >> 7), below = over.y;           // no rain falls in a room
			v_wall = mix(vec2(1.0), mv_shade(above, over.x), side * weather_k);
			vec2 run = frame_run(fr, v_wp.xz, face_n);
			vec2 wall_p = vec2(dot(v_wp.xz, run), v_wp.y);
			if (round_r > 0.3 && round_r < 9.0) wall_p.x = atan(facing.y, facing.x) * exp2((floor(log2(round_r) * 3.0 + 0.16) + 0.34) / 3.0);
			float px = max(dot(floor_fw, abs(run)), rise_fw);
			if (surf.x == 2.0) {
				hand = true;
				float bare = 0.0, age = fract(float(own) * 0.618034 + 0.31);
				c.rgb = own > 0 && own < CITY ? mv_wash(c.rgb, own) : c.rgb * 1.12;
				c.rgb = mv_plaster(c.rgb, wall_p + vec2(float(own & 127) * 1.7, 0.0), mix(above, 4.0, dry), below, 6.5, mix(0.25, 1.1, age * age) * (1.0 - dry), px, bare);
			} else if (surf.x == 3.0) {
				hand = true;
				vec3 bed = c.rgb;
				c.rgb = mv_ashlar(bed, wall_p, mix(above, 6.0, dry), texture(wall_tex, wall_p / 5.3 + 0.41), px);
				float kerb = (1.0 - smoothstep(0.10, 0.19, above)) * step(-0.05, above);
				if (kerb > 0.0) {                                  // the side of a kerb in the street belongs to the paving, a house's foot does not
					float edge = frame_wall(fr, v_wp.xz);
					kerb *= smoothstep(0.10, 0.40, edge);
					c.rgb = mix(c.rgb, 0.88 * mv_paving(bed, v_wp.xz, edge, px), kerb);
					v_wall = mix(v_wall, vec2(0.62 + 0.30 * smoothstep(0.0, 1.3, edge), 1.0), kerb);
				}
			} else {
				if (surf.x == 1.0) {
					int no = frame_house(fr, v_wp.xz - out_ * 0.6) & 127;
					if (no < CITY) { if (dry < 0.5) c.rgb = mv_boards(c.rgb, wall_p, above, below, px); }
					else if (no < LANDMARK && above > 3.3) {               // painted once, faded in patches, flaking off the oak
						vec4 coat = texture(wall_tex, wall_p / 2.3 + 0.17);
						c.rgb = mix(mv_beam(c.rgb, no), c.rgb * 1.2, 0.8 * smoothstep(0.80, 0.86, coat.a)) * (1.0 + 0.50 * (coat.r - 0.5));
					}
				}
				vec4 nz = texture(look_noise, vec2(wall_p.x * 0.21, v_wp.y * 0.013 + 0.31));
				float grime = (1.0 - smoothstep(0.1, 0.55 + 0.75 * (nz.g * 0.6 + nz.b * 0.4), above)) * side * weather_k * (1.0 - 0.7 * dry);
				c.rgb *= mix(vec3(1.0), vec3(0.66, 0.62, 0.56), grime * 0.8 * (1.0 - v_glass));
				c.rgb *= 1.0 - 0.13 * smoothstep(0.52, 0.78, nz.b * 0.7 + nz.a * 0.3) * smoothstep(0.8, 2.2, above) * side * weather_k * (1.0 - v_glass);
			}
		} else if (surf.x == 3.0 && face_n.y > 0.98 && above > -0.8) {
			hand = true;
			float edge = above < 0.6 ? frame_wall(frame_find(v_wp.xz), v_wp.xz) + 1.2 * smoothstep(0.13, 0.24, above) : 3.0;      // a door step is no gutter
			c.rgb = abs(v_wp.y - 30.18) < 0.004 && v_wp.x < -1800.0 && in_star(v_wp)
				? vec3(0.60, 0.37, 0.10) * (0.62 + 0.9 * texture(wall_tex, v_wp.xz / 1.9).r)
				: mv_paving(c.rgb, v_wp.xz, edge, max(floor_fw.x, floor_fw.y));
			v_wall = vec2(0.62 + 0.38 * smoothstep(0.0, 1.3, edge), 1.0);
		}
		if (surf.x == 0.0 && c.g > 2.7 * c.b && c.g > 1.75 * c.r && c.g < 2.6 * c.r) {
			// hedges, tubs and flower beds of the bake are plain green lumps: their leaves are painted here
			hand = true;
			vec3 flat_ = abs(face_n);
			vec2 q = flat_.y > max(flat_.x, flat_.z) ? v_wp.xz : flat_.x > flat_.z ? v_wp.zy : v_wp.xy;      // by its main axis: a round bush turns
			// (small leaves close together, and hardly a bunch before the others: it has been clipped)
			vec4 nz = mix(vec4(0.56), vec4(texture(wall_tex, q / 0.9 + 0.4).r, texture(wall_tex, q / 2.3).grr), vec4(1.0, 1.0, 0.45, 0.45));
			vec3 leaf = mv_leaves(4.3 * q, 0.92, 0, 6.0 * max(max(floor_fw.x, floor_fw.y), rise_fw), nz, true).rgb;
			// clipped green in large bunches, dim in its heart and at the foot; leaf by leaf only within a few steps
			c.rgb = leaf * clamp(mv_lum(c.rgb) / 0.155, 0.8, 1.5) * mix(0.72, 1.12, smoothstep(0.0, 0.9, above));
		}
		vec3 raw = c.rgb;
		if (surf.x == 5.0 && above < 6.0) {                       // a stack of hay; under a roof's frame it is thatch after all
			bool stack = round_r > 0.3 && round_r < 9.0;
			c.rgb = mv_hay(c.rgb, vec2(stack ? atan(facing.y, facing.x) * 1.7 : dot(v_wp.xz, vec2(facing.y, -facing.x)), v_wp.y), above,
				max(slide, rise_fw));
			hand = true;
		}
		if ((surf.x == 6.0 || surf.x == 5.0) && above > 1.5) {
			Frame fr = frame_find(v_wp.xz);
			vec2 under = v_wp.xz - facing * (face_n.y < 0.45 ? 0.6 : 0.0);      // a tile's end hangs over the next roof below
			vec4 rf = frame_roof(fr, under);
			if (rf.y < 0.6) {                                     // the lips hang out over the eave, or over a ledge below it
				vec4 up = frame_roof(fr, under - facing * 0.6);
				if (up.y > rf.y) {
					under -= facing * 0.6;
					rf = up;
				}
			}
			if (abs(v_wp.y - rf.x - 0.5 * rf.y) > 0.5 * rf.y + 0.6) {      // the cell of a neighbour's roof, by its height: the tile's own lies up the slope
				for (float far = 0.7; far < 1.5; far += 0.6) {
					vec4 up = frame_roof(fr, under - facing * far);
					if (up.y >= 0.6 && abs(v_wp.y - up.x - 0.5 * up.y) < 0.5 * up.y + 0.6) {
						under -= facing * far;
						rf = up;
						break;
					}
				}
			}
			if (rf.y > 0.0) {
				// the pans lie in the roof's plane, the round tiles over them lean to both sides along the eave
				vec3 run = vec3(cos(rf.z), 0.0, sin(rf.z)), plane = normalize(face_n - run * dot(face_n, run) + vec3(1e-5));
				float high = v_wp.y - rf.x, id = mv_hash2(vec2(floor(rf.x * 5.0 + 0.5), rf.y * 4.0) + 3.0);
				int own = frame_house(fr, under) & 127;
				c.rgb = own != LANDMARK ? mv_kiln(raw, id, own == 0 || own >= CITY) : raw;
				if (plane.y > 0.12 && high > -0.8) {
					hand = true;
					vec2 rp = vec2(dot(v_wp.xz, run.xz), high / max(length(plane.xz), 0.25));
					float px = max(fwidth(rp.x), fwidth(rp.y));
					c.rgb = surf.x == 5.0 ? mv_thatch(c.rgb, rp, high / rf.y, rf.w, px)
						: mv_tiles(c.rgb, rp, high / rf.y, rf.w, id, 0.0, smoothstep(0.62, 0.40, plane.y), px);
					v_wall = vec2(1.0 - 0.35 * exp(-rf.w / 0.7), 1.0);
				}
			}
		}
	}
	// the surface detail (web veilhook FRAG_DETAIL): colour drift, the kind's painted pattern and speckle, the shading
	// normal bent by its relief; without a kind the painted wash, a faint warm / cool macro drift, quiet by design
	v_det_h = 0.5;
	if (hand) {
		// nothing more: no relief on a painted wall
	} else if (surf.y > 0.0 && !field_paint) {
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(bent, 0.0)).xyz);
		vec3 cc = c.rgb;
		v_det_h = mv_surface(surf_tex, look_noise, v_wp, length(VERTEX), surf, surf_fine, cc, wn);
		c.rgb = cc;
		bent = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	} else {
		float wash = field_paint ? 0.0 : mv_fbm4(look_noise, v_wp.xz / 37.0) - 0.5;
		c.rgb *= vec3(1.0 + 0.05 * wash, 1.0, 1.0 - 0.05 * wash);
	}
	if (season_snow > 0.5 && surf.y > 0.0 && length(VERTEX) < 110.0 && !field_paint && !hand) {
		vec3 face = face_n;
		float side = dot(v_wp.xz, normalize(vec2(face.z, -face.x) + vec2(1e-5)));
		float near_k = 1.0 - smoothstep(53.0, 110.0, length(VERTEX));
		if (surf.x == 6.0 && face.y > 0.24 && face.y < 0.98) {
			vec2 p = vec2(side / 0.39, v_wp.y / (0.38 * max(0.30, length(face.xz))));
			vec3 tile = courses(p, 0.036);
			c.rgb *= 1.0 + near_k * (tile.z * 0.28 - 0.45 * tile.x + 0.26 * tile.y);
			c.rgb += near_k * vec3(0.033, 0.019, 0.006) * tile.y;
		}
	}
	if (hoodoo) {
		vec3 gorge_n = normalize(mat3(INV_VIEW_MATRIX) * bent);
		vec3 gorge_rock = country_rock(v_wp, gorge_n, length(VERTEX), c.rgb);
		float gorge_bed = v_wp.y * 0.82 + 0.11 * sin(v_wp.x * 0.8) + 0.07 * sin(v_wp.z * 1.3);
		float gorge_ash = smoothstep(0.76, 0.91, sin(gorge_bed + 0.53 * sin(gorge_bed * 0.71)));
		vec3 gorge_clay = mix(vec3(0.74, 0.62, 0.74), vec3(1.1, 1.0, 0.84), smoothstep(-0.29, 0.46, gorge_n.y));
		c.rgb = mix(mix(c.rgb, gorge_rock, 0.54) * gorge_clay, vec3(0.78, 0.51, 0.311), 0.31 * gorge_ash);
	}
	if (field_layer > 0) {
		c.rgb = field_stone(v_wp, normalize(mat3(INV_VIEW_MATRIX) * glass_n), length(VERTEX), c.rgb, field_layer == 2);
	} else if (surf.x == 4.0 && season_snow > 0.5 && !field_paint) {
		c.rgb = country_rock(v_wp, normalize(mat3(INV_VIEW_MATRIX) * glass_n), length(VERTEX), c.rgb);
	}
	if (v_glass > 0.0) {   // a pane: no brush strokes, a flat face, a dark room behind it
		c.rgb = mix(c.rgb, glass_c * 0.3, v_glass);
		bent = normalize(mix(bent, glass_n, v_glass));
	}
	if (season_snow > 0.0 && mv_season.x > 0.001) {
		vec4 sm = mv_season_at(v_wp.xz);
		float w = sm.x * mv_season.x * step(sm.z + 0.05, v_wp.y);
		if (w > 0.001) {
			c.rgb = mix(c.rgb, vec3(mv_lum(c.rgb)) * vec3(1.02, 0.94, 0.86), 0.75 * w * season_bark);
			float up = (INV_VIEW_MATRIX * vec4(bent, 0.0)).y;
			float nz = mv_fbm4(look_noise, v_wp.xz / 2.3 + v_wp.y * 0.21) - 0.5;
			c.rgb = mix(c.rgb, MV_SNOW, smoothstep(0.42, 0.68, up + nz * 0.35) * smoothstep(0.2, 0.6, w) * season_snow);
		}
	}
	v_bent = normalize(bent);      // (between two corners of a round roof it is short; what is in NORMAL the engine cures itself)
#ifdef PAINTED_DEPTH
	NORMAL = bent;
#endif
	ALBEDO = c.rgb;
	if (alpha_scissor > 0.0) { ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = alpha_scissor; }
	EMISSION = mv_linear_input(emission_col) * emission_k + glass_refl * v_glass;
	ROUGHNESS = 1.0;
	AO_LIGHT_AFFECT = mv_ao_affect(ALBEDO, length(VERTEX));   // web post.js GTAO share (look.gdshaderinc)
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);   // the env fog with the web's near fade (look.gdshaderinc)
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	METALLIC = 0.0;
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	vec3 N = v_bent, L = LIGHT, V = VIEW;
	float ndl = dot(N, L);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float band = smoothstep(-0.03, 0.09, ndl + look_b.z + (v_det_h - 0.5) * 0.5 * surf.z);
		float lit = band * sh;
		float wrap = look_a.z;
		float soft = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
		float inc = clamp(ndl, 0.0, 1.0);
		float planes = 0.27 + 0.32 * smoothstep(0.16, 0.35, inc) + 0.41 * smoothstep(0.57, 0.79, inc);
		vec3 col = LIGHT_COLOR;
		DIFFUSE_LIGHT += col * (lit * v_wall.y * mix(0.17 + 0.83 * inc, planes, surf.x == 2.0 ? 0.35 : 0.62) + (1.0 - lit) * soft * 0.075 * sh) / PI;
		// rim toward the sun, strongest back-lit; grows in the low dusk light
		float ndv = clamp(dot(N, V), 0.0, 1.0);
		float fres = (1.0 - ndv) * (1.0 - ndv); fres *= fres;
		float back = 0.4 + 0.6 * clamp(dot(-V, L), 0.0, 1.0);
		float toL = clamp(ndl * 0.6 + 0.55, 0.0, 1.0);
		SPECULAR_LIGHT += col * mix(ALBEDO, vec3(1.0), 0.15) * (1.7 * look_a.x * fres * toL * back * sh * mv_light.z) / PI;
		if (look_a.y > 0.0) {
			vec3 H = normalize(L + V);
			float s = pow(clamp(dot(N, H), 0.0, 1.0), max(look_b.y, 1.0));
			SPECULAR_LIGHT += col * (look_a.y * smoothstep(0.42, 0.62, s) * lit * 0.5);
		}
		if (look_b.x > 0.0) {
			float bt = clamp(dot(-V, L), 0.0, 1.0); bt *= bt * bt;
			DIFFUSE_LIGHT += col * (look_b.x * (0.25 + bt) * (0.4 + 0.6 * sh) * clamp(0.7 - ndl * 0.5, 0.0, 1.0)) / PI;
		}
		// the whole ambient lives here (the environment's own ambient is black): see docs/systems/look.md
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		DIFFUSE_LIGHT += mv_ambient_at(nw, lit, look_a.w, v_wp, INV_VIEW_MATRIX[3].xyz) * v_wall.x / PI;
		// Rain catches the view of the sky on the horizontal faces only.
		if (surf.x == 3.0 && nw.y > 0.72) {
			float film = mv_weather.y * smoothstep(0.72, 0.99, nw.y) * smoothstep(0.19, 0.62, v_det_h);
			vec3 wet_sky = mix(mv_hemi_sky, mv_fog_col, 0.38);
			SPECULAR_LIGHT += wet_sky * film * (0.008 + 0.155 * fres) * (1.0 - 0.69 * mv_sky.x);
		}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		// lanterns / point lights: half-wrapped, rolled off so a lamp beside a wall never clips it white
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
