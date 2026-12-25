shader_type spatial;
// The three wells of the Cinder Crown (systems/regions/places/cinder_crown.gd): warm water so full of minerals that one
// cannot see into it, like thinned paint. A cast colours it: the new colour runs out from where it struck (front) over
// the old one (was). Slow swirls of what rises from below, a pale crust along the shore, the sky low over it. At night it
// shines a little of its own.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;
#include "res://render/depth.gdshaderinc"
#include "res://render/look.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 now : source_color = vec3(0.22, 0.74, 0.70);
uniform vec3 was : source_color = vec3(0.22, 0.74, 0.70);
uniform vec4 front = vec4(0.0, 0.0, 9999.0, 1.0);        // where the cast struck (x, z), how far the new colour has run (m), how fast the rings still are
uniform vec3 middle = vec3(0.0, 0.0, 80.0);              // the lake's middle (x, z) and radius
uniform float boil = 1.0;                                // the bubbling patch in the middle
uniform float shore = 1.0;                               // how wide its crusts are: a bath's are narrow

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 turn(vec2 p, float a) { float s = sin(a), c = cos(a); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }

void fragment() {
	float t = mv_wind.w, dist = length(VERTEX);
	vec2 p = world_pos.xz - middle.xy;
	float r = length(p) / middle.z;
	// what wells up: the pattern turned slowly about the middle, folded into itself
	vec2 q = turn(p, 0.35 * sin(t * 0.013) + 0.9 * (1.0 - r) * (1.0 - r));
	vec4 broad = texture(look_noise, q / 118.0 + vec2(t * 0.0011, -t * 0.0008));
	vec2 fold = (broad.rg - 0.5) * 34.0;
	vec4 mid = texture(look_noise, (q + fold) / 61.0 - vec2(t * 0.0017, t * 0.0012));
	vec4 fine = texture(look_noise, (q + fold * 1.6 + (mid.gb - 0.5) * 9.0) / 21.0);
	float veil = smoothstep(0.34, 0.70, mid.r * 0.62 + fine.g * 0.38);
	float thread = 1.0 - smoothstep(0.0, 0.045 + 0.02 * smoothstep(30.0, 160.0, dist), abs(mid.b * 0.66 + fine.r * 0.34 - 0.5));

	float run = length(world_pos.xz - front.xy) + (mid.g - 0.5) * 22.0 + (fine.r - 0.5) * 9.0;
	float fresh = 1.0 - smoothstep(front.z - 5.0, front.z + 1.0, run);
	float brim = exp(-pow((run - front.z + 2.0) / 3.2, 2.0)) * front.w;
	vec3 c = mix(was, now, fresh);
	float l = mv_lum(c);
	vec3 deep = mix(vec3(l), c, 1.18) * 0.66, milk = mix(c, vec3(1.0), 0.30) * 1.10;
	vec3 col = mix(deep, c, smoothstep(0.02, 0.55, veil));
	col = mix(col, milk, smoothstep(0.55, 1.0, veil) * 0.62 + thread * 0.20);
	col = mix(col, vec3(1.0, 0.98, 0.92), brim * 0.55);

	// the shore: pale crust, a yellow line of sulphur, then the paint
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mv_clip_depth(depth), 1.0);
	float under = max(0.0, VERTEX.z - vp.z / vp.w);                       // m of water along the look
	float up = abs(dot(normalize(VERTEX), normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz)));
	float thick = under * max(up, 0.10) / shore;
	float lap = 0.10 * sin(t * 0.9 + broad.r * 21.0) + 0.24 * (fine.b - 0.5);
	float crust = 1.0 - smoothstep(0.10, 0.62, thick + lap), sulphur = smoothstep(0.10, 0.34, thick + lap) * (1.0 - smoothstep(0.42, 1.15, thick + lap));
	col = mix(col, vec3(0.86, 0.74, 0.26), sulphur * 0.62);
	col = mix(col, vec3(0.94, 0.91, 0.80), crust * 0.80);

	// a skin of small waves, and the sky low over it
	vec2 a = vec2(t * 0.045, t * 0.031);
	vec2 w1 = texture(look_noise, world_pos.xz / 7.3 + a).rg - 0.5, w2 = texture(look_noise, world_pos.xz / 2.6 - a * 1.7).gb - 0.5;
	float calm = 1.0 / (1.0 + dist * 0.022);
	vec3 n = normalize(vec3((w1.x + w2.x * 0.6) * 0.24 * calm, 1.0, (w1.y + w2.y * 0.6) * 0.24 * calm));
	float bubble = boil * (1.0 - smoothstep(0.03, 0.15, r)) * smoothstep(0.55, 0.80, texture(look_noise, world_pos.xz / 5.0 + vec2(0.0, t * 0.11)).a);
	col = mix(col, milk, bubble * 0.8);
	vec3 eye = normalize(world_pos - INV_VIEW_MATRIX[3].xyz), back = reflect(eye, n);
	float graze = pow(clamp(1.0 - abs(dot(eye, n)), 0.0, 1.0), 4.0);
	vec3 sky = mix(mv_hor, mv_zen, smoothstep(0.0, 0.55, back.y));
	float sun = pow(max(0.0, dot(back, mv_sun_dir)), 260.0) * mv_light.y;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col * (1.0 - 0.62 * graze);
	EMISSION = sky * graze * 0.55 + mv_sun_col * sun * 0.35 + c * mv_sky.x * (0.15 + 0.16 * veil + 0.55 * brim);
	ALPHA = smoothstep(0.0, 0.30, thick);
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		float key = smoothstep(-0.05, 0.45, dot(NORMAL, LIGHT));
		DIFFUSE_LIGHT += (mv_ambient(n, key * ATTENUATION, 0.9) + LIGHT_COLOR * (0.10 + 0.90 * key) * ATTENUATION) / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0, dot(NORMAL, LIGHT)) / PI;
	}
}
