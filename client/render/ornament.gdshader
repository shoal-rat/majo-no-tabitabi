// Opaque relief. One draw per visible site, independent of the number of
// boards, petals and fittings. UV.x selects a finish, UV.y its local phase.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

#include "res://render/country_rock.gdshaderinc"
#include "res://render/thatch.gdshaderinc"
#include "res://render/wall.gdshaderinc"
uniform float local_hour = 12.0;
uniform sampler2D sign_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;   // tools/look/gen-signs.py: 8 x 4 pictures
varying vec3 pigment;
varying vec3 world_pos;
varying float stone;
varying float lit_glass;
varying float steel;
varying vec3 wall_at;        // metres from the building's own foot
varying flat vec2 wall_up;   // its eave over that foot (< 0: a round tower), its own number 0..1
varying vec2 wall_light;     // share of the sky and of the sun, for light()
varying vec3 v_bent;         // the painted normal, for light(): see render/toon.gdshader

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = mv_wind.w;
	float kind = round(UV.x);
	// High bits mark fitted street hardware. Measure a single camera
	// distance per fitting so that the glass never loses its frame.
	float fixture = floor(kind / 32.0);
	if (fixture >= 2.0) kind -= fixture * 32.0;
	bool display = kind >= 32.0;
	if (display) kind -= 32.0;
	pigment = COLOR.rgb;
	world_pos = p;
	stone = step(6.5, kind) * (1.0 - step(7.5, kind));
	if (kind == 0.0) {                 // plain paint takes the brush too, in the piece's own metres: it may be carried about
		stone = 0.25;
		wall_at = VERTEX;
		wall_up = vec2(0.0);
	}
	lit_glass = 0.0;
	steel = 0.0;
	if (kind == 1.0) {
		// Sewn edge is fixed. The tabs, hems and studs share this function.
		float wave = sin(3.1 * t + p.y * 1.36 + p.x * 0.84) + 0.43 * sin(4.5 * t + p.y * 2.95 + p.z);
		VERTEX.z += UV.y * (0.32 + mv_wind.z * 0.34) * wave;
		VERTEX.x += UV.y * 0.44 * sin(1.7 * t + p.y);
		pigment *= 0.95 + 0.12 * wave;
	} else if (kind == 2.0) {
		lit_glass = (0.12 + 1.95 * mv_sky.x + 0.45 * mv_sky.y) * (0.95 + 0.05 * sin(t * 3.4 + p.x));
	} else if (kind == 3.0) {
		float drop = sin(t * 6.0 - UV.y * 27.0);
		pigment *= 0.79 + 0.2 * drop;
		lit_glass = (0.07 + 0.27 * smoothstep(0.52, 0.88, drop)) * (1.0 - 0.65 * mv_sky.x);
		steel = 0.72;
	} else if (kind == 4.0) {
		steel = 0.6;
	} else if (kind == 25.0) {
		// Enamel, with the same moving sky reflection as the shop glass.
		steel = 0.98;
		lit_glass = 0.076;
	} else if (kind == 26.0) {
		float wave = sin(4.6*t + p.y*7.0 + p.x*5.1) + 0.42*sin(6.7*t + p.z*4.25);
		VERTEX.z += UV.y * (0.32 + mv_wind.z*0.32) * wave;
		VERTEX.x += UV.y * 0.32 * sin(2.7*t + p.y*3.1);
		// Cloth falls onto the stump when the bottle tips onto its side.
		vec3 up = vec3(MODEL_MATRIX[0].y, MODEL_MATRIX[1].y, MODEL_MATRIX[2].y);
		float pivot = length(up.xz)*0.086;
		VERTEX += up * max(0.0, 0.006 - pivot - dot(up, VERTEX));
		pigment *= 0.95 + 0.11*wave;
	} else if (kind == 27.0) {
		// Capsule stalks grow straight out of a tilted cushion. Scale in
		// local space around their planted root, out of sight at 28 m.
		stone = -1.0;
		float dist = length(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
		float winter = mv_season_at(p.xz).x * mv_season.x;
		float growth = (1.0 - smoothstep(13.0, 27.0, dist)) * (1.0 - smoothstep(0.39, 0.86, winter));
		VERTEX.xz += mv_wind.xy * UV.y * UV.y * 0.013 * sin(t * 3.2 + p.x + 2.0 * p.z) * mv_wind.z;
		VERTEX *= growth;
		pigment = mix(pigment, MV_SNOW, winter * 0.79);
	} else if (kind == 24.0) {
		stone = -1.0; // the free-standing rose lattice, never a solid wall
	} else if (kind == 5.0 || kind == 19.0) {
		stone = -1.0;
		float winter = mv_season_at(p.xz).x * mv_season.x;
		pigment = mix(pigment, MV_SNOW, winter * 0.85);
		VERTEX.xz += mv_wind.xy * UV.y * 0.07 * sin(t * 2.2 + p.x + 2.0 * p.y) * mv_wind.z;
		if (kind == 19.0) {
			// A little transmitted light through the cup, gone after sunset.
			float backlit = max(0.0, -dot(normalize(mat3(MODEL_MATRIX) * NORMAL), mv_sun_dir));
			lit_glass = (0.026 + 0.078 * backlit) * (1.0 - mv_sky.x) * (1.0 - winter);
		}
	} else if (kind == 18.0) {
		// Only the enamel carries the house colour. Brass, timber and
		// the semi-circular light remain independent of the paint.
		float upper = clamp((VERTEX.y - 0.27) * 0.51, 0.0, 1.0);
		pigment *= INSTANCE_CUSTOM.rgb * (0.82 + 0.51 * upper);
		lit_glass = 0.026 + 0.064 * upper;
		steel = 0.21;
	} else if (kind == 17.0) {
		stone = 6.0;
		wall_up = vec2(step(0.99, UV.y) * step(UV.y, 1.01), 0.0);      // 1: what a warm spring has laid down (systems/regions/forms.gd basin)
	} else if (kind == 16.0) {
		float open = smoothstep(6.25, 6.45, local_hour) * (1.0 - smoothstep(20.25, 20.45, local_hour));
		VERTEX.y = mix(VERTEX.y, 2.51 + 0.022 * VERTEX.y, open);
	} else if (kind == 14.0 || kind == 15.0) {
		float angle = 6.2831853 * local_hour / (kind == 14.0 ? 1.0 : 12.0);
		mat2 turn = mat2(vec2(cos(angle), -sin(angle)), vec2(sin(angle), cos(angle)));
		VERTEX.xy = turn * VERTEX.xy;
		NORMAL.xy = turn * NORMAL.xy;
		steel = 0.5;
	} else if (kind == 10.0) {
		// One light per room. Neighbours finish the day at different times.
		float shift = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(3.1, 8.2)) + UV.y) * 173.23);
		float light_on = smoothstep(0.13, 0.46, mv_sky.x + mv_sky.y * 0.43 - 0.27 * shift)
			* smoothstep(0.16, 0.24, shift);
		pigment = mix(pigment, vec3(1.0, 0.54 + shift * 0.18, 0.19), light_on);
		lit_glass = light_on * (0.57 + shift * 0.58);
		steel = 0.75;                                   // a pane, see fragment()
	} else if (kind == 22.0 || kind == 30.0) {
		stone = kind == 22.0 ? 21.0 : 20.0;   // straw, dry stone (systems/regions/forms.gd)
	} else if (kind == 31.0) {
		lit_glass = mix(0.42, 0.12, mv_sky.x);   // a painted board under a roof: bright enough to be read
	} else if ((kind >= 11.0 && kind <= 13.0) || kind == 20.0) {
		stone = kind == 20.0 ? 7.0 : kind - 8.0;
		wall_at = p - MODEL_MATRIX[3].xyz;
		wall_up = vec2(UV.y * length(MODEL_MATRIX[1].xyz), mv_hash2(floor(MODEL_MATRIX[3].xz * 0.5)));
		if (UV.y > 899.0) wall_at.x = UV.y;             // an eight-sided wall: the metres round it (house_kit.gd AROUND)
	} else if (kind == 21.0 || kind == 23.0 || kind == 28.0 || kind == 29.0) {
		// the fittings of the City of Magic's houses (systems/world/house_kit.gd): tiles in the house's own pigment
		// with the height of their eave, bricks, dressed stone and joinery, printed signs
		stone = kind == 21.0 ? 8.0 : kind == 23.0 ? 9.0 : kind - 18.0;
		wall_at = p;
		wall_up = vec2(UV.y, mv_hash2(floor(COLOR.rg * 97.0)));
	} else if (kind == 9.0) {
		stone = UV.y < -0.5 ? 2.0 : 1.8;                // in its bark, or sawn
		wall_at = vec3(UV.y, COLOR.a * 2.0, 0.0);
	} else if (kind == 8.0) {
		// A single phase for the whole seed. Follow the breeze by day,
		// pulse in pockets under trees and over the pond at dusk.
		float phase = UV.y;
		float pulse = smoothstep(-0.37, 0.93, sin(t * 1.73 + phase));
		VERTEX.xz += vec2(0.61 * sin(t * 0.5 + phase), 0.58 * cos(t * 0.77 + phase * 2.1));
		VERTEX.y += 0.29 * sin(t * 1.12 + phase);
		lit_glass = 0.23 + (mv_sky.x + mv_sky.y * 0.42) * (0.74 + 4.52 * pulse);
		pigment = mix(pigment, vec3(0.73, 1.0, 0.34), mv_sky.x);
	} else if (kind == 6.0) {
		float turn = max(0.0, cos(UV.y - t * 1.23));
		lit_glass = (0.08 + 4.0 * pow(turn, 7.0)) * (0.2 + mv_sky.y + mv_sky.x);
	}
	if (display) {
		// Warmth comes from the shelf above. Every bay belongs to one
		// interior, even when another house has gone to bed.
		float dark = smoothstep(0.12, 0.86, mv_sky.x + 0.33 * mv_sky.y + 0.17 * mv_sky.z);
		float shift = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(0.86, 4.53))) * 156.24);
		float closed = (1.0 - smoothstep(5.0, 6.4, local_hour) + smoothstep(21.0, 23.7, local_hour))
			* smoothstep(0.07, 0.36, shift);
		float warm = dark * (1.0 - closed * 0.94);
		vec3 sunset = vec3(1.0, 0.71, 0.45);
		if (kind == 22.0) {
			float height = smoothstep(1.20, 2.34, VERTEX.y);
			pigment *= 0.32 + height * 0.71;
			float gold = 0.5 + 0.32 * height;
			pigment = mix(pigment, vec3(0.87, 0.394, 0.14) * gold, warm * 0.92);
			lit_glass = 0.032 + warm * 0.43;
			steel = 0.95;
		} else {
			vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
			float rim = smoothstep(-0.5, 0.68, n.y);
			pigment = mix(pigment, pigment * sunset, warm * 0.67);
			lit_glass += (0.028 + 0.29 * warm + 0.018 * dark) * (0.33 + rim * 0.89);
		}
	}
	if (fixture >= 2.0) {
		vec3 centre = vec3(0.0, -0.55, 0.64);
		vec3 extent = vec3(0.24, 0.45, 0.36);
		if (fixture == 3.0) {
			extent = vec3(1.40, 0.51, 0.67);
		} else if (fixture > 3.0) {
			extent = vec3(0.36, 0.75, 0.68);
		}
		vec3 lens = -MODELVIEW_MATRIX[3].xyz * mat3(MODELVIEW_MATRIX);
		float gap = length(max(abs(lens - centre) - extent, vec3(0.0)));
		stone = -2.0 - (1.0 - smoothstep(0.73, 1.18, gap));
	}
}

