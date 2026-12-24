// The ring of a rune circle on the ground (goals.gd): a double line with a script between, filling from stone to stone as
// she holds it. UV = the place in the disc, -1..1.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float fill = 0.0;                 // 0..1 held
uniform float glow = 0.45;                // 0.45 waiting .. 1 she stands in it
uniform float turn = 0.0;                 // where the first of the five stones stands; the light reaches it at a fifth
uniform vec3 tint : source_color = vec3(0.45, 0.85, 1.0);
uniform vec3 warm : source_color = vec3(1.0, 0.86, 0.55);

float line(float d, float w) {
	float f = fwidth(d) * 1.2;
	return 1.0 - smoothstep(w, w + f, abs(d));
}

// Far off the land is drawn coarser than it is: the ring comes a little towards the eye along its own ray, so that it
// stays on the grass and nothing seems to move.
void vertex() {
	vec3 eye = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz - VERTEX;
	VERTEX += normalize(eye) * clamp((length(eye) - 5.0) * 0.05, 0.10, 1.1);
}

float hash(float n) { return fract(sin(n * 91.7) * 43758.5); }

void fragment() {
	float r = length(UV);
	float a = fract((atan(UV.x, UV.y) - turn) / TAU + 0.2);
	float held = smoothstep(fill + 0.004, fill - 0.004, a);
	float ring = line(r - 0.965, 0.012) + line(r - 0.80, 0.007) + 0.6 * line(r - 0.42, 0.005);
	// thirty signs of three strokes each
	float cell = a * 30.0;
	float id = floor(cell);
	vec2 q = vec2((fract(cell) - 0.5) * 1.35, (r - 0.882) * 11.0);
	float h = hash(id);
	float sign_ = line(q.x + 0.20 * q.y * (h - 0.5), 0.045) * step(abs(q.y), 0.62);
	sign_ += line(q.y - (h - 0.5) * 0.9 - q.x * (hash(id + 7.0) - 0.5) * 2.2, 0.055) * step(abs(q.x), 0.34);
	sign_ += line(length(q - vec2(0.0, 0.35 * (hash(id + 3.0) - 0.5))) - 0.24, 0.045) * step(0.62, hash(id + 5.0));
	// five rays to the stones and a slow breath in the middle
	float ray = abs(fract(a * 5.0 + 0.5) - 0.5);          // a whole fifth is a stone
	float star = line(ray * r, 0.006) * step(0.42, r) * step(r, 0.80);
	// held, the light stands along the ring and thins out towards her: a full ring at night is no plate
	float veil = (1.0 - smoothstep(0.0, 0.96, r)) * (0.07 + 0.05 * sin(TIME * 2.2)) * (1.0 - 0.6 * held) + held * 0.10 * smoothstep(0.30, 0.95, r) * step(r, 0.965);
	vec3 c = mix(tint, warm, held);
	float k = clamp(ring + sign_ * step(0.80, r) * step(r, 0.965) + star * 0.7, 0.0, 1.0);
	float edge = 1.0 - smoothstep(0.975, 1.0, r);
	ALBEDO = c * (0.8 + 1.6 * glow * (0.35 + 0.65 * held));
	ALPHA = clamp((k * (0.55 + 0.45 * held) + veil) * (0.55 + 0.45 * glow), 0.0, 0.95) * edge;
}
