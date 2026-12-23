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

// Showers seen from afar: grey curtains hang from the thick cores of a grey deck. Where a front rains (the same moving waves
// as systems/weather front(), or the story's own rain) they reach the land, elsewhere they thin out on the way down.
uniform vec4 rain_front = vec4(0.0);         // the phases of its three waves, w how much of all this shows 0..1
uniform vec4 rain_cue = vec4(0.0);           // the story's rain: middle x, z (m), 1 / radius (0 = none), rain 0..1

float rain_falls(vec2 p) {
	float f = 0.56 * sin(p.x * 0.00215 + p.y * 0.0012 + rain_front.x) + 0.31 * sin(p.x * 0.0039 - p.y * 0.0015 + rain_front.y) + 0.18 * cos(p.y * 0.006 + p.x * 0.0008 + rain_front.z);
	float cue = rain_cue.z > 0.0 ? 1.0 - smoothstep(0.6, 1.0, length(p - rain_cue.xy) * rain_cue.z) : 0.0;
	return mix(smoothstep(0.5, 0.88, f), rain_cue.w, cue);
}

// lays them before the picture c (cloud_trace) along the ray
vec4 rain_curtains(vec3 dir, vec4 c) {
	float run = max(length(dir.xz), 0.05), climb = dir.y / run, tr = 1.0;
	vec3 acc = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		float r = 800.0 * exp2(float(i) * 0.62);   // 800 m .. 6.9 km
		vec3 p = eye + vec3(dir.x / run, climb, dir.z / run) * r;
		float hang = 1.0 - smoothstep(-20.0, 70.0, p.y - mv_cloud.y);
		if (hang <= 0.0 && climb > 0.0) break;
		vec2 lean = p.xz + mv_wind.xy * (p.y * 0.30);   // the wind slants them
		float falls = rain_falls(p.xz), core = smoothstep(0.62, 0.92, cloud_plan_at(lean, 1.0).x);
		float a = hang * max(core * mix(smoothstep(0.0, 0.8, p.y / mv_cloud.y), 1.0, falls), 0.5 * falls) * rain_front.w;
		if (a <= 0.004) continue;
		float strand = textureLod(cloud_billow, vec3(lean.x / 700.0, 0.2, lean.y / 700.0), 0.0).r;
		a *= mix(0.25, 1.0, smoothstep(0.38, 0.80, strand)) * (0.34 + 0.04 * float(i));
		acc += tr * a * vec3(0.0, 0.66, cloud_code(r));
		tr *= 1.0 - a;
	}
	if (tr >= 0.996) return c;
	float behind = smoothstep(0.18, 0.82, c.a), cover = 1.0 - tr * (1.0 - behind);
	acc += tr * behind * c.rgb / max(c.a, 1e-3);
	// cloud_seen() takes a cover between .18 and .82 for its own: store the one it turns back into this
	float a = 0.18 + 0.64 * (0.5 - sin(asin(clamp(1.0 - 2.0 * cover, -1.0, 1.0)) / 3.0));
	return vec4(acc / max(cover, 1e-3) * a, a);
}

void fragment() {
	vec3 dir = normalize(ray_o + ray_x * UV.x + ray_y * UV.y);
	float dy = abs(dir.y) < 0.0001 ? (dir.y < 0.0 ? -0.0001 : 0.0001) : dir.y;
	float a = (mv_cloud.y - eye.y) / dy, b = (mv_cloud.y + mv_cloud_depth - eye.y) / dy;
	float lo = max(0.0, min(a, b)), hi = min(CLOUD_FAR, max(a, b));
	vec4 c = hi > lo ? cloud_trace(eye, dir, lo, hi, px) : vec4(0.0);
	if (rain_front.w > 0.0) c = rain_curtains(dir, c);
	COLOR = c;
}
