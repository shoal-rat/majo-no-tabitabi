// The cloud deck over the world (web render/post.js depth composite + render/cloud-shafts.js beams): one full-screen
// pass in the sky's view that
//  1. marches the deck along each pixel's ray up to the scene depth, so a rider above the clouds sees the City of
//     Magic's gate, towers and walls sink into a dense bank and come back in the openings (the sky dome only draws
//     clouds over the sky);
//  2. adds the light of sunbeams through the cloud gaps in the humid air under the deck (web BEAM_FRAG): each step
//     looks up the sun-column survey (cloud_column.gdshader, drawn by systems/weather/weather.gd) at its sun foot;
//     the air is lit where the column is clear, and glows where its column passes the rim of an opening or is
//     brighter than the shade around it, so uniformly clear weather adds no veil.
// The deck's density is cloud_density.gdshaderinc (render/sky.gdshader's); systems/weather/weather.gd copies its uniforms.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
#include "res://render/depth.gdshaderinc"

#include "res://render/look.gdshaderinc"
#include "res://systems/weather/cloud_density.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 cloud_lit = vec3(1.25);
uniform vec3 cloud_sh = vec3(0.27, 0.42, 0.64);
uniform vec3 hor_col = vec3(0.25, 0.6, 0.8);
uniform float sun_vis = 1.0;
uniform int cloud_steps = 7;
uniform bool deck = true;                 // march the deck over the geometry (off far below it)
uniform float shaft_k = 0.0;              // web sky.js shaftK (0 = no beams)
uniform vec3 shaft_col = vec3(1.0, 0.85, 0.6);
uniform int beam_steps = 8;
uniform int air_taps = 4;                 // screen-space taps toward the sun per air test (0 = no air shadow)
uniform int air_tests = 5;                // air tests per pixel at most
uniform vec4 air_box = vec4(0.0, 0.0, 0.0, 0.0);   // the web's first sun cascade: centre xyz, half width (m); 0 = off
uniform float sea_level = 0.0;
// the sun-column survey (web mvCloudSunMap / mvCloudSunBox): rgba = broad, near transmittance, broad, near rim
uniform sampler2D column_map : filter_linear, repeat_disable;
uniform sampler2D column_blur : filter_linear, repeat_disable;   // r, g = the broad transmittance blurred (mips 3, 4.8)
uniform vec4 column_box = vec4(0.0, 0.0, 0.0002, 0.0);          // corner x, z (m), 1 / span, ready

const vec3 MOON_GLOW = vec3(0.74, 0.82, 1.0);   // render/sky.gdshader's (the Moon's silver lining)

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);   // the 1 x 1 quad covers the screen
	// the deck and the beams are the view's own (web post.js / cloud-shafts.js run after the scene): the water's mirror
	// (systems/water/mirror.gd, the only camera without render layers 18-20) leaves them out, or they would cover its
	// sky with alpha and lay their haze over the reflected banks
	if ((CAMERA_VISIBLE_LAYERS & MV_MIRROR_LAYERS) == 0u) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	}
}