// Stone rubbed round by water, feet or hands: the broad brush in warm and cool, finer dabs when she stands close, a vein of
// quartz here and there. Marks on a grid would look sewn on. sinter 1: what a warm spring has laid down, wavy lips a thumb
// high with a soft shade under each, rust where it dries. Geometry carries the joint; px = metres per pixel.
vec3 rubbed_stone(vec3 p, vec3 n, float px, vec3 tint, float sinter) {
	vec2 x = vec2(p.x + p.z * 0.26, p.z - p.x * 0.26) + p.y * vec2(0.92, 0.53);
	vec4 b = texture(wall_tex, x / 2.7 + 0.13), f = texture(wall_tex, x.yx / 0.83 + 0.57);
	float close = 1.0 - smoothstep(0.004, 0.016, px);
	vec3 c = tint * mix(vec3(0.91, 0.945, 1.02), vec3(1.05, 1.0, 0.925), clamp(b.g + 0.5 * (f.g - 0.5) * close, 0.0, 1.0));
	c *= 1.0 + 0.30 * (b.r - 0.5) + 0.24 * (f.r - 0.5) * close;
	if (sinter > 0.5) {
		float side = 1.0 - smoothstep(0.80, 0.97, abs(n.y)), q = fract(p.y / 0.052 + 1.9 * (b.r - 0.5) + 0.7 * (f.g - 0.5));
		c *= 1.0 + side * (1.0 - smoothstep(0.010, 0.026, px)) * (0.20 * smoothstep(0.0, 0.34, q) * smoothstep(1.0, 0.58, q) - 0.12);
		c = mix(c, c * vec3(1.06, 0.86, 0.66), 0.55 * side * smoothstep(0.52, 0.74, b.g));
	} else {
		vec2 z = x * vec2(2.94, 4.77);
		float warp = sin(z.x * 2.71 + z.y * 0.09) + 0.37 * cos(z.y * 2.1 + z.x * 1.65), run = sin(z.y + z.x * 0.53 + 0.67 * warp);
		c *= 1.0 + 0.14 * (1.0 - smoothstep(0.012, 0.095, abs(run - 0.28))) * smoothstep(0.03, 1.09, warp + 0.49 * sin(z.x - 3.93 * run)) * (1.0 - smoothstep(0.014, 0.050, px));
	}
	return c * (1.0 - 0.11 * smoothstep(0.31, 1.0, mv_weather.y) * smoothstep(0.55, 0.98, n.y));
}

