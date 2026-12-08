// World / prop toon shader: port of the web lighting hook's sun term (veilhook.js mvSun) + ambient block.
// Knobs (web material.userData.look): look_a = (rim, spec, wrap, shadowTint), look_b = (trans, specPower, band, -).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"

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
uniform float season_snow = 0.0;
uniform float season_bark = 0.0;   // a tree's trunk (the instanced site trees): its summer green cast goes grey in winter
// the countryside's painted crop fields (web flora/fields.js; Look.world_material on the bake's "flora-fields" mesh): the
// parcel under a fragment from a 16 m grid of up to four candidates (field_grid r..a = index + 1) and two texels of
// parameters per parcel (field_par: centre x, z, axis cos, sin | half width, depth, kind, seed)
uniform bool field_paint = false;
uniform sampler2D field_grid : filter_nearest, repeat_disable;
uniform sampler2D field_par : filter_nearest, repeat_disable;
uniform vec4 field_rect = vec4(0.0, 0.0, 1.0, 16.0);   // grid origin x, z, cells across, cell m
// the web's surface detail (look.gdshaderinc mv_surface; Look.set_world_surface from the bake row's / the manifest's
// surface kind, web veilhook surfaceOf): (layer (< 0: the colour drift alone), albedo amp (0: none), bump, metres per
// tile), the fine speckle's amp
uniform vec4 surf = vec4(-1.0, 0.0, 0.0, 1.0);
uniform float surf_fine = 0.0;
uniform sampler2DArray surf_tex : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 v_wp;
varying float v_det_h;   // the surface pattern's height at the fragment (0.5 flat): shifts the cel band in light()

float fl_h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float fl_n(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(fl_h(i), fl_h(i + vec2(1.0, 0.0)), f.x), mix(fl_h(i + vec2(0.0, 1.0)), fl_h(i + vec2(1.0, 1.0)), f.x), f.y);
}
// web fields.js: lavender rows, wheat / barley combed, hay in mown stripes, poppies on green; w = the ragged rim's cover
vec4 field_colour(vec2 p) {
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
		vec3 lav = mix(vec3(0.36, 0.26, 0.62), vec3(0.46, 0.34, 0.72), n1);
		col = mix(vec3(0.24, 0.30, 0.20), lav, smoothstep(0.25, 0.7, row + 0.15 * (n2 - 0.5)));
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
	}
	return vec4(col * (0.92 + 0.16 * n2), smoothstep(0.0, 1.4, best + (n2 - 0.5) * 1.2));
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.z)) discard;   // the follow camera's near fade (look.gdshaderinc)
	vec4 c = albedo * texture(albedo_tex, UV);
	if (use_vertex_color) c *= COLOR;
	if (field_paint) {
		vec4 fc = field_colour(v_wp.xz);
		if (fc.w < fl_h(FRAGCOORD.xy)) discard;   // ragged, dithered rim
		c = vec4(fc.rgb, 1.0);
	}
	// the surface detail (web veilhook FRAG_DETAIL): colour drift, the kind's painted pattern and speckle, the shading
	// normal bent by its relief; without a kind the painted wash, a faint warm / cool macro drift, quiet by design
	v_det_h = 0.5;
	if (surf.y > 0.0 && !field_paint) {
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 cc = c.rgb;
		v_det_h = mv_surface(surf_tex, look_noise, v_wp, length(VERTEX), surf, surf_fine, cc, wn);
		c.rgb = cc;
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	} else {
		float wash = field_paint ? 0.0 : mv_fbm4(look_noise, v_wp.xz / 37.0) - 0.5;
		c.rgb *= vec3(1.0 + 0.05 * wash, 1.0, 1.0 - 0.05 * wash);
	}
	if (season_snow > 0.0 && mv_season.x > 0.001) {
		vec4 sm = mv_season_at(v_wp.xz);
		float w = sm.x * mv_season.x * step(sm.z + 0.05, v_wp.y);
		if (w > 0.001) {
			c.rgb = mix(c.rgb, vec3(mv_lum(c.rgb)) * vec3(1.02, 0.94, 0.86), 0.75 * w * season_bark);
			float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
			float nz = mv_fbm4(look_noise, v_wp.xz / 2.3 + v_wp.y * 0.21) - 0.5;
			c.rgb = mix(c.rgb, MV_SNOW, smoothstep(0.42, 0.68, up + nz * 0.35) * smoothstep(0.2, 0.6, w) * season_snow);
		}
	}
	ALBEDO = c.rgb;
	if (alpha_scissor > 0.0) { ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = alpha_scissor; }
	EMISSION = emission_col * emission_k;
	ROUGHNESS = 1.0;
	AO_LIGHT_AFFECT = mv_ao_affect(ALBEDO, length(VERTEX));   // web post.js GTAO share (look.gdshaderinc)
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);   // the env fog with the web's near fade (look.gdshaderinc)
	METALLIC = 0.0;
}

void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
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
		DIFFUSE_LIGHT += col * (lit * mix(0.17 + 0.83 * inc, planes, 0.62) + (1.0 - lit) * soft * 0.075 * sh) / PI;
		// rim toward the sun, strongest back-lit; grows in the low dusk light
		float ndv = clamp(dot(N, V), 0.0, 1.0);
		float fres = (1.0 - ndv) * (1.0 - ndv); fres *= fres;
		float back = 0.4 + 0.6 * clamp(dot(-V, L), 0.0, 1.0);
		float toL = clamp(ndl * 0.6 + 0.55, 0.0, 1.0);
		SPECULAR_LIGHT += col * mix(ALBEDO, vec3(1.0), 0.35) * (1.7 * look_a.x * fres * toL * back * sh * mv_light.z) / PI;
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
		DIFFUSE_LIGHT += mv_ambient_at(nw, lit, look_a.w, v_wp, INV_VIEW_MATRIX[3].xyz) / PI;
	} else {
		// lanterns / point lights: half-wrapped, rolled off so a lamp beside a wall never clips it white
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
