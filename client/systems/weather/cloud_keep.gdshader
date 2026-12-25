// The clouds' picture kept over time (systems/weather/cloud_view.gd): cloud_view.gdshader sends rays through one pixel of
// every block a frame, this takes them and carries the others over from the last picture, from where the same piece of cloud
// stood in it. What comes into view meanwhile it traces itself.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#define MV_NO_CLOUD_SUN
#include "res://render/look.gdshaderinc"
#include "res://systems/weather/cloud_density.gdshaderinc"
#include "res://systems/weather/cloud_look.gdshaderinc"
#include "res://systems/weather/cloud_trace.gdshaderinc"
#include "res://systems/weather/cloud_rays.gdshaderinc"

uniform sampler2D drawn : filter_nearest, repeat_disable;    // this frame's rays
uniform sampler2D drawn_soft : filter_linear, repeat_disable;   // and what lies between them
uniform sampler2D before : filter_linear, repeat_disable;   // the last picture
uniform vec2 dots = vec2(2.0);                              // the picture's size (pixels)
uniform int block = 3;                                      // pixels, per axis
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
			ivec2 at = ivec2(UV * dots), last = textureSize(drawn, 0) - 1;
			vec2 among = (vec2(at) - turn) / float(block);                // this pixel's place among the rays
			ivec2 next = clamp(ivec2(round(among)), ivec2(0), last);      // and the nearest of them
			vec4 mine = texelFetch(drawn, next, 0), least = mine, most = mine;
			float code = mine.a > 0.02 ? mine.b / mine.a : 9.0;
			for (int i = 0; i < 4; i++) {
				ivec2 o = i == 0 ? ivec2(1, 0) : i == 1 ? ivec2(-1, 0) : i == 2 ? ivec2(0, 1) : ivec2(0, -1);
				vec4 r = texelFetch(drawn, clamp(next + o, ivec2(0), last), 0);
				least = min(least, r);
				most = max(most, r);
				if (r.a > 0.02) code = min(code, r.b / r.a);
			}
			float far = code > 8.0 ? 30000.0 : max(cloud_metres(code), 40.0);   // the mist round the eye goes with it
			vec3 rel = dir * far + moved;
			float w = dot(was_w, rel);
			vec2 uv = vec2(dot(was_u, rel), dot(was_v, rel)) / max(w, 1e-4), in_it = min(uv, 1.0 - uv);
			if (at == next * block + ivec2(turn)) {
				c = mine;
			} else if (w <= 0.0 || min(in_it.x, in_it.y) < 0.0) {
				trace = true;
			} else {
				// still, the last picture is as good as new; the faster it moves, the closer it must keep to the rays
				float way = length((uv - UV) * dots), slack = mix(1.0, 0.04, smoothstep(0.3, 6.0, way));
				c = clamp(textureLod(before, uv, 0.0), least - slack, most + slack);
				// mist close by changes with every metre: what lies between this frame's rays is truer than the last picture
				c = mix(c, textureLod(drawn_soft, (among + 0.5) / vec2(last + 1), 0.0), smoothstep(0.05, 1.0, way) * (1.0 - smoothstep(100.0, 300.0, far)));
			}
		}
		if (trace) c = cloud_ray(dir);
	}
	COLOR = c;
}
