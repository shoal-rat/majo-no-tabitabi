shader_type spatial;
// Clear ice one looks through (systems/regions/ice.gd): what the sea has washed for a year and thrown on the black sand, the
// blocks in which something is frozen, the seals' stones. The finished picture is read back where the bent ray leaves the
// piece, red a little nearer than blue, and takes on the ice's green over the way; its skin shows the sky, the sun stands
// on every edge. What lies below the sea's level behind it is painted as water, which is not in that picture.
// COLOR: r how open to the sky, b how thick it is behind the skin (0 an edge .. 1), a its number.
render_mode blend_mix, depth_draw_always, cull_back, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/depth.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float girth = 0.8;                         // m across at scale 1
uniform float inner = 0.0;                         // light it keeps for the night
uniform float plain = 0.0;                         // 1: a window with something behind it; even skin, the ray hardly bent
uniform float milk = 0.0;                          // how clouded it is with fine air, 0..1
instance uniform float held = 0.0;                 // something in it shines, 0..1

varying vec3 v_p;
varying vec3 v_ln;
varying vec3 v_wp;
varying float v_across;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_p = VERTEX * size + COLOR.a * vec3(37.0, 11.0, 23.0) + MODEL_MATRIX[3].xzx * 0.37;
	v_ln = NORMAL / size;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_across = girth * pow(size.x * size.y * size.z, 0.3333);
}

vec4 wrap(vec3 p, vec3 w, float m, float px) {
	float lod = log2(max(px * 256.0 / m, 1.0));
	return (w.x * textureLod(look_noise, p.zy / m, lod) + w.y * textureLod(look_noise, p.xz / m + 0.31, lod) + w.z * textureLod(look_noise, p.xy / m + 0.67, lod));
}

// what stands behind the piece where the ray comes out: colour, and how far below the sea it lies
vec4 behind(vec2 su, vec2 own_uv, float near_z, mat4 back, mat4 view_back) {
	su = clamp(su, vec2(0.002), vec2(0.998));
	float z = textureLod(depth_tex, su, 0.0).r;
	vec4 at = back * vec4(su * 2.0 - 1.0, mv_clip_depth(z), 1.0);
	float d = abs(at.w) > 1e-6 ? -at.z / at.w : 6000.0;
	if (d > 0.0 && d < near_z - 0.02) {            // something stands before the ice there
		su = own_uv;
		z = textureLod(depth_tex, su, 0.0).r;
		at = back * vec4(su * 2.0 - 1.0, mv_clip_depth(z), 1.0);
	}
	float y = 1.0;
	if (abs(at.w) > 1e-6) y = (view_back * vec4(at.xyz / at.w, 1.0)).y;
	vec3 c = max(mv_linear_input(textureLod(screen_tex, su, 0.0).rgb), vec3(0.0));
	return vec4(c, y);
}

