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
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"
#include "res://render/cel_paint.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool has_tex = false;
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
uniform vec3 emission_col : source_color = vec3(0.0);
uniform float emission_k = 0.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
// posed -> bind space for head parts (rows of a 3x4 transform, systems/look/cel_head.gd)
instance uniform vec4 head_x = vec4(1.0, 0.0, 0.0, 0.0);
instance uniform vec4 head_y = vec4(0.0, 1.0, 0.0, 0.0);
instance uniform vec4 head_z = vec4(0.0, 0.0, 1.0, 0.0);

varying vec3 v_wp;
varying vec3 v_obj;        // bind-space position relative to the head centre (web vCelObj)
varying vec3 v_face_key;   // the key light in the head's axes (web vFaceKey)
varying vec3 v_strand;     // hair: the strand's run (view space), from the crown whorl over the head and down its length
varying float v_hn;        // hair: lock-by-lock noise 0..1 (shifts the sheen band)
varying float v_fold;      // garments: how deep this texel sits in a painted fold (web celFoldD)
varying float v_grain;
varying float v_det;       // the surface relief from the detail map (-0.5 .. 0.5; 0 far away / no detail)
varying float v_fw;        // screen-space width of the key term (the key plane's anti-aliasing)
varying float v_rim;       // the crisp rim: 1 within ~2 px (at 900 lines) of a silhouette, 0 elsewhere
varying float v_paint;     // face: 1 lit plane, 0 painted cut (web facePaint)
varying vec3 v_lift;       // silver hair: the painted lock planes (web silverHairPaint lift)
varying float v_back;      // the inside of single-layer cloth seen from behind

float cel_lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
// the albedo's hue at full value (a sheen / rim of the cloth's own colour, never a white wash)
vec3 cel_hue(vec3 a) { return a / max(max(max(a.r, a.g), a.b), 0.02); }

