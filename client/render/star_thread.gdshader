shader_type spatial;
// Stars that lie on the water and the threads drawn between them (systems/regions/places/glass_flats.gd), the lamps in the
// Tree Below's reflection. All of it is light added to what stands behind.
// Stars and lamps are cards that turn to the eye, threads ribbons that do; all are pushed a little towards it, so the water
// they lie on does not cut them in half.
// UV: on a star the corner -1..1; on a thread x across -1..1, y metres along it, NORMAL the way it runs. UV2: x 0 a star,
// 1 a thread, 2 the loose thread from a star to her feet; y its number. COLOR.r a number of its own.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://render/look.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform int walked = 0;                            // the threads that are drawn, a bit each
uniform int here = -1;                             // the star she stood on last
uniform int heads = 0;                             // stars one can begin at, a bit each …
uniform float hint = 0.0;                          // … how plainly they show it
uniform float show = 0.0;                          // 0 gone .. 1 night
uniform float whole = 0.0;                         // 1: the figure is finished
uniform float flash = 0.0;
uniform float lamps = 0.0;                         // 1: a MultiMesh of lamps (INSTANCE_CUSTOM x when it lights, y its own number, z size)
uniform float lit = 0.0;                           // the lamps: how many of them burn, 0..1
uniform float size = 1.5;                          // m, a star's half width
uniform float width = 0.30;                        // m, a thread's
uniform float even = 1.0;                          // 1: both keep their size on the screen from 20 m on

varying float v_own;
varying float v_burn;
varying float v_far;

void vertex() {
	v_own = COLOR.r;
	v_burn = 1.0;
	vec4 eye = VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	float away = length(eye.xyz), big = length(MODEL_MATRIX[1].xyz) * mix(1.0, clamp(away / 20.0, 0.5, 3.2), even);
	v_far = UV.y;
	if (UV2.x < 0.5) {
		if (lamps > 0.5) {
			v_own = INSTANCE_CUSTOM.y;
			v_burn = smoothstep(INSTANCE_CUSTOM.x - 0.02, INSTANCE_CUSTOM.x + 0.02, lit);
			big = INSTANCE_CUSTOM.z * v_burn;
			eye.xy += vec2(sin(mv_wind.w * 0.9 + v_own * 30.0), cos(mv_wind.w * 0.7 + v_own * 19.0)) * 0.2 * mv_wind.z;
		} else {
			big *= size;
		}
		eye.xy += UV * big;
	} else {
		vec3 along = (VIEW_MATRIX * MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
		if (UV2.x > 1.5) v_far = UV.y * length(along);
		eye.xyz += normalize(cross(along, eye.xyz) + vec3(0.0, 1e-6, 0.0)) * UV.x * width * big;
	}
	vec4 clip = PROJECTION_MATRIX * eye;
	vec4 fore = PROJECTION_MATRIX * vec4(eye.xyz * max(1.0 - 2.6 / max(length(eye.xyz), 0.1), 0.25), 1.0);
	clip.z = fore.z / fore.w * clip.w;
	POSITION = clip;
}

float bit(int bits, int i) { return float((bits >> i) & 1); }

void fragment() {
	float t = mv_wind.w, dark = clamp(mv_sky.x, 0.0, 1.0);
	int num = int(UV2.y + 0.5);
	vec3 cold = vec3(0.50, 0.76, 1.00), warm = vec3(1.00, 0.80, 0.46);
	vec3 c = vec3(0.0);
	if (UV2.x < 0.5) {
		float r = length(UV);
		vec2 a = abs(UV);
		float soft = max(1.0 - r, 0.0);
		float beat = 0.82 + 0.18 * sin(t * (1.7 + v_own) + v_own * 40.0);
		float core = exp(-r * r * 70.0) * 2.4 + exp(-r * r * 11.0) * 0.42;
		float ray = (exp(-a.x * 34.0) * exp(-a.y * 4.2) + exp(-a.y * 34.0) * exp(-a.x * 4.2)) * 0.8;
		if (lamps > 0.5) {
			c = warm * vec3(1.0, 0.92, 0.80) * (core + 0.35 * ray) * beat * v_burn;
		} else {
			float on = max(whole, float(num == here));
			float ring = exp(-pow((r - 0.52) * 16.0, 2.0)) * (float(num == here) * (1.0 - whole) * 0.9 + hint * bit(heads, num) * (0.35 + 0.35 * sin(t * 2.2)));
			c = mix(cold, warm, on * 0.75) * (core + ray) * beat * (0.85 + 0.5 * on) + warm * ring;
		}
		c *= smoothstep(0.0, 0.25, soft);
	} else {
		float w = abs(UV.x), run = texture(look_noise, vec2(v_far / 9.0 - t * 0.11, v_own)).g;
		float on = UV2.x > 1.5 ? 1.0 : max(bit(walked, num), whole);
		float dots = smoothstep(0.30, 0.10, abs(fract(v_far / 1.6 + 0.5) - 0.5)) * exp(-w * w * 60.0) * 0.30;
		float thread = exp(-w * w * 130.0) * 1.5 + exp(-w * w * 9.0) * 0.20;
		c = mix(cold * dots, mix(warm, cold, 0.25 + 0.3 * run) * thread * (0.75 + 0.6 * run), on);
		c *= smoothstep(1.0, 0.7, w);
	}
	c *= 1.0 + 1.6 * flash;
	c *= show * (lamps > 0.5 ? dark : 1.0);
	float a = clamp(max(c.r, max(c.g, c.b)), 0.0, 1.0);      // (the mirror keeps what is there by its alpha)
	ALBEDO = c / max(a, 0.004);
	ALPHA = a;
}
