// City of Magic ambient bodies (systems/life/ambient.gd): pigeons, cats and the floating book cart, one MultiMesh each.
// Motion = web city-ambient.js vertex patches (one time uniform; INSTANCE_CUSTOM.x = phase). Light = the look's toon
// light (the same sun term and ambient block as render/toon.gdshader: the environment's ambient is black).
// kind 0 pigeon (peck), 1 cat (tail + head turn; INSTANCE_CUSTOM.yzw = coat colour), 2 book cart (bob, rock, book).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform int kind = 0;
uniform float u_time = 0.0;
uniform vec3 visitor = vec3(0.0);
uniform vec4 look_a = vec4(0.3, 0.0, 0.4, 1.0);
uniform vec4 look_b = vec4(0.0, 24.0, 0.0, 0.0);
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;
varying vec3 v_col;

mat2 book_rotation(float angle) {
	float c = cos(angle), s = sin(angle);
	return mat2(vec2(c, s), vec2(-s, c));
}

void vertex() {
	float ph = INSTANCE_CUSTOM.x;
	vec3 p = VERTEX;   // the web's `position` (rest pose); VERTEX = its `transformed`
	v_col = COLOR.rgb;
	if (kind == 0) {
		float pk = pow(max(0.0, sin(u_time * 2.3 + ph * 37.0)), 6.0);
		if (p.z > 0.05) {
			float a = pk * 0.9;
			float yy = VERTEX.y - 0.12, zz = VERTEX.z - 0.05;
			VERTEX.y = 0.12 + yy * cos(a) - zz * sin(a);
			VERTEX.z = 0.05 + yy * sin(a) + zz * cos(a);
		}
	} else if (kind == 1) {
		if (p.z < -0.17) {
			float w = clamp((-p.z - 0.17) / 0.22, 0.0, 1.0);
			VERTEX.x += sin(u_time * 1.3 + ph * 20.0 + w * 2.0) * 0.09 * w;
		}
		if (p.y > 0.14 && p.z > 0.1) {
			float a = sin(u_time * 0.37 + ph * 9.0) * 0.35;
			float x0 = VERTEX.x, z0 = VERTEX.z - 0.17;
			VERTEX.x = x0 * cos(a) + z0 * sin(a);
			VERTEX.z = 0.17 - x0 * sin(a) + z0 * cos(a);
		}
		v_col *= INSTANCE_CUSTOM.yzw;
	} else {
		float bob = sin(u_time * 0.9 + ph * 6.28);
		float rk = sin(u_time * 0.6 + ph * 3.0) * 0.06;
		// UV.x is the part, never infer it from the height of a book.
		// Rotate the leaf on its spine, then the whole ledger and the frame.
		if (UV.x > 19.5) {
			if (UV.x > 20.5) {
				float u = smoothstep(-0.77, 0.77, cos(u_time * 1.63 + ph * 6.28));
				mat2 page = book_rotation(mix(0.217, 2.9246, u));
				VERTEX.xy = page * (VERTEX.xy - vec2(0., 0.523)) + vec2(0., 0.523);
				NORMAL.xy = page * NORMAL.xy;
			}
			mat2 lift = book_rotation(0.44 + 0.073 * sin(u_time * 1.92 + ph));
			VERTEX.yz = lift * (VERTEX.yz - vec2(0.473, 0.0)) + vec2(0.723 + sin(u_time * 1.7 + ph) * 0.08, 0.);
			NORMAL.yz = lift * NORMAL.yz;
			VERTEX.x += sin(u_time * 0.8 + ph * 6.28) * 0.1;
		}
		mat2 tilt = book_rotation(rk);
		VERTEX.xy = tilt * VERTEX.xy;
		NORMAL.xy = tilt * NORMAL.xy;
		// One visitor uniform for the whole street. Slip outside the
		// awning lip before rising. A rider passing vertically through
		// the lift leaves the little library safely folded away.
		vec3 delta = visitor - MODEL_MATRIX[3].xyz;
		float close = 1.0 - smoothstep(1.32, 3.74, length(delta.xz));
		float rise = close * (1.0 - smoothstep(1.67, 2.17, delta.y));
		float fold = close * smoothstep(1.14, 1.67, delta.y) * (1.0 - smoothstep(2.17, 2.69, delta.y));
		VERTEX *= 1.0 - fold;
		VERTEX.z += 0.395 * smoothstep(0.02, 0.36, rise);
		VERTEX.y += 0.75 + bob * 0.12 + (1.81 + clamp(delta.y, 0.0, 1.22)) * rise;
	}
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (kind == 2 && mv_near_cut(VERTEX, FRAGCOORD.xy, 1.22)) discard;
	vec3 c = v_col;
	float wash = mv_fbm4(look_noise, v_wp.xz / 37.0) - 0.5;
	c *= vec3(1.0 + 0.05 * wash, 1.0, 1.0 - 0.05 * wash);
	ALBEDO = mv_surface_out(c);
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, vec3(0.0));
	FOG = vec4(0.0);
#endif
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

// render/toon.gdshader light(), unchanged
void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
	float ndl = dot(N, L);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float band = smoothstep(-0.03, 0.09, ndl + look_b.z);
		float lit = band * sh;
		float wrap = look_a.z;
		float soft = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
		float inc = clamp(ndl, 0.0, 1.0);
		float planes = 0.27 + 0.32 * smoothstep(0.16, 0.35, inc) + 0.41 * smoothstep(0.57, 0.79, inc);
		vec3 col = LIGHT_COLOR;
		DIFFUSE_LIGHT += col * (lit * mix(0.17 + 0.83 * inc, planes, 0.62) + (1.0 - lit) * soft * 0.075 * sh) / PI;
		float ndv = clamp(dot(N, V), 0.0, 1.0);
		float fres = (1.0 - ndv) * (1.0 - ndv); fres *= fres;
		float back = 0.4 + 0.6 * clamp(dot(-V, L), 0.0, 1.0);
		float toL = clamp(ndl * 0.6 + 0.55, 0.0, 1.0);
		SPECULAR_LIGHT += col * mix(ALBEDO, vec3(1.0), 0.35) * (1.7 * look_a.x * fres * toL * back * sh * mv_light.z) / PI;
		if (look_a.y > 0.0) {
			vec3 H = normalize(L + V);
			float s = pow(clamp(dot(N, H), 0.0, 1.0), max(look_b.y, 1.0));
			SPECULAR_LIGHT += col * (look_a.y * smoothstep(0.42, 0.62, s) * lit * 0.5);
		}
		if (look_b.x > 0.0) {
			float bt = clamp(dot(-V, L), 0.0, 1.0); bt *= bt * bt;
			DIFFUSE_LIGHT += col * (look_b.x * (0.25 + bt) * (0.4 + 0.6 * sh) * clamp(0.7 - ndl * 0.5, 0.0, 1.0)) / PI;
		}
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		DIFFUSE_LIGHT += mv_ambient_at(nw, lit, look_a.w, v_wp, INV_VIEW_MATRIX[3].xyz) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e, 0.9, 1.6);
	}
}
