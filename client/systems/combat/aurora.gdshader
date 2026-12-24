// The curtain of northern light Whitecrown stands in (stock.gd drum(), named.gd): rays climb from a bright hem, each to
// its own height, green below, violet above. `up` draws it out of the ground, `crack` tears holes in it.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://render/local.gdshaderinc"

MV_LOCAL float up = 0.0;
MV_LOCAL float crack = 0.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

void vertex() {
	// it hangs in deep folds that wander round, and leans in a little towards the top
	float a = UV.x * TAU;
	float fold = sin(a * 3.0 + TIME * 0.5) * 0.11 + sin(a * 8.0 - TIME * 0.9) * 0.045;
	VERTEX.xz *= 1.0 + fold * (0.55 + 0.6 * UV.y) - 0.05 * UV.y;
}

void fragment() {
	float h = UV.y;
	float slow = texture(look_noise, vec2(UV.x * 2.0 + TIME * 0.011, TIME * 0.017)).r;
	float ray = texture(look_noise, vec2(UV.x * 7.0 + slow * 0.35, TIME * 0.043)).r;
	float thin = texture(look_noise, vec2(UV.x * 23.0 - TIME * 0.02, h * 0.06 + TIME * 0.06)).r;
	float reach = 0.30 + 1.05 * smoothstep(0.30, 0.72, slow * 0.55 + ray * 0.45);       // some rays are short, a few climb to the very top
	float body = (1.0 - smoothstep(reach * 0.10, reach, h)) * smoothstep(0.0, 0.05, h) * (1.0 - smoothstep(0.55, 0.98, h));
	float hem = smoothstep(0.0, 0.02, h) * exp(-h * 11.0);
	float k = body * (0.20 + 1.35 * smoothstep(0.36, 0.72, ray)) * (0.70 + 0.60 * thin) + hem * 0.95;
	k *= smoothstep(h - 0.02, h + 0.16, up * 1.18);
	k *= smoothstep(0.03, 0.60, abs(dot(normalize(NORMAL), normalize(VIEW))));       // no hard edge where it turns away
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
