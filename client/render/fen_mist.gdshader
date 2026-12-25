shader_type spatial;
// The ground mist of the Lampwick Fen (systems/regions/places/lampwick_fen.gd): four soft sheets, one above the other
// from the water to a child's height, torn into slow banks. Each lit wick thins it (thick). At night the cold light of
// the wicks lies in it. UV.x: 1 inside, 0 at the fen's rim. UV2.x: which sheet, 0 the lowest .. 1.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert;
#include "res://render/depth.gdshaderinc"
#include "res://render/look.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float thick = 1.0;
uniform float fine = 1.0;                              // how much smaller its banks are than the fen's (over a tarn)
uniform float soft = 5.0;                              // m to what stands behind it, until it is whole
uniform vec4 glow = vec4(-352.0, 86.0, 0.0, 60.0);     // where the wicks stand (x, z), how brightly they burn, how far
uniform vec3 shine = vec3(0.07, 0.30, 0.40);           // the colour of their light

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float layer = UV2.x, t = mv_wind.w, dist = length(VERTEX);
	vec2 xz = world_pos.xz * fine, run = mv_wind.xy * t * (0.30 + 0.35 * layer);
	float n1 = texture(look_noise, (xz - run) / 96.0 + layer * 0.37).r;
	float n2 = texture(look_noise, (xz - run * 1.8) / 31.0 + layer * 0.61).g;
	float n3 = texture(look_noise, (xz + run * 0.6) / 11.0 + layer * 0.17).b;
	float bank = n1 * 0.56 + n2 * 0.30 + n3 * 0.14;
	float d = smoothstep(0.34 + 0.08 * layer, 0.74 + 0.06 * layer, bank + 0.05 * UV.x) * mix(0.17, 0.085, layer);
	// the flatter one looks through a sheet, the longer the way inside it: thin from above, a white band far off
	float flat_ = abs(dot(normalize(VERTEX), normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz)));
	d = 1.0 - exp(-d / max(flat_, 0.16));
	d *= UV.x * thick;
	// soft where it meets the ground, a stem, her: and open round the eye
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mv_clip_depth(depth), 1.0);
	float behind = VERTEX.z - vp.z / vp.w;
	d *= smoothstep(0.0, 1.0, behind / soft);
	d *= smoothstep(1.5, 13.0, dist);
	vec2 off = world_pos.xz - glow.xy;
	float near_wicks = exp(-dot(off, off) / (glow.w * glow.w)) * glow.z;
	// far off it is one with the air over the land; near by it is the blue of the water it rises from
	ALBEDO = mix(vec3(0.46, 0.62, 0.84), vec3(0.78, 0.87, 0.96), smoothstep(0.30, 0.72, bank)) * mix(1.0, 0.86, layer * 0.0 + mv_sky.y);
	EMISSION = shine * near_wicks * (0.4 + 0.9 * bank);
	// (a sheet level with the eye is a line across the whole picture: there it is only a breath)
	ALPHA = clamp(d, 0.0, mix(0.05, 0.34, smoothstep(0.012, 0.10, flat_)));
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// the sun stands in it: brighter looking towards it
		float into = pow(max(0.0, dot(-VIEW, LIGHT)), 6.0);
		DIFFUSE_LIGHT += LIGHT_COLOR * (0.36 + 0.30 * ATTENUATION + 0.55 * into * ATTENUATION) / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.5 / PI;
	}
}