// direction to the key light (world): the sun by day, handing over to the Moon by night (systems/sky key_dir)
vec3 cel_key_dir() {
	vec3 s = normalize(vec3(mv_sun_dir.x, max(mv_sun_dir.y, 0.06), mv_sun_dir.z));
	vec3 m = normalize(vec3(mv_moon.x, max(mv_moon.y, 0.06), mv_moon.z));
	return normalize(mix(s, m, mv_moon_k()));
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 pb = VERTEX;
	if (head_rigid) pb = vec3(dot(head_x.xyz, VERTEX) + head_x.w, dot(head_y.xyz, VERTEX) + head_y.w, dot(head_z.xyz, VERTEX) + head_z.w);
	v_obj = pb - head_c;
	v_face_key = vec3(0.0, 0.0, 1.0);
	if (kind == 2) {
		mat3 mm = mat3(MODEL_MATRIX);
		vec3 k = cel_key_dir();
		v_face_key = vec3(dot(normalize(mm * head_x.xyz), k), dot(normalize(mm * head_y.xyz), k), dot(normalize(mm * head_z.xyz), k));
	}
	v_strand = vec3(0.0, -1.0, 0.0);
	if (kind == 3) {
		// strands leave the whorl (a little behind the crown) and fall: bind direction -> posed -> view
		vec3 d = v_obj - vec3(0.0, 0.115, -0.035);
		d.y -= 0.06 * smoothstep(0.0, -0.2, v_obj.y);   // below the head the run turns straight down
		vec3 b = normalize(d + vec3(0.0, -1e-3, 0.0));
		vec3 posed = head_rigid ? head_x.xyz * b.x + head_y.xyz * b.y + head_z.xyz * b.z : b;
		v_strand = (MODELVIEW_MATRIX * vec4(posed, 0.0)).xyz;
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
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.w)) discard;   // the follow camera's near fade (look.gdshaderinc)
	vec4 c = albedo * texture(albedo_tex, UV);
	if (use_vertex_color) c *= COLOR;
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
		c.rgb *= max(1.0 + v_det * surf_k.w * 2.0, 0.0) * (1.0 + mot * surf_k.w * 1.4);
	}
	v_fold = 0.0;
	if (kind == 0 && garment) {
		vec3 cc = c.rgb;
		float mc = max(max(cc.r, cc.g), cc.b);
		if (has_tex) {
			// painted folds -> light: darker than the blurred surroundings in the same hue = a pleat valley
			vec3 bl = textureLod(albedo_tex, UV, 4.5).rgb * albedo.rgb;
			float lc = cel_lum(cc), lb = cel_lum(bl);
			float mb = max(max(bl.r, bl.g), bl.b);
			if (lb > 0.01 && mc > 1e-3 && mb > 1e-3) {
				float same = 1.0 - smoothstep(0.25, 0.6, length(cc / mc - bl / mb));
				float ratio = clamp(lc / lb, 0.0, 1.0);
				float lt = smoothstep(0.55, 0.85, lb);
				v_fold = (1.0 - ratio) * same * (1.0 + 1.6 * lt);
				c.rgb *= mix(1.0, 1.0 / max(ratio, 0.4), 0.4 * same * (1.0 - lt));
			}
		}
		// loud primaries: a touch less chroma
		float mn = min(min(cc.r, cc.g), cc.b);
		float sat = mc > 1e-3 ? (mc - mn) / mc : 0.0;
		c.rgb = mix(vec3(cel_lum(c.rgb)), c.rgb, 1.0 - 0.1 * smoothstep(0.75, 0.98, sat));
	}
	ALBEDO = c.rgb;
	if (alpha_scissor > 0.0) { ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = alpha_scissor; }
	v_fw = length(fwidth(NORMAL)) * 0.75;
	// pixels to the silhouette ~ (N.V) / fwidth(N.V) / 2 on a rounded surface: a rim of steady width at any size
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float px = nv / max(fwidth(nv), 1e-4) * 0.5 / max(max(VIEWPORT_SIZE.y, 400.0) / 900.0, 0.5);
	v_rim = (1.0 - smoothstep(1.6, 3.2, px)) * smoothstep(0.45, 0.7, 1.0 - nv);
	v_back = FRONT_FACING ? 0.0 : cel_g.y;
	v_paint = 1.0;
	if (kind == 2 && cel_q.w > 0.5) v_paint = face_key_mask(v_obj, v_face_key);
	v_lift = vec3(1.0);
	// hair: the painterly grain (vertical-stretched noise in the head's frame) doubles as the lock-by-lock shift
	v_hn = kind == 3 ? clamp(v_grain * 1.6 + 0.5, 0.0, 1.0) : 0.5;
	if (kind == 3 && cel_q.w > 0.0) {
		vec3 kv = normalize((VIEW_MATRIX * vec4(cel_key_dir(), 0.0)).xyz);
		float whorl;
		v_lift = silver_hair_lift(UV, v_obj, dot(NORMAL, kv), 1.0 - smoothstep(0.12, 0.55, mv_sky.x), c.rgb, whorl);
	}
	vec3 e = emission_col * emission_k;
	if (kind == 4) {
		// eyes stay bright and glossy: a little self light; highlights twinkle softly (never go dark)
		e += c.rgb * cel_q.w;
		if (cel_q.w > 0.3) e += c.rgb * (0.55 + 0.12 * sin(TIME * 3.1 + v_obj.x * 40.0));
	}
	if (kind == 2) e += c.rgb * vec3(1.0, 0.9, 0.86) * 0.04;   // face: warm lift in the shade, stable under any light
	if (surf == 7) e += c.rgb * 0.22;                           // glass / gems: light caught inside
	EMISSION = e;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);   // the env fog with the web's near fade (look.gdshaderinc)
}

// FRAG_POST factors on one light's direct (d) and the ambient (i): back face of single-layer cloth, the garment hem
// gradient, hair depth, fur body gradient
void post_factors(vec3 nw, out vec3 kd, out vec3 ki) {
	kd = vec3(1.0);
	ki = vec3(1.0);
	if (kind == 0) {
		kd *= 1.0 - v_back;
		ki *= mix(vec3(1.0), shade_tint * 1.25, v_back * 0.6);
		if (cel_g.z > 0.5) {
			float gk = mix(0.8, 1.04, smoothstep(-1.6, -0.35, v_obj.y));
			kd *= mix(1.0, gk, 0.6);
			ki *= gk;
		}
	}
	if (kind == 6) {
		vec3 gk3 = mix(vec3(0.78, 0.8, 0.95), vec3(1.06, 1.04, 1.0), clamp(nw.y * 0.5 + 0.5, 0.0, 1.0));
		kd *= gk3;
		ki *= gk3;
	}
	if (kind == 3) {
		vec3 dk = mix(vec3(0.80, 0.82, 1.0), vec3(1.0), clamp((v_obj.y + 0.05) / 0.35 + 1.0, 0.0, 1.0));
		kd *= dk;
		ki *= dk;
	}
}

