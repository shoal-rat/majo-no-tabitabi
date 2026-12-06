shader_type canvas_item;
// Gradient fill for text and masks (web `background-clip: text` / `mask` + linear-gradient): the drawn alpha (glyph
// coverage, mask) is kept, the colour comes from a three-stop gradient along x or y of the node, with an optional
// slanted sheen band (web mv-sheen, 100deg). Lengths in the node's local units.

uniform vec4 c0 : source_color = vec4(1.0);
uniform vec4 c1 : source_color = vec4(1.0);
uniform vec4 c2 : source_color = vec4(1.0);
uniform float s0 = 0.0;
uniform float s1 = 0.5;
uniform float s2 = 1.0;
uniform int axis = 1;                 // 0 = left to right, 1 = top to bottom
uniform vec2 span = vec2(100.0);      // the node's size
uniform float sheen = -10.0;          // centre of the sheen band, 0..1 along the 100deg axis (far outside = off)
uniform float sheen_w = 0.21;         // half width of the band
uniform vec4 sheen_c : source_color = vec4(1.0, 1.0, 1.0, 0.65);

varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float t = axis == 0 ? lp.x / max(span.x, 1e-3) : lp.y / max(span.y, 1e-3);
	vec4 g = t < s1 ? mix(c0, c1, clamp((t - s0) / max(s1 - s0, 1e-4), 0.0, 1.0))
		: mix(c1, c2, clamp((t - s1) / max(s2 - s1, 1e-4), 0.0, 1.0));
	float x = (lp.x * 0.985 + lp.y * 0.174) / max(span.x * 0.985 + span.y * 0.174, 1e-3);
	float k = 1.0 - clamp(abs(x - sheen) / max(sheen_w, 1e-4), 0.0, 1.0);
	g.rgb = mix(g.rgb, sheen_c.rgb, k * sheen_c.a);
	float a = texture(TEXTURE, UV).a;
	COLOR = vec4(g.rgb, g.a * a * COLOR.a);
}