// Sawn wood. g: metres along the board and across it (systems/world/atelier_mesh.gd grain()): long pulls of lighter and darker
// wood, thin winding veins, the plane's lines when she stands close. px = metres per pixel.
vec3 timber(vec3 tint, vec2 g, vec3 at, float px) {
	vec4 broad = texture(wall_tex, (at.xz + at.y * vec2(0.9, 0.4)) / 5.7), pull = texture(wall_tex, g / vec2(8.0, 0.66) + 0.19), line = texture(wall_tex, g / vec2(2.8, 0.15) + 0.57);
	float board = step(0.99, g.x), close = board * (1.0 - smoothstep(0.002, 0.009, px));      // (a turned or bent piece has no long way)
	vec3 c = tint * mix(vec3(0.90, 0.97, 1.09), vec3(1.09, 1.015, 0.89), clamp(mix(0.5, pull.g, 0.62 * board) + 0.38 * (broad.g - 0.5), 0.0, 1.0));
	c *= 1.0 + 0.40 * (pull.r - 0.5) * board + 0.24 * (broad.r - 0.5) + 0.34 * (line.r - 0.5) * close;
	return c * (1.0 - 0.20 * board * (1.0 - smoothstep(0.03, 0.11, abs(fract(pull.a * 2.0) - 0.5))) * (1.0 - smoothstep(0.006, 0.022, px)));
}