float hair_dark() { return hair_b.z < -0.5 ? clamp(-hair_b.z - 1.0, 0.0, 1.0) : 0.0; }

// the hair's sheen band: a Kajiya-Kay highlight round the strands' run, shifted strand by strand so its edge breaks
// into the locks (the band follows the hair, it is not a blob on the mesh). 0..1
float hair_sheen(vec3 N, vec3 V, vec3 L) {
	vec3 T = v_strand - N * dot(N, v_strand);
	float tl = length(T);
	if (tl < 1e-4) return 0.0;
	T /= tl;
	float st = v_hn;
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
			vec3 p3 = mix(vec3(0.43, 0.30, 0.29), vec3(0.85, 0.83, 0.82), v_paint) + vec3(0.22, 0.20, 0.18) * edge_l;
			plane = mix(vec3(0.26, 0.2, 0.2), p3, visible);
			key = v_paint * visible;
		} else {
			// the weave / grain breaks the terminator a little (cloth reads as cloth where the light turns)
			float d = ndl - v_fold * 0.18 + v_det * (surf == 1 ? 0.45 : surf == 2 ? 0.0 : 0.35);
			float th = (cel_p.x - 0.5) * 1.6;
			float w = max(0.043, v_fw * 1.3);
			if (kind == 2) { th -= 0.16; w = max(w, 0.11); }
			if (kind == 1) { th -= 0.06; w = max(w, 0.1); }      // skin: a soft turn into its shade
			if (surf == 1 || surf == 2) w = max(w, 0.075);       // wool, felt: fibres soften the edge
			key = smoothstep(th - w, th + w, d) * smoothstep(0.16, 0.85, shadow);
			// the lit side: a small turning value (cloth flatter than the web's: a long smooth gradient over a garment
			// read as moulded plastic)
			float turning = kind == 0 ? 0.62 + 0.31 * smoothstep(0.15, 0.75, d) : 0.56 + 0.37 * smoothstep(0.23, 0.79, d);
			vec3 sh3 = skin ? vec3(1.3, 1.0, 1.0) : mix(vec3(0.94, 0.91, 0.98), clamp(shade_tint, vec3(0.55), vec3(1.15)), 0.42);
			plane = mix(0.045 * sh3, vec3(turning), key);
			if (kind == 1) {
				// light through the skin: a warm band where the key turns away
				float band = key * (1.0 - key) * 4.0;
				plane += vec3(0.30, 0.09, 0.05) * band * smoothstep(0.16, 0.85, shadow);
			}
		}
		float mn = ndl;
		float mb = 0.07 + 0.64 * smoothstep(-0.07, 0.09, mn) + 0.13 * smoothstep(0.27, 0.78, mn);
		if (kind == 2 && cel_q.w > 0.5) mb = mix(0.19, 0.80, v_paint) + 0.22 * edge_l;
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
			float sp = pow(nh, mix(8.0, 30.0, surf_k.z)) * max(0.4 + v_det * 2.6, 0.0);
			direct += mix(vec3(1.0, 0.95, 0.88), hue, 0.35) * Lc / PI * sp * surf_k.z * lit_side;
		} else if (surf >= 6) {
			// metal, glass: a small tight glint of the key
			direct += mix(hue, vec3(1.0), surf == 7 ? 0.85 : 0.35) * Lc / PI * (pow(nh, surf == 7 ? 160.0 : 60.0) * 5.0 + pow(nh, 12.0) * (surf == 6 ? 0.6 : 0.0)) * lit_side;
		} else if (kind == 0 && cel_q.w > 0.0) {
			// garment finishes (brass, glass): a small glint of the key
			direct += mix(a, vec3(1.0), 0.25) * Lc * pow(nh, mix(24.0, 65.0, cel_q.w)) * cel_q.w * key;
		}
		direct *= kd;
		// ---- the ambient (web hook hemisphere block + RE_IndirectDiffuse_Toon on the saturated albedo) ----------
		// with the City of Magic's street canyons and the night lamp pools, as every hooked web material (a face in a
		// shaded alley took the open sky's fill, 3x the web's, and paled under the tone curve)
		vec3 sat = max(mix(vec3(cel_lum(a)), a, skin ? 0.94 : 1.12), vec3(0.0));
		vec3 amb = mv_ambient_at(nw, key, tint_k, v_wp, INV_VIEW_MATRIX[3].xyz);
		// the cloth's own shade hue, its chroma pushed (a clear coloured shade, never a grey one)
		vec3 st_h = max(mix(vec3(1.0), shade_tint / max(cel_lum(shade_tint), 1e-3), 1.6), vec3(0.0));
		// cloth in the shade: the fill takes the cloth's own cool shade hue, so the shade stays clear and coloured
		if (kind == 0 && cel_g.z < 1.5) amb = mix(amb, vec3(cel_lum(amb)) * st_h, (1.0 - key) * 0.6);
		// skin in the shade: an even, slightly rosy fill (the skin's own warmth carries it; a warm fill on a warm skin
		// went orange)
		if (skin) amb = mix(amb, vec3(cel_lum(amb)) * vec3(1.0, 0.97, 1.03), 0.7 * (1.0 - key * 0.6));
		vec3 ind = amb * sat / PI * ki;
		if (cel_g.z > 1.5) {
			// wardrobe cloth: where the key does not reach, the bounce keeps its value but takes the cloth's own shade hue
			ind = mix(ind, vec3(cel_lum(ind)) * st_h, (1.0 - key) * 0.85);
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
		ind += rim_c * rim_l / PI * edge * cel_p.z * ki;
		if (kind == 2 && cel_q.w > 0.5) ind *= mix(vec3(0.92, 0.80, 0.82), vec3(1.0), v_paint);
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
			if (hair_b.w > 0.0 && hair_b.z < 0.5) {
				// the sheen band along the strands (replaces the web's fixed ring on the head's roundness)
				float ring = hair_sheen(N, V, L) * (0.45 + 0.55 * clamp(ndl * 0.8 + 0.3, 0.0, 1.0)) * hair_b.w * (cel_q.w > 0.0 ? 1.3 : 0.8);
				float sun_e = cel_lum(Lc) / PI * (0.3 + 0.7 * key);
				float lvl = mix((0.3 * irr_l + 1.4 * cel_lum(Lc) * mk) / PI, 0.9 * sun_e, day_k);
				vec3 bc = mix(min(a * 1.7 + 0.08, vec3(1.0)), vec3(0.8, 0.87, 1.0), hk);
				bc = mix(bc, vec3(0.62, 0.72, 1.0) * max(cel_lum(bc), 0.5), night_k * 0.6);
				direct += bc * lvl * clamp(ring, 0.0, 1.0);
			}
			if (cel_q.w > 0.0) {
				// silver fibre reflects the sky without becoming its saturated blue
				vec3 ash = vec3(1.03, 0.976, 1.095);
				float sky_y = cel_lum(ind);
				float blue = smoothstep(0.08, 0.58, (ind.b - ind.r) / max(0.002, sky_y));
				float neutral = cel_q.w * mix(0.72, 0.94, day_k);
				ind = mix(ind, ash * sky_y * (1.0 + 0.40 * day_k), neutral * blue);
				float key_y = cel_lum(direct);
				float cool_key = smoothstep(0.08, 0.58, (direct.b - direct.r) / max(0.002, key_y));
				direct = mix(direct, ash * key_y * (1.0 + 0.12 * day_k), neutral * cool_key);
				// the painted lock planes
				ind *= mix(v_lift, vec3(1.04, 1.04, 1.09), 0.27 * night_k) * (1.0 + 0.15 * night_k);
				direct *= v_lift;
			}
		}
		SPECULAR_LIGHT += direct + ind;
	} else {
		// ---- lamps and other local lights: RE_Direct_Toon --------------------------------------------------------
		vec3 Lc = LIGHT_COLOR * ATTENUATION;
		float h = ndl * 0.5 + 0.5 + v_grain * cel_g.x * 0.9 - v_fold * 1.1 + v_det * 0.15;
		float r = smoothstep(cel_p.x - cel_p.y, cel_p.x + cel_p.y, h);
		float gm = step(0.5, cel_g.z);
		vec3 col = mix(shade_col(a) * (1.0 - v_fold * 0.7), a * mix(vec3(1.0), vec3(1.035, 1.0, 0.94), gm), r);
		float band = r * (1.0 - r) * 4.0;
		col += a * vec3(1.0, 0.36, 0.22) * band * (cel_q.x + gm * 0.1);
		if (kind <= 3) Lc *= min(1.0, 3.2 / max(cel_lum(Lc), 1e-4));   // no lamp past full sun on cloth / skin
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
		if (kind == 3 && cel_q.w > 0.0) direct *= v_lift;
		SPECULAR_LIGHT += direct;
	}
}
