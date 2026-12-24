shader_type spatial;
// Steam that rises in puffs (systems/regions/places/cinder_crown.gd, warmstone_bath.gd): each copy of the quad climbs from
// its foot, swells, leans away with the wind and is gone, and begins again below. It comes in breaths, three or four to the
// column: heads that billow out with thinner, narrower steam between them; the column wanders, and aloft the wind takes it. The copy's transform is the foot (its
// scale: how big the whole plume is). INSTANCE_CUSTOM: x where in its climb it is, y which way it swings, z how large, w its
// own noise; its COLOR the steam's own. All are drawn in one order for ever: a puff turns over only while nobody can see it.
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://render/depth.gdshaderinc"
#include "res://render/look.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float glow = 0.0;                               // how much of its own colour comes up from under it at night
uniform float high = 300.0;                             // m a plume of scale 1 climbs
uniform vec2 wide = vec2(13.0, 58.0);                   // half its width at the foot and at the top, m
uniform float climb = 0.021;                            // of its height a second
uniform float lean = 0.34;                              // how far the wind carries it, of its height
uniform float body = 0.62;                              // how thick it stands

varying flat vec4 who;
varying flat vec3 tint;
varying flat float life;
varying flat float size;
varying flat float rise;
varying flat float breath;                              // 1 in a head, 0 between two
varying vec3 at;

void vertex() {
	who = INSTANCE_CUSTOM;
	tint = pow(COLOR.rgb, vec3(2.2));                                // instance colours come as they are written
	float k = length(MODEL_MATRIX[1].xyz), t = mv_wind.w;
	life = fract(who.x + t * climb);
	rise = pow(life, 0.90) * high;
	breath = 0.5 + 0.5 * sin(who.x * TAU * 4.0 + MODEL_MATRIX[3].x);         // a puff keeps to its head all the way up
	size = mix(wide.x, wide.y, pow(life, 0.80)) * (0.62 + 0.50 * who.z) * mix(0.66, 1.22, breath) * k;
	float a = who.y * TAU + life * 3.4 + sin(t * 0.05 + who.y * 9.0) * 0.4, out_ = mix(wide.x, wide.y, life) * mix(0.30, 0.74, breath) * (0.35 + 0.65 * who.z);
	float blown = lean * (0.55 + 0.75 * mv_wind.z) * rise * (0.10 + 1.05 * life * life);
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec2 way = vec2(mv_wind.x, mv_wind.y), wander = vec2(sin(life * 4.7 - t * 0.055 + foot.x), sin(life * 3.6 - t * 0.047 + foot.z + 2.0)) * high * 0.050 * life;
	vec3 c = foot + vec3(cos(a) * out_ + way.x * blown + wander.x, rise - 0.10 * blown * life, sin(a) * out_ + way.y * blown + wander.y) * k;
	vec3 right = INV_VIEW_MATRIX[0].xyz, up = INV_VIEW_MATRIX[1].xyz;
	at = c + (right * VERTEX.x + up * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0; q.y = -q.y;
	float t = mv_wind.w, r2 = dot(q, q);
	float spin = who.y * 21.0 + t * 0.045 * (who.z - 0.4);
	vec2 s = vec2(cos(spin) * q.x - sin(spin) * q.y, sin(spin) * q.x + cos(spin) * q.y);
	vec2 seed = vec2(who.w * 7.31, who.w * 3.77) + life * vec2(0.11, -0.16);
	vec3 lump = texture(look_noise, s * 0.17 + seed).rgb;
	float curl = lump.r * 0.60 + texture(look_noise, s * 0.43 + seed * 1.7 + (lump.gb - 0.5) * 0.10).g * 0.40;
	float ball = 1.0 - sqrt(r2);                                         // 1 in the middle, 0 at the rim
	// it dries up from its rim: gaps open, wisps are left, and only they grow thin (a whole pale puff would hang there blue)
	float old = smoothstep(0.30 + 0.18 * who.z, 0.90 + 0.10 * who.z, life);
	float d = smoothstep(0.02, 0.46, ball - (0.60 - curl) * mix(0.95, 1.9, old) - 0.55 * old);
	float a = d * body * mix(0.62, 1.10, breath) * smoothstep(0.0, 0.07, life) * (1.0 - smoothstep(0.66, 1.0, life));
	// a round body, its lumps pushed into the light
	vec3 n = normalize(vec3(q * 0.95 + (lump.gb - 0.5) * vec2(1.5), sqrt(max(0.0, 1.0 - r2)) + 0.25));
	vec3 nw = normalize(mat3(INV_VIEW_MATRIX) * n);
	float face = dot(nw, normalize(mv_sun_dir)) * 0.5 + 0.5, lit = smoothstep(0.30, 0.74, face + (curl - 0.5) * 0.34);
	vec3 eye = normalize(at - INV_VIEW_MATRIX[3].xyz);
	float through = pow(max(0.0, dot(eye, normalize(mv_sun_dir))), 5.0) * (1.0 - d * 0.55);
	vec3 shade = mv_hemi_sky * 0.62 + mv_hemi_gnd * 0.30 + mv_bounce * 0.14;
	shade = mix(vec3(dot(shade, vec3(0.30, 0.55, 0.15))), shade, 0.40);      // (thin steam before the sky is no bluer than the sky)
	vec3 c = tint * (shade * (0.80 + 0.24 * nw.y) + mv_sun_col * (0.05 + 0.30 * lit + 0.40 * through + 0.20 * (1.0 - d)));
	c += tint * glow * (exp(-rise / (high * 0.34)) * (0.75 - 0.45 * nw.y) + 0.05);
	// soft against rock and water, gone before the eye
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mv_clip_depth(depth), 1.0);
	a *= smoothstep(0.0, size * 0.55, VERTEX.z - vp.z / vp.w);
	a *= smoothstep(size * 0.25, size * 1.3, -VERTEX.z);
	vec4 air = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
	ALBEDO = mix(c, air.rgb, air.a);
	ALPHA = a;
}
