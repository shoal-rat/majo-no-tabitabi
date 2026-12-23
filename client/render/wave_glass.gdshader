shader_type spatial;
// Volcanic glass that froze while it ran (systems/regions/places/glass_slope.gd). How much light comes through follows how
// thick it is: clear sea-green at the torn lip, deep teal further in, black at the foot, with the paler flow lines of the
// melt running along it. The sky lies on it as on dark water, bright on the edges between two flutes. Froth on it is
// pumice, dull and white. A sounding flute lights up from its foot to the lip (wave), a cast of fire wakes the heat it was
// born with (heat). Opaque: what seems to shine through is the sky behind it, worked out, so it stands right in every
// other picture that is made of the scene.
// UV: x which flute and where in it, y along the flow (1 = the lip). UV2.x thickness (m). COLOR.r a tone, g froth.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 wave = vec4(0.0);                              // which flute, how far the light has run 0..1, how many wide, how strong
uniform vec4 heat = vec4(0.0, 0.0, 1.0, 0.0);               // where it was heated (x, z), how far (m), how much is left 0..1
uniform vec3 stain = vec3(2.9, 0.92, 0.74);                 // what a metre of it swallows

varying vec3 world_pos;

vec3 heaven(vec3 d, vec3 sun_dir) {                         // the sky seen that way; earth below it
	vec3 c = mix(mv_hor * 1.02, mv_zen, smoothstep(0.02, 0.6, d.y));
	return mix(mv_hemi_gnd * 0.42, c, smoothstep(-0.20, 0.05, d.y));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 eye = normalize(world_pos - INV_VIEW_MATRIX[3].xyz);
	float px = fwidth(UV.x) + 1e-5, fine_k = 1.0 - smoothstep(0.10, 0.45, px);
	// the melt's flow: broad pale and dark lanes along the flutes, finer threads in them near by
	vec4 lane = texture(look_noise, vec2(UV.x * 0.083, UV.y * 0.33));
	float thread = texture(look_noise, vec2(UV.x * 0.9, UV.y * 0.8 + 0.4)).b;
	float melt = mix(lane.g, thread, 0.35 * fine_k);
	float place = abs(fract(UV.x) * 2.0 - 1.0), rim = smoothstep(1.0 - max(0.10, 1.6 * px), 1.0, place) * (1.0 - smoothstep(0.25, 0.9, px));
	n = normalize(n + (vec3(lane.b, lane.r, lane.a) - 0.5) * 0.16 + (vec3(thread, melt, lane.g) - 0.5) * 0.10 * fine_k);

	float deep = max(UV2.x, 0.03) * mix(0.45, 1.5, smoothstep(0.32, 0.66, melt));
	vec3 through = exp(-deep * stain) * mix(0.92, 1.0, COLOR.r);
	float sees = clamp(dot(-eye, n), 0.0, 1.0), skin = 0.045 + 0.955 * pow(1.0 - sees, 4.2);
	vec3 bent = refract(eye, n, 0.70), back = reflect(eye, n);
	bent = dot(bent, bent) < 0.1 ? eye : bent;
	vec3 lies = heaven(back, mv_sun_dir);
	lies += mv_sun_col * 0.09 * smoothstep(0.52, 0.72, texture(look_noise, back.xz * 0.27 + mv_wind.w * 0.0008).r) * smoothstep(0.05, 0.4, back.y);
	float sun = pow(max(0.0, dot(back, mv_sun_dir)), 480.0) + 0.035 * pow(max(0.0, dot(back, mv_sun_dir)), 18.0);
	float shine = pow(max(0.0, dot(eye, mv_sun_dir)), 5.0), other = clamp(0.35 - 0.65 * dot(n, mv_sun_dir), 0.0, 1.0);   // the sun behind it

	float froth = smoothstep(0.35, 0.75, COLOR.g + (texture(look_noise, world_pos.xy * 0.31 + world_pos.z * 0.23).g - 0.5) * 0.9 * step(0.001, COLOR.g));
	float pore = texture(look_noise, world_pos.xz * 0.9 + world_pos.y * 0.7).b;

	float run = wave.w * exp(-pow((UV.x - wave.x) / max(wave.z, 0.1), 2.0)) * (0.35 + 0.65 * exp(-pow((UV.y - wave.y) * 4.0, 2.0)));
	float d = length(world_pos.xz - heat.xy), h = heat.w * (1.0 - smoothstep(heat.z * 0.4, heat.z, d + (melt - 0.5) * 9.0));
	vec3 ember = mix(vec3(0.80, 0.09, 0.02), vec3(1.0, 0.60, 0.17), h * h) * h * (0.20 + 0.9 * smoothstep(0.40, 0.70, melt) + 0.6 * rim);

	ALBEDO = mix(vec3(0.012, 0.030, 0.040) + vec3(0.05, 0.13, 0.14) * through.g * through.g, vec3(0.74, 0.79, 0.82) * (0.80 + 0.32 * pore), froth);
	vec3 light_in = heaven(bent, mv_sun_dir) * (0.80 + 0.35 * mv_light.y) + mv_sun_col * (0.30 * other + 0.55 * shine) * mv_light.y;
	EMISSION = (light_in * through * (1.0 - skin) * 0.86 + lies * skin * (0.80 + 0.20 * mv_light.y) + mv_sun_col * sun * 0.6 * mv_light.y
		+ lies * rim * 0.16 * (1.0 - skin)) * (1.0 - froth)
		+ (vec3(0.42, 0.92, 1.0) * (0.35 + 0.9 * rim) + 0.35) * run * (0.55 + 0.45 * through.g) + ember * 1.6;
	ROUGHNESS = 0.2;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		float key = smoothstep(-0.05, 0.55, dot(NORMAL, LIGHT));
		DIFFUSE_LIGHT += (mv_ambient(n, key * ATTENUATION, 0.9) + LIGHT_COLOR * key * ATTENUATION) / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.3 + 0.7 * max(0.0, dot(NORMAL, LIGHT))) / PI;
	}
}
