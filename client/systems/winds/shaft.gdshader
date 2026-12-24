shader_type spatial;
// The rain under a storm as one sees it from outside: a wide round curtain (crossings/storm.gd) with streaks that fall down
// its wall, thicker where the eye goes through more of it, fading into whatever stands in it. From inside only the far wall
// is left; the drops round the lens are the weather's own.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, blend_mix;
#include "res://render/look.gdshaderinc"
#include "res://render/depth.gdshaderinc"

uniform sampler2D noise4 : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float k = 1.0;                 // how hard it rains
uniform float foot = 100.0;            // m: the cloud's foot, where it begins
varying vec3 v_p;
varying vec3 v_n;

void vertex() {
	v_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = mat3(MODEL_MATRIX) * vec3(NORMAL.x, 0.0, NORMAL.z);
}

void fragment() {
	vec3 to = v_p - INV_VIEW_MATRIX[3].xyz;
	float d = length(to), t = mv_wind.w;
	float through = abs(dot(normalize(to.xz + vec2(1e-4)), normalize(v_n.xz)));
	float broad = mv_fbm4(noise4, vec2(UV.x * 2.0, v_p.y * 0.0011 + t * 0.021));
	float fine = mv_fbm4(noise4, vec2(UV.x * 21.0, v_p.y * 0.0042 + t * 0.105));
	float hair = mv_fbm4(noise4, vec2(UV.x * 57.0 + 0.3, v_p.y * 0.0085 + t * 0.19));
	float a = 0.16 + 0.44 * smoothstep(0.38, 0.66, broad) + 0.34 * smoothstep(0.44, 0.64, fine) + 0.26 * smoothstep(0.50, 0.66, hair);
	a *= smoothstep(0.05, 0.75, through) * (1.0 - smoothstep(foot - 26.0, foot + 6.0, v_p.y)) * smoothstep(12.0, 60.0, d);
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mv_clip_depth(textureLod(depth_tex, SCREEN_UV, 0.0).r), 1.0);
	a *= smoothstep(0.0, 26.0, VERTEX.z - hit.z / hit.w);
	float day = clamp(mv_lum(mv_hemi_sky) * 0.9 + mv_lum(mv_sun_col) * 0.087, 0.06, 1.0);
	vec3 c = mix(vec3(0.150, 0.195, 0.330), vec3(0.42, 0.52, 0.72), (1.0 - smoothstep(foot - 70.0, foot, v_p.y)) * 0.6 + 0.4 * smoothstep(0.52, 0.66, hair)) * day;
	ALBEDO = mv_surface_out(mix(c, mv_hor * 0.8, 1.0 - exp(-d * 0.0004)));
	ALPHA = clamp(a * 0.55 * k, 0.0, 1.0);
}
