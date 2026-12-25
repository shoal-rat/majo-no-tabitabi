// The flower sea's heads (chapter three; systems/look/flower_sea.gd builds the mesh and the material). Every baked
// instance of world source "flowerSea:heads" (its transform: the stem top, the bake's lean to the sun, its size; its
// colour: the band) is a small branched clump of five flowers of its band at life size: a main head on the stem and
// four side heads on short stalks that branch off the stem 0.32 m lower. The band colour picks the flower
// (render/flower.gdshaderinc): poppy, cornflower, buttercup, ox-eye daisy; each head is a cup (a disc of two rings)
// painted from render/tex/flower_heads.png, tinted by the band colour where its mask says so (the centres keep their
// own colour and dull with the grey return). Far heads grow (grow: from x to y m, heads × z, spacing × w) so the bands
// keep their colour across the sea; near ones are true to life. From a few metres out a bed of heads seen from above
// (render/tex/flower_bed.png) lies flat under each clump: the band's lower layer, so the bands read as one colour with
// only a little dark green between. A soft nod in the world wind. The grey return (the heads dulled by world.set_fade)
// turns each clump into one spent flower on the main cup's ten spokes: five limp petals hanging from the stem top, far off
// at the bake's head size, near the eye half of it; the life-size heads, stalks, bunches and beds go.
// The story's vertex block (systems/story/client/ep3_flowersea.gd patch_toon) goes in at the "// K5" line: it turns
// the whole clump about the stem top after the shape is built; the stalks' lower ends are pinned to the stem after it.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled, alpha_to_coverage;

#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = true;
uniform sampler2D heads_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D heads_m : filter_linear_mipmap, repeat_disable;
uniform sampler2D bed_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D bed_m : filter_linear_mipmap, repeat_disable;
// the band that clearly holds each spot of the sea (tools/look/gen-sea-bands.py: 0 none or mixed, .25 red, .5 blue,
// .75 yellow) over (x0, z0, size m): a band clump standing alone inside another band gets no bed (no lone pad)
uniform sampler2D sea_bands : filter_nearest, repeat_disable;
uniform vec3 sea_bands_rect = vec3(-1410.0, 175.0, 160.0);
uniform bool has_bands = false;
uniform vec4 look_a = vec4(0.16, 0.0, 0.45, 1.0);
uniform vec4 look_b = vec4(0.32, 24.0, 0.0, 0.0);
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 grow = vec4(3.5, 30.0, 4.0, 1.5);
uniform vec3 face = vec3(0.35, 40.0, 12.0);   // far heads tilt toward the camera: up to x rad, from z m, full by y m
uniform float far_sat = 0.35;   // extra chroma on far petals, against haze and AgX
uniform vec3 mottle = vec3(7.0, 0.5, 0.12);   // the bands' light and deep patches: scale m, value range, warm / cool drift
uniform float nod = 0.07;
uniform vec4 card = vec4(0.55, 0.55, 1.8, 0.5);   // the bunch card: width, height (m), × far, its foot under the stem top (m)
uniform vec2 card_near = vec2(1.5, 3.5);         // its flowers appear from x to y m from the camera
uniform float card_crop = 0.55;                  // the share of the card's height drawn, from its top (the heads crowd it; the stems' feet go)
uniform vec4 card_keep = vec4(0.4, 0.4, 0.4, 0.15);   // the share of clumps that carry a bunch card, per flower: the bands'
                                                       // cores dense, the pale daisies between them loose
uniform float ring_far = 7.5;                    // m: farther, a head is one fan from its centre (fewer, larger tris)
uniform vec3 thin = vec3(25.0, 45.0, 0.6);       // far clumps thin out from x to y m down to the share z (the grown heads still close the sea)
uniform vec4 bed = vec4(1.3, 0.28, 1.3, 0.45);   // the bed of heads: its tile (m), under the stem top (m), × far, the least angle
                                                  // it is seen at (rad: a lower eye tips its far side up toward the camera)