void fragment() {
	// Even a swept camera can pass into an uncollided basket or garland.
	// Keep shadow and reflection views intact.
	if (PROJECTION_MATRIX[3][3] < 0.5 && (CAMERA_VISIBLE_LAYERS & MV_MIRROR_LAYERS) != 0u) {
		// Treat herbs, flowers and the thin trellis as foliage in the
		// main view. The camera can sit right inside a climbing rose.
		if (stone < -1.5 && mv_follow_focus.w != 0.0) {
			float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
			if (-stone - 2.0 > ign || mv_leaf_cut(VERTEX, FRAGCOORD.xy, CAMERA_VISIBLE_LAYERS)) discard;
		} else if (stone < -0.5 && mv_follow_focus.w != 0.0) {
			if (mv_leaf_cut(VERTEX, FRAGCOORD.xy, CAMERA_VISIBLE_LAYERS)
					|| mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.y)) discard;
		} else if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.z)) discard;
	} else if (mv_drowned(world_pos.y, CAMERA_VISIBLE_LAYERS)) discard;
	// sills, bands and buttresses on a hollow house: nothing of them from inside
	if (!FRONT_FACING && wall_up.x > 0.5 && wall_up.x < 1.5 && (abs(stone - 10.0) < 0.1 || abs(stone - 5.0) < 0.1)) discard;
	ALBEDO = pigment;
	v_bent = normalize(NORMAL);
	wall_light = vec2(1.0);
	if (stone > 20.5) {
		ALBEDO = mv_thatch(world_pos, normalize(mat3(INV_VIEW_MATRIX) * NORMAL), pigment, 2.0 * length(VERTEX) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y));
	} else if (stone > 19.5) {
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		ALBEDO = mv_drystone(world_pos, n, pigment, 2.0 * length(VERTEX) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y));
		v_bent = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
