shader_type spatial;
// The falling sheet of the ice page trial's spring (web wilds-pages.js spring sheetMat): narrow scrolling streaks of
// water; frozen (ice = 1) it holds still and turns to rime.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform float ice = 0.0;
uniform float t = 0.0;

float h(float x) { return fract(sin(x * 91.7) * 4375.5); }

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float col = floor(uv.x * 14.0);
	float flow = fract(uv.y * 3.0 + t * (1.6 + h(col) * 0.8) * (1.0 - ice));
	float streak = smoothstep(0.0, 0.25, flow) * (1.0 - smoothstep(0.55, 1.0, flow));
	vec3 water = mix(vec3(0.55, 0.78, 0.92), vec3(0.95, 0.99, 1.0), streak * 0.7);
	vec3 icec = mix(vec3(0.78, 0.92, 1.0), vec3(1.0), h(col + floor(uv.y * 9.0)) * 0.35);
	float edge = smoothstep(0.0, 0.12, uv.x) * smoothstep(1.0, 0.88, uv.x);
	ALBEDO = mix(water, icec, ice);
	ALPHA = mix(0.45 + streak * 0.4, 0.88, ice) * edge;
}
