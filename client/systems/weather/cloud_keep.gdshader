// The clouds' picture kept over time (systems/weather/cloud_view.gd): cloud_view.gdshader sends rays through one pixel of
// every 2 x 2 block a frame, this takes them and carries the other three over from the last picture, from where the same
// piece of cloud stood in it. What comes into view meanwhile it traces itself.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#define MV_NO_CLOUD_SUN
#include "res://render/look.gdshaderinc"
#include "res://systems/weather/cloud_density.gdshaderinc"
#include "res://systems/weather/cloud_look.gdshaderinc"
#include "res://systems/weather/cloud_trace.gdshaderinc"
#include "res://systems/weather/cloud_rays.gdshaderinc"

uniform sampler2D drawn : filter_nearest, repeat_disable;    // this frame's rays
uniform sampler2D before : filter_linear, repeat_disable;   // the last picture
uniform vec2 dots = vec2(2.0);                              // the picture's size (pixels)
uniform vec2 turn = vec2(0.0);                              // which pixel of each block the rays went through
uniform bool fresh = true;                                  // the last picture is of no use
uniform vec3 was_u;                                         // the last camera: a direction from its eye to its uv (x w, y w, w)
uniform vec3 was_v;
uniform vec3 was_w;
uniform vec3 moved;                                         // from the last eye to this one, against the clouds' drift (m)

void fragment() {
	vec3 dir = cloud_dir(UV);
	float lo, hi;
	vec4 c = vec4(0.0);
	if (cloud_span(dir, lo, hi) || rain_front.w > 0.0) {
		bool trace = fresh;
		if (!fresh) {
			// the rays round here: how near the nearest of them met a cloud, and between what the picture can lie
			ivec2 at = ivec2(UV * dots), block = at / 2, last = textureSize(drawn, 0) - 1;
			vec4 mine = texelFetch(drawn, min(block, last), 0), least = mine, most = mine;
			float code = mine.a > 0.02 ? mine.b / mine.a : 9.0;
			for (int i = 0; i < 4; i++) {
				ivec2 o = i == 0 ? ivec2(1, 0) : i == 1 ? ivec2(-1, 0) : i == 2 ? ivec2(0, 1) : ivec2(0, -1);
				vec4 r = texelFetch(drawn, clamp(block + o, ivec2(0), last), 0);
				least = min(least, r);
				most = max(most, r);
				if (r.a > 0.02) code = min(code, r.b / r.a);
			}
			vec3 rel = dir * (code > 8.0 ? 30000.0 : max(cloud_metres(code), 1.0)) + moved;
			float w = dot(was_w, rel);
			vec2 uv = vec2(dot(was_u, rel), dot(was_v, rel)) / max(w, 1e-4), in_it = min(uv, 1.0 - uv);
			if (at - block * 2 == ivec2(turn)) {
				c = mine;
			} else if (w <= 0.0 || min(in_it.x, in_it.y) < 0.0) {
				trace = true;
			} else {
				// still, the last picture is as good as new; the faster it moves, the closer it must keep to the rays
				float slack = mix(1.0, 0.04, smoothstep(0.3, 6.0, length((uv - UV) * dots)));
				c = clamp(textureLod(before, uv, 0.0), least - slack, most + slack);
			}
		}
		if (trace) c = cloud_ray(dir);
	}
	COLOR = c;
}
