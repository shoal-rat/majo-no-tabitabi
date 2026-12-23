// The clouds as the camera sees them (docs/systems/sky.md "Clouds"), drawn by systems/weather/cloud_view.gd at a share of
// the picture's resolution, ahead of it. Not colours but what they need: light, sky, distance, cover (cloud_trace).
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#define MV_NO_CLOUD_SUN
#include "res://render/look.gdshaderinc"
#include "res://systems/weather/cloud_density.gdshaderinc"
#include "res://systems/weather/cloud_look.gdshaderinc"
#include "res://systems/weather/cloud_trace.gdshaderinc"

uniform vec3 eye;
uniform vec3 ray_o = vec3(0.0, 0.0, -1.0);   // the view ray through the picture's top left corner
uniform vec3 ray_x;                          // and how it moves along the top and the left edge
uniform vec3 ray_y;
uniform float px = 0.001;                    // a pixel's width (rad)

void fragment() {
	vec3 dir = normalize(ray_o + ray_x * UV.x + ray_y * UV.y);
	float dy = abs(dir.y) < 0.0001 ? (dir.y < 0.0 ? -0.0001 : 0.0001) : dir.y;
	float a = (mv_cloud.y - eye.y) / dy, b = (mv_cloud.y + mv_cloud_depth - eye.y) / dy;
	float lo = max(0.0, min(a, b)), hi = min(CLOUD_FAR, max(a, b));
	COLOR = hi > lo ? cloud_trace(eye, dir, lo, hi, px) : vec4(0.0);
}
