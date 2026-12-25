// Round 20's falling water (systems/world/landforms.gd, docs/systems/map-design.md): one shader for the fall's ribbon,
// the spray puffs at its foot, the foam pool where it lands and the brooks that feed it.
// mode 0 ribbon: a curved sheet from the lip (COLOR.r = 0) to the foot (1), UV.x across, UV.y metres down; streaks race
//        down, the edges fray, and past `breakup` the sheet opens into strands and spray (long falls: Angel Falls,
//        Múlafossur)
// mode 1 spray: camera-facing puffs (UV corners, UV2 = size, phase) that rise, swell and fade at the foot
// mode 2 foam: the pool where the water lands, UV = disc coordinates (-1..1): rings of foam spreading out
// mode 3 brook: a ribbon over the ground, UV.y metres along the flow
// mode 4 surf: a strip on the sea round a cliff's foot, UV.x metres off the rock: a torn ring of the sea's own foam
// Lit like the world (sun + sky through light()), soft where it meets the ground or the water (depth fade).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert;
#include "res://render/depth.gdshaderinc"

#include "res://render/look.gdshaderinc"
#include "res://render/shore.gdshaderinc"

uniform int mode = 0;
uniform float breakup = 0.55;
uniform float speed = 1.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2DArray foam_tex : filter_linear_mipmap, repeat_enable;      // the sea's (systems/water/sea_tiles.png)

varying vec4 v_c;
varying float v_age;

