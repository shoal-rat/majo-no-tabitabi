shader_type canvas_item;
// Backdrop blur under modal veils (web `.modal.on { backdrop-filter: blur(3px) }`, desktop only). Gaussian with the
// CSS standard deviation in design units, turned into pixels from the render size (1u = 1.5 px at 1080p), so it
// matches at any window size. The node's alpha (modulate) fades the blur in and out with the modal.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float sigma_u = 3.0;

void fragment() {
	vec2 vp = 1.0 / SCREEN_PIXEL_SIZE;
	float k = min(vp.x / 1280.0, vp.y / 720.0);
	float s = max(sigma_u * k, 0.5);
	float lod = max(0.0, log2(s) - 1.5);
	vec3 acc = vec3(0.0);
	float wsum = 0.0;
	for (int y = -3; y <= 3; y++) {
		for (int x = -3; x <= 3; x++) {
			vec2 o = vec2(float(x), float(y)) * s * 0.66;
			float w = exp(-dot(o, o) / (2.0 * s * s));
			acc += textureLod(screen_tex, SCREEN_UV + o * SCREEN_PIXEL_SIZE, lod).rgb * w;
			wsum += w;
		}
	}
	COLOR = vec4(acc / wsum, COLOR.a);
}
