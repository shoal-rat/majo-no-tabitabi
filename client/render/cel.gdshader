// Character / creature cel shader. Base: a port of the web edition's CelMaterial (web src/actors/celmat.js) as the 2.1.0
// world lighting runs it: the sun / moon key through celSunPlane (a broad flat key plane, one shadow plane and a small
// turning value on the key side; the face takes its painted key mask), the sky / ground ambient on the saturated albedo,
// then FRAG_POST (garment hem gradient, cloth shade hue, hair depth, silver hair, face plane, eyes, fur). Lamps and other
// local lights keep RE_Direct_Toon (half-Lambert ramp, coloured shade, rims).
// Client-only surfaces (r17): every material has a surface class (systems/look/look.gd SURF) that decides how it takes
// light: wool and felt (matte, soft terminator broken by the twill / fibre, a hue-tinted sheen at grazing angles),
// cotton and silk (finer weave, lighter sheen), leather (pebbled grain breaking a soft broad highlight), metal (the sky and
// ground reflected, a tight key glint) and glass; skin keeps a soft terminator with warm light through it; hair takes a
// strand-following sheen band; every silhouette a thin rim of the sky and the key instead of a broad fresnel glow.
// One material per source material; Look.cel (systems/look/look.gd) fills the kind presets and the tints;
// systems/look/cel_head.gd keeps the head's frame (head_x/y/z) so the face and hair paint stay in bind space.
//   cel_p = (terminator, softness, rim, shadow weight)   cel_q = (warm band / sss, hair spec, sheen, self light / glint)
//   cel_g = (grain, inside-of-cloth shade, garment 0 / 1 / 2 wardrobe cloth, -)
//   kind: 0 cloth 1 skin 2 face 3 hair 4 eye 5 line 6 fur
//   surf: 0 none 1 wool 2 felt 3 cotton 4 silk 5 leather 6 metal 7 glass
//   surf_k = (detail repeats per UV unit, sheen, gloss, detail strength)
// Round 19 (skin and clothes only, kind 0 / 1; the face, hair and eyes keep their own branches untouched): a crisp key
// with a coloured shade ramp (the shade side keeps ~3/4 of the lit value, cool on cloth, warm on skin), the crease shade
// baked per vertex from the rest pose (systems/look/char_ao.gd) as a painted shadow shape, a top-lit height gradient
// over the figure, a fill that keeps a figure in the shade readable, a bright rim on the edges facing the light, white
// cloth held under clipping, painted metal highlights and a softer leather gloss.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/cel_paint.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool has_tex = false;
uniform bool carried = false;
uniform bool use_vertex_color = false;
uniform float alpha_scissor = 0.0;
uniform int kind = 0;
uniform vec4 cel_p = vec4(0.5, 0.05, 0.55, 1.0);
uniform vec4 cel_q = vec4(0.0, 0.0, 0.12, 0.0);
uniform vec4 cel_g = vec4(0.07, 0.0, 0.0, 0.0);
uniform int surf = 0;
uniform vec4 surf_k = vec4(0.0);
// r wool twill, g plain weave, b leather pebble, a fibre fbm (render/tex/char_detail.png, tools/look/gen-char-detail.mjs)
uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec3 shade_tint = vec3(0.39, 0.41, 0.5);
uniform float tint_k = 1.0;          // how much the shade takes the land's shadow colour (skin / face 0.35)
uniform vec3 head_c = vec3(0.0, 1.45, 0.0);   // the head centre in bind space (the Face mesh's box centre, metres)
uniform bool head_rigid = false;     // face / hair / eyes: positions follow the head's frame back to bind space
// hair band: x height above the head centre, y half width, z -1 - darkness (soft band), w strength
uniform vec4 hair_b = vec4(0.0);
// combed hair (actors/groom.gd): locks cut from the strand sheet (render/tex/hair_strands.png, tools/look/gen-hair.mjs);
// COLOR carries each lock: r its tone, g 0 under others .. 1 on top, b its number, a how loose it hangs
uniform bool combed = false;
uniform bool wisps = false;          // ... its single hairs, threads that turn to the eye; dyed ones wear the model's pale "glint"
uniform sampler2D strand_tex : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform vec3 emission_col : source_color = vec3(0.0);
uniform float emission_k = 0.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
// round 19: the crease shade, one value per vertex (systems/look/char_ao.gd: AO_W texels a row, read by VERTEX_ID)
uniform bool has_ao = false;
uniform int ao_first = 0;
uniform sampler2D ao_tex : filter_nearest, repeat_disable;
// posed -> bind space for head parts (rows of a 3x4 transform, systems/look/cel_head.gd)
#include "res://render/local.gdshaderinc"
MV_LOCAL vec4 head_x = vec4(1.0, 0.0, 0.0, 0.0);
MV_LOCAL vec4 head_y = vec4(0.0, 1.0, 0.0, 0.0);
MV_LOCAL vec4 head_z = vec4(0.0, 0.0, 1.0, 0.0);
// the drawn face (actors/faces.gd sets a row per person): 0 none 1 skin 2 white 3 iris 4 lights 5 lashes, brows 6 mouth
uniform int face_part = 0;
uniform vec4 shape_eye = vec4(0.0);
uniform vec4 shape_lid = vec4(0.0);
uniform vec4 shape_mid = vec4(0.0);
uniform vec4 shape_jaw = vec4(0.0);
uniform vec4 shape_lip = vec4(0.0);
uniform vec4 shape_grow = vec4(0.0);
uniform vec4 shape_smile = vec4(0.0, 0.0, 0.014, 0.004);
uniform vec4 lash_k = vec4(1.0);
uniform vec4 brow_k = vec4(1.0, 1.0, 0.0, 0.0);
uniform vec4 face_more = vec4(0.0, 1.0, 1.0, 0.0);
uniform vec4 face_k = vec4(1.0, 0.0, 0.0, 1.0);
uniform vec3 iris_deep : source_color = vec3(0.16, 0.15, 0.38);
uniform vec3 iris_clear : source_color = vec3(0.31, 0.39, 0.78);
uniform vec3 iris_pool : source_color = vec3(0.81, 0.89, 1.0);
uniform vec3 lash_col : source_color = vec3(0.2, 0.13, 0.17);
uniform vec3 brow_col : source_color = vec3(0.49, 0.42, 0.53);
uniform vec3 skin_col : source_color = vec3(0.985, 0.825, 0.765);
uniform float fringe_k = 0.0;  // the skin of a face: how deep its hair shades it (strand_tex holds where the locks hang, actors/groom.gd)
uniform float brim_y = 0.0;    // a hat's brim over the middle of the head (m, bind space), 0 without a hat
uniform sampler2D face_lines : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
MV_LOCAL vec4 face_mood = vec4(0.0);   // x joy or shyness: the strokes on the cheeks; y, z how far the eye at -x, at +x is closed; w surprise: the lids stand higher
#include "res://render/face_shape.gdshaderinc"
#include "res://render/face_paint.gdshaderinc"

