shader_type spatial;
// Seven strands of wind that leave the fins of the White Combs and stream out over the sea
// (systems/regions/places/white_combs.gd). Loose they lie side by side; what has been plaited (plait, 0..1, from the fins
// outward) runs in and out like hair in a braid: each strand swings from side to side once in TURN metres and twice up and
// down meanwhile, the seven a seventh of a turn apart. A strand is a handful of silk threads, no beam: they wander across it,
// and each has an end of its own.
// VERTEX.x which layer (0 the loose threads outside, 1 the bright ones in its middle), y the side -1 | 1; UV.x how far along 0..1. INSTANCE_CUSTOM: x which
// strand 0..1, y its height at the fin (m / 200), z a number of its own.
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://render/look.gdshaderinc"
#include "res://render/depth.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float plait = 0.0;
uniform float glow = 0.0;                       // a light that runs down it when it is done, 0..1
uniform vec3 mid = vec3(571.0, 74.0, 1012.0);   // the middle fin
const vec2 WAY = vec2(0.8645, 0.5026);          // where the wind goes
const float FIRST = 96.0;                       // m from the middle fin: here the plait begins
const float LAST = 400.0;                       // and here the strands have thinned out
const float TURN = 118.0;

varying vec4 v_at;                              // m along the wind, side, which, layer
varying vec3 v_wp;

vec3 strand(vec3 root, float at, float which) {
	float t = mv_wind.w;
	vec3 w = vec3(WAY.x, 0.0, WAY.y), a = vec3(-WAY.y, 0.0, WAY.x);
	float from = dot(root - mid, w), x = from + at, loose = smoothstep(0.0, 160.0, at);
	vec3 p = root + w * at + a * sin(at * 0.022 - t * 0.55 + which * 40.0) * 3.4 * loose
		+ vec3(0.0, sin(at * 0.029 - t * 0.72 + which * 23.0) * 2.8 * loose + 0.055 * at, 0.0);
	float end = FIRST + plait * (LAST - FIRST + 40.0);
	float k = smoothstep(FIRST - 34.0, FIRST + 44.0, x) * (1.0 - smoothstep(end - 34.0, end + 12.0, x));
	float th = 6.2832 * (x / TURN + which) - t * 0.10;
	vec3 q = mid + w * x + vec3(0.0, 12.0 + 0.085 * (x - FIRST) + 2.0 * sin(x * 0.019 - t * 0.5), 0.0)
		+ a * 13.5 * sin(th) + vec3(0.0, 5.6 * sin(2.0 * th), 0.0);
	return mix(p, q, k);
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz + vec3(0.0, INSTANCE_CUSTOM.y * 200.0 * 0.66, 0.0);
	float which = INSTANCE_CUSTOM.x, from = dot((root - mid).xz, WAY), at = UV.x * (LAST - from);
	vec3 p = strand(root, at, which), next = strand(root, at + 2.0, which);
	vec3 eye = p - CAMERA_POSITION_WORLD;
	float far = length(eye);
	vec3 side = normalize(cross(next - p, eye) + vec3(0.0, 1e-4, 0.0));
	// (never thinner than a pixel and a half, or it flickers from afar)
	float wide = mix(mix(0.9, 3.4, smoothstep(0.0, 90.0, at)), mix(0.35, 1.2, smoothstep(0.0, 60.0, at)), VERTEX.x);
	wide = max(wide, far * 0.0014);
	v_at = vec4(at, VERTEX.y, which, VERTEX.x);
	v_wp = p + side * VERTEX.y * wide;
	VERTEX = (VIEW_MATRIX * vec4(v_wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float t = mv_wind.w, at = v_at.x, y = v_at.y, which = v_at.z, core = v_at.w, from = dot(v_wp.xz - mid.xz, WAY);
	float a = texture(look_noise, vec2(at / 74.0 - t * 0.060 + which * 3.7, y * 0.11 + which * 5.1)).r;
	float b = texture(look_noise, vec2(at / 21.0 - t * 0.19 + which * 1.3, y * 0.23 + which * 2.9)).g;
	float stray = textureLod(look_noise, vec2(at / 190.0 - t * 0.022 + which * 2.3, which * 7.7 + core * 0.31), 0.0).r - 0.5;
	float lane = y * mix(3.2, 1.5, core) * (1.0 + 0.35 * sin(at * 0.031 - t * 0.3 + which * 9.0)) + 2.4 * stray + which * 11.0;
	float own = fract(sin(floor(lane) * 12.9898 + which * 78.233 + core * 4.1) * 43758.5453), px = fwidth(lane);
	float hair = mix(0.026, 0.050, own) * mix(1.0, 1.7, core), body = 1.0 - y * y;
	// (from afar a thread is thinner than a pixel: it keeps half of its light)
	float silk = smoothstep(hair + max(px, 0.03), hair * 0.4, abs(fract(lane) - 0.5)) * clamp(2.0 * hair / max(px, 1e-4), 0.5, 1.0);
	float ends = smoothstep(0.0, 24.0 + 60.0 * own, at) * (1.0 - smoothstep(LAST - 210.0 + 130.0 * own, LAST - 100.0 + 94.0 * own, from));
	float gleam = smoothstep(0.22, 0.66, 0.55 * a + 0.45 * b);
	float haze = body * body * 0.075 * gleam * smoothstep(0.0, 40.0, at) * (1.0 - smoothstep(LAST - 170.0, LAST - 20.0, from));
	float thick = silk * ends * sqrt(max(body, 0.0)) * (0.30 + 0.70 * gleam) * mix(0.55, 0.92, core) + haze;
	thick *= mix(0.72, 1.0, smoothstep(0.0, 0.2, plait));
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mv_clip_depth(textureLod(depth_tex, SCREEN_UV, 0.0).r), 1.0);
	thick *= smoothstep(0.0, 3.0, VERTEX.z - p.z / p.w) * smoothstep(2.0, 12.0, length(VERTEX));
	vec3 way = normalize(v_wp - CAMERA_POSITION_WORLD);
	float into = pow(max(0.0, dot(way, mv_sun_dir)), 6.0) * mv_light.y;
	// mother-of-pearl: every strand leans to a hue of its own
	vec3 pearl = 0.5 + 0.5 * cos(6.2832 * (which + vec3(0.02, 0.36, 0.66)) + at * 0.012);
	vec3 c = mix(mv_hor * 1.08, mv_hemi_sky * 0.75, 0.25) + mv_sun_col * (0.10 * mv_light.y + 0.20 * into);
	c *= mix(vec3(1.0), 0.80 + 0.42 * pearl, 0.55 * mix(0.35, 1.0, smoothstep(0.0, 0.3, plait)));
	c += mv_sun_col * 0.22 * silk * gleam * mv_light.y;                           // silk takes the light on its crests
	c += (vec3(0.05, 0.06, 0.09) + pearl * 0.05) * mv_sky.x;                      // a glimmer of its own at night
	float run = exp(-pow((from - FIRST - glow * 330.0) / 24.0, 2.0)) * step(0.001, glow) * step(glow, 0.999);
	ALBEDO = c * (0.92 + 0.22 * b) + vec3(1.0, 0.90, 0.66) * run * 0.8;
	ALPHA = clamp(thick * (1.0 + run), 0.0, 0.92);
}