#ifdef PAINTED_DEPTH
		NORMAL = v_bent;
#endif
	} else if (stone > 7.5) {
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		vec2 run = normalize(vec2(n.z, -n.x) + vec2(1e-5)), p = vec2(dot(wall_at.xz, run), wall_at.y);
		float px = 2.0 * length(VERTEX) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		if (stone > 10.5) {
			// a picture of the sheet; from 32 on a climbing plant (its cover in red), 36 a stack of firewood, 37 field
			// stones (red: their height over the ground)
			float cell = floor(pigment.b * 64.0 + 0.5);
			if (cell > 36.5) {
				ALBEDO = mv_rubble(p, pigment.r * 2.0, px);
				wall_light = mv_wall_light(pigment.r * 2.0, 99.0);
			} else if (cell > 35.5) {
				ALBEDO = mv_logs(p, px);
			} else if (cell > 31.5) {
				vec4 b = texture(wall_tex, p / 4.3 + 0.17), b2 = texture(wall_tex, p / 1.9 + 0.61);
				float m = pigment.r * 1.6 - 0.6 + 0.9 * (b.g - 0.5) + 0.7 * (b2.g - 0.5);
				vec4 lf = mv_leaves(p, m, int(cell) - 32, px, vec4(b2.r, b.g, b2.g, b.r), true);
				if (lf.a < 0.5) discard;
				ALBEDO = lf.rgb;
				wall_light = vec2(0.62 + 0.38 * smoothstep(0.0, 0.7, m), 1.0);
			} else ALBEDO = mv_colour_sample(texture(sign_tex, (vec2(mod(cell, 8.0), floor(cell / 8.0)) + clamp(pigment.rg, 0.01, 0.99)) / vec2(8.0, 4.0))).rgb;
		} else if (stone > 9.5) {
			// a broad brush for the large tones, the plane's or the chisel's strokes when she stands close
			vec4 b = texture(wall_tex, p / 3.1 + 0.27), fine = texture(wall_tex, p.yx * vec2(0.45, 1.7) + 0.63);
			ALBEDO *= (1.0 + 0.34 * (b.r - 0.5) + 0.36 * (fine.r - 0.5) * (1.0 - smoothstep(0.006, 0.030, px)))
				* mix(vec3(0.93, 0.98, 1.08), vec3(1.07, 1.01, 0.90), b.g) * (1.0 - 0.22 * b.b * (1.0 - abs(n.y)));
		} else if (stone > 8.5) {
			ALBEDO = mv_brick(p, pigment, px) * (0.82 + 0.36 * texture(wall_tex, p / 3.1).r);
		} else {
			float high = wall_at.y - wall_up.x;
			ALBEDO = mv_tiles(pigment, vec2(p.x, high / max(length(n.xz), 0.25)), clamp(high / 3.0, 0.0, 1.0), 9.0, wall_up.y, 1.0, 1.0, px);
		}
	} else if (stone > 6.5 || (stone > 2.5 && stone < 5.5)) {
		// plaster, dressed stone, paving and tiles by the hand that paints every wall (render/wall.gdshaderinc)
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		vec2 run = normalize(vec2(n.z, -n.x) + vec2(1e-5));
		float px = 2.0 * length(VERTEX) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		bool round_ = wall_up.x < -0.5;
		float along = (round_ ? atan(wall_at.x, wall_at.z) * 4.2 : wall_up.x < 899.0 ? dot(wall_at.xz, run) : wall_at.x) + wall_up.y * 41.0;
		if (stone > 6.5) {
			float bare = 0.0, age = fract(wall_up.y * 7.3);
			ALBEDO = mv_plaster(mv_wash(pigment, int(wall_up.y * 7.99)), vec2(along, wall_at.y), wall_at.y, wall_up.x - wall_at.y, 6.5, mix(0.25, 1.1, age * age), px, bare);
			wall_light = mv_wall_light(wall_at.y, wall_up.x - wall_at.y);
		} else if (stone > 4.5) {
			if (n.y > 0.9) {
				ALBEDO = mv_paving(pigment, world_pos.xz, 3.0, px);
			} else {
				ALBEDO = mv_ashlar(pigment, vec2(along, wall_at.y), wall_at.y, texture(wall_tex, vec2(along, wall_at.y) / 5.3 + 0.41), px);
				wall_light = mv_wall_light(wall_at.y, 99.0);
			}
		} else if (stone > 3.5) {
			float high = wall_at.y - abs(wall_up.x), rise = round_ ? 7.0 : 3.7;
			ALBEDO = mv_tiles(mv_kiln(pigment, wall_up.y, false), vec2(round_ ? along : dot(wall_at.xz, run), high / max(length(n.xz), 0.25)), clamp(high / rise, 0.0, 1.0), 9.0, wall_up.y, 1.0, smoothstep(0.62, 0.40, n.y), px);
		} else {
			ALBEDO = mv_paving(pigment, world_pos.xz, 3.0, px);
		}
	} else if (stone > 5.5) {
		ALBEDO = rubbed_stone(world_pos, normalize(mat3(INV_VIEW_MATRIX) * NORMAL), 2.0 * length(VERTEX) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y), pigment, wall_up.x);
	} else if (stone > 1.5 && stone < 1.9) {
		ALBEDO = timber(pigment, wall_at.xy, world_pos, 2.0 * length(VERTEX) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y));
	} else if (stone > 1.5) {
		float run = world_pos.x - world_pos.z;
		float bark = 1.4 * world_pos.y + 0.71 * (world_pos.x + world_pos.z);
		float groove = 16.0 * bark + 0.74 * sin(run * 2.1 + bark) + 0.34 * sin(run * 3.7);
		float split = smoothstep(0.43, 0.81, sin(groove) * sin(0.57 * groove + 0.38 * run));
		ALBEDO *= mix(1.0, 0.63 + 0.21 * sin(0.37 * groove) - 0.26 * split, 1.0 - smoothstep(10.0, 32.0, length(VERTEX)));
	} else if (stone > 0.2 && stone < 0.3) {
		float px = 2.0 * length(VERTEX) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		vec4 b = texture(wall_tex, vec2(wall_at.x + 0.71 * wall_at.z, wall_at.y + 0.33 * wall_at.z) / 1.9 + 0.27);
		ALBEDO *= (1.0 + 0.30 * (b.r - 0.5) * (1.0 - smoothstep(0.03, 0.10, px))) * mix(vec3(0.95, 0.985, 1.06), vec3(1.05, 1.01, 0.92), b.g);
	} else if (stone > 0.5) {
		ALBEDO = country_rock(world_pos, normalize(mat3(INV_VIEW_MATRIX) * NORMAL), length(VERTEX), pigment);
	}
	// The arch and gallery put their metalwork in permanent shadow.
	// Keep a broad band of sky on the convex edges, a dark reflected
	// floor underneath and a narrow highlight along the rubbed lip.
	// Fade the narrow bands before they are smaller than a pixel.
	if (steel > 0.57 && steel < 0.63) {
		vec3 r = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, normalize(NORMAL));
		float eye = 1.0 - smoothstep(5.5, 23.0, length(VERTEX));
		float sky = smoothstep(-0.15, 0.53, r.y);
		float edge = 1.0 - smoothstep(0.055, 0.175, abs(r.y - 0.58 - 0.19 * r.x));
		float rim = 1.0 - smoothstep(0.02, 0.15, abs(r.y + 0.62));
		ALBEDO *= mix(1.0, 0.51 + 0.84 * sky + 0.46 * rim, eye);
		ALBEDO += vec3(0.78, 0.63, 0.38) * edge * eye;
	}
	if (steel > 0.90) {
		// The moving reflection is confined to the glass behind the goods.
		vec3 r = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, normalize(NORMAL));
		float sky = smoothstep(-0.31, 0.65, r.y);
		float d = abs(r.y - 0.19 + 0.62 * r.x + 0.37 * r.z);
		if (steel > 0.97) {
			float rim = pow(1.0 - abs(dot(VIEW, normalize(NORMAL))), 2.4);
			float glint = 1.0 - smoothstep(0.012, 0.084, abs(r.y - 0.22 - 0.38*r.z));
			ALBEDO *= 0.73 + 0.46*sky;
			ALBEDO += vec3(0.62, 0.87, 0.97) * (0.48*rim + 0.5*glint);
		}
		float drift = 1.0 - smoothstep(0.04, 0.29, d);
		float feather = 1.0 - smoothstep(0.01, 0.037, abs(d - 0.144));
		float light = (1.0 - 0.85 * mv_sky.x) * (1.0 - smoothstep(9.0, 39.0, length(VERTEX)));
		ALBEDO += vec3(0.516, 0.755, 0.883) * light * (0.13 * sky + 0.052 * drift + 0.062 * feather);
	}
	EMISSION = pigment * lit_glass;
	if (steel > 0.74 && steel < 0.76) {                  // the pane of a dormer or a fanlight
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL), r = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, normalize(NORMAL));
		float side = dot(world_pos.xz, normalize(vec2(n.z, -n.x) + vec2(1e-5)));
		float fold = 0.5 + 0.5 * sin(side * 47.0 + sin(world_pos.y * 2.1)), cloth = smoothstep(0.35, 0.55, abs(sin(side * 2.9 + 1.3)));
		vec3 mirror = mix(mv_hemi_gnd * vec3(0.20, 0.22, 0.28), mix(mv_hor, mv_zen, smoothstep(0.0, 0.7, r.y)) * 0.8, smoothstep(-0.05, 0.45, r.y + 0.08 * sin(side * 6.0)));
		float fres = 0.12 + 0.88 * pow(1.0 - abs(dot(VIEW, normalize(NORMAL))), 4.0);
		vec3 warm = mix(vec3(1.10, 0.52, 0.16), vec3(0.90, 0.40, 0.13) * (0.70 + 0.45 * fold), cloth);
		ALBEDO = vec3(0.012, 0.013, 0.016) + 0.10 * cloth * vec3(0.72, 0.62, 0.50) * (0.6 + 0.4 * fold) * (1.0 - lit_glass);
		EMISSION = warm * lit_glass * 1.35 + mix(vec3(mv_lum(mirror)), mirror, 0.6) * mix(0.17, 0.80, fres) * (1.0 - 0.80 * mv_sky.x);
	}
	ROUGHNESS = 0.83;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, EMISSION);
	FOG = vec4(0.0);
	EMISSION = vec3(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float front = dot(v_bent, LIGHT);
		float key = smoothstep(-0.15, 0.18, front);
		float band = 0.09 + 0.42 * key + 0.49 * smoothstep(0.36, 0.95, front);
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * v_bent);
		DIFFUSE_LIGHT += (mv_ambient_at(n, key * ATTENUATION, 0.95, world_pos, INV_VIEW_MATRIX[3].xyz) * wall_light.x + LIGHT_COLOR * band * ATTENUATION * wall_light.y) / PI;
		float hl = smoothstep(0.925, 0.993, max(0.0, dot(v_bent, normalize(VIEW + LIGHT))));
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * steel * hl / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(0.0, dot(v_bent, LIGHT)) / PI;
	}
}
