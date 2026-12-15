// A single, depth-tested pass over the floor and desk. Vertex alpha
// stores local weight. UV.y > 1 is the oblique image of a window.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
#include "res://render/look.gdshaderinc"
varying vec3 tint;
varying float strength;

void vertex() {
	tint = COLOR.rgb;
	strength = COLOR.a;
}

void fragment() {
	vec2 q = UV;
	float w;
	vec3 c = tint;
	if (q.y > 1.5) {
		q.y -= 4.0;
		float day = (1.0 - mv_sky.x) * (1.0 - 0.9 * mv_sky.z) * (1.0 - mv_sky.w);
		vec2 e = abs(q);
		float edge = 1.0 - smoothstep(0.74, 1.0, max(e.x, e.y));
		// Broken light through the mullions. A second softer image
		// remains at the edge to suggest penumbra from the shutters.
		float x = smoothstep(0.0, 0.12, e.x);
		float y = smoothstep(0.0, 0.10, abs(e.y - 0.33));
		w = day * edge * (0.32 + x * y * 0.68) * (0.83 - q.y * 0.16);
		c *= vec3(1.0, 1.0 - 0.17 * mv_sky.y, 1.0 - 0.34 * mv_sky.y);
	} else {
		float d = max(0.0, 1.0 - dot(q, q));
		w = d * d;
	}
	ALBEDO = mv_surface_out(c);
	ALPHA = w * strength;
}
