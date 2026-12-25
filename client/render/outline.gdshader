// Ink outline (inverted hull), the next_pass of a cel material. Port of web celmat.js OUT_VERT_POST + inkOf():
// constant screen width (mv_look.x px at a 900-line viewport, half of it from 14 m on, at most 5.5 mm), gone by
// mv_look.y m; colour = the texture colour round the vertex (a 64 px copy, like the web's per-vertex sample) darkened
// and saturated (HSL l*0.32+0.025 <= 0.2, s*1.15+0.08). weight < 0: single-layer garment (double-sided cloth): the
// hull is not pulled toward the camera, so no ink shows through the cloth.
// The offset is applied in model space (not POSITION) so TAA jitter and skinning stay identical to the base pass.
// The projection's y scale is negative in the sky's HDR view (systems/sky view, a flipped render target): taken as
// abs(), or the hull turns inward and its back faces cover thin layers (hair locks, the hat brim) in ink.
// Round 19: skin and clothes (ink_k 1, Look.outline_for) take a coloured ink, a darker and more saturated version of the
// surface's own colour (cream cloth a deep warm brown, navy a deep saturated navy); the face and hair keep the web's ink.
shader_type spatial;
render_mode cull_front, diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float weight = 1.0;          // face 0.45, hair 0.85 (her hair mesh x0.65), hat x0.12, double-sided garments -0.85, rest 1
uniform float alpha_scissor = 0.0;
uniform float ink_k = 0.0;           // round 19: 1 on skin and clothes (the coloured ink), 0 face / hair / fur
uniform float deep = 0.0;            // m by which the hull lies further off than its cloth: a gown full of folds gets one line round it, not one along each fold
// the hull of a face takes the person's shape with it (render/cel.gdshader, actors/faces.gd)
uniform int face_part = 0;
uniform vec4 shape_eye = vec4(0.0);
uniform vec4 shape_lid = vec4(0.0);
uniform vec4 shape_mid = vec4(0.0);
uniform vec4 shape_jaw = vec4(0.0);
uniform vec4 shape_lip = vec4(0.0);
uniform vec4 shape_grow = vec4(0.0);
#include "res://render/local.gdshaderinc"
MV_LOCAL vec4 head_x = vec4(1.0, 0.0, 0.0, 0.0);
MV_LOCAL vec4 head_y = vec4(0.0, 1.0, 0.0, 0.0);
MV_LOCAL vec4 head_z = vec4(0.0, 0.0, 1.0, 0.0);
#include "res://render/face_shape.gdshaderinc"

#ifdef MV_DRAW_SKIN
#include "res://render/live_skin.gdshaderinc"
#endif

// How much of the ink a line carries. Round a face it is thinner than a pixel from two metres on, and such a line breaks
// into dots (a dotted profile): there it is drawn a pixel wide and as much paler.
varying float v_ink;
varying float v_line;