void vertex() {
	v_c = COLOR;
	v_age = 0.0;
	if (mode == 1 && UV2.x < 0.0) {
		float rise = -UV2.x;
		float life = fract(mv_look.w * speed * inversesqrt(0.8155 * rise) + UV2.y);
		float az = UV2.y * 257.71;
		vec3 spread = vec3(sin(az),0.0,cos(az)) * (0.9 + rise*1.52);
		vec3 velocity = spread + vec3(0.0,4.0*rise*(1.0-2.0*life),0.0);
		VERTEX += spread * life + vec3(0.0,4.0*rise*life*(1.0-life),0.0);
		VERTEX += INV_VIEW_MATRIX[0].xyz * (UV.x-0.5)*0.064 + velocity * (UV.y-0.5)*0.032;
		v_age = life;
	} else if (mode == 1) {
		float life = fract(mv_look.w * 0.13 * speed + UV2.y);
		float sz = UV2.x * (0.55 + 0.9 * life);
		vec2 cr = UV * 2.0 - 1.0;
		vec3 right = normalize(INV_VIEW_MATRIX[0].xyz), up = normalize(INV_VIEW_MATRIX[1].xyz);
		VERTEX += (right * cr.x + up * cr.y) * sz + vec3(0.0, life * UV2.x * 0.9, 0.0);
		v_age = life;
	}
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float t = mv_look.w * speed;
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 col = vec3(1.0);
	float a = 0.0;
	if (mode == 0) {
		float s = v_c.r, u = UV.x;
		// Packets accelerate from the brink. Successive thin grooves in the
		// curtain carry pale, short-lived crests down the same paths.
		float travel = sqrt(1.0 + 0.56 * UV.y) - 1.0;
		float wake = travel - t * 1.62;
		float twist = sin(u*23.0 + v_c.g*11.4 + travel*1.9) * 0.041;
		vec2 p = vec2(u * 2.2 + v_c.g * 5.0 + twist, wake + twist*4.8);
		float n = texture(look_noise, p * vec2(1.0, 0.35)).r * 0.6 + texture(look_noise, p * vec2(2.6, 0.9) + 0.31).g * 0.4;
		float m = texture(look_noise, vec2(u * 1.3, UV.y / 40.0 - t * 0.8) + 0.57).b;
		float brk = smoothstep(breakup, 1.0, s);
		float rim = min(u, 1.0 - u);
		float edge = smoothstep(0.0, 0.12 + 0.18 * brk, rim + 0.11 * (n - 0.48));
		float rib = 0.5 + 0.5 * sin(u * 39.0 + v_c.g * 13.0 + m * 4.0 + travel * 0.93);
		float glint = smoothstep(0.65, 0.78, n * 0.57 + rib * 0.43);
		float sheet = mix(0.62 + 0.38 * smoothstep(0.35, 0.7, n), smoothstep(0.45 + 0.1 * brk, 0.75, n * 0.7 + m * 0.5), brk);
		a = edge * sheet * mix(0.92, 0.55, brk) * (1.0 - smoothstep(0.92, 1.0, s) * 0.6);
		float froth = smoothstep(0.46,0.67,n + 0.16 * (m - 0.5) + 0.13 * rib);
		float crest = 1.0 - smoothstep(0.35, 3.2, UV.y);
		col = mix(vec3(0.19, 0.52, 0.66), vec3(0.83,0.96,1.0), 0.16 + 0.63 * froth + 0.21 * brk);
		col = mix(col, vec3(1.15), max(glint, crest * n));
		float lace = texture(look_noise, vec2(u*6.7 + twist, wake*0.57)).g;
		float flute = smoothstep(0.39,0.68,0.46*lace+rib*0.30+n*0.24);
		float open = smoothstep(0.06,0.95,s) * (1.0-smoothstep(0.21,0.56,lace*0.45+rib*0.31+n*0.24));
		a *= (0.81 + 0.19 * flute)*(1.0-0.86*open);
		col *= mix(vec3(0.73,0.91,1.0),vec3(1.16,1.12,1.04),flute);
		col = mix(col, vec3(0.075,0.44,0.53), (1.0-froth)*crest*0.63);
		if (v_c.b > 0.5) {
			float pulse = texture(look_noise, vec2(v_c.g, wake * 0.31)).g;
			a *= (0.22 + 0.68 * smoothstep(0.26, 0.62, pulse)) * (1.0 - 0.32 * brk);
			col = mix(col, vec3(0.87, 0.98, 1.0), 0.64);
		}
	} else if (mode == 1 && UV2.x < 0.0) {
		a = smoothstep(0.0,0.09,v_age)*(1.0-smoothstep(0.72,1.0,v_age))*0.93;
		col = vec3(1.42,1.58,1.68);
	} else if (mode == 1) {
		vec2 c = UV * 2.0 - 1.0;
		float r = length(c);
		float n = texture(look_noise, UV * 0.6 + UV2.y * 3.0 + vec2(0.0, -t * 0.05)).r;
		a = (1.0 - smoothstep(0.35, 1.0, r + (n - 0.5) * 0.5)) * (1.0 - v_age) * smoothstep(0.0, 0.15, v_age) * 0.29;
		// Avoid looking into an opaque billboard while flying through the plume.
		a *= smoothstep(0.12,1.24,length(VERTEX)/max(UV2.x,0.01));
		col = vec3(0.77, 0.91, 0.98);
		// r21: the rainbow in the spray, real optics: the primary bow 40.6-42.4 deg round the antisolar point (red
		// outside), so it shows only with the sun behind the camera and low enough; faint, a tint of the droplets
		vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float ang = degrees(acos(clamp(dot(normalize(wp - cam), -mv_sun_dir), -1.0, 1.0)));
		float bt = (ang - 40.6) / 1.8;
		float bow = smoothstep(-0.25, 0.1, bt) * (1.0 - smoothstep(0.9, 1.25, bt)) * mv_light.y * (1.0 - mv_sky.z);
		if (bow > 0.001) {
			float hue = (1.0 - clamp(bt, 0.0, 1.0)) * 0.76;
			vec3 rb = clamp(abs(fract(hue + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
			col = mix(col, rb, 0.45 * bow);
			a *= 1.0 + 0.35 * bow;
		}
	} else if (mode == 2) {
		float r = length(UV);
		float n = texture(look_noise, wp.xz / 9.0 + vec2(t * 0.02, -t * 0.03)).r;
		float cells = texture(look_noise, wp.xz * 0.43 + vec2(n*0.21,-t*0.08)).b;
		float pulse = fract(r * 3.6 - t * 0.39 + n * 0.63 + cells * 0.29);
		float rings = smoothstep(0.54, 0.84, pulse) * (1.0 - smoothstep(0.84, 0.96, pulse));
		a = (1.0 - smoothstep(0.45, 1.0, r)) * (0.31 + 0.69*rings) * smoothstep(0.09,0.64,cells+n*0.29);
		a = max(a, (1.0-smoothstep(0.09,0.47,r)) * (0.51+0.48*cells));
		col = vec3(0.95, 0.98, 1.0);
	} else if (mode == 4) {
		// as wide, as ragged and as far as the ring the sea draws by itself where it feels for the rock (water.gdshader, w_contact)
		float dist = length(VERTEX), px = dist * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		float down = abs((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).y) / dist;
		vec4 n = textureLod(look_noise, wp.xz / 7.0 + vec2(t * 0.013, -t * 0.009), log2(max(px * 73.0, 1.0)));
		float wide = clamp(dist * 0.011, 0.55, 2.4) * (0.45 + 1.1 * n.r) * (0.86 + 0.14 * sin(t * 0.9 + n.b * 9.0));
		float cover = 0.95 * smoothstep(0.05, 0.62, 1.0 - UV.x / wide) * (1.0 - smoothstep(210.0, 300.0, dist));
		vec2 lace = mv_lace(foam_tex, wp.xz, cover, dFdx(wp.xz), dFdy(wp.xz), px / sqrt(max(down, 0.03)));
		a = lace.x;
		col = mv_foam_tone(lace.y);
	} else {
		float u = UV.x;
		if (!FRONT_FACING) discard;
		float side = abs(2.0*u-1.0);
		float rim = smoothstep(0.48,1.0,side);
		vec2 p = vec2(1.4*u,UV.y*0.21-t*0.62);
		vec3 water = texture(look_noise,p).rgb;
		float wake = texture(look_noise,p*vec2(2.27,1.41)+water.rg*0.13+vec2(0.24,t*0.22)).g;
		float ridge = 1.0 - smoothstep(0.023,0.084,abs(water.r*0.52+wake*0.48-0.54));
		float foam = smoothstep(0.61,0.84,wake*0.62+water.g*0.38 + rim*0.21);
		float edge = 1.0-smoothstep(0.74,1.0,side+(water.b-0.5)*0.105);
		a = edge * (0.79+0.17*foam-0.11*rim);
		col = mix(vec3(0.026,0.21,0.36),vec3(0.15,0.61,0.66),water.g*0.86+rim*0.14);
		col = mix(col,vec3(0.92,1.03,1.12),clamp(0.74*foam+ridge*(0.078+rim*0.176),0.0,1.0));
	}
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mv_clip_depth(depth), 1.0);
	vp.xyz /= vp.w;
	float soft = clamp((VERTEX.z - vp.z) / (mode == 1 && UV2.x > 0.0 ? 3.6 : (mode == 0 ? 0.42 : 0.106)), 0.0, 1.0);
	ALBEDO = col;
	ALPHA = clamp(a * soft, 0.0, 1.0);
	EMISSION = col * mv_hemi_sky * 0.22;   // r21: the open sky's fill on the white water (it reads against lit rock)
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
	EMISSION = mv_surface_out(EMISSION);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR * (0.45 + 0.35 * ATTENUATION) / PI;
	}
}