varying vec3 v_wp;
varying vec3 v_obj;        // bind-space position relative to the head centre (web vCelObj)
varying vec3 v_face_key;   // the key light in the head's axes (web vFaceKey)
varying vec3 v_strand;     // hair: the strand's run (view space), from the crown whorl over the head and down its length
varying vec2 v_own;        // x garments: how deep this texel sits in a painted fold (web celFoldD); y hair: lock-by-lock noise
                           // 0..1 (shifts the sheen band). Pack before adding: the Compatibility renderer allows 16 varyings
varying float v_grain;
varying float v_det;       // the surface relief from the detail map (-0.5 .. 0.5; 0 far away / no detail)
varying float v_fw;        // screen-space width of the key term (the key plane's anti-aliasing)
varying float v_rim;       // the crisp rim: 1 within ~2 px (at 900 lines) of a silhouette, 0 elsewhere
varying float v_paint;     // face: 1 lit plane, 0 painted cut (web facePaint)
varying vec4 v_lift;       // silver and combed hair: the painted lock planes, a multiplier of the light;
                           // a: combed hair's band of light round the crown
varying float v_back;      // the inside of single-layer cloth seen from behind
varying float v_ao;        // the baked occlusion at the vertex: 1 open .. 0 closed in
varying float v_crease;    // its painted shape: 0 inside a crease shade, 1 outside (a crisp edge)

float cel_lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
// the albedo's hue at full value (a sheen / rim of the cloth's own colour, never a white wash)
vec3 cel_hue(vec3 a) { return a / max(max(max(a.r, a.g), a.b), 0.02); }

// round 19 (skin and clothes)
const float CREASE = 0.62;        // the baked occlusion under which a crease takes the shade
const float SHADE_K = 0.4;        // the key on the shade side (x the sun): cloth's shade keeps ~3/4 of its lit value
const float SHADE_DARK = 0.58;    // dark cloth's (the tone curve's toe would sink its shade)
const float SHADE_SKIN = 0.46;    // skin's (its warm ramp reads lighter)
const float CAST_K = 0.72;         // ... under a cast shadow (a figure in the shade stays readable)
const vec3 SKIN_RAMP = vec3(1.0, 0.8, 0.82);   // the skin's shade turns warm peach-pink
const float LAMP_NIGHT = 1.5;      // the most a lamp gives cloth and skin at night (the sun gives about 5)
const vec3 CLOTH_RAMP = vec3(0.97, 0.88, 1.0); // cloth turns toward plum (with its own shade hue)
bool body_part() { return kind == 0 || kind == 1; }
// how black the hair is, 0..1 (Look._hair_band)
float hair_dark() { return hair_b.z < -0.5 ? clamp(-hair_b.z - 1.0, 0.0, 1.0) : 0.0; }

// direction to the key light (world): the sun by day, handing over to the Moon by night (systems/sky key_dir)
vec3 cel_key_dir() {
	vec3 s = normalize(vec3(mv_sun_dir.x, max(mv_sun_dir.y, 0.06), mv_sun_dir.z));
	vec3 m = normalize(vec3(mv_moon.x, max(mv_moon.y, 0.06), mv_moon.z));
	return normalize(mix(s, m, mv_moon_k()));
}

#ifdef MV_DRAW_SKIN
#include "res://render/live_skin.gdshaderinc"
#endif

void vertex() {
#ifdef MV_DRAW_SKIN
#ifdef MV_EXPRESS
	mv_morph(VERTEX, NORMAL, CUSTOM0.xy);
#endif
	mv_draw_skin(VERTEX, NORMAL, ivec4(BONE_INDICES), BONE_WEIGHTS);
#endif
	if (combed) {
		// loose ends stir on their own, a few millimetres, more in a wind; the chains carry the rest
		float t = mv_wind.w * 2.1 + COLOR.b * 6.283 + VERTEX.y * 11.0;
		vec3 air = vec3(mv_wind.x, 0.12 * sin(t * 0.7), mv_wind.y) * (0.5 + 0.5 * sin(t)) + vec3(-mv_wind.y, 0.0, mv_wind.x) * 0.45 * sin(t * 1.7 + 1.0);
		VERTEX += transpose(mat3(MODEL_MATRIX)) * air * COLOR.a * COLOR.a * (0.0015 + 0.0045 * min(mv_wind.z, 1.5));
	}
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 pb = VERTEX;
	if (head_rigid) pb = vec3(dot(head_x.xyz, VERTEX) + head_x.w, dot(head_y.xyz, VERTEX) + head_y.w, dot(head_z.xyz, VERTEX) + head_z.w);
	v_obj = pb - head_c;
	int vertex_address = VERTEX_ID + ao_first;
	v_ao = has_ao ? texelFetch(ao_tex, ivec2(vertex_address % 512, vertex_address / 512), 0).r : 1.0;
	v_face_key = vec3(0.0, 0.0, 1.0);
	if (kind == 2 || (kind == 4 && head_rigid)) {
		mat3 mm = mat3(MODEL_MATRIX);
		vec3 k = cel_key_dir();
		v_face_key = vec3(dot(normalize(mm * head_x.xyz), k), dot(normalize(mm * head_y.xyz), k), dot(normalize(mm * head_z.xyz), k));
	}
	v_strand = vec3(0.0, -1.0, 0.0);
	if (face_part > 0) {
		vec3 q = face_shape(face_smile(pb, face_part, UV, shape_smile, face_mood.x), face_part, shape_eye, shape_lid, shape_mid, shape_jaw, shape_lip, shape_grow, face_mood.x);
		if (face_part == 5) {
			// a lash or a brow has no strand to follow: y which line it is; x, z what the upper lash is painted with (face_lash)
			vec2 line = face_ink_part(pb, UV), drawn;
			q += face_ink_shape(pb, UV, line, lash_k, brow_k, drawn) - pb;
			v_strand = vec3(drawn.x, line.y, drawn.y);
		}
		if (face_part == 1) v_strand = q;   // the skin: where the hair before it is looked up
		q = (q - pb) / dot(head_x.xyz, head_x.xyz);   // a head may be smaller than its body (actors/faces.gd)
		VERTEX += head_x.xyz * q.x + head_y.xyz * q.y + head_z.xyz * q.z;
		if (face_part == 4) VERTEX = vec3(0.0);   // the lights are painted into the iris: they close with the lids
		if (face_part == 5 && v_strand.y > 1.5 && v_strand.y < 2.5) {
			// the brows are drawn over the fringe: along the line of sight in front of it, behind a hat or a hand
			vec3 to_eye = normalize((inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz - VERTEX);
			VERTEX += to_eye * 0.040 * (1.0 - shape_lip.w) * smoothstep(0.10, 0.45, dot(normalize(NORMAL), to_eye));
		}
		v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
	if (kind == 3) {
		// strands leave the whorl (a little behind the crown) and fall: bind direction -> posed -> view
		vec3 d = v_obj - vec3(0.0, 0.115, -0.035);
		d.y -= 0.06 * smoothstep(0.0, 0.2, -v_obj.y);   // below the head the run turns straight down
		vec3 b = normalize(d + vec3(0.0, -1e-3, 0.0));
		vec3 posed = head_rigid ? head_x.xyz * b.x + head_y.xyz * b.y + head_z.xyz * b.z : b;
		v_strand = (MODELVIEW_MATRIX * vec4(posed, 0.0)).xyz;
	}
	if (wisps) {
		// a single hair is a thread: the mesh holds its middle, its run (NORMAL) and its half width (COLOR.g, mm). It turns
		// to the eye and is never thinner than a pixel and a half: what it gains in width it pays in strength (v_strand.x).
		// Below a third of that it would break up into dots, and one that runs at the eye is a dot: both go out.
		vec3 eye = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 aside = cross(normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), normalize(eye));
		float own = COLOR.g * 0.001, drawn = max(own, -1.5 * eye.z / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y)), turn = length(aside);
		aside /= max(turn, 1e-4);
		v_strand.x = own / drawn;
		v_strand.x *= smoothstep(0.12, 0.40, v_strand.x) * smoothstep(0.10, 0.45, turn);
		VERTEX += transpose(mat3(MODEL_MATRIX)) * (INV_VIEW_MATRIX * vec4(aside * (fract(UV.x * 8.0) < 0.5 ? -drawn : drawn), 0.0)).xyz;
		vec3 o = normalize(v_obj);   // the light falls on it as on the head it stands off
		NORMAL = head_rigid ? head_x.xyz * o.x + head_y.xyz * o.y + head_z.xyz * o.z : o;
	}
}