uniform vec2 bed_near = vec2(3.5, 8.0);          // its heads appear one by one from x to y m from the camera
uniform vec2 bed_el = vec2(0.01, 0.07);           // rad: and as the eye rises from x to y over it (none seen level: a low eye
                                                  // sees the heads and bunches side on, never a wall of faces)
uniform vec4 bed_keep = vec4(1.0, 1.0, 1.0, 0.0);  // the share of clumps with a bed, per flower: the bands', not the pale and
                                                   // violet heads strewn between them (no lone pads)
uniform vec3 bed_gold : source_color = vec3(1.0, 0.96, 0.93);   // the yellow bed's band colour × this (sRGB): the grade turns a yellow
                                                   // in the heads' shade olive; a painter warms it to gold
uniform vec2 bed_tone = vec2(1.15, 0.2);           // the bed's heads: value (in the shade of the heads over them), extra chroma
uniform float stalk_far = 16.0;                  // m: farther, the side heads' stalks (sub-pixel) are not drawn
uniform vec3 stalk_col : source_color = vec3(0.373, 0.541, 0.235);
uniform vec3 stalk_dull : source_color = vec3(0.478, 0.455, 0.345);
uniform vec2 grey_star = vec2(0.35, 0.75);       // dullness (0 bright .. 1 grey) over which the clump becomes one spent head

varying vec3 v_wp;
varying flat vec4 v_fl;   // xy the flower's tile in the atlas, z dull (0 bright .. 1 grey), w 0 head, 1 stalk, 2 card, 3 bed, 4 spent
varying float v_ao;
varying vec3 v_top;      // the cup's inner side (view space): its outside is darker
varying float v_thin;
varying float v_gloss;
varying float v_far;      // 0 near .. 1 at grow.y: far heads keep their colour through the haze
varying flat vec3 v_mot;  // the clump's place in the bands' light and deep patches (mottle)

#include "res://render/flower.gdshaderinc"

// per flower: radius (model units: the bake's head size is ~0.17 m for yellow .. 0.28 m for red), cup depth (× radius),
// cup power, centre lift (× radius)
const vec4 FL_SHAPE[4] = vec4[4](
	vec4(0.18, 0.72, 1.7, 0.0),     // poppy: 10 cm across, a deep cup
	vec4(0.18, 0.2, 1.0, 0.12),     // cornflower: 7.5 cm, a flat funnel ring round a raised tuft
	vec4(0.22, 0.6, 1.4, 0.0),      // buttercup: 7.5 cm (painted large: the band's bulk), a lacquered cup
	vec4(0.16, 0.06, 1.0, 0.14));   // daisy: 7 cm, flat rays round a domed eye
// the clump: xyz where the head sits (model units, +y the stem), w its size
const vec4 FL_HEAD[5] = vec4[5](
	vec4(0.0, 0.0, 0.0, 1.0),
	vec4(0.46, -0.28, 0.14, 0.85),
	vec4(-0.32, -0.52, -0.4, 0.75),
	vec4(-0.5, -0.2, 0.36, 0.8),
	vec4(0.18, -0.78, -0.62, 0.62));