void fragment() {
	vec3 ln = normalize(v_ln);
	float dist = length(VERTEX), px = max(length(dFdx(v_wp)), length(dFdy(v_wp)));
	float near_ = 1.0 - smoothstep(0.004, 0.03, px), mid_ = 1.0 - smoothstep(0.03, 0.14, px);
	vec3 w = pow(abs(ln), vec3(6.0));
	w /= w.x + w.y + w.z;
	float s = clamp(v_across, 0.25, 2.0);
	vec4 a = wrap(v_p, w, 2.6 * s, px), b = wrap(v_p, w, 0.75 * s, px);
	ln = normalize(ln + ((vec3(a.r, a.g, a.b) - 0.5) * 0.30 + (vec3(b.g, b.r, b.b) - 0.5) * 0.09 * mid_) * mid_ * (1.0 - 0.80 * plain));
	vec3 nw = normalize(mat3(MODEL_MATRIX) * ln), v = normalize(CAMERA_POSITION_WORLD - v_wp);
	float facing = clamp(dot(nw, v), 0.0, 1.0), rim = pow(1.0 - facing, 4.0);
	// through it
	float way = v_across * (0.30 + 0.70 * facing) * mix(0.40, 1.0, COLOR.b);
	vec3 go = refract(-v, nw, 0.763);
	vec4 cl = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(v_wp + mix(go, -v, 0.72 * plain) * way * 1.7, 1.0));
	vec2 su = cl.xy / cl.w * 0.5 + 0.5, bend = su - SCREEN_UV;
	vec4 g = behind(su, SCREEN_UV, -VERTEX.z, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	vec3 back = g.rgb;
	if (near_ > 0.0) {                               // near by its edges part the light
		back.r = mix(back.r, behind(SCREEN_UV + bend * 0.965, SCREEN_UV, -VERTEX.z, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX).r, near_);
		back.b = mix(back.b, behind(SCREEN_UV + bend * 1.04, SCREEN_UV, -VERTEX.z, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX).b, near_);
	}
	float day = 0.10 + 0.90 * clamp(mv_lum(mv_hor) * 1.6, 0.0, 1.0);
	vec3 sea = mix(vec3(0.030, 0.330, 0.430) * day, mv_hor, 0.30);
	back = mix(back, sea, smoothstep(0.02, -0.20, g.a) * step(0.0, CAMERA_POSITION_WORLD.y));
	back = mix(sea, back, smoothstep(0.0, 0.0006, dot(back, vec3(1.0))));   // (crowns are not in the picture)
	vec3 soak = exp(-way * vec3(0.62, 0.13, 0.08) / max(v_across, 0.7) * 1.3);
	vec3 through = back * soak + (1.0 - soak) * vec3(0.10, 0.44, 0.52) * day * 0.55;
	through = mix(through, mix(vec3(0.30, 0.60, 0.70), vec3(0.66, 0.84, 0.88), clamp(0.55 * a.g + 0.55 * b.b, 0.0, 1.0)) * day * 0.80, milk * (0.55 + 0.45 * COLOR.b));
	// its skin and the walls inside that throw the sky back
	vec3 m = reflect(-v, nw);
	vec3 sky = mix(mv_hor, mv_zen, pow(clamp(m.y, 0.0, 1.0), 0.6)) * mix(0.35, 1.0, smoothstep(-0.25, 0.10, m.y));
	float face = fract(dot(floor(nw * 3.7), vec3(0.37, 0.61, 0.23)) + COLOR.a);
	float wall = smoothstep(0.62, 0.92, face + 0.35 * (a.a - 0.5)) * (0.28 + 0.5 * rim) * (1.0 - 0.7 * plain);
	vec3 up = mix(mv_hor, vec3(1.0) * mv_lum(mv_hor), 0.35) * 1.15;
	through = mix(through, up * vec3(0.80, 0.96, 1.0), wall);
	through = mix(through, sky, clamp(0.03 + 0.85 * rim, 0.0, 1.0));
	// frost in it: a crack or two, bubbles
	float white = 0.0;
	vec3 one = step(w.yzx, w) * step(w.zxy, w);
	for (int i = 0; i < 2; i++) {
		vec3 q = v_p + go * s * (0.10 + 0.32 * float(i));
		vec4 n = wrap(q, one, (1.5 + 0.8 * float(i)) * s, px);
		float thin = 0.0060 + 0.6 * px / s;
		white += (1.0 - smoothstep(thin, thin * 3.0, abs(n.r - 0.5))) * smoothstep(0.50, 0.70, n.g) * 0.5;
		white += smoothstep(0.70, 0.80, wrap(q, one, 0.21 * sqrt(s), px).g) * smoothstep(0.58, 0.70, n.b) * near_ * 0.55;
	}
	white = clamp(white * mid_ * (1.0 - 0.65 * plain) + 0.10 * (1.0 - COLOR.b), 0.0, 0.75);
	float dark = clamp(mv_sky.x, 0.0, 1.0);
	EMISSION = through * (1.0 - white);
	EMISSION += vec3(0.060, 0.340, 0.460) * inner * dark * (0.25 + 0.75 * (1.0 - COLOR.b) + 0.5 * white);
	EMISSION += vec3(1.0, 0.62, 0.26) * held * (0.05 + 0.45 * white + 0.25 * rim + 0.10 * facing);
	ALBEDO = vec3(0.86, 0.94, 0.98) * (0.03 + white);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS) * vec4(1.0, 1.0, 1.0, smoothstep(40.0, 160.0, dist));   // (what one sees through it has its air already)
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float cloud = mv_cloud_shadow(look_noise, v_wp), sh = mix(0.25, 1.0, ATTENUATION) * cloud;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		DIFFUSE_LIGHT += (LIGHT_COLOR * smoothstep(-0.4, 0.6, ndl) * sh + mv_ambient_at(nw, 0.5, 1.0, v_wp, INV_VIEW_MATRIX[3].xyz)) / PI;
		vec3 half_ = normalize(LIGHT + VIEW);
		float up = max(dot(NORMAL, half_), 0.0), under = max(dot(-NORMAL, normalize(VIEW * 0.7 - LIGHT)), 0.0);
		SPECULAR_LIGHT += LIGHT_COLOR * (pow(up, 260.0) * 5.0 + pow(up, 36.0) * 0.16 + pow(under, 60.0) * 0.7) * sh;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.6 + 0.4, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e;
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), 90.0) * 0.8;
	}
}
