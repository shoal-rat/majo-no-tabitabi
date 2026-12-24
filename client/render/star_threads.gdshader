shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The stars drawn out into threads round the pole while the hours of a night go by at a fire
// (systems/campfire/star_threads.gd). VERTEX is a star's direction, UV.x how far back along its thread (0 its head),
// UV.y the side, COLOR its light; the node stands at the camera.
uniform vec3 pole = vec3(0.0, 0.64, -0.77);
uniform float turned = 0.0;          // rad since she began to wait
uniform float longest = 0.42;        // rad a thread is at most
uniform float light_k = 0.0;
varying float at;
varying float up_k;

vec3 about(vec3 v, float a) {
	return v * cos(a) + cross(pole, v) * sin(a) + pole * dot(pole, v) * (1.0 - cos(a));
}

void vertex() {
	vec3 d = about(VERTEX, turned - min(turned, longest) * UV.x);
	vec3 side = normalize(cross(d, cross(pole, d)) + vec3(0.0001));
	VERTEX = (d + side * UV.y * 0.0011) * 2200.0;
	at = UV.x;
	up_k = smoothstep(0.02, 0.22, d.y);
}

void fragment() {
	ALBEDO = COLOR.rgb * light_k * up_k * (1.0 - at) * (1.0 - at);
}
