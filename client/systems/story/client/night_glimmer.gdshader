shader_type spatial;
// A warm light seen through a lens. The lamp has a luminous pane and a
// separate bloom. Its angular spread collapses at the porch for close-ups.
render_mode skip_vertex_transform, unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.87, 0.59);
uniform float phase = 0.0;
uniform bool window_light = false;
varying float distance_gain;

void vertex() {
	vec3 at = MODELVIEW_MATRIX[3].xyz;
	distance_gain = smoothstep(13.0, 71.0, length(at));
	float size = length(MODEL_MATRIX[0].xyz);
	if (window_light) {
		size *= mix(0.57, 2.26, distance_gain);
	}
	VERTEX = at + vec3(VERTEX.xy * size, 0.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = 0.62*sin(TIME*1.73+phase) + 0.38*sin(TIME*2.7-phase);
	float radius = window_light ? 0.122 : 0.162 + 0.012*a;
	float f = max(0.019, 0.67 * fwidth(r));
	float core = 1.0 - smoothstep(max(0.0, radius-f),radius+f,r);
	vec2 d = abs(p);
	float flare = exp(-24.0*min(d.x,d.y)) * pow(max(1.0-r,0.0),2.1);
	float spread = window_light ? 0.45 * distance_gain : 0.94 + 0.15*a;
	float intensity = core * (window_light ? 1.04*distance_gain : 1.26)
			+ exp(-4.2*r) * (window_light ? 0.40 : 0.50) + spread*flare;
	vec3 rgb = mix(tint, vec3(1.0,0.98,0.92), 0.55*core);
	ALBEDO = OUTPUT_IS_SRGB ? pow(rgb,vec3(0.454545)) : rgb;
	ALPHA = clamp(intensity * (1.0-smoothstep(0.74,1.0,r)),0.0,1.0);
}
