// The clouds as the camera sees them (docs/systems/sky.md "Clouds"), drawn by systems/weather/cloud_view.gd at a share of
// the picture's resolution, ahead of it. Not colours but what they need: light, sky, distance, cover (cloud_trace). Where
// the picture is built up over a few frames (cloud_keep.gdshader) this draws one pixel of each of its blocks.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#define MV_NO_CLOUD_SUN
#include "res://render/look.gdshaderinc"
#include "res://systems/weather/cloud_density.gdshaderinc"
#include "res://systems/weather/cloud_look.gdshaderinc"
#include "res://systems/weather/cloud_trace.gdshaderinc"
#include "res://systems/weather/cloud_rays.gdshaderinc"

uniform vec4 grid = vec4(1.0, 1.0, 0.0, 0.0);   // where this pixel lies in the whole picture: scale, offset

void fragment() {
	COLOR = cloud_ray(cloud_dir(UV * grid.xy + grid.zw));
}
