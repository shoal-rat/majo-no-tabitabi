// The clouds in front of the land, and sunbeams through their gaps: one full-screen pass in the 3D view that
//  1. lays the clouds' picture (cloud_view.gdshader, the one the dome shows) over whatever stands behind it, so a rider
//     above them sees towers and walls sink into a bank and peaks come out of it, and one inside goes white;
//  2. adds the light of sunbeams through the cloud gaps in the humid air under the deck (web BEAM_FRAG): each step
//     looks up the sun-column survey (cloud_column.gdshader, drawn by systems/weather/weather.gd) at its sun foot;
//     the air is lit where the column is clear, and glows where its column passes the rim of an opening or is
//     brighter than the shade around it, so uniformly clear weather adds no veil;
//  3. in the rain draws two sheets of falling streaks past the drops round the camera (rain.gdshader), and after it the
//     rainbow in front of the far land.
// Under the clouds, with neither beams nor rain, only a summit can lie in one: instead of the screen's quad weather.gd then
// shows boxes round those, and each draws what stands in it.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
#include "res://render/depth.gdshaderinc"

#include "res://render/look.gdshaderinc"
#include "res://systems/weather/cloud_look.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float sun_vis = 1.0;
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
uniform float shower = 0.0;                                      // how hard it rains here 0..1
uniform vec2 breeze = vec2(0.0);                                 // the wind that slants it (m/s)
uniform sampler2D noise4 : filter_linear_mipmap, repeat_enable;

// two sheets of rain, 18 and 50 m off: how much of it stands before a thing st metres away along the ray. Every lane round
// the eye has drops of its own pace and length, so none fall in rows.
float rain_sheets(vec3 dir, vec3 cam, float st) {
	float run = max(length(dir.xz), 0.05), climb = dir.y / run, round_k = atan(dir.z, dir.x) / TAU, a = 0.0;
	float slant = 0.06 * dot(breeze, vec2(-dir.z, dir.x) / run);   // as rain.gdshader
	for (int i = 0; i < 2; i++) {
		float r = i == 0 ? 18.0 : 50.0, y = r * climb, apart = i == 0 ? 4.5 : 7.0;   // m from one drop to the next
		float lanes = i == 0 ? 1400.0 : 2600.0, lane = lanes * (round_k + y * slant / (TAU * r)), id = floor(lane);
		vec4 h = fract((id + 331.0 * float(i) + 2000.0) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
		h += dot(h, h.wzxy + 33.33);
		h = fract((h.xxyz + h.yzzw) * h.zywx);
		float fall = (cam.y + y + mv_wind.w * (12.8 + 4.5 * h.x)) / apart + 37.0 * h.y, n = floor(fall), g = fall - n, tail = 0.24 + 0.34 * h.w;
		float gust = textureLod(noise4, vec2(round_k * 2.0 + 0.3 * float(i), (cam.y + y) / 280.0 + mv_wind.w * 0.056), 0.0).r;
		float streak = step(fract(h.z * 17.0 + n * 0.7548), 0.35 + 0.55 * smoothstep(0.35, 0.65, gust));
		streak *= smoothstep(0.0, 0.05, g) * (1.0 - smoothstep(0.25 * tail, tail, g)) * (1.0 - smoothstep(0.10, 0.42, abs(lane - id - 0.5 + (h.w - 0.5) * 0.2)));
		a += streak * smoothstep(r * 0.9, r * 1.8, st) * (i == 0 ? 0.34 : 0.26);
	}
	return a * (1.0 - smoothstep(1.2, 3.5, abs(climb)));
}

varying flat vec4 summit;   // the box's middle x, z and half its sides (m); 0 = the whole screen

void vertex() {
	bool box = VERTEX.z != 0.0;
	summit = box ? vec4(MODEL_MATRIX[3].xz, 0.5 * MODEL_MATRIX[0].x, 0.5 * MODEL_MATRIX[2].z) : vec4(0.0);
	POSITION = box ? PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)) : vec4(VERTEX.xy * 2.0, 0.0, 1.0);   // the 1 x 1 quad covers the screen
	// the deck and the beams are the view's own (web post.js / cloud-shafts.js run after the scene): the water's mirror
	// (systems/water/mirror.gd, the only camera without render layers 18-20) leaves them out, or they would cover its
	// sky with alpha and lay their haze over the reflected banks
	if ((CAMERA_VISIBLE_LAYERS & MV_MIRROR_LAYERS) == 0u) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	}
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
	if (summit.z > 0.0) {   // a box shows its far sides only, so that each pixel is drawn once
		vec2 off = abs(cam.xz + dir.xz * st - summit.xy);
		if (FRONT_FACING || open_sky || off.x > summit.z || off.y > summit.w) discard;
	}
	// over the open sky the dome has drawn them already
	float far;
	vec4 cloud = cloud_seen(SCREEN_UV, far);
	cloud.a *= (1.0 - exp(-max(st - far, 0.0) / FOG_M)) * (open_sky ? smoothstep(0.0, -0.01, dir.y) : 1.0);
	cloud.rgb = cloud.a > 0.0 ? cloud_colour(cloud.rgb, mv_dome(dir)) * cloud.a : vec3(0.0);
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
	vec4 arc = rainbow(dir) * smoothstep(200.0, 1100.0, st) * (open_sky ? smoothstep(0.0, -0.01, dir.y) : 1.0);
	float transmittance = (1.0 - cloud.a) * (1.0 - 0.45 * arc.a);
	vec3 veil = cloud.rgb + (arc.rgb + beams) * (1.0 - cloud.a);
	if (shower > 0.0) {
		float wet = shower * rain_sheets(dir, cam, st);
		veil = mix(veil, vec3(0.578, 0.687, 0.823) * clamp(mv_lum(mv_hemi_sky) * 0.9 + mv_lum(mv_sun_col) * 0.087, 0.06, 1.0), wet);
		transmittance *= 1.0 - wet;
	}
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
	ALPHA = 1.0 - transmittance;
}