void vertex() {
	vec3 f_o = MODEL_MATRIX[3].xyz;
	float mo = mv_fbm4(look_noise, f_o.xz / mottle.x + 0.37), mo2 = mv_fbm4(look_noise, f_o.xz / (mottle.x * 2.3) + 0.81);
	v_mot = vec3(1.0 + mottle.z * (mo2 - 0.5), 1.0, 1.0 - mottle.z * (mo2 - 0.5)) * (1.0 + mottle.y * (mo - 0.5) * 2.0);
	mat3 f_m = mat3(MODEL_MATRIX);
	int f_sp = fl_species(COLOR.rgb);
	float f_j = fract(sin(dot(f_o.xz, vec2(41.31, 17.77))) * 9631.7);
	int f_id = int(UV2.x + 0.5);
	bool f_bed = f_id >= 24;
	bool f_stray = false;   // a band clump alone inside another band (sea_bands): no bed under it
	if (f_bed && has_bands && f_sp < 3) {
		int f_band = int(textureLod(sea_bands, (f_o.xz - sea_bands_rect.xy) / sea_bands_rect.z, 0.0).r * 4.0 + 0.5);
		f_stray = f_band != 0 && f_band != f_sp + 1;
	}
	bool f_card = f_id >= 16 && !f_bed;
	bool f_stalk = f_id >= 8 && f_id < 16;
	f_id = f_id % 8;
	float f_dist = distance(CAMERA_POSITION_WORLD, f_o);
	float f_star = smoothstep(grey_star.x, grey_star.y, fl_dull(COLOR.rgb, f_sp));
	bool f_spent = f_id == 0 && !f_card && !f_bed && !f_stalk && f_star > 0.0;
	// what can't be seen costs nothing: a card whose flowers are all gone, a far stalk → one point, before anything else
	// is worked out for it (the spent heads are the whole field: none thinned; the life-size parts they replace are
	// gone)
	bool f_gone = f_star > 0.0 ? f_card || (!f_spent && f_star > 0.99) || (f_bed && f_star > 0.5)
		: fract(f_j * 31.7) > mix(1.0, thin.z, smoothstep(thin.x, thin.y, f_dist));
	if (f_gone || (f_card && f_star <= 0.0 && (f_dist < card_near.x || fract(f_j * 23.17) > card_keep[f_sp])) || (f_stalk && f_dist > stalk_far)
			|| (f_bed && (f_stray || f_dist < bed_near.x || fract(f_j * 17.31) > bed_keep[f_sp] || (f_sp == 1 && COLOR.r > COLOR.g * 1.12)))) {
		VERTEX = vec3(0.0);
	} else {
		float f_far = pow(clamp((f_dist - grow.x) / (grow.y - grow.x), 0.0, 1.0), 0.7);
		v_far = f_far;
		vec3 f_vl = normalize(transpose(f_m) * (CAMERA_POSITION_WORLD - f_o));   // to the camera, model space
		vec4 f_shape = FL_SHAPE[f_sp];
		vec4 f_head = FL_HEAD[f_id];
		float f_r = f_shape.x * f_head.w * (0.88 + 0.24 * fract(f_j * 7.0 + float(f_id) * 0.37)) * mix(1.0, grow.z, f_far) * (1.0 - f_star);
		vec3 f_ctr = f_head.xyz * mix(1.0, grow.w, f_far);
		vec3 f_dir = normalize(vec3(f_head.x, 0.0, f_head.z) + vec3(1e-4, 0.0, 0.0));
		vec3 f_ax = vec3(f_dir.z, 0.0, -f_dir.x);
		float f_tilt = f_id == 0 ? 0.0 : 0.32 + 0.25 * fract(f_j * 13.0 + float(f_id));
		float f_el = 1.0;
		if (f_bed) {
			// the bed: a tile of heads seen from above (world metres), flat under the stem top, fixed in the world (turned
			// by the clump's own jitter); seen low, its far side lifts toward the camera
			float sc = max(length(f_m[0]), 1e-4);
			vec3 up = normalize(transpose(f_m) * vec3(0.0, 1.0, 0.0));
			vec3 hz = f_vl - up * dot(f_vl, up);
			hz = dot(hz, hz) > 1e-6 ? normalize(hz) : vec3(0.0, 0.0, 1.0);
			vec3 e1 = normalize(vec3(1.0, 0.0, 0.0) - up * up.x + vec3(0.0, 0.0, 1e-4));
			vec3 e2 = cross(e1, up);
			float ga = f_j * 6.2832;
			vec3 p = ((e1 * cos(ga) + e2 * sin(ga)) * (UV.x - 0.5) + (e2 * cos(ga) - e1 * sin(ga)) * (UV.y - 0.5)) * (mix(1.0, bed.z, f_far) * bed.x / sc);
			f_el = asin(clamp(dot(f_vl, up), -1.0, 1.0));
			float tl = clamp(bed.w - f_el, 0.0, bed.w);   // seen low, tipped up to bed.w toward the eye
			p -= up * dot(p, hz) * tan(tl);
			VERTEX = p - up * (bed.y / sc);
			NORMAL = normalize(up + hz * 0.5);   // one light for every bed, however tipped (no patchwork)
			v_ao = smoothstep(bed_near.x, bed_near.y, f_dist) * smoothstep(bed_el.x, bed_el.y, f_el) * mix(1.0, 0.35, fl_dull(COLOR.rgb, f_sp));
		} else if (f_card) {
			// the bunch: a card of painted side views (world metres), its foot on the stems 0.5 m under the stem top,
			// turned to the camera about the world's up and leaning back when seen from above
			float sc = max(length(f_m[0]), 1e-4);
			vec3 up = normalize(transpose(f_m) * vec3(0.0, 1.0, 0.0));
			vec3 hz = f_vl - up * dot(f_vl, up);
			hz = dot(hz, hz) > 1e-6 ? normalize(hz) : vec3(0.0, 0.0, 1.0);
			vec3 side = normalize(cross(up, hz));
			float back = 0.65 * clamp(dot(f_vl, up), 0.0, 0.95);
			vec3 upc = up * cos(back) - hz * sin(back);
			float gc = mix(1.0, card.z, f_far) / sc;
			UV.y *= card_crop;
			VERTEX = -up * (card.w / sc) + (side * (UV.x - 0.5) * card.x + upc * (1.0 - UV.y) * card.y) * gc;
			NORMAL = normalize(up + 0.7 * hz);
			// its flowers go one by one as the eye comes near (none within card_near.x m), and thin out in the grey sea
			v_ao = smoothstep(card_near.x, card_near.y, f_dist) * mix(1.0, 0.35, fl_dull(COLOR.rgb, f_sp));
		} else if (!f_stalk) {
			// the cup: height over the disc radius, its slope for the normal (softened toward up: a painted, not a glassy cup)
			vec2 d = UV;
			if (!f_spent && f_dist > ring_far && length(d) < 0.9) {
				d = vec2(0.0);   // the inner ring onto the centre: its fan collapses, the outer ring fans from the centre
				UV = d;
			}
			float rho = min(length(d), 1.0);
			float cup = f_shape.y * pow(rho, f_shape.z) + f_shape.w * (1.0 - smoothstep(0.0, 0.42, rho));
			float slope = f_shape.y * f_shape.z * pow(max(rho, 1e-3), f_shape.z - 1.0);
			vec2 g = d / max(length(d), 1e-3) * slope;
			// Alternate the rim of each living cup, keeping the ten primary
			// spokes intact for the spent head on the grey return.
			if (!f_spent && f_dist < ring_far && rho > 0.01) {
				float a = atan(d.y, d.x);
				float lobes = f_id == 0 ? 5.0 : (f_id == 1 ? 4.0 : 3.0);
				float fold = cos(a * lobes + 0.32 * float(f_id)) * (1.0 - smoothstep(2.5, ring_far, f_dist));
				cup += (fold * 0.119 + 0.041) * rho * rho;
				g += d * 0.23 * fold;
			}
			vec3 p = vec3(d.x, cup, d.y) * f_r;
			vec3 n = normalize(mix(normalize(vec3(-g.x, 1.0, -g.y)), vec3(0.0, 1.0, 0.0), 0.15));
			if (f_spent) {
				// A spent head: ten spokes, five of them the petals' midribs. From a raised shoulder the petals fall over and
				// hang, each as far as it has withered; the seams between them hang less. UV keeps the head laid out flat, for
				// the petals' outline (fragment). Close by it is hardly larger than life, far off it fills the field.
				float angle = atan(d.y, d.x + 1e-6);
				float rib = 0.80 + 0.20 * cos(5.0 * angle);
				float edge = smoothstep(0.42, 1.0, rho);
				float limp = 0.5 + 0.5 * sin(3.0 * angle + TAU * f_j);
				vec2 radial = d / max(length(d), 1e-4);
				vec3 down = -normalize(vec3(f_m[0].y, f_m[1].y, f_m[2].y));
				float reach = mix(0.80 * rho, mix(0.46, 0.50 + 0.34 * limp, rib), edge);
				vec3 hang = vec3(radial.x * reach, mix(0.16 * smoothstep(0.0, 0.42, rho), -0.06, edge), radial.y * reach)
					+ down * edge * mix(0.24, 0.30 + 0.42 * (1.0 - limp), rib);
				p += hang * f_star * mix(0.46, 1.0, smoothstep(2.5, 18.0, f_dist));
				n = normalize(mix(n, normalize(vec3(radial.x * (0.35 + 0.75 * edge), 1.0 - 0.45 * edge, radial.y * (0.35 + 0.75 * edge))), f_star));
				UV = d / 2.1 + 0.5;
			} else if (f_dist < 8.0) {
				float pleat = sin(4.0 * atan(d.y, d.x + 1e-6) + TAU * f_j);
				p.y += f_r * (0.045 + 0.14 * pleat) * smoothstep(0.46, 1.0, rho)
					* (1.0 - smoothstep(3.0, 8.0, f_dist));
			}
			p = fl_rot(p, f_ax, f_tilt);
			n = fl_rot(n, f_ax, f_tilt);
			VERTEX = f_ctr + p;
			NORMAL = n;
			v_ao = mix(0.7, 1.0, smoothstep(0.05, 0.85, rho));
		} else {
			// a stalk: a thin strip under the side head, turned to the camera about its length
			vec3 top = f_ctr - fl_rot(vec3(0.0, f_r * 0.25, 0.0), f_ax, f_tilt);
			vec3 sd = normalize(cross(vec3(0.0, 1.0, 0.0), f_vl) + vec3(1e-4, 0.0, 0.0));
			VERTEX = top + sd * UV.x * (0.0032 / max(length(f_m[0]), 1e-4));
			NORMAL = f_vl;
			v_ao = 1.0;
		}
		// far clumps tilt toward the camera (seen low across the sea, a cup facing up would be a sliver)
		if (!f_card && !f_bed && !f_spent) {
			vec3 ax = cross(vec3(0.0, 1.0, 0.0), f_vl);
			float sl = length(ax);
			float a = min(face.x * smoothstep(face.z, face.y, f_dist), atan(sl, f_vl.y));
			if (sl > 1e-3 && a > 0.0) {
				VERTEX = fl_rot(VERTEX, ax / sl, a);
				NORMAL = fl_rot(NORMAL, ax / sl, a);
			}
		}
		// a nod in the world wind, about the stem top
		if (mv_wind.z > 0.0 && nod > 0.0) {
			vec3 aw = normalize(cross(vec3(0.0, 1.0, 0.0), vec3(mv_wind.x, 0.0, mv_wind.y)) + vec3(1e-4, 0.0, 0.0));
			vec3 al = normalize(transpose(f_m) * aw);
			float a = nod * mv_wind.z * (0.55 + 0.45 * sin(TIME * (1.6 + 0.5 * f_j) + f_j * 6.283 + dot(f_o.xz, mv_wind.xy) * 0.3));
			VERTEX = fl_rot(VERTEX, al, a);
			NORMAL = fl_rot(NORMAL, al, a);
		}
		vec3 f_pre = VERTEX;
		vec3 f_pre_n = NORMAL;
		// K5
		// the bed (the band's lower layer) follows the story's turn of the clump only a little: a gust or her feet bow the
		// heads, not a 1.3 m tile
		if (f_bed) {
			VERTEX = mix(f_pre, VERTEX, 0.3);
			NORMAL = normalize(mix(f_pre_n, NORMAL, 0.3));
		}
		// the stalk's lower end on the main stem, 0.32 m under the stem top (world space, whatever turned the head)
		if (f_stalk && UV.y > 0.5) {
			vec3 sw = normalize(cross(vec3(0.0, 1.0, 0.0), CAMERA_POSITION_WORLD - f_o) + vec3(1e-4, 0.0, 0.0));
			VERTEX = inverse(f_m) * (vec3(0.0, -0.32, 0.0) + sw * UV.x * 0.0032);
		}
		v_fl = vec4(float(f_sp % 2) * 0.5, float(f_sp / 2) * 0.5, fl_dull(COLOR.rgb, f_sp),
			f_spent ? 4.0 : (f_bed ? 3.0 : (f_card ? 2.0 : (f_stalk ? 1.0 : 0.0))));
		v_top = (VIEW_MATRIX * vec4(normalize(f_m * NORMAL), 0.0)).xyz;
		v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		if (f_bed && f_el < bed_el.x) {   // no bed is seen from the side
			VERTEX = vec3(0.0);
		}
	}
}