// the deck between lo and hi along the ray (web traceCloud, the opaque composite stopping at the scene)
vec4 trace(vec3 cam, vec3 dir, float lo, float hi) {
	// lit from the sun's side, by night from the Moon's (render/sky.gdshader trace_cloud)
	float mk = mv_moon_k();
	vec3 sun = normalize(vec3(mv_sun_dir.x, max(0.18, mv_sun_dir.y), mv_sun_dir.z));
	sun = normalize(mix(sun, normalize(vec3(mv_moon.x, max(0.18, mv_moon.y), mv_moon.z)), mk));
	float glare = pow(max(dot(dir, sun), 0.0), 9.0) * sun_vis;
	float mc = max(dot(dir, mv_moon.xyz), 0.0);
	float silver = mk * (pow(mc, 900.0) * 2.2 + pow(mc, 60.0) * 0.55 + pow(mc, 8.0) * 0.07);
	float span = hi - lo;
	float grazing = smoothstep(220.0, 540.0, span);
	vec2 shells = mv_cloud_shells(cloud_steps, lo);
	float start = lo;
	float tr = 1.0;
	vec3 acc = vec3(0.0);
	float dark = max(mv_sky.x, mv_sky.w * 0.92);
	float clear = (1.0 - mv_sky.z) * (1.0 - mv_sky.x);
	for (int i = 0; i < 64; i++) {
		if (start >= hi) break;
		float end = min(hi, shells.x - 88.0);
		float step_len = max(0.0, end - start);
		float t = 0.5 * (start + end);
		start = end;
		shells.x *= shells.y;
		vec3 p = cam + dir * t;
		// Use the mean field for unresolved billows at the far end of the ray.
		float keep = 1.0 - smoothstep(25.0, 70.0, step_len);
		float den = mix(keep < 1.0 ? cloud_density_mean(p) : 0.0,
			keep > 0.0 ? cloud_density(p) : 0.0, keep);
		if (den < 0.008) continue;
		float h = clamp((p.y - mv_cloud.y) / CLOUD_DEPTH, 0.0, 1.0);
		vec3 q = p + sun * mix(17.0, 28.0, grazing);
		float ext = 1.45 + 0.95 * grazing;
		float shadow = mix(keep < 1.0 ? exp(-ext * cloud_density_mean(q)) : 1.0,
			keep > 0.0 ? exp(-ext * cloud_density(q)) : 1.0, keep);
		float facing = clamp(0.05 + 0.58 * h + 0.46 * shadow, 0.0, 1.0);
		// the dome's clear-day bellies and crowns (r19), so the deck matches the sky where they meet at the horizon
		vec3 belly = mix(cloud_sh, CLEAR_BELLY * mv_lum(cloud_sh) / 0.4, clear * (1.0 - mv_sky.y));
		vec3 crown = cloud_lit * (1.0 + 0.25 * mk) * mix(vec3(1.0), CLEAR_CROWN, clear * (1.0 - mv_sky.y));
		vec3 pigment = mix(belly, crown, mix(smoothstep(0.12, 0.93, facing), 0.34 * smoothstep(0.21, 0.45, facing) + 0.66 * smoothstep(0.476, 0.71, facing), clear));
		float lip = shadow * (1.0 - smoothstep(0.12, 0.68, den)) * smoothstep(0.22, 0.66, h);
		pigment += vec3(1.0, 0.92, 0.75) * lip * (0.31 + glare * 0.75) * clear;
		float grey = mv_sky.z * (1.0 - 0.72 * smoothstep(0.38, 0.92, h) * shadow);
		pigment *= mix(vec3(1.0 + 0.07 * mv_sky.y, 1.0, 1.0 - 0.07 * mv_sky.y), vec3(0.49, 0.56, 0.66), grey);
		pigment += cloud_lit * 0.27 * glare * shadow * (1.0 - den * 0.65) * (1.0 - mv_sky.w);
		pigment *= mix(vec3(1.0), vec3(0.24, 0.31, 0.42), dark);
		pigment += MOON_GLOW * silver * (1.0 - smoothstep(0.0, 0.7, den)) * (1.0 - 0.6 * mv_sky.z);
		pigment = mix(pigment, hor_col, 0.48 * smoothstep(800.0, 3200.0, t));
		float opacity = 1.0 - exp(-den * step_len * 0.079);
		acc += tr * opacity * pigment;
		tr *= 1.0 - opacity;
		if (tr < 0.015) break;
	}
	return vec4(acc, 1.0 - tr);
}

// web mvSunFoot / mvSunEdge / mvSunColumn: where the sun's ray through a point of air crosses the cloud base, in the
// survey's uv; the survey's fade at its border; the column there (x = transmittance, y = rim), from the near survey
// round the camera and the broad one past it
vec2 sun_foot(vec3 p) {
	return (p.xz + mv_sun_dir.xz * ((mv_cloud.y - p.y) / max(0.055, mv_sun_dir.y)) - column_box.xy) * column_box.z;
}
float sun_edge(vec2 uv) {
	vec2 e = min(uv, 1.0 - uv);
	return smoothstep(0.0, 0.05, min(e.x, e.y)) * column_box.w;
}
vec2 sun_column(vec2 uv) {
	vec2 near_uv = (uv - 0.5) * 4.0 + 0.5;
	vec2 border = min(near_uv, 1.0 - near_uv);
	float blend = smoothstep(0.015, 0.12, min(border.x, border.y));
	if (blend <= 0.001) return textureLod(column_map, uv, 0.0).rb;
	vec2 near_light = textureLod(column_map, near_uv, 0.0).ga;
	if (blend >= 0.999) return near_light;
	return mix(textureLod(column_map, uv, 0.0).rb, near_light, blend);
}