vec3 shade_col(vec3 a) {
	float l = cel_lum(a);
	if (cel_g.z > 0.5) {
		// garments: light cloth keeps a light blue-grey shade, strong colours go deeper, warm reds lean crimson
		vec3 g = max(mix(vec3(l), a, 1.15), vec3(0.0)) * shade_tint * mix(0.9, 1.32, smoothstep(0.3, 0.85, l));
		g.b += g.r * 0.06;
		return g;
	}
	return max(mix(vec3(l), a, 1.3), vec3(0.0)) * shade_tint;
}

void fragment() {
	if (mv_cast_cut(VERTEX, FRAGCOORD.xy, NODE_POSITION_WORLD, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS, PROJECTION_MATRIX[3][3], carried)) discard;
	vec4 c = mv_colour_sample(albedo) * mv_colour_sample(texture(albedo_tex, UV));
	if (use_vertex_color && !combed) c *= COLOR;
	if (wisps && cel_q.w <= 0.0) c.rgb *= 0.24 + 0.42 * cel_lum(c.rgb);   // back from the pale dye to the tone of the locks
	if (combed && cel_q.w <= 0.0) {
		c.rgb = mix(vec3(cel_lum(c.rgb)), c.rgb, wisps ? 1.0 : 0.70);   // the grade gives the colour back: dyed hair comes out as painted (the glint dye is pale already)
		c.rgb += vec3(0.022, 0.018, 0.027) * (1.0 - smoothstep(0.0, 0.05, cel_lum(c.rgb)));   // painted black still shows its locks
	}
	bool garment = cel_g.z > 0.5;
	v_grain = 0.0;
	if (cel_g.x > 0.0) {
		v_grain = cel_grain(v_obj, length(VERTEX), garment, cel_q.w < 0.0);
		c.rgb *= 1.0 + v_grain * cel_g.x;
	}
	v_det = 0.0;
	if (surf >= 1 && surf <= 5 && surf_k.x > 0.0) {
		// the cloth / leather relief on the garment's own UVs (no swimming as she moves): one fine read, one broad
		vec2 du = UV * surf_k.x;
		vec4 dt = texture(detail_tex, du);
		float mot = texture(detail_tex, du * 0.0731 + vec2(0.37, 0.11)).a - 0.5;
		float h = surf == 1 ? mix(dt.r, dt.a, 0.3) : surf == 2 ? dt.a : surf == 5 ? dt.b : dt.g;
		v_det = (h - 0.5) * (1.0 - smoothstep(4.0, 14.0, length(VERTEX)));
		c.rgb *= max(1.0 + v_det * surf_k.w * 2.0, 0.0) * (1.0 + mot * 0.16);   // the weave a breath, the cloth's slow unevenness what one sees
	}
	v_own.x = 0.0;
	if (kind == 0 && garment) {
		vec3 cc = c.rgb;
		float mc = max(max(cc.r, cc.g), cc.b);
		if (has_tex) {
			// painted folds -> light: darker than the blurred surroundings in the same hue = a pleat valley
			vec3 bl = mv_linear_input(textureLod(albedo_tex, UV, 4.5).rgb) * mv_linear_input(albedo.rgb);
			float lc = cel_lum(cc), lb = cel_lum(bl);
			float mb = max(max(bl.r, bl.g), bl.b);
			if (lb > 0.01 && mc > 1e-3 && mb > 1e-3) {
				float same = 1.0 - smoothstep(0.25, 0.6, length(cc / mc - bl / mb));
				float ratio = clamp(lc / lb, 0.0, 1.0);
				float lt = smoothstep(0.55, 0.85, lb);
				v_own.x = (1.0 - ratio) * same * (1.0 + 1.6 * lt);
				c.rgb *= mix(1.0, 1.0 / max(ratio, 0.4), 0.4 * same * (1.0 - lt));
			}
		}
		// loud primaries: a touch less chroma
		float mn = min(min(cc.r, cc.g), cc.b);
		float sat = mc > 1e-3 ? (mc - mn) / mc : 0.0;
		c.rgb = mix(vec3(cel_lum(c.rgb)), c.rgb, 1.0 - 0.1 * smoothstep(0.75, 0.98, sat));
	}
	vec2 iris_light = vec2(0.0);
	if (face_part > 0 && face_part < 6) {
		float far = length(VERTEX);
		c.a = 1.0;
		if (face_part == 1) {
			c.rgb = face_skin(texture(face_lines, UV), UV, v_obj + head_c, mv_linear_input(skin_col) * mv_colour_sample(albedo).rgb, mv_linear_input(brow_col), v_face_key, face_k, face_more, shape_grow.w, face_mood, far, 1.0 - 0.6 * fringe_k);
			if (fringe_k > 0.0) c.rgb *= face_fringe(strand_tex, v_strand, v_face_key, step(0.5, shape_grow.w));
		}
		else if (face_part == 2) c.rgb = face_white(v_obj + head_c);
		else if (face_part == 3) c.rgb = face_iris(UV, v_obj.x < 0.0 ? -1.0 : 1.0, v_face_key, mv_linear_input(iris_deep), mv_linear_input(iris_clear), mv_linear_input(iris_pool), face_more, (v_obj.x < 0.0 ? face_mood.y : face_mood.z) - 0.19 * face_mood.w, far, face_over_lid(v_obj + head_c, shape_lid), iris_light);
		else if (face_part == 5) {
			c.rgb = face_ink(v_strand.y, v_strand.z, mv_linear_input(lash_col), mv_linear_input(brow_col));
			float edge = v_strand.y < 0.5 ? face_lash(UV.x, v_strand.xz, lash_k) : v_strand.y > 1.5 && v_strand.y < 2.5 ? face_brow(UV.x, v_strand.z, brow_k) : -1.0;   // mm, < 0 ink
#ifdef MV_COVERAGE
			// the engine's edge filter makes one soft pixel of it: (alpha - 0.35 - 0.5) / fwidth(alpha) + 0.5
			ALPHA = clamp(0.85 - 0.1 * edge, 0.0, 1.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
			ALPHA = clamp(0.5 - edge / max(fwidth(edge), 0.02), 0.0, 1.0);   // no such filter there: cut along the shape
#endif
			ALPHA_SCISSOR_THRESHOLD = 0.35;
			ALPHA_ANTIALIASING_EDGE = 0.5;
			ALPHA_TEXTURE_COORDINATE = UV * 0.001;
#else
			if (edge > 0.0) discard;
#endif
		}
		if (face_part == 2 || face_part == 3) {
			// between closed lids there is ink, not a thread of white
			float shut = face_shut(v_obj.x, face_mood);
			c.rgb = mix(c.rgb, mv_linear_input(lash_col), shut);
			iris_light *= 1.0 - shut;
		}
	} else if (face_part == 6) {
		c.rgb = face_mouth(c.rgb, abs(v_obj.x));
	} else if (kind == 4 && head_rigid && cel_q.w < 0.3) {
		// a head that brings its own painted eyes (the rogues on the road): the shade of the upper lid
		c.rgb *= mix(vec3(1.0), cel_q.w > 0.16 ? vec3(0.40, 0.35, 0.58) : vec3(0.70, 0.67, 0.83), 1.0 - smoothstep(0.1, 0.5, UV.y));
	}
	if (brim_y > 0.0 && (kind == 3 || face_part == 1)) {
		// the brim lays a soft shade on the hair under it and on the top of the forehead
		float under = smoothstep(brim_y - 0.064, brim_y - 0.004, v_obj.y) * smoothstep(-0.09, -0.01, v_obj.z);
		if (combed) under *= 1.20 - 0.95 * COLOR.r;   // the light locks keep their light, the grooves take the shade
		c.rgb *= mix(vec3(1.0), kind == 3 ? vec3(0.80, 0.70, 0.93) : vec3(0.88, 0.75, 0.79), under);
	}
	ALBEDO = c.rgb;
	if (alpha_scissor > 0.0) { ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = alpha_scissor; }
	v_fw = length(fwidth(NORMAL)) * 0.75;
	// pixels to the silhouette ~ (N.V) / fwidth(N.V) / 2 on a rounded surface: a rim of steady width at any size
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float px = nv / max(fwidth(nv), 1e-4) * 0.5 / max(max(VIEWPORT_SIZE.y, 400.0) / 900.0, 0.5);
	v_rim = (1.0 - smoothstep(1.6, 3.2, px)) * smoothstep(0.45, 0.7, 1.0 - nv);
	v_back = FRONT_FACING ? 0.0 : cel_g.y;
	float aw = max(fwidth(v_ao) * 0.75, 0.04);
	v_crease = has_ao ? smoothstep(CREASE - aw, CREASE + aw, v_ao) : 1.0;
	v_paint = 1.0;
	if (kind == 2 && cel_q.w > 0.5) {
		// under a man's jaw the shade is a band of even width along the bone, from the chin to the ear
		float side = abs(v_obj.x) / 0.082;
		float drawn = 0.100 * (-0.983 + side * (0.30 + 0.23 * side) + 0.20 * (1.0 - smoothstep(-0.003, 0.048, v_obj.z)));
		float bone = 1.3122 - head_c.y + 0.53 * max(0.052 - head_c.z - v_obj.z, 0.0);
		v_paint = face_key_mask(v_obj + vec3(0.0, shape_grow.y * shape_grow.w * (drawn - bone), 0.0), v_face_key);
	}
	v_lift = vec4(1.0, 1.0, 1.0, 0.0);
	// hair: the painterly grain (vertical-stretched noise in the head's frame) doubles as the lock-by-lock shift
	v_own.y = kind == 3 ? clamp(v_grain * 1.6 + 0.5, 0.0, 1.0) : 0.5;
	if (combed) {
		vec4 st = wisps ? vec4(0.75, 0.0, 0.0, 1.0) : texture(strand_tex, UV);   // a single hair has no grooves and no band of light
		ALPHA = wisps ? v_strand.x : st.a;
		ALPHA_SCISSOR_THRESHOLD = 0.35;
#ifdef MV_COVERAGE
		ALPHA_ANTIALIASING_EDGE = 0.5;
		ALPHA_TEXTURE_COORDINATE = UV * vec2(1024.0, 512.0);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		if (wisps) {
			// its strength as a share of the pixel's samples, past the engine's edge filter (alpha - edge) / 0.0001 + 0.5,
			// which would make it all or nothing
			ALPHA = 0.9;
			ALPHA_ANTIALIASING_EDGE = 0.55 - (v_strand.x - 0.5) * 0.0001;
			ALPHA_TEXTURE_COORDINATE = UV * 0.001;
		}
#endif
#endif
		bool outer = FRONT_FACING || wisps;
		if (!outer) NORMAL = -NORMAL;   // a strand has no inside: both faces take the light of the head's roundness
		vec3 kv = normalize((VIEW_MATRIX * vec4(cel_key_dir(), 0.0)).xyz);
		v_det = (st.r - 0.5) + (COLOR.r - 0.5) * 0.6;
		float band;
		if (cel_q.w <= 0.0) st.g *= 1.0 - 0.5 * smoothstep(0.28, 0.58, cel_lum(c.rgb));   // on pale hair a line reads twice as strong
		v_lift.rgb = combed_colour(st, vec4(COLOR.r, wisps ? 1.0 : COLOR.g, COLOR.ba), v_obj, UV.y, abs(dot(NORMAL, VIEW)), dot(NORMAL, kv), hair_dark(), step(0.01, cel_q.w), outer, brim_y, band);
		v_lift.a = band;
	} else if (kind == 3 && cel_q.w > 0.0) {
		vec3 kv = normalize((VIEW_MATRIX * vec4(cel_key_dir(), 0.0)).xyz);
		float whorl;
		v_lift.rgb = silver_hair_lift(UV, v_obj, dot(NORMAL, kv), 1.0 - smoothstep(0.12, 0.55, mv_sky.x), c.rgb, whorl);
		v_lift.rgb *= lock_colour(UV, v_obj, nv, dot(NORMAL, kv), whorl);
	}
	vec3 e = mv_linear_input(emission_col) * emission_k;
	if (kind == 4) {
		// eyes stay bright and glossy: a little self light; highlights twinkle softly (never go dark)
		e += c.rgb * cel_q.w;
		if (face_part == 3) e += (c.rgb * (0.16 + 0.24 * iris_light.y) + vec3(0.62, 0.62, 0.64) * iris_light.x) * mix(0.50, 0.38, mv_sky.x);   // in the dark it stays an eye, not a lamp
		if (cel_q.w <= 0.16) e += vec3(0.225, 0.234, 0.265) * c.rgb * (1.0 - 0.71 * mv_sky.x);
		if (cel_q.w > 0.3) e += c.rgb * (0.55 + 0.12 * sin(TIME * 3.1 + v_obj.x * 40.0));
	}
	if (kind == 2) e += c.rgb * vec3(1.0, 0.9, 0.86) * 0.04;   // face: warm lift in the shade, stable under any light
	if (kind == 1) e += c.rgb * vec3(1.0, 0.84, 0.80) * 0.05 * smoothstep(0.2, 0.6, mv_sky.x);   // at night hands and neck stay as warm as the face
	if (surf == 7) e += c.rgb * 0.22;                           // glass / gems: light caught inside
	EMISSION = e;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	// From the waist down cloth takes its shadow a little off its face: the ridges of the pleats threw square patches of shade into the
	// next fold, and they jumped with every step.
	if (kind == 0 && surf >= 1 && surf <= 4) LIGHT_VERTEX = VERTEX + NORMAL * (0.018 * (1.0 - smoothstep(-0.80, -0.50, v_obj.y)));
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);   // the env fog with the web's near fade (look.gdshaderinc)
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

// FRAG_POST factors on one light's direct (d) and the ambient (i): back face of single-layer cloth, the garment hem
// gradient, hair depth, fur body gradient
void post_factors(vec3 nw, out vec3 kd, out vec3 ki) {
	kd = vec3(1.0);
	ki = vec3(1.0);
	if (kind == 0) {
		kd *= 1.0 - v_back;
		ki *= mix(vec3(1.0), shade_tint * 1.25, v_back * 0.6);
	}
	if (body_part()) {
		// the whole figure lit from above: a little darker toward the feet; the crease shade deepens the fill
		float gk = mix(0.84, 1.03, smoothstep(-1.45, -0.15, v_obj.y));
		kd *= gk;
		ki *= gk * mix(0.74, 1.0, smoothstep(0.25, CREASE + 0.05, v_ao));
	}
	if (kind == 6) {
		vec3 gk3 = mix(vec3(0.78, 0.8, 0.95), vec3(1.06, 1.04, 1.0), clamp(nw.y * 0.5 + 0.5, 0.0, 1.0));
		kd *= gk3;
		ki *= gk3;
	}
	if (kind == 3) {
		vec3 dk = mix(vec3(0.87, 0.82, 0.98), vec3(1.0), clamp((v_obj.y + 0.05) / 0.35 + 1.0, 0.0, 1.0));
		kd *= dk;
		ki *= dk;
	}
}


// the hair's sheen band: a Kajiya-Kay highlight round the strands' run, shifted strand by strand so its edge breaks
// into the locks (the band follows the hair, it is not a blob on the mesh). 0..1
float hair_sheen(vec3 N, vec3 V, vec3 L) {
	vec3 T = v_strand - N * dot(N, v_strand);
	float tl = length(T);
	if (tl < 1e-4) return 0.0;
	T /= tl;
	float st = v_own.y;
	vec3 H = normalize(L + V);
	float th = dot(normalize(T + N * (0.16 + (st - 0.5) * 0.5)), H);
	float kk = sqrt(max(1.0 - th * th, 0.0));
	// full on the crown and the fringe (the ring of an anime head of hair), faint down the hanging lengths
	float crown = mix(0.3, 1.0, smoothstep(-0.07, 0.02, v_obj.y));
	return smoothstep(0.945, 0.99, kk) * smoothstep(0.0, 0.3, dot(N, V)) * mix(0.5, 1.0, st) * crown;
}

void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
	vec3 a = ALBEDO;
	float ndl = dot(N, L);
	float ndv = clamp(dot(N, V), 0.0, 1.0);
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
	vec3 kd, ki;
	post_factors(nw, kd, ki);
	float night_k = smoothstep(0.12, 0.55, mv_sky.x), day_k = 1.0 - night_k;
	bool cloth = surf >= 1 && surf <= 4;
	bool skin = kind == 1 || kind == 2;
	vec3 hue = cel_hue(a);
	float graze = 1.0 - ndv;
	float edge = v_rim;
	if (LIGHT_IS_DIRECTIONAL) {
		// ---- the key (web veilhook patchLights: celSunPlane for the sun, celMoonPlane band for the Moon) ----------
		vec3 Lc = LIGHT_COLOR;
		float shadow = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float edge_l = kind == 2 && cel_q.w > 0.5 ? face_edge_light(N, V, v_obj, v_face_key) : 0.0;
		float key;
		vec3 plane;
		if (kind == 2 && cel_q.w > 0.5) {
			// her face: the painted key mask instead of the mesh's normals; the cut and the cast shade soft and warm
			float visible = smoothstep(0.13, 0.84, shadow);
			vec3 p3 = mix(vec3(0.68, 0.50, 0.49), vec3(1.17, 1.12, 1.10), v_paint) + vec3(0.22, 0.20, 0.18) * edge_l;
			plane = mix(vec3(0.70, 0.55, 0.55), p3, visible);
			key = v_paint * visible;
		} else {
			// the weave / grain breaks the terminator a little (cloth reads as cloth where the light turns); round 19:
			// skin and clothes keep a crisp edge (a third of the break, narrower)
			bool bp = body_part();
			float d = ndl - v_own.x * 0.18 + v_det * (surf == 2 ? 0.0 : 0.15) * (bp ? 0.35 : 1.0);
			float th = (cel_p.x - 0.5) * 1.6;
			float w = max(0.043, v_fw * 1.3);
			if (kind == 2) { th -= 0.16; w = max(w, 0.11); }
			if (kind == 1) { th -= 0.06; w = max(w, bp ? 0.06 : 0.1); }      // skin: a soft turn into its shade
			if (combed) { d += v_det * 0.30; w = max(w, 0.22); }             // hair: the turn frays along the strands
			if (surf == 1 || surf == 2) w = max(w, bp ? 0.05 : 0.075);       // wool, felt: fibres soften the edge
			float vis = smoothstep(0.16, 0.85, shadow);
			key = smoothstep(th - w, th + w, d) * vis;
			// the lit side: a small turning value (cloth flatter than the web's: a long smooth gradient over a garment
			// read as moulded plastic)
			float turning = kind == 0 ? 0.62 + 0.31 * smoothstep(0.15, 0.75, d) : 0.56 + 0.37 * smoothstep(0.23, 0.79, d);
			vec3 sh3 = skin ? vec3(1.3, 1.0, 1.0) : mix(vec3(0.94, 0.91, 0.98), clamp(shade_tint, vec3(0.55), vec3(1.15)), 0.42);
			plane = mix(0.045 * sh3, vec3(turning), key);
			if (bp) {
				// round 19: the crease shade takes the key off; the lit side flat with a faint turn (white cloth held
				// under clipping); the shade side keeps a share of the key in its own hue, less under a cast shadow
				key = smoothstep(th - w, th + w, d) * v_crease * vis;
				turning = mix(0.8, 0.96, smoothstep(0.1, 0.8, d));
				if (kind == 0) turning *= 1.0 - 0.13 * smoothstep(0.5, 0.85, cel_lum(a));
				vec3 rc = kind == 1 ? SKIN_RAMP : mix(CLOTH_RAMP, clamp(shade_tint / max(cel_lum(shade_tint), 1e-3), vec3(0.5), vec3(1.5)), 0.35);
				// strong colours keep their own hue in the shade (a yellow ribbon went brown under the lavender), and
				// every shade is a little richer than the lit colour
				float mx = max(max(a.r, a.g), a.b);
				rc = mix(rc, vec3(1.0), 0.6 * smoothstep(0.25, 0.7, mx > 1e-3 ? (mx - min(min(a.r, a.g), a.b)) / mx : 0.0));
				rc /= max(cel_lum(rc), 1e-3);
				vec3 rich = max(mix(vec3(cel_lum(a)), a, 1.1), vec3(0.0)) / max(a, vec3(1e-3));
				float sk = kind == 1 ? SHADE_SKIN : mix(SHADE_DARK, SHADE_K, smoothstep(0.04, 0.4, cel_lum(a)));
				plane = mix(sk * rc * rich * mix(CAST_K, 1.0, vis), vec3(turning), key);
			}
			if (kind == 1) {
				// light through the skin: a warm band where the key turns away
				float band = key * (1.0 - key) * 4.0;
				plane += vec3(0.30, 0.09, 0.05) * band * smoothstep(0.16, 0.85, shadow);
			}
			if (face_part >= 2) {
				// what is drawn on a face lies in the light of that face: under a brim it falls as far as the cheeks do, no
				// further (by their own normals lashes went black there, brows navy, the white of the eye grey)
				float sunny = smoothstep(0.13, 0.84, shadow);
				if (face_part >= 5) {
					key = sunny;
					plane = mix(vec3(0.51, 0.42, 0.42), vec3(0.85), key);
				} else plane = max(plane, mix(vec3(0.56, 0.50, 0.54), vec3(0.80), sunny));
			}
		}
		float mn = ndl;
		float mb = 0.07 + 0.64 * smoothstep(-0.07, 0.09, mn) + 0.13 * smoothstep(0.27, 0.78, mn);
		if (kind == 2 && cel_q.w > 0.5) mb = mix(0.19, 0.80, v_paint) + 0.22 * edge_l;
		if (face_part >= 2) mb = max(mb, 0.55);
		float mk = mv_moon_k();
		vec3 direct = a * Lc * mix(plane, vec3(mb * shadow), mk) / PI;
		float lit_side = smoothstep(-0.25, 0.5, ndl) * smoothstep(0.16, 0.85, shadow);
		if (cloth) {
			// fabric sheen: the fibres catch the light at grazing angles, in the cloth's own hue, lifted by the weave
			vec3 sc = mix(hue, vec3(1.0), 0.3) * mix(0.25, 0.5, cel_lum(a));
			direct += sc * Lc / PI * pow(graze, surf == 4 ? 4.0 : 2.2) * lit_side * surf_k.y * (1.0 + v_det * 1.8);
		}
		vec3 H = normalize(L + V);
		float nh = max(dot(N, H), 0.0);
		if (surf == 6) direct *= 0.45;   // metal: little diffuse, the light comes back as reflection
		if (surf == 5) {
			// leather: a soft broad highlight, broken by the pebbled grain
			float sp = pow(nh, mix(8.0, 30.0, surf_k.z)) * max(0.75 + v_det * 1.2, 0.0);   // r19: a softer gloss, less broken
			direct += mix(vec3(1.0, 0.95, 0.88), hue, 0.35) * Lc / PI * sp * surf_k.z * lit_side;
		} else if (surf >= 6) {
			// metal, glass: a small tight glint of the key
			direct += mix(hue, vec3(1.0), surf == 7 ? 0.85 : 0.35) * Lc / PI * (pow(nh, surf == 7 ? 160.0 : 60.0) * 5.0 + pow(nh, 12.0) * (surf == 6 ? 0.6 : 0.0)) * lit_side;
			// round 19: metal takes a painted highlight, a crisp bright shape round the key's reflection
			if (surf == 6) direct += mix(hue, vec3(1.0), 0.55) * Lc / PI * smoothstep(0.84, 0.88, nh) * 1.4 * lit_side;
		} else if (kind == 0 && cel_q.w > 0.0) {
			// garment finishes (brass, glass): a small glint of the key
			direct += mix(a, vec3(1.0), 0.25) * Lc * pow(nh, mix(24.0, 65.0, cel_q.w)) * cel_q.w * key;
		}
		direct *= kd;
		// ---- the ambient (web hook hemisphere block + RE_IndirectDiffuse_Toon on the saturated albedo) ----------
		// with the City of Magic's street canyons and the night lamp pools, as every hooked web material (a face in a
		// shaded alley took the open sky's fill, 3x the web's, and paled under the tone curve)
		vec3 sat = max(mix(vec3(cel_lum(a)), a, skin ? 0.94 : cel_g.z > 1.5 ? 1.0 : 1.06), vec3(0.0));
		vec3 amb = mv_ambient_at(nw, key, tint_k, v_wp, INV_VIEW_MATRIX[3].xyz);
		// the cloth's own shade hue, its chroma pushed (a clear coloured shade, never a grey one)
		vec3 st_h = max(mix(vec3(1.0), shade_tint / max(cel_lum(shade_tint), 1e-3), 1.15), vec3(0.0));
		// cloth in the shade: the fill takes the cloth's own cool shade hue, so the shade stays clear and coloured
		if (kind == 0 && cel_g.z < 1.5) amb = mix(amb, vec3(cel_lum(amb)) * st_h, (1.0 - key) * 0.8);
		// skin in the shade: an even, slightly rosy fill (the skin's own warmth carries it; a warm fill on a warm skin
		// went orange)
		if (skin || face_part >= 2) amb = mix(amb, vec3(cel_lum(amb)) * vec3(1.0, 0.97, 1.03), 0.7 * (1.0 - key * 0.6));
		vec3 ind = amb * sat / PI * ki;
		if (cel_g.z > 1.5) {
			// wardrobe cloth: where the key does not reach, the bounce is the cloth's own colour under its shade hue
			ind = mix(ind, sat * vec3(cel_lum(amb)) / PI * ki * st_h, (1.0 - key) * 0.85);
		}
		if (surf >= 6) {
			// metal / glass: the sky above and the ground below, reflected (a bright upper band, a dark lower one)
			vec3 vw = normalize((INV_VIEW_MATRIX * vec4(V, 0.0)).xyz);
			vec3 rw = reflect(-vw, nw);
			vec3 env = mix(mv_hemi_gnd * 0.3, mv_hemi_sky * 1.8, smoothstep(-0.03, 0.08, rw.y)) + MV_SUN_TINT * mv_light.x * 0.1;
			ind = ind * (surf == 6 ? 0.35 : 0.6) + env * (surf == 6 ? hue * 0.7 : vec3(0.35 * (0.2 + 0.8 * pow(graze, 3.0)))) / PI;
		}
		if (surf == 5) ind += mv_hemi_sky * smoothstep(-0.2, 0.6, nw.y) * pow(graze, 3.0) * 0.3 * surf_k.z * mix(hue, vec3(1.0), 0.5) / PI;   // leather: a soft sky sheen
		// the crisp rim: a thin line of the sky (and of the key from the side / behind) on the silhouette
		float sky_k = smoothstep(-0.35, 0.45, nw.y);
		vec3 rim_l = mv_hemi_sky * sky_k * 1.2 + Lc * clamp(ndl * 0.8 + 0.35, 0.0, 1.0) * smoothstep(0.16, 0.85, shadow) * 0.5;
		// in the surface's colour; on near-black cloth only a dim line of its hue (a bright one read as neon)
		vec3 rim_c = mix(a, hue, skin ? 0.3 : 0.55) * mix(0.45, 1.0, smoothstep(0.0, 0.25, cel_lum(a)));
		if (body_part()) {
			// round 19: a clean bright line on the edges that face the light (the light's side on screen)
			float nl2 = length(N.xy), ll2 = length(L.xy);
			float side = (nl2 > 1e-4 && ll2 > 1e-4) ? dot(N.xy / nl2, L.xy / ll2) : 0.0;
			rim_l = mv_hemi_sky * sky_k * 0.7 + Lc * smoothstep(-0.15, 0.55, side) * smoothstep(0.16, 0.85, shadow) * 0.95;
			rim_c = mix(rim_c, mix(a, vec3(1.0), 0.3), 0.5);
		}
		ind += rim_c * rim_l / PI * edge * cel_p.z * ki;
		if (kind == 2 && cel_q.w > 0.5) {
			// A hat may hide the key entirely. Keep the cheek plane and a cool cut at the
			// shadow edge under the brim without switching the face to an unlit material.
			float front = smoothstep(0.008, 0.057, v_obj.z);
			ind *= mix(vec3(1.02, 0.90, 1.00), vec3(1.17, 1.19, 1.22), v_paint);
			vec3 bounce = mix(vec3(0.119, 0.129, 0.172), vec3(0.22, 0.207, 0.209), day_k);
			ind += a * front * bounce * (1.0 - 0.77 * key);
		} else if (face_part >= 5) {
			// the ink of the face takes the same bounce as its skin
			ind = ind * vec3(1.10, 1.05, 1.11) + a * mix(vec3(0.119, 0.129, 0.172), vec3(0.22, 0.207, 0.209), day_k) * (1.0 - 0.77 * key);
		}
		if (kind == 0 && cloth) {
			// Wardrobe silk takes a broad turning plane. The bright hem stays distinct
			// from the narrow reflected sky on the side turned away from the key.
			float wrap = smoothstep(-0.78, -0.18, ndl) * (1.0 - smoothstep(-0.18, 0.14, ndl));
			ind += a * mv_hemi_sky * vec3(0.32, 0.30, 0.44) * wrap * v_crease / PI;
			ind += mix(hue, vec3(1.0), 0.24) * (0.016 + 0.022 * day_k)
				* smoothstep(0.62, 0.92, graze) * (1.0 - key) * v_crease;
		}
		if (kind == 3) {
			float hk = hair_dark();
			float cool = night_k * hk;
			// dark hair at dusk / night: the fill and the key turn cool and lower (black hair stays black-blue)
			float irr_l = cel_lum(ind) / max(cel_lum(a), 0.03);
			ind = mix(ind, vec3(cel_lum(ind)) * vec3(0.8, 0.88, 1.12) * 0.62, cool);
			direct = mix(direct, vec3(cel_lum(direct)) * vec3(0.82, 0.9, 1.12) * 0.8, cool);
			vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
			if (cool > 0.0) {
				float f = smoothstep(-0.1, 0.75, ndl) * 0.65 + smoothstep(-0.2, 0.9, dot(N, up)) * 0.35;
				ind += vec3(0.55, 0.63, 0.95) * (cel_lum(Lc) * mk + 0.04) * f * f * cool * 0.08;
			}
			if (combed || (hair_b.w > 0.0 && hair_b.z < 0.5)) {
				// the sheen band along the strands (replaces the web's fixed ring on the head's roundness)
				float ring = combed ? v_lift.a * (cel_q.w > 0.0 ? 0.0 : 0.45)
					: hair_sheen(N, V, L) * (0.45 + 0.55 * clamp(ndl * 0.8 + 0.3, 0.0, 1.0)) * hair_b.w * (cel_q.w > 0.0 ? 1.3 : 0.8);
				float sun_e = cel_lum(Lc) / PI * (0.3 + 0.7 * key);
				float lvl = mix((0.3 * irr_l + 1.4 * cel_lum(Lc) * mk) / PI, 0.9 * sun_e, day_k);
				vec3 bc = mix(min(a * 1.7 + 0.08, vec3(1.0)), vec3(0.8, 0.87, 1.0), hk);
				bc = mix(bc, vec3(0.62, 0.72, 1.0) * max(cel_lum(bc), 0.5), night_k * 0.6);
				direct += bc * lvl * clamp(ring, 0.0, 1.0);
			}
			if (combed && cel_q.w <= 0.0) {
				// painted hair keeps its dye: the sun warms it and the sky cools it a little, neither repaints it
				vec3 own = a / max(cel_lum(a), 1e-4);
				ind = mix(ind, own * cel_lum(ind), 0.80 * (1.0 - 0.5 * cool));
				direct = mix(direct, own * cel_lum(direct), 0.80 * (1.0 - 0.5 * cool));
				ind *= v_lift.rgb;
				// (light dyes lose their locks to the grade in the sun as her silver does: see below)
				direct *= v_lift.rgb * mix(1.0, cel_lum(v_lift.rgb), smoothstep(0.25, 0.55, cel_lum(a)) * day_k);
			}
			if (cel_q.w > 0.0) {
				// silver fibre reflects the sky without becoming its saturated blue
				vec3 ash = vec3(1.08, 0.965, 1.06);
				float sky_y = cel_lum(ind);
				float blue = smoothstep(0.08, 0.58, (ind.b - ind.r) / max(0.002, sky_y));
				float neutral = cel_q.w * mix(0.72, 0.94, day_k);
				ind = mix(ind, ash * sky_y * (1.0 + 0.40 * day_k), neutral * blue);
				float key_y = cel_lum(direct);
				float cool_key = smoothstep(0.08, 0.58, (direct.b - direct.r) / max(0.002, key_y));
				direct = mix(direct, ash * key_y * (1.0 + 0.12 * day_k), neutral * cool_key);
				// the painted lock planes
				ind *= mix(v_lift.rgb, vec3(1.04, 1.04, 1.09), 0.27 * night_k) * (1.0 + 0.15 * night_k);
				// (in the sun the grade presses bright silver together: there the locks part by the square of it)
				direct *= v_lift.rgb * (combed ? mix(1.0, 0.82 * cel_lum(v_lift.rgb), day_k) : 1.0);
				// Deeper lengths stay blue-violet. Give the locks a slender light-facing
				// edge even when the head is in open shadow.
				float under = smoothstep(0.055, 0.34, -v_obj.y);
				vec3 silver = mix(vec3(1.22, 1.15, 1.19), vec3(1.08, 1.02, 1.13), under);
				ind *= silver;
				ind += vec3(0.95, 0.86, 0.96) * (0.022 + 0.048 * day_k) * v_lift.rgb;
				float rim = smoothstep(0.58, 0.86, graze) * smoothstep(-0.05, 0.32, dot(N.xy, L.xy));
				direct += vec3(1.0, 0.91, 0.78) * Lc * 0.12 * rim * (0.28 + 0.72 * shadow);
			}
		}
		// A broad sky reflection keeps the figure readable beneath a hat or
		// a roof. Model the face, silver strands and dyed folds separately.
		// This is incident light: it recedes with night and the eclipse.
		float open_sky = (1.0 - max(mv_sky.x, mv_sky.w)) * (0.78 + 0.22 * mv_sky.z);
		float shade = 1.0 - 0.83 * key;
		float fill = open_sky * shade * (0.54 + 0.46 * sky_k);
		if (skin) {
			float front = kind == 2 ? smoothstep(0.0, 0.06, v_obj.z) : 0.0;
			vec3 cheek = mix(vec3(1.0, 0.753, 0.695), vec3(1.0, 0.909, 0.867), sky_k);
			ind += a * cheek * fill * (0.26 + 0.19 * front) * (0.74 + 0.26 * v_crease);
			if (kind == 2) {
				float turn = (1.0 - v_paint) * shade * open_sky;
				ind *= mix(vec3(1.0), vec3(0.94, 0.836, 0.91), turn);
			}
		} else if (kind == 3) {
			float silver = smoothstep(0.16, 0.62, cel_lum(a));
			float sweep = smoothstep(0.07, 0.5, nw.y + 0.13 * v_own.y);
			vec3 pearl = mix(vec3(0.78, 0.854, 1.074), vec3(1.12, 1.04, 0.97), sweep);
			// ... and the painted locks go on under a brim: dark hair is never a hole
			if (combed && cel_q.w <= 0.0) ind += (a + 0.006) * mix(pearl, vec3(1.02, 0.95, 1.0), 0.7) * fill * 0.62 * v_lift.rgb;
			else ind += a * pearl * fill * (0.11 + 0.46 * silver);
			ind += pearl * open_sky * silver * (0.052 + 0.10 * sweep) * smoothstep(0.4, 0.8, graze);
		} else if (kind == 0 && (cloth || cel_g.z > 0.5)) {
			float fold = clamp(v_crease * (1.0 - 0.92 * v_own.x), 0.0, 1.0);
			float dark_dye = 1.0 - smoothstep(0.038, 0.29, cel_lum(a));
			vec3 skylight = mix(vec3(0.85, 0.86, 1.15), vec3(1.04, 0.96, 1.11), sky_k);
			ind += a * skylight * fill * (0.105 + 0.28 * dark_dye) * mix(0.38, 1.0, fold);
			// A narrow satin rim, tinted by the dye and broken by the pleats.
			vec3 silk = mix(hue, vec3(0.69, 0.82, 1.0), 0.33);
			ind += silk * fill * fold * dark_dye * (0.014 + 0.103 * smoothstep(0.39, 0.87, graze));
		}
		SPECULAR_LIGHT += direct + ind;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		// ---- lamps and other local lights: RE_Direct_Toon --------------------------------------------------------
		vec3 Lc = LIGHT_COLOR * ATTENUATION;
		float h = ndl * 0.5 + 0.5 + v_grain * cel_g.x * 0.9 - v_own.x * 1.1 + v_det * 0.15;
		float r = smoothstep(cel_p.x - cel_p.y, cel_p.x + cel_p.y, h);
		float gm = step(0.5, cel_g.z);
		vec3 col = mix(shade_col(a) * (1.0 - v_own.x * 0.7), a * mix(vec3(1.0), vec3(1.035, 1.0, 0.94), gm), r);
		float band = r * (1.0 - r) * 4.0;
		col += a * vec3(1.0, 0.36, 0.22) * band * (cel_q.x + gm * 0.1);
		if (kind <= 3) {
			// no lamp past full sun on cloth / skin. At night the picture is exposed for the dark: there the light bends over
			// long before, so that a white blouse beside a lamp keeps its folds and a face its drawing
			float ly = max(cel_lum(Lc), 1e-4);
			Lc *= mix(min(1.0, 3.2 / ly), LAMP_NIGHT * (1.0 - exp(-ly / LAMP_NIGHT)) / ly, night_k);
		}
		float hair_day = smoothstep(0.6, 1.8, cel_lum(Lc)) * smoothstep(0.25, 0.08, (Lc.r - Lc.b) / max(cel_lum(Lc), 1e-3));
		if (kind == 3) col *= mix(vec3(0.42, 0.46, 0.62), vec3(1.0), max(hair_day, 1.0 - hair_dark()));   // black hair keeps its value
		vec3 add = col;
		float toL = clamp(ndl * 0.75 + 0.4, 0.0, 1.0) * (0.45 + 0.55 * clamp(-dot(V, L) * 0.5 + 0.5, 0.0, 1.0));
		// the lamp's rim in the surface's own hue (a white rim read as plastic)
		add += mix(a, hue, 0.6) * edge * toL * cel_p.z;
		if (cloth) add += mix(hue, vec3(1.0), 0.3) * mix(0.25, 0.5, cel_lum(a)) * pow(graze, 2.2) * r * surf_k.y;
		else add += a * pow(graze, 2.0) * cel_q.z * r;
		vec3 Hl = normalize(L + V);
		if (surf >= 5) add += mix(hue, vec3(1.0), 0.4) * pow(max(dot(N, Hl), 0.0), surf == 5 ? 24.0 : 80.0) * (surf == 5 ? 0.4 * surf_k.z : 3.0) * r;
		if (kind <= 3) {
			// thin rim on the light's side of the silhouette
			float nl = length(N.xy), ll = length(L.xy);
			float side = (nl > 1e-4 && ll > 1e-4) ? dot(N.xy / nl, L.xy / ll) : 0.0;
			float thin = smoothstep(0.66, 0.82, graze) * smoothstep(0.05, 0.55, side);
			float back = 0.6 + 0.4 * clamp(-dot(V, L), 0.0, 1.0);
			add += mix(a, mix(hue, vec3(1.0, 0.95, 0.86), 0.4), 0.7) * thin * back * min(1.3, 2.2 * cel_p.z) / max(cel_lum(Lc), 0.6) * step(1e-3, cel_lum(Lc));
		}
		if (kind == 3 && cel_q.y > 0.0) {
			// hair: the strand sheen under a day-white lamp
			add += mix(a * 2.5 + 0.1, vec3(1.0, 0.96, 0.9), 0.5) * hair_sheen(N, V, L) * (0.3 + 0.7 * r) * cel_q.y * hair_day * 0.8;
		}
		vec3 direct = Lc * add / PI * kd;
		if (combed || (kind == 3 && cel_q.w > 0.0)) direct *= v_lift.rgb;
		SPECULAR_LIGHT += direct;
	}
}
