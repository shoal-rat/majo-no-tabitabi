// The cloud deck over the world (web render/post.js depth composite + render/cloud-shafts.js beams, simplified): one
// full-screen pass in the sky's view that
//  1. marches the deck along each pixel's ray up to the scene depth, so a rider above the clouds sees the City of
//     Magic's gate, towers and walls sink into a dense bank and come back in the openings (the sky dome only draws
//     clouds over the sky);
//  2. adds the light of sunbeams through the cloud gaps in the humid air under the deck (web shaftK / shaftCol:
//     only where an opening is brighter than the shade around it, so uniformly clear weather adds no veil).
// cloud_density is render/sky.gdshader's (keep the two in step); systems/weather/weather.gd copies its uniforms.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

#include "res://render/look.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D noise4 : filter_linear_mipmap, repeat_enable;
uniform sampler3D cloud3d : filter_linear, repeat_enable;
uniform vec4 cloud_shape = vec4(0.52, 0.4, 1.0, 0.0);   // threshold, sheet fraction, extinction, billow phase
uniform vec3 cloud_lit = vec3(1.25);
uniform vec3 cloud_sh = vec3(0.27, 0.42, 0.64);
uniform vec3 hor_col = vec3(0.25, 0.6, 0.8);
uniform float sun_vis = 1.0;
uniform int cloud_steps = 7;
uniform bool deck = true;                 // march the deck over the geometry (off far below it)
uniform float shaft_k = 0.0;              // web sky.js shaftK (0 = no beams)
uniform vec3 shaft_col = vec3(1.0, 0.85, 0.6);
uniform int beam_steps = 8;
uniform float sea_level = 0.0;

const float CLOUD_DEPTH = 66.0;
const vec3 MOON_GLOW = vec3(0.74, 0.82, 1.0);   // render/sky.gdshader's (the Moon's silver lining)

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);   // the 1 x 1 quad covers the screen
}

float cloud_density(vec3 p) {
	float h = (p.y - mv_cloud.y) / CLOUD_DEPTH;
	if (h <= 0.0 || h >= 1.0) return 0.0;
	float weather = mv_cloud_macro_lod(noise4, p.xz, 0.0);
	vec2 adv = p.xz + mix(mv_cloud_flow.xy, mv_cloud_flow.zw, h * (0.5 + 0.5 * h));
	vec3 v = vec3(adv.x, 125.0 + h * 108.0, adv.y) / 330.0;
	float billow = textureLod(cloud3d, v + vec3(0.0, cloud_shape.w * 0.3, 0.0), 0.0).r;
	float detail = textureLod(cloud3d, v * 3.13 + vec3(0.17, cloud_shape.w, 0.45), 0.0).r;
	float shape_k = mix(0.31, 0.22, cloud_shape.y);
	float ruffle = mix(0.55, 0.26, cloud_shape.y);
	float body = weather - mv_cloud.x + ruffle * (billow - 0.45) + 0.105 * (detail - 0.5);
	float d = smoothstep(-0.022, 0.115, body - shape_k * h * h);
	return d * smoothstep(0.0, 0.15, h) * (1.0 - smoothstep(0.8, 1.0, h)) * cloud_shape.z;
}

