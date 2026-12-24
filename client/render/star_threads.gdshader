shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The stars drawn out into threads round the pole while the hours of a night go by at a fire
// (systems/campfire/star_threads.gd). The node stands at the camera, its y axis on the pole; VERTEX is a star's direction,
// UV.x how far back along its thread (0 its head), UV.y the side, COLOR its light and (a) its width.
global uniform vec4 mv_cloud_flow;
uniform sampler2D cloud_view : filter_linear, repeat_disable, hint_default_transparent;     // the clouds' picture, as in
uniform sampler2D cloud_view_b : filter_linear, repeat_disable, hint_default_transparent;   // systems/weather/cloud_look.gdshaderinc
uniform float turned = 0.0;          // rad since she began to wait
uniform float longest = 0.95;        // rad a thread is at most
uniform float light_k = 0.0;
varying float up_k;
varying vec3 tone;

void vertex() {
	float a = turned - min(turned, longest) * UV.x;
	float c = cos(a), s = sin(a);
	vec3 d = vec3(VERTEX.x * c - VERTEX.z * s, VERTEX.y, VERTEX.x * s + VERTEX.z * c);
	float r = max(length(d.xz), 1e-4);
	vec3 out_ = vec3(d.x / r * d.y, -r, d.z / r * d.y);             // square to the thread, along the dome
	tone = COLOR.rgb;
	VERTEX = (d + out_ * UV.y * 0.00125 * COLOR.a) * 2200.0;
	up_k = smoothstep(0.01, 0.16, (MODEL_NORMAL_MATRIX * d).y);
}

void fragment() {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	float g = textureLod(cloud_view, SCREEN_UV, 0.0).a;
#else
	float g = (mv_cloud_flow.z > 0.5 ? textureLod(cloud_view_b, SCREEN_UV, 0.0) : textureLod(cloud_view, SCREEN_UV, 0.0)).a;
#endif
	float body = 1.0 - UV.y * UV.y;
	ALBEDO = tone * light_k * up_k * body * pow(1.0 - UV.x, 1.6) * (1.0 - smoothstep(0.10, 0.70, g)) * 1.5;
}
