shader_type spatial;
// Shafts of sun between trees (systems/regions/places/{hollow_cedars, thousand_ring}.gd). A shaft is a card along the
// light's own way that turns to face the eye: VERTEX = where it starts, NORMAL = its way when COLOR.g is 1, else it goes
// with the sun. UV.x across -1..1, UV.y along; UV2 = length, half width (m); COLOR.r strength, b its own number.
// They come and go with the sun and with clouds; motes drift in them. Added light: it never darkens what is behind.
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://render/additive.gdshaderinc"
#include "res://render/look.gdshaderinc"
#include "res://render/depth.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 tint = vec3(1.0, 0.95, 0.80);
uniform float strength = 1.0;

varying vec3 v_wp;
varying float v_k;

void vertex() {
	vec3 from = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 way = COLOR.g > 0.5 ? NORMAL : -mv_sun_dir;
	way = normalize(way + vec3(0.0, -1e-3, 0.0));
	vec3 at = from + way * UV.y * UV2.x, eye = at - CAMERA_POSITION_WORLD;
	vec3 side = cross(way, eye);
	float l = length(side);
	side /= max(l, 1e-4);
	float wide = UV2.y * mix(0.82, 1.35, UV.y);              // a little wider where it lands
	v_wp = at + side * UV.x * wide;
	// from inside one, or looking along it, there is nothing to see
	v_k = COLOR.r * smoothstep(1.2, 5.0, length(eye)) * smoothstep(0.10, 0.40, l / max(length(eye), 1e-3)) * (1.0 - smoothstep(150.0, 260.0, length(eye)));
	if (COLOR.g < 0.5) {   // under a low sun they would lie like bars across the wood; and air shines most towards the light
		float into = max(0.0, dot(eye / max(length(eye), 1e-3), mv_sun_dir));
		v_k *= smoothstep(0.30, 0.56, mv_sun_dir.y) * mix(0.55, 1.30, into * into);
	}
	VERTEX = v_k * mv_light.y < 0.004 ? vec3(0.0) : (VIEW_MATRIX * vec4(v_wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float e = 1.0 - abs(UV.x), t = mv_wind.w;
	float body = e * e * e * (4.0 - 3.0 * e);
	float streak = texture(look_noise, vec2(UV.x * 0.13 + COLOR.b * 3.0, UV.y * 0.03 + t * 0.004)).r * 0.75 + texture(look_noise, vec2(UV.x * 0.30 + COLOR.b * 7.0, t * 0.006)).g * 0.25;
	float ends = smoothstep(0.0, 0.34, UV.y) * (1.0 - smoothstep(0.55, 1.0, UV.y));
	float behind = mv_clip_depth(textureLod(depth_tex, SCREEN_UV, 0.0).r);
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, behind, 1.0);
	float room = clamp((VERTEX.z - q.z / q.w) / 2.2, 0.0, 1.0);
	vec2 g = vec2(UV.x * UV2.y, UV.y * UV2.x) * 1.6 + vec2(0.0, t * 0.05);
	vec2 c = floor(g), h = fract(sin(vec2(dot(c, vec2(12.9898, 78.233)), dot(c, vec2(39.346, 11.135)))) * 43758.5453);
	float mote = (1.0 - smoothstep(0.010, 0.045, length(fract(g) - 0.2 - 0.6 * h))) * step(0.72, h.x) * (0.5 + 0.5 * sin(t * 2.3 + h.y * 50.0));
	MV_ADD(tint * mv_sun_col * mv_light.y * strength * v_k * (body * mix(0.35, 1.0, smoothstep(0.30, 0.70, streak)) * 0.13 + mote * body * 0.55) * ends * room)
}
