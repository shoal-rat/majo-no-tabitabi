shader_type spatial;
// The white birds of the Organ Shore (systems/regions/places/organ_shore.gd): they sit on the broken columns with folded
// wings. What frightens them is a circle and the seconds since: every bird in it goes up in its turn, wheels out over the
// sea and comes back to its place. All of it is worked out here; nothing is moved from outside.
// COLOR.rgb its feathers, COLOR.a how much of the wing's beat a point takes. UV2.x across the wings (-1..1, 0 the body).
// INSTANCE_CUSTOM.x a number of its own.
render_mode depth_draw_opaque, cull_disabled, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 scare[4];                  // x, z, radius (0: none), seconds since
uniform vec2 sea = vec2(0.0, -1.0);     // which way is out
varying vec3 world_pos;
varying float up_;

const float LONG = 15.0;                // s in the air

vec3 path(float t, float me) {
	float s = clamp(t / LONG, 0.0, 1.0), env = smoothstep(0.0, 0.22, s) * (1.0 - smoothstep(0.72, 1.0, s));
	float r = 11.0 + 17.0 * fract(me * 7.3), a = (me < 0.5 ? 1.0 : -1.0) * (s * 12.5 + 0.7 * sin(s * 9.0 + me * 6.0)) + me * 6.28;
	vec2 c = sea * (13.0 + 16.0 * fract(me * 3.7)) + vec2(cos(a), sin(a)) * r;
	return env * vec3(c.x, 3.0 + 15.0 * fract(me * 5.1) + 2.0 * sin(s * 17.0 + me * 9.0), c.y);
}

void vertex() {
	float me = INSTANCE_CUSTOM.x;
	vec3 home = MODEL_MATRIX[3].xyz;
	float t = -1.0;
	for (int i = 0; i < 4; i++) {
		if (scare[i].z <= 0.0) continue;
		float d = distance(home.xz, scare[i].xy), at = scare[i].w - d * 0.035 - me * 0.7;
		if (d < scare[i].z && at > 0.0 && at < LONG && at > t) t = at;
	}
	float air = t < 0.0 ? 0.0 : smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(LONG - 0.6, LONG, t));
	up_ = air;
	vec3 v = VERTEX, n = NORMAL;
	float span = UV2.x, wing = abs(span);
	// folded: the wing lies back along the body
	vec3 shut = vec3(sign(span) * (0.052 + 0.012 * wing), 0.075 + 0.02 * wing, v.z * 0.55 - wing * 0.17 - 0.02);
	float beat = sin(mv_wind.w * (13.0 + 4.0 * me) + me * 40.0) * mix(0.35, 1.0, smoothstep(3.0, 0.5, t) + 0.35 * step(0.35, fract(me * 9.0 + t * 0.21)));
	vec3 open_ = v + vec3(0.0, (beat * 0.42 + 0.10) * wing * wing, 0.0);
	v = mix(v, mix(shut, open_, air), step(0.02, wing));
	if (t >= 0.0) {
		vec3 a = path(t, me), b = path(t + 0.06, me), way = (b - a) / 0.06;
		float pace = length(way.xz);
		vec2 f = pace > 0.2 ? way.xz / pace : vec2(0.0, 1.0);
		mat3 M = mat3(MODEL_MATRIX), T = mat3(vec3(f.y, 0.0, -f.x), vec3(0.0, 1.0, 0.0), vec3(f.x, 0.0, f.y));
		float size = length(M[1]), lean = air * 0.55 * (me < 0.5 ? -1.0 : 1.0);
		mat3 L = mat3(vec3(cos(lean), sin(lean), 0.0), vec3(-sin(lean), cos(lean), 0.0), vec3(0.0, 0.0, 1.0));
		vec3 fly = T * L * v * size, sit = M * v;
		vec3 w = mix(sit, fly, smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(LONG - 0.5, LONG, t))) + a + home;
		world_pos = w;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
		NORMAL = normalize(transpose(M) * (T * L * n));
	} else {
		v.y += 0.004 * sin(mv_wind.w * 1.7 + me * 50.0);
		VERTEX = v;
		world_pos = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
	}
}

void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, vec3(0.0));
	FOG = vec4(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ndl = dot(NORMAL, LIGHT), key = smoothstep(-0.12, 0.30, ndl) * ATTENUATION * mv_cloud_shadow(look_noise, world_pos);
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		float through = 0.35 * clamp(-ndl, 0.0, 1.0) * up_;
		DIFFUSE_LIGHT += (LIGHT_COLOR * (key + through) + mv_ambient_at(n, key, 1.0, world_pos, INV_VIEW_MATRIX[3].xyz)) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	}
}