void fragment() {
	if (mv_follow_focus.w < 0.0 && mv_leaf_cut(VERTEX, FRAGCOORD.xy, CAMERA_VISIBLE_LAYERS)) discard;
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.y)) discard;   // the follow camera's near fade (look.gdshaderinc)
	vec4 c = vec4(1.0);
	vec2 uv = (v_fl.xy + (clamp(UV, vec2(-1.06), vec2(1.06)) * 0.47 + 0.5) * 0.5) * vec2(0.5, 1.0);
	if (v_fl.w > 2.5) {
		uv = v_fl.xy + clamp(UV, vec2(0.0), vec2(1.0)) * 0.5;
	} else if (v_fl.w > 1.5) {
		uv = vec2(0.5 + v_fl.x * 0.5 + clamp(UV.x, 0.0, 1.0) * 0.25, v_fl.y + clamp(UV.y, 0.0, 1.0) * 0.5);
	}
	if (v_fl.w > 3.5) {
		// a spent head laid out flat: five petals with worn lips round a dark eye, no two alike, one of them often short;
		// dry at the edges, a rib down the middle, the halves a little apart in tone like a fold
		vec2 q = (UV - 0.5) * 2.1;
		float turn = atan(q.y, q.x + 1e-6) + 0.6283;
		float a = mod(turn, 1.2566) - 0.6283;
		float span = length(q);
		float own = fract(sin(floor(turn / 1.2566) * 12.9898 + v_mot.y * 437.0) * 4375.5);   // the petal's own number
		float tip = own < 0.22 ? 0.66 : 0.90 + 0.12 * own;
		float wide = 0.33 * pow(max(sin(3.1416 * clamp(span / (tip * 1.06) + 0.02, 0.0, 1.0)), 0.0), 0.6)
			* (1.0 + 0.10 * sin(span * 23.0 + own * 40.0));
		float sd = wide - span * sin(abs(a));
		float close_up = 1.0 - smoothstep(5.0, 14.0, length(VERTEX));
		float vein = 1.0 - smoothstep(0.006, 0.030, abs(a) * span);
		float ridge = smoothstep(0.2, 0.97, cos(26.0 * a + 3.0 * span + own * 6.0));
		float dry = smoothstep(0.55, 1.0, span / tip) + 0.8 * (1.0 - smoothstep(0.0, 0.07, sd));
		float heart = 1.0 - smoothstep(0.13, 0.24, span);
		c.rgb = (use_vertex_color ? COLOR.rgb : mv_linear_input(albedo.rgb)) * (a > 0.0 ? 1.0 : 0.88) * (0.86 + 0.22 * own);
		c.rgb *= 1.0 + close_up * (0.20 * vein - 0.16 * ridge) - 0.34 * clamp(dry, 0.0, 1.0) * mix(0.5, 1.0, close_up);
		c.rgb = mix(c.rgb, vec3(0.120, 0.078, 0.052) * (1.0 + 0.6 * ridge), heart * mix(0.5, 0.85, close_up));
		if (dot(v_top, VIEW) < 0.0) c.rgb *= 0.78;   // the hollow under it
		c.a = clamp(0.5 + sd / max(fwidth(sd), 1e-4), 0.0, 1.0);
		v_thin = 0.0;    // web flower-lands.js: the grey head is plain toon (look trans 0, rim 0): dark against
		v_gloss = -1.0;  // the light, not lit through
		uv = UV;
	} else if (v_fl.w > 0.5 && v_fl.w < 1.5) {
		c.rgb = mix(mv_linear_input(stalk_col), mv_linear_input(stalk_dull), v_fl.z) * (0.7 + 0.3 * (1.0 - abs(UV.x)));
		v_thin = 0.35 * (1.0 - v_fl.z);   // and its stalks plain toon as they dull
		v_gloss = -v_fl.z;
		uv = vec2(0.5);
	} else {
		vec4 a, m;
		if (v_fl.w > 2.5) {
			a = texture(bed_tex, uv);
			m = texture(bed_m, uv);
		} else {
			a = texture(heads_tex, uv);
			m = texture(heads_m, uv);
		}
		vec3 band = use_vertex_color ? COLOR.rgb : mv_linear_input(albedo.rgb);
		// the band colour over the whole petal (the painted lit rim read as a pale ring round every head), in light and
		// deep patches across the band with a little warm / cool drift, so a band is a field of flowers, not a plate
		c.rgb = mv_linear_input(a.rgb) * mix(vec3(1.0), band, min(1.0, m.r * 1.5));
		c.rgb *= mix(vec3(1.0), v_mot, m.r * (1.0 - v_fl.z));
		c.rgb = mix(c.rgb, vec3(mv_lum(c.rgb)) * vec3(1.0, 0.94, 0.82) * 0.85, v_fl.z * (1.0 - m.r));
		c.rgb = max(mix(vec3(mv_lum(c.rgb)), c.rgb, 1.0 + far_sat * v_far * m.r * (1.0 - v_fl.z)), vec3(0.0));
		c.a = a.a;
		if (v_fl.w > 2.5) {
			if (v_fl.x < 0.25 && v_fl.y > 0.25) {
				c.rgb *= mix(vec3(1.0), mv_linear_input(bed_gold), m.r);
			}
			c.rgb = max(mix(vec3(mv_lum(c.rgb)), c.rgb, 1.0 + bed_tone.y * m.r * (1.0 - v_fl.z)), vec3(0.0)) * bed_tone.x;
		}
		if (v_fl.w > 1.5) {
			c.a *= step(m.a, v_ao);
		} else {
			// a cup's outside is darker, but a buttercup's back is lacquered yellow too (it went olive under the grade)
			float yel = smoothstep(0.3, 0.6, (min(band.r, band.g) - band.b) / max(band.r, 1e-3)) * m.r;
			c.rgb *= v_ao * (dot(v_top, VIEW) < 0.0 ? mix(0.74, 0.95, yel) : 1.0);
		}
		v_thin = m.b;
		v_gloss = m.g * (1.0 - v_fl.z);
	}
	// painted wash: the toon look's faint warm / cool drift
	float wash = mv_fbm4(look_noise, v_wp.xz / 37.0) - 0.5;
	c.rgb *= vec3(1.0 + 0.05 * wash, 1.0, 1.0 - 0.05 * wash);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = uv * (v_fl.w > 3.5 ? vec2(256.0) : v_fl.w > 2.5 ? vec2(1024.0) : vec2(2048.0, 1024.0));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);   // the env fog with the web's near fade (look.gdshaderinc)
	ALBEDO = mv_surface_out(ALBEDO);
}
