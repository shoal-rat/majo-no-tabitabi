// A flat pictogram as she would have painted it: the outline wanders, the colour pools at its edge and blooms inside,
// a sepia pen goes round it. For pictures that stand still (the bag's things): five reads of the icon a pixel.
shader_type canvas_item;

uniform sampler2D pigment : repeat_enable, filter_linear_mipmap;   // r blooms, g grains, b the unsteady hand
uniform vec2 seed = vec2(0.0);
uniform vec4 ink : source_color = vec4(0.24, 0.15, 0.11, 1.0);
uniform float line = 0.022;              // the pen's width, as a share of the picture

void fragment() {
	vec4 p = texture(pigment, UV * 0.34 + seed);
	vec2 uv = UV + (vec2(p.b, texture(pigment, UV.yx * 0.34 + seed + 0.37).b) - 0.5) * 0.03;
	vec4 c = texture(TEXTURE, uv);
	float l = texture(TEXTURE, uv - vec2(line, 0.0)).a;
	float r = texture(TEXTURE, uv + vec2(line, 0.0)).a;
	float u = texture(TEXTURE, uv - vec2(0.0, line)).a;
	float d = texture(TEXTURE, uv + vec2(0.0, line)).a;
	float lo = min(c.a, min(min(l, r), min(u, d)));
	float hi = max(c.a, max(max(l, r), max(u, d)));
	vec3 wash = mix(c.rgb, vec3(1.0, 0.95, 0.85), 0.14);
	wash *= 0.72 + 0.56 * p.r;
	wash *= 0.94 + 0.12 * p.g;
	float pen = smoothstep(0.25, 0.9, hi - lo) * (0.5 + 0.6 * p.g);
	COLOR = vec4(mix(wash, ink.rgb, pen * 0.82), max(c.a, pen * 0.9) * COLOR.a);
}
