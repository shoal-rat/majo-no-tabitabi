// A unit box and one draw per live stamp, with the same textures as
// Forward+ decals. The far face covers the footprint from inside as well.
shader_type spatial;
render_mode unshaded, cull_front, blend_premul_alpha, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
#include "res://render/depth.gdshaderinc"
#include "res://render/colour_space.gdshaderinc"
global uniform vec4 mv_follow_focus;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D light_map : source_color, filter_linear_mipmap, repeat_disable, hint_default_black;
uniform vec4 dye : source_color = vec4(1.0);
uniform float opacity = 1.0;
uniform float radiance = 0.0;
varying flat mat4 box_from_view;
varying flat float distance_fade;

void vertex() {
	box_from_view = inverse(MODELVIEW_MATRIX);
	distance_fade = 1.0 - smoothstep(150.0, 190.0, length(MODELVIEW_MATRIX[3].xyz));
}

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 h = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, mv_clip_depth(depth), 1.0);
	vec3 local = (box_from_view * h).xyz / max(0.000001, h.w);
	vec2 uv = vec2(local.x + 0.5, 0.5 - local.z);
	float footprint = 1.0 - smoothstep(0.489, 0.5, max(abs(local.x), abs(local.z)));
	float margin = 1.0 - smoothstep(0.29, 0.5, abs(local.y));
	// Reconstruction in view space avoids cancellation at map extremes.
	vec3 p = h.xyz / max(0.000001, h.w);
	vec3 n = cross(dFdx(p), dFdy(p));
	float top = abs(dot(n, VIEW_MATRIX[1].xyz)) * inversesqrt(max(1e-14, dot(n,n)));
	// Adjacent pixels often alternate between grass and soil. A normal
	// reconstructed across those depth steps is not a wall normal.
	float floor_band = 1.0 - smoothstep(.13, .32, abs(local.y));
	float surface = max(floor_band, smoothstep(.10,.39,top));
	vec3 delta = p - mv_follow_focus.xyz;
	float height = dot(delta, VIEW_MATRIX[1].xyz);
	float radial = length(delta - height * VIEW_MATRIX[1].xyz);
	float actor = step(.02,mv_follow_focus.w) * (1.0 - smoothstep(.22,.47,radial))
		* smoothstep(-1.0,-.80,height) * (1.0 - smoothstep(.74,1.04,height));
	float k = footprint * margin * surface * distance_fade * dye.a * (1.0 - actor);
	vec4 ink = mv_colour_sample(texture(paint, uv));
	vec3 shine = mv_linear_input(texture(light_map, uv).rgb);
	// Native decals modulate a lit surface. In an LDR transparent pass
	// retain some of that light and the colour of the underlying meadow.
	float pigment = dot(ink.rgb, vec3(0.2126,0.7152,0.0722));
	float a = opacity * ink.a * k * mix(.61,.88,smoothstep(.02,.74,pigment));
	// The emission artwork is already premultiplied by coverage.
	vec3 col = ink.rgb * a + shine * (0.89 * radiance * k);
	ALBEDO = mv_surface_out(col * mv_linear_input(dye.rgb));
	ALPHA = a;
}
