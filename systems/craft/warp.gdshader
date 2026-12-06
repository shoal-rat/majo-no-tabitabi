shader_type canvas_item;
// 溯光 screen ripple: while history runs backwards, a fine wave rolls inward to the target and the light around it
// turns pale silver-blue, with a slight colour split. Subtle by design (offsets under half a percent of the screen).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 center = vec2(0.5);
uniform float radius = 0.2;      // screen heights
uniform float strength = 0.0;    // 0..1
uniform float phase = 0.0;       // run progress 0..1
uniform float aspect = 1.7778;

void fragment() {
	vec2 d = SCREEN_UV - center;
	d.x *= aspect;
	float r = length(d);
	vec2 dir = r > 0.0001 ? d / r : vec2(0.0);
	float x = r / max(radius, 0.001);
	// rings that travel inward (time runs the wrong way)
	float wave = sin(x * 16.0 + phase * 26.0);
	float env = smoothstep(1.7, 0.6, x) * smoothstep(0.0, 0.25, x);
	vec2 off = dir * wave * env * strength * 0.0045;
	off.x /= aspect;
	vec3 c;
	c.r = texture(screen_tex, SCREEN_UV + off * 1.35).r;
	c.g = texture(screen_tex, SCREEN_UV + off).g;
	c.b = texture(screen_tex, SCREEN_UV + off * 0.65).b;
	float inside = smoothstep(1.5, 0.0, x) * strength;
	vec3 silver = c * vec3(0.93, 1.0, 1.07) + vec3(0.015, 0.03, 0.045);
	COLOR = vec4(mix(c, silver, inside * 0.55), 1.0);
}
