// The 3D view, drawn smaller than the window (systems/sky/frame_governor.gd), brought back to its size: an edge-directed
// cubic over the twelve nearest pixels. Along an edge its kernel is long, across it short, and the result stays inside
// what the four nearest pixels show, so ink lines neither stair nor ring. Display values in and out; the same size
// passes straight through.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float shrunk = 0.0;

float grey(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

// Catmull-Rom over a radius
float cubic(float x) {
	return x < 1.0 ? (1.5 * x - 2.5) * x * x + 1.0 : x < 2.0 ? ((-0.5 * x + 2.5) * x - 4.0) * x + 2.0 : 0.0;
}

void fragment() {
	if (shrunk < 0.5) {
		COLOR = vec4(textureLod(TEXTURE, UV, 0.0).rgb, 1.0);
	} else {
		ivec2 size = textureSize(TEXTURE, 0);
		vec2 p = UV * vec2(size) - 0.5;
		ivec2 o = ivec2(floor(p)), top = size - 1;
		vec2 f = p - vec2(o);
		ivec2 step_at[12] = ivec2[12](ivec2(0, -1), ivec2(1, -1), ivec2(-1, 0), ivec2(0, 0), ivec2(1, 0), ivec2(2, 0),
			ivec2(-1, 1), ivec2(0, 1), ivec2(1, 1), ivec2(2, 1), ivec2(0, 2), ivec2(1, 2));
		vec3 c[12];
		float g[12];
		for (int i = 0; i < 12; i++) {
			c[i] = texelFetch(TEXTURE, clamp(o + step_at[i], ivec2(0), top), 0).rgb;
			g[i] = grey(c[i]);
		}
		// the way the picture changes at the four nearest pixels, as a tensor: a thin line's two flanks do not cancel out
		vec4 w = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
		vec4 dx = vec4(g[4] - g[2], g[5] - g[3], g[8] - g[6], g[9] - g[7]);
		vec4 dy = vec4(g[7] - g[0], g[8] - g[1], g[10] - g[3], g[11] - g[4]);
		float xx = dot(w, dx * dx), yy = dot(w, dy * dy), xy = dot(w, dx * dy);
		float a = xx - yy, b = 2.0 * xy, far = sqrt(a * a + b * b), all = xx + yy;
		float ca = far > 1e-7 ? a / far : 1.0;
		vec2 across = vec2(sqrt(max(0.5 + 0.5 * ca, 0.0)), sqrt(max(0.5 - 0.5 * ca, 0.0)) * (b < 0.0 ? -1.0 : 1.0));
		float edge = far / max(all, 1e-6) * smoothstep(0.0006, 0.012, all);
		vec2 pull = mix(vec2(1.0), vec2(1.1, 0.62), edge);
		vec3 sum = vec3(0.0);
		float weight = 0.0;
		for (int i = 0; i < 12; i++) {
			vec2 d = vec2(step_at[i]) - f;
			float k = cubic(length(vec2(dot(d, across), dot(d, vec2(-across.y, across.x))) * pull));
			sum += c[i] * k;
			weight += k;
		}
		vec3 lo = min(min(c[3], c[4]), min(c[7], c[8])), hi = max(max(c[3], c[4]), max(c[7], c[8]));
		COLOR = vec4(clamp(sum / max(weight, 1e-3), lo, hi), 1.0);
	}
}