// Is the air at point p in a cast shadow? (web BEAM_FRAG nearbyOcclusion: air in a cast shadow scatters nothing.)
// The web reads its sun shadow map at the point; a Godot shader cannot, so this marches from p toward the sun through
// the scene's depth: a tap that lands 0.25-9 m behind the surface seen there is inside a house, a wall or a crown.
// Taps off the screen, into the open sky or behind the camera tell nothing. 1 = lit, 0 = shaded. p_v and sun_v are in
// view space; zr, wr are the inverse projection's z and w rows (the view depth of a depth-buffer value).
// Only the air in the web's first sun cascade is tested (air_box), where its rims sit next to her.
float air_sun(vec3 p_v, vec3 sun_v, mat4 proj, vec4 zr, vec4 wr) {
	for (int k = 0; k < 8; k++) {
		if (k >= air_taps) break;
		float f = float(k + 1) / float(air_taps);
		vec3 v = p_v + sun_v * (0.6 + 26.0 * f * f);  // 0.6 .. 26.6 m: from the eaves up to the roof line
		if (v.z > -0.2) continue;                      // behind the camera
		vec4 c = proj * vec4(v, 1.0);
		vec2 uv = c.xy / c.w * 0.5 + 0.5;
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) continue;
		float zb = textureLod(depth_tex, uv, 0.0).r;
		if (zb <= 0.0000005) continue;                 // open sky
		vec4 n = vec4(uv * 2.0 - 1.0, mv_clip_depth(zb), 1.0);
		float behind = -v.z + dot(zr, n) / dot(wr, n); // metres the tap lies behind the surface seen there
		if (behind > 0.25 && behind < 9.0) return 0.0;
	}
	return 1.0;
}