void vertex() {
	v_ink = 1.0;
#ifdef MV_DRAW_SKIN
#ifdef MV_EXPRESS
	mv_morph(VERTEX, NORMAL, CUSTOM0.xy);
#endif
	mv_draw_skin(VERTEX, NORMAL, ivec4(BONE_INDICES), BONE_WEIGHTS);
#endif
	float calm = 1.0;
	v_line = ink_k > 0.5 ? COLOR.a : 1.0;   // clothes may tell where they want no line (actors/neckwear.gd)
	if (face_part > 0) {
		vec3 pb = vec3(dot(head_x.xyz, VERTEX) + head_x.w, dot(head_y.xyz, VERTEX) + head_y.w, dot(head_z.xyz, VERTEX) + head_z.w);
		vec3 q = face_shape(pb, face_part, shape_eye, shape_lid, shape_mid, shape_jaw, shape_lip, shape_grow, 0.0) - pb;
		q /= dot(head_x.xyz, head_x.xyz);   // a head smaller than its body
		VERTEX += head_x.xyz * q.x + head_y.xyz * q.y + head_z.xyz * q.z;
		// lids and lips have drawn lines of their own: there the hull sinks into the head, or slivers of it show between
		// the open lips, on the teeth and in the fold below a talking mouth
		calm = smoothstep(1.0, 1.35, length((vec2(abs(pb.x), pb.y) - vec2(0.0335, 1.3945)) / vec2(0.0205, 0.0165)))
			* smoothstep(0.75, 1.25, length((pb.xy - vec2(0.0, 1.3455)) / vec2(0.0235, 0.0125)));
	}
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 vn = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float vl = length(vn);
	float depth = -vp.z;
	if (vl > 1e-5 && depth > 0.0) {
		vn /= vl;
		float vh = max(VIEWPORT_SIZE.y, 200.0);
		float px_world = 2.0 * depth / (abs(PROJECTION_MATRIX[1][1]) * vh);
		float px = mv_look.x * (vh / 900.0) * mix(1.0, 0.5, smoothstep(2.0, 14.0, depth));
		float t = min(px * px_world, 0.0055) * abs(weight);
		t *= calm * v_line * (1.0 - smoothstep(mv_look.y * 0.55, mv_look.y, depth));
		if (face_part > 0) {
			float drawn = t / px_world, whole = max(drawn, min(1.1, drawn * 3.0));
			v_ink = drawn / max(whole, 1e-4);
			t = whole * px_world;
		}
		vec3 off_view = vn * t + vec3(0.0, 0.0, (weight > 0.0 ? -t * 0.6 : 0.0) - 0.02 * (1.0 - calm));
		off_view += vp.xyz * (deep / depth);
		vec3 off_world = (INV_VIEW_MATRIX * vec4(off_view, 0.0)).xyz;
		mat3 m = mat3(MODEL_MATRIX);
		float s2 = max(dot(m[0], m[0]), 1e-8);
		VERTEX += transpose(m) * off_world / s2;
	}
}

vec3 rgb2hsl(vec3 c) {
	float hi = max(c.r, max(c.g, c.b)), lo = min(c.r, min(c.g, c.b));
	float l = (hi + lo) * 0.5, d = hi - lo;
	if (d < 1e-5) return vec3(0.0, 0.0, l);
	float s = l > 0.5 ? d / (2.0 - hi - lo) : d / (hi + lo);
	float h = hi == c.r ? (c.g - c.b) / d + (c.g < c.b ? 6.0 : 0.0) : hi == c.g ? (c.b - c.r) / d + 2.0 : (c.r - c.g) / d + 4.0;
	return vec3(h / 6.0, s, l);
}
vec3 hsl2rgb(vec3 h) {
	vec3 k = clamp(abs(mod(h.x * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
	return h.z + h.y * (k - 0.5) * (1.0 - abs(2.0 * h.z - 1.0));
}

void fragment() {
	if (v_line < 0.3) discard;
	if (mv_cast_cut(VERTEX, FRAGCOORD.xy, NODE_POSITION_WORLD, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS, PROJECTION_MATRIX[3][3], false)) discard;
	// the web samples a 64 px copy of the map per vertex: a coarse mip keeps the ink free of texel noise
	float lod = max(0.0, log2(float(textureSize(albedo_tex, 0).y) / 64.0));
	vec4 c = mv_colour_sample(albedo) * mv_colour_sample(textureLod(albedo_tex, UV, lod));
	if (alpha_scissor > 0.0) { ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = alpha_scissor; }
	// inkOf works on sRGB values in the web (Color.getHSL): convert, darken, back to linear
	vec3 s = pow(max(c.rgb, vec3(0.0)), vec3(1.0 / 2.2));
	vec3 hsl = rgb2hsl(s);
	if (ink_k > 0.5) {
		hsl.y = min(1.0, hsl.y * 1.35 + 0.15);
		hsl.z = min(0.24, hsl.z * 0.3 + 0.03);
	} else {
		hsl.y = min(1.0, hsl.y * 1.15 + 0.08);
		hsl.z = min(0.2, hsl.z * 0.32 + 0.025);
	}
	// a line round a small figure turns into the surface's own shade: near black it read as a cut-out sticker
	hsl.z = mix(hsl.z, min(0.4, hsl.z * 1.7 + 0.05), smoothstep(2.5, 12.0, -VERTEX.z));
	ALBEDO = mix(c.rgb * vec3(0.62, 0.46, 0.44), pow(hsl2rgb(hsl), vec3(2.2)), v_ink);
	ROUGHNESS = 1.0;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		DIFFUSE_LIGHT += (mv_ambient(nw, 1.0, 1.0) + LIGHT_COLOR * 0.5 * ATTENUATION) / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.5 / PI;
	}
}