// the deck between lo and hi along the ray (web traceCloud, the opaque composite stopping at the scene)
vec4 trace(vec3 cam, vec3 dir, float lo, float hi, float jitter) {
	// lit from the sun's side, by night from the Moon's (render/sky.gdshader trace_cloud)
	float mk = mv_moon_k();
	vec3 sun = normalize(vec3(mv_sun_dir.x, max(0.18, mv_sun_dir.y), mv_sun_dir.z));
	sun = normalize(mix(sun, normalize(vec3(mv_moon.x, max(0.18, mv_moon.y), mv_moon.z)), mk));
	float glare = pow(max(dot(dir, sun), 0.0), 9.0) * sun_vis;
	float mc = max(dot(dir, mv_moon.xyz), 0.0);
	float silver = mk * (pow(mc, 900.0) * 2.2 + pow(mc, 60.0) * 0.55 + pow(mc, 8.0) * 0.07);
	float span = hi - lo;
	float grazing = smoothstep(220.0, 540.0, span);
	int samples = int(float(cloud_steps) * (1.0 + 2.2 * grazing) + 0.5);
	float tr = 1.0;
	vec3 acc = vec3(0.0);
	float dark = max(mv_sky.x, mv_sky.w * 0.92);
	for (int i = 0; i < 40; i++) {
		if (i >= samples) break;
		float f = float(i) / float(samples), g = float(i + 1) / float(samples);
		float a = mix(f, f * f, 0.52), b = mix(g, g * g, 0.52);
		float step_len = (b - a) * span;
		float phase = fract(jitter + 0.5 + float(i) * 0.61803399) - 0.5;
		float t = mix(lo, hi, mix(a, b, 0.5 + phase * 0.86 * smoothstep(8.0, 40.0, step_len)));
		vec3 p = cam + dir * t;
		float den = cloud_density(p);
		if (den < 0.008) continue;
		float h = clamp((p.y - mv_cloud.y) / CLOUD_DEPTH, 0.0, 1.0);
		float shadow = exp(-(1.45 + 0.95 * grazing) * cloud_density(p + sun * mix(17.0, 28.0, grazing)));
		float facing = clamp(0.05 + 0.58 * h + 0.46 * shadow, 0.0, 1.0);
		vec3 pigment = mix(cloud_sh, cloud_lit * (1.0 + 0.25 * mk), smoothstep(0.12, 0.93, facing));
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

// direct sun through the deck above a point of air (1 = an opening): the cloud shadow's own soft edge
float sun_through(vec2 foot, float lod) {
	return 1.0 - smoothstep(-0.12, 0.24, mv_cloud_macro_lod(noise4, foot, lod) - mv_cloud.x);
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
		vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zb, 1.0);
		vec3 to = (INV_VIEW_MATRIX * vec4(vp.xyz / vp.w, 0.0)).xyz;
		st = length(to);
		dir = to / max(st, 0.0001);
	}
	// no per-pixel jitter (as render/sky.gdshader since r7): this full-res pass has no TAA or resolve to average it
	// away, so the IGN noise stayed on screen as a dotted veil over the mountains in the deck; the steps keep a fixed
	// phase and grazing rays take more of them instead (trace)
	float jitter = 0.0;
	vec4 cloud = vec4(0.0);
	if (deck && (!open_sky || dir.y < -0.0001)) {
		float dy = abs(dir.y) < 0.0001 ? (dir.y < 0.0 ? -0.0001 : 0.0001) : dir.y;
		float a = (mv_cloud.y - cam.y) / dy, b = (mv_cloud.y + CLOUD_DEPTH - cam.y) / dy;
		float lo = max(0.0, min(a, b)), hi = min(min(3200.0, max(a, b)), st);
		if (hi > lo + 0.05) cloud = trace(cam, dir, lo, hi, jitter);
	}
	vec3 beams = vec3(0.0);
	if (shaft_k > 0.001) {
		// only the humid air under the deck scatters; stop at the scene or the cloud base (web cloud-shafts.js)
		float reach = min(st, 820.0);
		float ceiling = mv_cloud.y + 2.5, start = 0.0;
		if (dir.y > 0.0001) reach = clamp((ceiling - cam.y) / dir.y, 0.0, reach);
		if (dir.y < -0.0001) start = max(0.0, (ceiling - cam.y) / dir.y);
		float span = max(0.0, reach - start);
		float energy = 0.0;
		if (span > 0.01) {
			float jit = 0.72 * jitter;
			float base = mv_cloud.y + 26.0;
			for (int i = 0; i < 16; i++) {
				if (i >= beam_steps) break;
				float a = float(i) / float(beam_steps), b = float(i + 1) / float(beam_steps);
				a = mix(a, a * a, 0.79);
				b = mix(b, b * b, 0.79);
				float t = start + mix(a, b, 0.5 + jit) * span;
				vec3 p = cam + dir * t;
				vec2 foot = p.xz + mv_sun_dir.xz * ((base - p.y) / max(0.055, mv_sun_dir.y));
				float light = sun_through(foot, 0.0);
				float surround = sun_through(foot, 3.1) * 0.36 + sun_through(foot, 4.8) * 0.64;
				float contrast = max(0.0, light - surround);
				float windows = light * (0.17 * smoothstep(0.08, 0.72, contrast) * contrast + 0.75 * contrast) * smoothstep(0.035, 0.52, light);
				float fog = exp(-t * 0.0048) * smoothstep(0.45, 7.0, t);
				energy += windows * fog * (b - a) * span;
			}
		}
		float phase = 0.14 + 0.86 * pow(max(dot(dir, mv_sun_dir), 0.0), 2.4);
		beams = shaft_col * shaft_k * min(0.85, energy * 0.014 * phase) * smoothstep(1.0, 10.0, min(st, 820.0));
	}
	ALBEDO = cloud.rgb + beams * (1.0 - cloud.a);
	ALPHA = cloud.a;
}
