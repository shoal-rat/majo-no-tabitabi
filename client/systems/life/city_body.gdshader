// City of Magic bodies (web life/city-flyers-bake.js SKIN + makeBodyMesh): vat.gdshaderinc skinning, the costume
// palette, hatless / parcel flags and the robe-hem / hair flutter of flyers, lit like vat_toon.gdshader (the look's toon
// sun term and ambient block). Per instance (systems/life/city_bodies.gd Bucket.write):
//   INSTANCE_CUSTOM.xyz  row A, row B, mix (vat)
//   INSTANCE_CUSTOM.w    palette row + 1024 * (flags + 4 * flutter); flags: 1 hatless, 2 parcel; flutter 0..31
// Per vertex: UV.x = part (0 keep, 1 robe, 2 hat, 3 hair, 4 trim, 5 hat trim, 6 broom, 7 parcel), UV.y = shade (the
// texture's light / dark detail kept under a palette colour). pal_tex: 4 texels per agent row (robe, hat, hair, trim).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://systems/life/vat.gdshaderinc"

uniform vec4 look_a = vec4(0.5, 0.0, 0.5, 0.8);
uniform float band_off = 0.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D pal_tex : filter_nearest, repeat_disable;
// The townswoman's shawl and blouse are kept colours, the same on everybody, and two of them in a street looked like twins.
// She wears no hat: that slot of the palette dyes her shawl, and the blouse is linen with a breath of it.
uniform bool shawled = false;

varying vec3 v_wp;
varying vec3 v_col;

void vertex() {
	vec3 anim = INSTANCE_CUSTOM.xyz;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// Half precision instance data. Even integers are distinct from a mix of 1.
	float id = floor(INSTANCE_CUSTOM.w + 0.5);
	float meta = floor(anim.z * 0.5);
	anim.z -= 2.0 * meta;
	float flags = mod(meta, 4.0);
	float fl = floor(meta * 0.25) / 7.0;
#else
	float packed = INSTANCE_CUSTOM.w + 0.5;
	float id = floor(mod(packed, 1024.0));
	float hi = floor(packed / 1024.0);
	float flags = mod(hi, 4.0);
	float fl = floor(hi / 4.0) / 31.0;
#endif
	float part = UV.x;
	bool hatless = mod(flags, 2.0) > 0.5;
	bool parcel = flags > 1.5;
	mat4 sk = vat_skin(CUSTOM0, CUSTOM1, anim);
	vec3 p = (sk * vec4(VERTEX, 1.0)).xyz;
	if ((hatless && (abs(part - 2.0) < 0.5 || abs(part - 5.0) < 0.5)) || (!parcel && abs(part - 7.0) < 0.5)) {
		p = vec3(0.0, 1.0, 0.0);
	}
	if (fl > 0.001 && (abs(part - 1.0) < 0.5 || abs(part - 3.0) < 0.5)) {
		float w = abs(part - 1.0) < 0.5 ? clamp((0.95 - VERTEX.y) / 0.75, 0.0, 1.0) : clamp((1.5 - VERTEX.y) / 0.55, 0.0, 1.0);
		float ph = TIME * 11.0 + VERTEX.y * 9.0 + VERTEX.x * 6.0 + fract(id * 0.618) * 6.283;
		p += vec3(sin(ph) * 0.03, sin(ph * 1.37) * 0.018, -0.11 - 0.04 * sin(ph * 0.71)) * (w * w * fl);
	}
	NORMAL = normalize(mat3(sk) * NORMAL);
	VERTEX = p;
	// Packed identically on all renderers. Non-palette parts store RGB
	// in the second UV pair and the palette's unused shade channel.
	vec3 c = vec3(UV2, UV.y);
	int slot = part < 0.5 ? -1 : part < 1.5 ? 0 : part < 2.5 ? 1 : part < 3.5 ? 2 : part < 5.5 ? 3 : -1;
	if (slot >= 0) {
		c = texelFetch(pal_tex, ivec2(slot, int(id)), 0).rgb * UV.y;
	} else if (shawled && part < 0.5 && c.b < 0.25 * c.r && c.g > 0.38 * c.r) {      // two yellows nothing else of her has
		vec3 dye = texelFetch(pal_tex, ivec2(1, int(id)), 0).rgb;
		c = c.g > 0.58 * c.r ? dye * (c.r / 0.76) : mix(vec3(0.66, 0.57, 0.45), dye, 0.3) * (c.r / 0.54);
	}
	v_col = c;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = mv_surface_out(v_col);
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, vec3(0.0));
	FOG = vec4(0.0);
#endif
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
	float ndl = dot(N, L);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float band = smoothstep(-0.03, 0.09, ndl + band_off);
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
