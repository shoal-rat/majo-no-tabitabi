// The giants on the horizon (docs/systems/sky.md "Clouds"): the same cumulus five times the size, standing 7 to 16 km off all
// round the world, where nobody can fly. Drawn once onto a cylinder round the island, then renewed strip by strip as the
// light moves (systems/weather/cloud_banks.gd); render/sky.gdshader shows it behind the clouds of cloud_view.gdshader.
// Holds what that picture holds: light, sky, distance, cover.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#define MV_NO_CLOUD_SUN
#define CLOUD_BANKS
#include "res://render/look.gdshaderinc"
#include "res://systems/weather/cloud_density.gdshaderinc"
#include "res://systems/weather/cloud_look.gdshaderinc"
#include "res://systems/weather/cloud_trace.gdshaderinc"

uniform vec2 strip = vec2(0.0, 1.0);   // the part of the round this draw renews
uniform float texel = 0.001;           // a texel's width (rad)
const float EYE = 150.0;               // m: seen from the middle of the island, a little over the hills

void fragment() {
	if (UV.x < strip.x || UV.x >= strip.y) discard;
	float a = UV.x * TAU;
	vec3 at = vec3(cos(a) * BANK_R, (1.0 - UV.y) * BANK_TOP, sin(a) * BANK_R);
	vec3 eye = vec3(0.0, (EYE - BANK_Y) / BANK_SCALE, 0.0), dir = normalize(at - vec3(0.0, EYE, 0.0));
	float run = length(dir.xz), lo = 1500.0 / run, hi = 3800.0 / run;
	// only the way through the layer
	float dy = abs(dir.y) < 0.0001 ? 0.0001 : dir.y, to = -eye.y / dy, off = (CLOUD_H - eye.y) / dy;
	lo = max(lo, min(to, off));
	hi = min(hi, max(to, off));
	COLOR = hi > lo ? cloud_trace(eye, dir, lo, hi, texel) : vec4(0.0);
}
