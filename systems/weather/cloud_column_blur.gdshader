// The sun-column survey seen from afar (systems/weather/cloud_column.gdshader, once per survey update, 48 x 48):
//  r = the broad transmittance over ~8 texels, g = over ~28 texels: the shade around each column (web cloud-shafts.js
//      `surround`, the survey's mips 3.1 and 4.8; viewport textures have no mips here);
//  b = the mean of the rim's window light (transmittance x rim x the faint-light cut) over ~8 broad texels,
//  a = the same over ~8 texels of the near survey, laid out over the near square.
// A beam step whose sun foot sweeps a long way across the survey takes these means instead of one point (the web
// marches 29 jittered steps at a quarter of the resolution and blurs the result, so its far haze is smooth).
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D column : filter_linear, repeat_disable;

float window_light(float light, float rim) {
	return light * rim * smoothstep(0.035, 0.52, light);
}

void fragment() {
	vec2 px = 1.0 / vec2(textureSize(column, 0));
	float light = 0.0, wide = 0.0, rim_b = 0.0, rim_n = 0.0;
	for (int j = 0; j < 4; j++) {
		for (int i = 0; i < 4; i++) {
			vec2 o = (vec2(float(i), float(j)) - 1.5) * 2.0 * px;
			vec4 b = texture(column, UV + o);
			light += b.r;
			rim_b += window_light(b.r, b.b);
			rim_n += window_light(b.g, b.a);   // g / a hold the near survey in its own frame: same texel reach
		}
	}
	for (int j = 0; j < 7; j++) {
		for (int i = 0; i < 7; i++) {
			wide += texture(column, UV + (vec2(float(i), float(j)) - 3.0) * 4.0 * px).r;
		}
	}
	COLOR = vec4(light / 16.0, wide / 49.0, rim_b / 16.0, rim_n / 16.0);
}
