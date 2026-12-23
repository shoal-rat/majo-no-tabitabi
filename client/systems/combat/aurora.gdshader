// The curtain of northern light Whitecrown stands in (stock.gd curtain(), named.gd): rays climb from a bright hem, each to
// its own height, green below, violet above. `up` draws it out of the ground, `crack` tears holes in it.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://render/local.gdshaderinc"

MV_LOCAL float up = 0.0;
MV_LOCAL float crack = 0.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

void vertex() {
	// it hangs in folds that wander round
	float a = UV.x * TAU;
	float fold = sin(a * 5.0 + TIME * 0.8) * 0.045 + sin(a * 11.0 - TIME * 1.1) * 0.022;
	VERTEX.xz *= 1.0 + fold * (0.5 + UV.y) + 0.10 * UV.y;
}

void fragment() {
	float h = UV.y;
	float slow = texture(look_noise, vec2(UV.x * 2.0 + TIME * 0.011, TIME * 0.017)).r;
	float ray = texture(look_noise, vec2(UV.x * 7.0 + slow * 0.35, TIME * 0.043)).r;
	float thin = texture(look_noise, vec2(UV.x * 23.0 - TIME * 0.02, h * 0.06 + TIME * 0.06)).r;
	float reach = 0.38 + 0.75 * slow;
	float body = (1.0 - smoothstep(reach * 0.35, reach, h)) * smoothstep(0.0, 0.05, h);
	float hem = smoothstep(0.0, 0.02, h) * exp(-h * 11.0);
	float k = body * (0.16 + 0.95 * smoothstep(0.34, 0.80, ray)) * (0.72 + 0.56 * thin) + hem * 0.95;
	k *= smoothstep(h - 0.02, h + 0.16, up * 1.18);
	// torn where a lance came back
	float web = texture(look_noise, vec2(UV.x * 5.0, h * 1.6)).r;
	float open = smoothstep(web - 0.10, web + 0.02, crack * 0.92);
	float edge = open * (1.0 - smoothstep(web + 0.02, web + 0.10, crack * 0.92));
	k = k * (1.0 - open) + edge * 0.9 * step(0.01, crack) * smoothstep(1.0, 0.7, h);
	vec3 c = mix(vec3(0.24, 1.0, 0.60), vec3(0.16, 0.72, 1.0), smoothstep(0.10, 0.42, h));
	c = mix(c, vec3(0.62, 0.32, 1.0), smoothstep(0.36, 0.85, h));
	c = mix(c, vec3(0.92, 1.0, 0.97), clamp(hem * 0.65 + edge * 0.7, 0.0, 1.0));
	ALBEDO = c * k * 0.95;
	ALPHA = clamp(k * 0.42, 0.0, 0.85);
}
