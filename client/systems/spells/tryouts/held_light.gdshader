// A small light over two open palms: the spark two beacons let fall (held.y = 0), the moon out of the tarn (1), still
// dripping, or the ring three pages close into, with a star in it (2). It always faces the lens. held.x = how much of
// it is there.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://render/local.gdshaderinc"
#include "res://render/colour_space.gdshaderinc"
#include "res://systems/spells/tryouts/moon_face.gdshaderinc"
MV_LOCAL vec4 held = vec4(1.0, 0.0, 0.0, 0.0);

const float R = 0.36;      // the moon's radius in its square

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s, 1.0)).xyz;
}

void fragment() {
	vec2 q = (UV * 2.0 - 1.0) * vec2(1.0, -1.0);
	float r = length(q);
	float away = max(0.0, 1.0 - r);
	if (held.y < 0.5) {
		float a = atan(q.y, q.x);
		float heart = 1.0 - smoothstep(0.12, 0.19, r * (1.0 + 0.05 * sin(TIME * 4.6)));
		float rays = 0.7 * pow(abs(cos(a * 3.0 + TIME * 0.30)), 18.0) + 0.5 * pow(abs(cos(a * 2.0 - TIME * 0.21 + 0.9)), 30.0);
		rays *= pow(away, 1.8) * smoothstep(0.08, 0.24, r);
		vec3 col = mix(vec3(1.35, 0.62, 0.10), vec3(1.75, 1.22, 0.42), smoothstep(0.55, 0.05, r));
		ALBEDO = mv_surface_out(mix(col, vec3(1.95, 1.75, 1.15), heart));
		ALPHA = clamp(heart + 0.95 * pow(away, 2.6) + rays, 0.0, 1.0) * held.x;
	} else if (held.y > 1.5) {
		// drawn like a page's ornament: the ring closes as it comes, the star opens in it
		float a = atan(q.x, q.y);
		float ring = smoothstep(0.030, 0.016, abs(r - 0.50)) * step(abs(a), PI * min(1.0, held.x * 1.3));
		ring += smoothstep(0.016, 0.006, abs(r - 0.58)) * 0.7 * step(0.35, abs(cos(a * 12.0 + TIME * 0.5)));
		vec2 k = abs(q) / 0.40;
		float star = 1.0 - smoothstep(0.97, 1.05, pow(k.x, 0.46) + pow(k.y, 0.46));
		float glow = pow(away, 2.4) * 0.65;
		ALBEDO = mv_surface_out(mix(mix(vec3(1.30, 0.62, 0.12), vec3(1.85, 1.28, 0.42), smoothstep(0.8, 0.2, r)), vec3(1.95, 1.72, 1.10), star));
		ALPHA = clamp(ring + star + glow, 0.0, 1.0) * held.x;
	} else {
		vec2 p = q / R;
		float disc = 1.0 - smoothstep(0.97, 1.02, length(p));
		vec2 m = moon_face(p);
		float ball = sqrt(max(0.0, 1.0 - dot(p, p)));
		vec3 c = mix(mix(vec3(1.30, 1.16, 0.78), vec3(0.46, 0.55, 0.88), m.x * 0.72), vec3(1.7, 1.6, 1.3), m.y * 0.8) * (0.60 + 0.44 * ball);
		float drip = 0.0;
		for (int i = 0; i < 3; i++) {
			float t = fract(TIME * 0.62 + float(i) * 0.37);
			vec2 d = q - vec2((float(i) - 1.0) * 0.11 + 0.03, -R * 0.94 - t * t * 0.62);
			d.y *= 0.55;
			drip = max(drip, (1.0 - smoothstep(0.012, 0.026, length(d))) * (1.0 - t) * smoothstep(0.0, 0.1, t));
		}
		float halo = pow(away, 2.2) * 0.62;
		ALBEDO = mv_surface_out(mix(vec3(0.62, 0.80, 1.45), c, disc));
		ALPHA = clamp(disc + (halo + drip) * (1.0 - disc), 0.0, 1.0) * held.x;
	}
}