void fragment() {
	float zb = texture(depth_tex, SCREEN_UV).r;
	bool open_sky = zb <= 0.0000005;   // reverse depth: the far plane is 0
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 dir;
	float st;
	if (open_sky) {
		vec4 far_p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
		dir = normalize((INV_VIEW_MATRIX * vec4(far_p.xyz / far_p.w, 0.0)).xyz);
		// nothing opaque: the sea (transparent, not in the depth buffer) or the sky; downward rays stop at sea level
		st = dir.y < -0.0001 ? (sea_level - cam.y) / dir.y : 1e6;
	} else {
		vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mv_clip_depth(zb), 1.0);
		vec3 to = (INV_VIEW_MATRIX * vec4(vp.xyz / vp.w, 0.0)).xyz;
		st = length(to);
		dir = to / max(st, 0.0001);
	}
	float share = open_sky ? 1.0 - smoothstep(-0.02, 0.02, dir.y) : 1.0;
	vec4 cloud = vec4(0.0);
	if (deck && share > 0.0) {
		float dy = abs(dir.y) < 0.0001 ? (dir.y < 0.0 ? -0.0001 : 0.0001) : dir.y;
		float a = (mv_cloud.y - cam.y) / dy, b = (mv_cloud.y + CLOUD_DEPTH - cam.y) / dy;
		float lo = max(0.0, min(a, b)), hi = min(min(3200.0, max(a, b)), st);
		if (hi > lo + 0.05) cloud = mv_cloud_share(trace(cam, dir, lo, hi), share);
		// open rays under eye level were the dome's before r22 (sky veil_below): its horizon haze over its clouds comes
		// along, so the two meet at eye level without a seam; over the land the deck stays as it was
		if (open_sky) cloud.rgb = mix(cloud.rgb, mv_fog_col * 1.04 * cloud.a, mv_horizon_haze(dir.y));
	}
	vec3 beams = vec3(0.0);
	vec3 air_r = vec3(1.0, 0.0, 0.0), air_u = vec3(0.0, 1.0, 0.0);
	if (shaft_k > 0.001 && column_box.w > 0.5) {
		// only the humid air under the deck scatters; stop at the scene or the cloud base (web BEAM_FRAG)
		float reach = min(st, 820.0);
		float ceiling = mv_cloud.y + 2.5, start = 0.0;
		if (dir.y > 0.0001) reach = clamp((ceiling - cam.y) / dir.y, 0.0, reach);
		if (dir.y < -0.0001) start = max(0.0, (ceiling - cam.y) / dir.y);
		float span = max(0.0, reach - start);
		float energy = 0.0;
		// the light space of the web's sun cascades (render/shadows.js: right = (-fwd.z, 0, fwd.x), up = right x fwd)
		vec3 air_f = -mv_sun_dir;
		air_r = normalize(vec3(-air_f.z, 0.0, air_f.x));
		air_u = cross(air_r, air_f);
		// the ray and the sun in view space, for the air test's taps; one test serves the steps up to half as far again
		// (at least 2 m; the near steps lie a few dm apart), so a pixel tests its air 3-5 times (air_tests at most)
		vec3 ray_v = mat3(VIEW_MATRIX) * dir, sun_v = mat3(VIEW_MATRIX) * mv_sun_dir;
		mat4 ip = INV_PROJECTION_MATRIX;
		vec4 zr = vec4(ip[0].z, ip[1].z, ip[2].z, ip[3].z), wr = vec4(ip[0].w, ip[1].w, ip[2].w, ip[3].w);
		float air_v = 1.0, air_at = -1e6;
		int air_n = 0;
		if (span > 0.01) {
			// metres the sun foot sweeps over the survey per metre of ray: a step longer than the survey's grain takes
			// its mean (column_blur) instead of one point, as the web's 29 jittered steps and resolve blur average it
			float sweep = length(dir.xz - mv_sun_dir.xz * (dir.y / max(0.055, mv_sun_dir.y)));
			for (int i = 0; i < 32; i++) {
				if (i >= beam_steps) break;
				float a = float(i) / float(beam_steps), b = float(i + 1) / float(beam_steps);
				a = mix(a, a * a, 0.79);
				b = mix(b, b * b, 0.79);
				float t = start + mix(a, b, 0.5) * span, step_len = (b - a) * span;
				vec2 uv = sun_foot(cam + dir * t);
				vec2 near_uv = (uv - 0.5) * 4.0 + 0.5;
				vec2 field = sun_column(uv);
				float light = field.x;
				// shaded air next to a clear column makes it visible; the rim of an opening scatters most (web windows)
				vec4 around = textureLod(column_blur, uv, 0.0);
				float contrast = max(0.0, light - (around.r * 0.36 + around.g * 0.64));
				float broad = 0.17 * smoothstep(0.08, 0.72, contrast) * contrast;
				float windows = light * (broad + 1.5 * field.y) * smoothstep(0.035, 0.52, light);
				float smear = smoothstep(18.0, 110.0, sweep * step_len);
				if (smear > 0.001) {
					vec2 nb = min(near_uv, 1.0 - near_uv);
					float near_k = smoothstep(0.015, 0.12, min(nb.x, nb.y));
					float rim_mean = mix(around.b, textureLod(column_blur, near_uv, 0.0).a, near_k);
					float lb = around.r, cb = max(0.0, lb - (around.r * 0.36 + around.g * 0.64));
					float mean_w = lb * 0.17 * smoothstep(0.08, 0.72, cb) * cb * smoothstep(0.035, 0.52, lb) + 1.5 * rim_mean;
					windows = mix(windows, mean_w, smear);
				}
				float fog = exp(-t * 0.0048) * smoothstep(0.45, 7.0, t);
				// the web tests the air within 75 m of the camera against its first sun cascade, a box round her
				// (nearbyOcclusion); its edge fades over 7.5 % of the width
				if (air_taps > 0 && air_box.w > 0.0 && t < 75.0 && windows * fog > 0.0) {
					vec3 q = cam + dir * t - air_box.xyz;
					vec2 lq = vec2(dot(q, air_r), dot(q, air_u)) / (2.0 * air_box.w);
					float inside = smoothstep(0.0, 0.075, 0.5 - max(abs(lq.x), abs(lq.y)));
					if (inside > 0.0) {
						if (air_n < air_tests && fog > 0.2 && t - air_at >= max(2.0, 0.5 * t)) {
							air_v = air_sun(ray_v * t, sun_v, PROJECTION_MATRIX, zr, wr);
							air_at = t;
							air_n++;
						}
						windows *= mix(1.0, air_v, inside);
					}
				}
				energy += windows * fog * step_len * sun_edge(uv);
			}
		}
		// toward the sun, and against the land only: over open sky a beam is a streak, but for the low sun's fans
		float phase = (0.03 + 0.97 * pow(max(dot(dir, mv_sun_dir), 0.0), 5.0)) * (open_sky ? 0.5 * mv_sky.y : 1.0);
		beams = shaft_col * shaft_k * min(0.85, energy * 0.014 * phase) * smoothstep(1.0, 10.0, min(st, 820.0));
	}
	float transmittance = 1.0 - cloud.a;
	vec3 veil = cloud.rgb + beams * transmittance;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// GL adds the premultiplied layer to an encoded framebuffer. Adding
	// an encoded beam directly bleaches distant hills and water. Approximate
	// the difference of the encoded colours using a square-root transfer.
	// Estimate the backdrop from distance so transparent water can remain
	// visible without an extra screen copy or another texture unit.
	vec3 backdrop = mix(vec3(0.13), mv_fog_col, smoothstep(25.0, 340.0, st));
	vec3 delta = sqrt(max(veil + transmittance * backdrop, vec3(0.0)))
		- transmittance * sqrt(max(backdrop, vec3(0.0)));
	veil = delta * delta;
#endif
	ALBEDO = mv_surface_out(veil);
	ALPHA = cloud.a;
}
