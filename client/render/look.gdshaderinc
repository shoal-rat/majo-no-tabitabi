// Shared look code for every lit client shader (render/*.gdshader). Port of the web edition's lighting hook
// (web src/render/veilhook.js mvSun + the ambient block, src/render/atmo.js palette rows) — see docs/systems/look.md.
//
// The globals below are declared in project.godot [shader_globals] and written every frame by systems/sky/sky.gd.
// Units follow the web: mv_sun_col is the sun's colour x intensity (three's directLight.color), the hemisphere rows
// are already multiplied by the hemisphere intensity. The DirectionalLight3D (the key) carries the same colour with
// energy = intensity / PI, so LIGHT_COLOR in light() equals three's directLight.color.

#include "res://render/colour_space.gdshaderinc"

global uniform vec3 mv_sun_dir;      // direction TO the sun disc (world, unit): sky, glints, cloud-shadow projection
global uniform vec3 mv_sun_col;      // sun colour x intensity at the camera (0 at night)
global uniform vec3 mv_hemi_sky;     // sky side of the ambient hemisphere (x hemisphere intensity)
global uniform vec3 mv_hemi_gnd;     // ground side
global uniform vec3 mv_shadow_tint;  // ambient multiplier where the sun does not reach (coloured shadows)
global uniform vec3 mv_bounce;       // light the sunlit ground throws back up (x sun colour)
global uniform vec4 mv_light;        // x hemi intensity, y sun availability, z dusk rim boost, w cloud transmission
global uniform vec4 mv_sky;          // x night 0..1, y dusk 0..1 (warm low sun), z overcast 0..1, w eclipse cover 0..1
global uniform vec3 mv_fog_col;      // the camera's air colour (fog / haze)
global uniform vec4 mv_fog;          // xyz direction to the key (sun / Moon), w the air's density (1/m): systems/sky env fog
global uniform float mv_fog_clip;    // the water mirror's clip fog height (m): systems/water/mirror.gd level - CLIP_FOG_DEPTH
global uniform vec4 mv_paint;        // r19 clear painted air: x strength 0..1, yzw the sky's horizon colour (linear): systems/sky
global uniform vec3 mv_zen;          // the dome's colour overhead and at the skyline (linear), what the far air fades to
global uniform vec3 mv_hor;
global uniform vec4 mv_cloud;        // x cover threshold, y cloud base (m), z shadow strength, w cloud shadows on (0/1)
global uniform vec4 mv_cloud_flow;   // lower deck xz offset, upper deck xz offset (m)
global uniform vec4 mv_cloud_pocket; // the City of Magic's dry pocket: centre xz, moisture loss, width scale (web)
global uniform vec4 mv_map_dry_a;    // round 20 (systems/world/landforms.gd): no fair-weather cumulus over the Frostwatch's snow
global uniform vec4 mv_map_dry_b;    //   and the Pillar Bay's cool water: centre xz, radius (m), moisture loss
// The sun-column survey under the deck (systems/weather: cloud_column.gdshader, web mvCloudSunMap / mvCloudSunBox):
// rgba = broad, near transmittance, broad, near rim; box = corner x, z (m), 1 / span, ready. The survey's own pass
// defines MV_NO_CLOUD_SUN (it draws into this map).
#ifndef MV_NO_CLOUD_SUN
global uniform sampler2D mv_cloud_sun_map : filter_linear, repeat_disable;
global uniform vec4 mv_cloud_sun_box;
#endif
global uniform vec4 mv_weather;      // x rain rings on water (at the camera, 0..1), y wet ground 0..1 (systems/weather)
global uniform vec4 mv_wind;         // x,y wind direction (world xz, unit), z strength (0..2), w gust phase (s)
global uniform vec4 mv_look;         // x outline px at 900 lines, y outline fade depth (m), z viewport height, w time
global uniform vec4 mv_moon;         // xyz direction to the Moon (its night path; by the sun in the eclipse), w the eclipse's cover of the sun disc 0..1
// Story seasons (systems/look/seasons.gd): the land round a chapter's home ground follows the story season.
global uniform vec4 mv_season;       // x winter 0..1, y autumn 0..1 (both fade), z snowfall 0..1, w roof code base (m)
global uniform vec4 mv_season_rect;  // the season map's world rect: x0, z0, 1 / width, 1 / depth (m)
#ifndef MV_NO_LAND_MAPS
global uniform sampler2D mv_season_map;  // r zone weight (ragged soft edge), g fallen-leaf litter, b roof underside code
#endif

// The follow camera's near fade (systems/camera/camera.gd _near): x on 0/1 (off for trailer rigs, cinematics and the
// free camera), y flora reach, z world-solid reach, w the cast's reach (m).
global uniform vec4 mv_near;

// True where a fragment this close to the follow camera is cut: an ordered dither (interleaved gradient noise on the
// pixel), so it costs no blending and no extra pass. Gone under 35 % of the reach, thinning out up to the reach. Things
// with no collider (tree crowns, foliage cards, small props, a passer-by) never fill the lens. Call from fragment()
// with VERTEX (view space): `if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.y)) discard;`
bool mv_near_cut(vec3 view_pos, vec2 frag, float reach) {
	if (mv_near.x < 0.5) return false;
	float d = length(view_pos);
	if (d >= reach) return false;
	float ign = fract(52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715))));
	return smoothstep(reach * 0.35, reach, d) <= ign;
}

#define MV_FILL_LIT 0.045
#define MV_FILL_SHADE 0.11

float mv_lum(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

// How much the night Moon is out, 0..1: night x above the horizon, none in an eclipse (systems/sky moon_k).
float mv_moon_k() { return mv_sky.x * smoothstep(-0.02, 0.10, mv_moon.y) * (1.0 - step(0.0005, mv_moon.w)); }

// four tileable gradient-noise octaves in one fetch (render/tex/noise4.png, the web's noise.js)
float mv_fbm4(sampler2D n, vec2 uv) { return dot(texture(n, uv), vec4(0.5, 0.25, 0.125, 0.0625)) * 1.0666667; }

// The cloud deck's coarse moisture over a world point (web cloud-field.js mvCloudMacroFiltered, with the dry pocket
// over the City of Magic): the same field the sky's clouds are built on, so the shadows drift under the clouds.
// Round 20's dry holes: no thermals rise off snow or cool water, so the fair-weather deck opens over them (a wet front,
// which closes the city's pocket, closes them too)
float mv_map_dry_cut(vec4 d, vec2 xz, float large, float small) {
	if (d.w <= 0.001) return 0.0;
	float e = length(xz - d.xy) / d.z + (small - 0.5) * 0.6 + (large - 0.5) * 0.4;
	return d.w * (1.0 - smoothstep(0.55, 1.15, e));
}
float mv_cloud_pocket_cut(vec2 xz, float large, float small) {
	float wet_close = clamp(mv_cloud_pocket.z * 4.5, 0.0, 1.0);
	float map_cut = wet_close * (mv_map_dry_cut(mv_map_dry_a, xz, large, small) + mv_map_dry_cut(mv_map_dry_b, xz, large, small));
	vec2 plateau = (xz - mv_cloud_pocket.xy) * vec2(1.0 / 146.0, 1.0 / 111.0) * mv_cloud_pocket.w;
	if (mv_cloud_pocket.z <= 0.001 || abs(plateau.x) >= 1.6 || abs(plateau.y) >= 1.6) return map_cut;
	float edge = length(plateau) + (small - 0.5) * 0.85 + (large - 0.5) * 0.55;
	return map_cut + mv_cloud_pocket.z * (1.0 - smoothstep(0.20, 1.26, edge));
}
float mv_cloud_macro(sampler2D n, vec2 xz) {
	float large = mv_fbm4(n, (xz + mv_cloud_flow.xy) / 1800.0);
	float small = mv_fbm4(n, (xz + mv_cloud_flow.zw) * (3.7 / 1800.0) + 0.13);
	return 0.72 * large + 0.38 * small - mv_cloud_pocket_cut(xz, large, small);
}
// the same at an explicit mip (loops, broad surroundings)
float mv_cloud_macro_lod(sampler2D n, vec2 xz, float lod) {
	const vec4 W = vec4(0.5, 0.25, 0.125, 0.0625) * 1.0666667;
	float large = dot(textureLod(n, (xz + mv_cloud_flow.xy) / 1800.0, lod), W);
	float small = dot(textureLod(n, (xz + mv_cloud_flow.zw) * (3.7 / 1800.0) + 0.13, lod), W);
	return 0.72 * large + 0.38 * small - mv_cloud_pocket_cut(xz, large, small);
}

// The two weather maps can travel independently for hours. Interpolating
// their full displacement across a 66 m cloud stretches a single billow by
// kilometres on an old save. Keep the base translation and smoothly limit
// the differential drift to one deck thickness, with no phase reset.
vec2 mv_cloud_advect(vec2 xz, float h) {
	vec2 delta = mv_cloud_flow.zw - mv_cloud_flow.xy;
	float gain = inversesqrt(1.0 + dot(delta, delta) / (66.0 * 66.0));
	return (xz + mv_cloud_flow.xy) + delta * (gain * h * (0.5 + 0.5 * h));
}

// Radial intervals for the sky and its foreground composite. Each pixel
// clips the same set of spherical shells to the deck and visible depth.
// A change in the exit point only changes the final segment. Moving every
// sample with the exit point draws stripes on almost horizontal rays.
vec2 mv_cloud_shells(int steps, float lo) {
	float count = clamp(float(steps) * 6.5, 24.0, 64.0);
	float k = log2(1.0 + 3200.0 / 88.0) / count;
	float first = floor(log2(1.0 + lo / 88.0) / k);
	return vec2(88.0 * exp2((first + 1.0) * k), exp2(k));
}

// Share optical depth across the half-resolution sky / full-resolution
// foreground boundary. The two transmissions multiply to the original.
vec4 mv_cloud_share(vec4 c, float weight) {
	if (weight >= 1.0 || c.a < 1e-5) return c;
	float opacity = 1.0 - pow(max(1.0 - c.a, 1e-5), weight);
	return c * (opacity / c.a);
}

// The sky dome's horizon haze at a view elevation (sin): the far air thickens into the land's fog colour, a thinner band
// on a clear day (r18). render/sky.gdshader lays it over its clouds; the deck over the world (cloud_veil) over its own.
float mv_horizon_haze(float el) {
	return exp(-max(el, 0.0) * 16.0) * (0.45 - 0.2 * (1.0 - mv_sky.z) * (1.0 - mv_sky.x)) * smoothstep(-0.05, 0.01, el);
}

// Direct-sun transmission through the cloud deck at a world point (1 = clear). By day the sun-column survey under the
// deck (systems/weather cloud_column.gdshader, web cloud-shafts.js mvCloudSunAt): the same 3D billows the sky draws
// and the beams read, so a cloud's shadow on the land lines up with its gap and its beam. Without the survey (no
// weather system, sun under 1.4 deg) and by night along the Moon while it is out (the moonlight's only shadow: it draws
// no shadow map, systems/sky), the coarse moisture field.
float mv_cloud_shadow(sampler2D n, vec3 wp) {
	if (mv_cloud.w < 0.5) return 1.0;
	vec3 L = mv_sun_dir;
#ifndef MV_NO_CLOUD_SUN
	if (mv_cloud_sun_box.w > 0.5 && L.y >= 0.025) {
		float top = mv_cloud.y + 66.0;
		if (wp.y >= top) return 1.0;
		vec2 uv = (wp.xz + L.xz * ((mv_cloud.y - wp.y) / max(0.055, L.y)) - mv_cloud_sun_box.xy) * mv_cloud_sun_box.z;
		vec2 e = min(uv, 1.0 - uv);
		float k = smoothstep(0.0, 0.05, min(e.x, e.y)) * (1.0 - smoothstep(mv_cloud.y, top, wp.y));
		if (k <= 0.0) return 1.0;
		// the camera's neighbourhood (the centre quarter) at four times the resolution (g), the rest broad (r)
		vec2 nuv = (uv - 0.5) * 4.0 + 0.5;
		vec2 b = min(nuv, 1.0 - nuv);
		float near_k = smoothstep(0.015, 0.12, min(b.x, b.y));
		float col = near_k >= 0.999 ? textureLod(mv_cloud_sun_map, nuv, 0.0).g
			: mix(textureLod(mv_cloud_sun_map, uv, 0.0).r, near_k > 0.001 ? textureLod(mv_cloud_sun_map, nuv, 0.0).g : 0.0, near_k);
		// a firmer edge than the raw optical depth: drifting shadows read as shapes on the land, not a dimmer day
		return 1.0 - mv_cloud.z * k * (1.0 - smoothstep(0.12, 0.82, col));
	}
#endif
	if (L.y < 0.02) {
		if (mv_moon_k() < 0.001) return 1.0;
		L = mv_moon.xyz;
	}
	float h = mv_cloud.y + 26.0 - wp.y;
	vec2 at = wp.xz + L.xz / max(L.y, 0.15) * max(h, 0.0);
	float m = mv_cloud_macro(n, at);
	// web: shadow strength 0.6, soft edge cover -0.12 .. +0.24 around the threshold
	float d = smoothstep(-0.12, 0.24, m - mv_cloud.x);
	return 1.0 - mv_cloud.z * d;
}

// Ambient irradiance of the web hook: sky / ground hemisphere + scattered sunlight in the shade + coloured shadow +
// warm bounce from below. lit = how much direct sun reaches the fragment (cel band x shadow).
// The scattered sunlight and the bounce are the web's mvSunLocal: the sun palette colour (0xfff5eb, linear) x the
// land's daylight, not x the sun's intensity, and they stay by night (web 2.1's land is always the sunlit Veil column).
const vec3 MV_SUN_TINT = vec3(1.0, 0.9131, 0.8308);
vec3 mv_ambient(vec3 nw, float lit, float tint_k) {
	float w = 0.5 * nw.y + 0.5;
	vec3 amb = mix(mv_hemi_gnd, mv_hemi_sky, w);
	amb += MV_SUN_TINT * (MV_FILL_LIT + MV_FILL_SHADE * (1.0 - lit)) * mv_light.x;
	amb *= mix(vec3(1.0), mv_shadow_tint, (1.0 - lit * mv_light.y) * tint_k);
	float down = clamp(0.55 - 0.5 * nw.y, 0.0, 1.0);
	amb += MV_SUN_TINT * mv_bounce * down * down * (0.18 + 0.55 * mv_light.w) * mv_light.x;
	return amb;
}

// ---- the lands (docs/systems/lands.md; data/map/lands.json, systems/world/lands.gd) ----
// mv_land, one layer per question, blended over ~70 m between lands, colours stored as square roots:
// 0 land, neighbour, share, blade height / 2 · 1 ground, level of its second tone · 2 second tone, level of its bare earth
// · 3 rock, stones · 4 blade tips, swell (0 a hollow .. 1 a crown) · 5 density / 2, droop / 2, dry stalks, clover · 6 flower a,
// level of its drifts · 7 flower b. A level is what the noise below has to reach.
global uniform sampler2DArray mv_land : filter_linear, repeat_disable;

// where to read it for the ground at p: a little to the side by the terrain noise (g1 = noise at p / 270 + 0.31 .g,
// g2 = at p / 57 + 0.77 .b), so a border runs in tongues
vec2 mv_land_uv(vec2 p, float g1, float g2) {
	return (p + vec2(g1 - 0.42, g2 - 0.5) * vec2(46.0, 26.0) + 2560.0) / 5120.0;
}
const vec2 MV_HOME = vec2(0.916, 0.508);   // the home meadow: what a chapter's season (mv_season) is painted over
// The lie of the grass: the long strokes a field is painted in, laid down by the prevailing wind, four times as long as
// wide, swaying to either side of it by some 20 deg. .r swaths of 150 x 37 m, .b of 85 x 21 m, .a of 70 x 17 m.
const vec2 MV_LEE = vec2(0.83, 0.56);
vec2 mv_laid(vec2 p, vec2 size) {
	p += 26.0 * vec2(sin(p.y / 67.0 + 1.3), sin(p.x / 73.0));
	return vec2(dot(p, MV_LEE), dot(p, vec2(-MV_LEE.y, MV_LEE.x))) / size;
}
vec4 mv_lie(sampler2D noise, vec2 p) {
	return textureLod(noise, mv_laid(p, vec2(620.0, 155.0)) + 0.13, 0.0);
}
// The ground's own colour, shared by the terrain and the roots of its blades: the land's two tones in swaths (the second
// where the land swells), then value: sun-dried crowns over cooler, deeper hollows. a, b = layers 1, 2; lie = mv_lie;
// n3 = noise at p / 9.1 .r, n4 = at p / 23 + 0.45 .g.
vec3 mv_meadow(vec4 a, vec4 b, float swell, vec4 lie, float g1, float n3, float n4) {
	vec3 c = mix(a.rgb, b.rgb, smoothstep(a.a - 0.05, a.a + 0.09, 0.36 * g1 + 0.4 * lie.r + 0.24 * swell + 0.04 * (n4 - 0.42)));
	c *= c;
	float v = clamp(0.47 + 1.15 * (swell - 0.5) + 0.5 * (lie.b - 0.5) + 0.3 * (g1 - 0.42) + 0.16 * (n4 - 0.42), 0.0, 1.0);
	c *= mix(vec3(0.46, 0.66, 0.84), vec3(1.2, 1.1, 0.88), v) * (0.94 + 0.08 * n3 + 0.05 * n4);
	return c * mix(vec3(1.0), vec3(0.84, 0.926, 1.16), mv_sky.z);
}
// Bare earth showing through, in patches of 3-12 m with a ragged rim: level = layer 2 a.
float mv_bald(float level, float g2, float n3, float n4) {
	return smoothstep(level - 0.03, level + 0.05, 0.38 * g2 + 0.34 * n4 + 0.28 * n3);
}
// How high the sea's sand reaches (m), in tongues between the turf's.
float mv_sand(float g2, float n3, float n4) {
	return clamp(0.5 + 3.0 * g2 + 1.9 * (n3 - 0.5) + 1.2 * (n4 - 0.42), 0.8, 3.6);
}
// The same field from afar: its blades' tips (tip = layer 4) over the ground colour c, deep in the hollows, pale on the
// crowns. The terrain turns to it from 8 m on, the blades with it.
vec3 mv_meadow_far(vec3 c, vec3 tip, float swell, vec4 lie, float n4) {
	float k = smoothstep(0.24, 0.76, swell + 0.5 * (lie.b - 0.5) + 0.12 * (n4 - 0.42));
	vec3 t = tip * tip * mix(vec3(0.5, 0.68, 0.84), vec3(1.12, 1.06, 0.9), k);
	return mix(c, t * mix(1.0, 0.85, mv_sky.z), 0.22 + 0.26 * k + 0.1 * smoothstep(0.55, 0.8, lie.a));
}
// Petals seen over green, k of them: a plain blend of two opposite hues would turn brown between them.
vec3 mv_petals(vec3 c, vec3 petal, float k) {
	vec3 m = mix(c, petal, k);
	return max(mix(vec3(mv_lum(m)), m, 1.0 + 1.6 * k * (1.0 - k)), vec3(0.0));
}
// The tussocks of a sward, 0.5-2 m across, deep ones among light ones: the dabs one sees from the path and the broom.
vec3 mv_tussock(float k) {
	return mix(vec3(0.66, 0.8, 0.9), vec3(1.12, 1.06, 0.92), smoothstep(0.12, 0.88, k));
}
// The flower drifts: bands of 8 x 20 to 30 x 80 m where one flower of the land stands thick, thinning out toward their
// rim (systems/world/lands.gd drift() is the same field for the planter). level = layer 6 a. x = how far inside a drift,
// y = which of the land's two flowers.
vec2 mv_drift(sampler2D noise, vec2 p, float level, float g1) {
	vec4 n = textureLod(noise, mv_laid(p, vec2(215.0, 86.0)) + 0.2, 0.0);
	return vec2(smoothstep(level - 0.01, level + 0.14, 0.6 * n.b + 0.4 * n.r), step(0.42, g1));
}
// The wind on the grass: crests ~40 m apart run over the field with the wind, ragged, in gusts that come and go.
// 0..1; the blades bend and turn their pale side up in it, the far ground takes the same light.
float mv_wind_wave(sampler2D noise, vec2 p) {
	float along = dot(p, mv_wind.xy), across = dot(p, vec2(-mv_wind.y, mv_wind.x));
	vec4 n = textureLod(noise, vec2(along - TIME * 5.0, across * 0.6) / 260.0 + 0.4, 0.0);
	float w = sin((along - TIME * 9.0) / 40.0 * TAU + 5.0 * (n.r - 0.5) + across * 0.016);
	return smoothstep(0.1, 0.95, w) * smoothstep(0.24, 0.7, n.g) * clamp(mv_wind.z * 0.55 + 0.3, 0.0, 1.2);
}

// Same coarse pigment beneath distant blades and close fern clumps. The
// underlying soil shows through separately at breaks in the forest floor.
vec3 mv_woodland(vec3 c, float wood) {
	vec3 moss = c * vec3(0.68, 0.81, 0.95) + vec3(0.016, 0.021, 0.027);
	return mix(c, moss, wood);
}

// The baked flora's albedo (web src/world/flora/material.js FRAG_MAP). col = the part's colour (vertex colour x its
// instance colour: the tint c0 on tinted parts, the land multiplier c1 on the others), col2 = the second colour where
// the atlas' tint mask is off. mode 1: the painted foliage atlas, linear data (R shade, G tint mask, B glow, A cover):
// the tint and the shade come from the instance, never the texel's own hue; painted = the broadleaf crowns' pigment
// (web canopyBrush.js canopyPigment: cool, lighter shade -> warm lit leaves). mode 2: a map whose luma lights the part
// (the birch bark). mode 0: a colour map (source_color) times the colour.
vec3 mv_canopy_pigment(float p) {
	float warm = smoothstep(0.37, 0.86, p);
	// A single mass of cool shade stepping up to a warm outer tier on both the
	// solid crown and the far cards, with a narrow third plane for sunlit leaf tips.
	float plane = smoothstep(0.34, 0.55, p);
	float top = smoothstep(0.68, 0.84, p);
	return mix(vec3(0.78, 0.995, 1.49), vec3(1.235, 1.095, 0.842), warm)
		* (0.59 + 0.16 * plane + 0.365 * p * p + 0.215 * top);
}
vec3 mv_flora_albedo(int mode, vec4 tx, vec3 col, vec3 col2, bool painted) {
	if (mode == 1) return mix(col2, col, tx.g) * (painted ? mv_canopy_pigment(tx.r) : vec3(0.25 + tx.r));
	if (mode == 2) return col * dot(tx.rgb, vec3(0.3, 0.59, 0.11)) * 2.4;
	return col * tx.rgb;
}
// How much of the screen-space ambient occlusion a world surface takes (web post.js: the GTAO darkens the whole lit
// colour, built things all of it, foliage, the saturated green leaf / grass and pink blossom colours, a third; none past
// 60-160 m). Write it to AO_LIGHT_AFFECT: the sky sets the environment's own SSAO light affect to 0 and its channel
// affect to 1, so Godot multiplies the light (all of it lives in DIFFUSE_LIGHT here) by mix(1, ao, this).
float mv_ao_affect(vec3 c, float dist) {
	float cmx = max(c.r, max(c.g, c.b)), cmn = min(c.r, min(c.g, c.b));
	float csat = (cmx - cmn) / max(cmx, 1e-4);
	float leaf = step(c.r, c.g) * step(c.b, c.g) * smoothstep(0.2, 0.45, csat);
	float bloss = step(c.g, c.r) * smoothstep(0.0, 0.08, (c.b - c.g) / max(cmx, 1e-4)) * smoothstep(0.08, 0.25, csat);
	return (1.0 - 0.65 * max(leaf, bloss)) * (1.0 - smoothstep(60.0, 160.0, dist));
}

// The camera's air on a world surface, written to FOG at the end of fragment() (VERTEX in view space, with
// CAMERA_VISIBLE_LAYERS). The web's fog (veilhook.js FOG) has no haze in the first 15 m and grows to full by 60 m,
// and its aerial perspective starts at 40 m (full from 100 m); the environment's exponential fog that stood in for
// both (fog_d x2.2 from 0 m) lit a near-black bark 20-45 m off 2-4 % toward the sky blue, which reads as navy. Here
// the web's base fog (fog_d) takes the web's near fade, and the aerial share (the environment's extra x1.2) a
// 50-150 m ramp. Round 17 (clear air): both thin with height, density x exp(-(mean height of the path - 10 m) /
// MV_AIR_THIN), so the upper slopes and the views from a height keep their colour; at sea level and past 150 m it is
// the environment's fog within a few %. Colour and the 0.08 sun scatter toward the key as the environment's. A material that writes FOG skips the
// environment's fog, so the water mirror's pass (systems/water/mirror.gd: the only camera that leaves out render
// layers 18-20) gets the same air along the reflected path, and magenta x 8 under the plane (water.gdshader
// MIRROR_MARK). Materials that leave FOG alone keep the environment fog. mv_fog: xyz direction to the key, w fog_d.
#define MV_FOG_SCATTER 0.08
#define MV_AIR_THIN 260.0
#define MV_PAINT_NEAR 700.0
#define MV_PAINT_L 1700.0
#define MV_PAINT_THIN 0.7
const vec3 MV_FOG_DAY = vec3(0.239, 0.439, 0.663);
#define MV_MIRROR_LAYERS 917504u
// The colour of the far air along a view direction (its height, sin): the dome's own colour there (render/sky.gdshader
// sky_base), a little deeper. A far ridge melts into the sky that stands behind it, never into one flat tint.
vec3 mv_far_air(float el) {
	float e = clamp(el, 0.0, 1.0), clr = (1.0 - mv_sky.z) * (1.0 - mv_sky.x) * (1.0 - mv_sky.y);
	vec3 c = mix(mv_zen, mv_hor, pow(1.0 - e, mix(3.2, 4.2, clr)));
	return c * mix(vec3(1.0), vec3(0.43, 0.88, 1.14), clr * smoothstep(0.025, 0.38, e)) * vec3(0.86, 0.90, 0.96);
}
vec4 mv_air(vec3 view_pos, mat4 inv_view, uint layers) {
	vec3 rd = mat3(inv_view) * view_pos;   // camera -> fragment, world
	float d = length(view_pos);
	float ov = mv_sky.z * (1.0 - mv_sky.x);
	// the air thins with height (r17): density x exp(-(mean height of the path - 10 m) / 260 m), so a mountain's upper
	// slopes and the view from a tower keep their colour while the valleys stay airy
	float air_thin = exp(-max(inv_view[3].y + 0.5 * rd.y - 10.0, 0.0) / MV_AIR_THIN);
	float fd = mv_fog.w * air_thin;
	float base = (1.0 - exp(-fd * d)) * smoothstep(15.0, 60.0, d);
	float aerial = (1.0 - exp(-1.2 * (1.0 - ov) * mv_fog.w * air_thin * d)) * smoothstep(50.0, 150.0, d);
	vec3 dir = rd / max(d, 1e-3);
	vec3 scatter = mv_sun_col * pow(max(dot(dir, mv_fog.xyz), 0.0), 8.0) * MV_FOG_SCATTER;
	vec3 far_air = mv_far_air(dir.y) + scatter;
	vec3 c = mix(mv_fog_col, MV_FOG_DAY, 0.75 * ov) + scatter;
	// on a clear day (mv_paint.x) the near and mid air is 0.3 as thick and takes the far air's blue, not a grey: the
	// valley keeps its colour and its shade stays dark; the painted distance below carries the depth
	c = mix(c, far_air, 0.7 * mv_paint.x);
	float paint_thin = 1.0 - MV_PAINT_THIN * mv_paint.x;   // (not "thin": render/flower_head.gdshader has a uniform of that name)
	vec4 air = vec4(c, (base + (1.0 - base) * aerial) * paint_thin);
	bool mirror = (layers & MV_MIRROR_LAYERS) == 0u;
	// the mirror: the reflected camera's distance is the reflected ray's whole path (eye -> water -> surface), so the
	// banks and trees in the water take the air of that path (the web's mirror draws its fog); under the plane the clip
	// marker. The aerial share at the web's own weight (veilhook.js FOG: mvAer x 0.48): the view's full share also
	// stands in for the web's light shafts, which never reach its mirror (round 14: the island in the sea, the far
	// river banks were a teal haze)
	if (mirror) air.a = (base + (1.0 - base) * aerial * 0.48) * paint_thin;
	// painted distance: the land melts into the far air, none before 700 m, a fifth at 1.5 km, 0.6 at 2.5 km, 0.9 by
	// 4 km, from a hilltop as from the valley floor (no height thinning): the valley below stays clear and saturated, the
	// horizon is one with the sky. Over the fog: alpha 1 - (1 - a)(1 - p).
	float paint = 0.92 * mv_paint.x * (1.0 - exp(-pow(max(d - MV_PAINT_NEAR, 0.0) / MV_PAINT_L, 2.0))) * (mirror ? 0.6 : 1.0);
	// Between the planes a breath of air parts the silhouettes: hardly any by day, a lavender mist in the low sun.
	float valley = mix(0.06 * smoothstep(250.0, 900.0, d), 0.05 * smoothstep(20.0, 100.0, d) + 0.17 * smoothstep(90.0, 520.0, d), mv_sky.y);
	valley *= mv_paint.x * (1.0 - ov) * mix(0.55, 1.0, air_thin) * (mirror ? 0.43 : 1.0);
	vec3 mist = mix(far_air, vec3(0.472, 0.294, 0.65), mv_sky.y);
	float veiled = air.a + valley * (1.0 - air.a);
	air.rgb = (air.rgb * air.a + mist * valley * (1.0 - air.a)) / max(veiled, 0.0001);
	air.a = veiled;
	float pa = 1.0 - (1.0 - air.a) * (1.0 - paint);
	air = vec4((air.rgb * air.a * (1.0 - paint) + far_air * paint) / max(pa, 1e-4), pa);
	if (mirror)
		return mix(air, vec4(8.0, 0.0, 8.0, 1.0), 1.0 - exp(min(0.0, (inv_view[3].y + rd.y - mv_fog_clip) * 400.0)));
	return air;
}

// The web's surface detail (veilhook.js FRAG_DETAIL) on a world part: a broad warm / cool colour drift (noise4 at
// 1/97 m), then within 85 m the part's painted pattern from the surface library (render/tex/surfaces.png = web
// surfaces.js, 12 layers: R albedo, G height, BA height gradient), mapped by world-space triplanar projection (one
// projection along the face on planar faces, the X / Z pair on curved ones: trunks, posts), plus a fine speckle of the
// same pattern 4.31x smaller within 22 m. The pattern modulates the colour (darker strokes a touch more saturated) and
// bends the shading normal by its height gradient. k = (layer (< 0: drift only), albedo amp, bump, metres per tile);
// fine = the speckle's amp (0 off). col and wn (world shading normal) in / out; returns the pattern height (0.5 flat),
// which shifts the cel band (web mvDetH). Reads: 1 drift + up to 3 pattern + 1 speckle.
float mv_surface(sampler2DArray surf, sampler2D nz, vec3 wp, float dist, vec4 k, float fine, inout vec3 col, inout vec3 wn) {
	if (k.y <= 0.0) return 0.5;
	vec4 mac = texture(nz, wp.xz * (1.0 / 97.0) + wp.y * 0.003);
	float m1 = (mac.r * 0.6 + mac.g * 0.4) - 0.5, m2 = mac.b - 0.5;
	col *= 1.0 + m1 * 0.34 * min(k.y, 1.0);
	col *= vec3(1.0 + m2 * 0.12, 1.0, 1.0 - m2 * 0.12);
	if (k.x < 0.0) return 0.5;
	// derivatives first, in uniform control flow
	float mid = 1.0 - smoothstep(30.0, 85.0, dist);
	vec3 P = wp / k.w;
	vec3 W = wn * wn; W *= W; W /= (W.x + W.y + W.z + 1e-5);
	vec2 sl = wn.xz;
	float sll = length(sl);
	vec2 dir = sll > 0.08 ? sl / sll : vec2(0.0, 1.0);
	vec2 perp = vec2(dir.y, -dir.x);
	bool planar = length(fwidth(wn)) < 0.004 && sll > 0.08;
	vec2 uvS = vec2(dot(P.xz, perp), P.y);
	vec2 uvX = planar ? uvS : vec2(P.z, P.y), uvY = vec2(dot(P.xz, perp), dot(P.xz, dir)), uvZ = planar ? uvS : vec2(P.x, P.y);
	vec2 gxX = dFdx(uvX), gyX = dFdy(uvX), gxY = dFdx(uvY), gyY = dFdy(uvY), gxZ = dFdx(uvZ), gyZ = dFdy(uvZ);
	if (dist >= 85.0) return 0.5;
	if (planar) { W.x += W.z; W.z = 0.0; }
	vec4 tX = vec4(0.5), tY = vec4(0.5), tZ = vec4(0.5);
	if (W.x > 0.02) tX = textureGrad(surf, vec3(uvX, k.x), gxX, gyX);
	if (W.y > 0.02) tY = textureGrad(surf, vec3(uvY, k.x), gxY, gyY);
	if (W.z > 0.02) tZ = textureGrad(surf, vec3(uvZ, k.x), gxZ, gyZ);
	vec4 T = tX * W.x + tY * W.y + tZ * W.z;
	float F = 0.0;
	float fine_k = 1.0 - smoothstep(6.0, 22.0, dist);
	if (fine > 0.0 && fine_k > 0.0) {
		bool top = W.y > max(W.x, W.z), xs = W.x > W.z;
		vec2 uvF = top ? uvY : (xs ? uvX : uvZ);
		vec2 gF = top ? gxY : (xs ? gxX : gxZ), gF2 = top ? gyY : (xs ? gyX : gyZ);
		F = (textureGrad(surf, vec3(uvF * 4.31 + 0.37, k.x), gF * 4.31, gF2 * 4.31).r - 0.5) * fine_k * fine;
	}
	float A = (T.r - 0.5) * k.y * mid + F;
	col *= max(1.0 + A * 0.95, 0.15);
	col = max(mix(vec3(mv_lum(col)), col, 1.0 + max(-A, 0.0) * 0.5), vec3(0.0));
	vec2 gX = tX.ba - 0.5, gY = tY.ba - 0.5, gZ = tZ.ba - 0.5;
	vec3 dn = (planar ? -W.x * (gX.x * vec3(perp.x, 0.0, perp.y) + vec3(0.0, gX.y, 0.0)) : W.x * vec3(0.0, -gX.y, -gX.x))
		- W.y * (gY.x * vec3(perp.x, 0.0, perp.y) + gY.y * vec3(dir.x, 0.0, dir.y))
		+ W.z * vec3(-gZ.x, -gZ.y, 0.0);
	wn = normalize(wn + dn * (1.3 * k.z * mid));
	return mix(0.5, T.g, mid);
}

#ifndef MV_NO_LAND_MAPS
// The season map at a world point: x zone weight 0..1, y fallen-leaf litter 0..1, z the underside of a roof over the
// point (m; -1e4 where open sky), w 1 under a roof. Zero outside the map. Callers test mv_season.x + mv_season.y first.
vec4 mv_season_at(vec2 xz) {
	vec2 uv = (xz - mv_season_rect.xy) * mv_season_rect.zw;
	if (uv.x <= 0.0 || uv.y <= 0.0 || uv.x >= 1.0 || uv.y >= 1.0) return vec4(0.0, 0.0, -1e4, 0.0);
	vec4 m = textureLod(mv_season_map, uv, 0.0);
	float roof = step(0.004, m.b);
	return vec4(m.r, m.g, mix(-1e4, mv_season.w + m.b * 32.0, roof), roof);
}
#endif
// fresh snow (the story props' snow, f3f6fa) in linear light
const vec3 MV_SNOW = vec3(0.896, 0.922, 0.955);

// Soft roll-off of the brightest channel above a knee (web mvRollK): hue kept, never clips to white.
float mv_roll_k(vec3 c, float knee, float lim) {
	float m = max(max(c.r, c.g), c.b);
	if (m <= knee) return 1.0;
	float r = knee + (lim - knee) * (1.0 - exp(-(m - knee) / (lim - knee)));
	return r / m;
}

#ifndef MV_NO_LAND_MAPS
// The surface shaders' ambient, mv_ambient_at(): the sky fill x the City of Magic's street canyons + the night lamp
// pools (web veilhook.js mvCanyonSky and light r3).
#include "res://render/canyon.gdshaderinc"
#include "res://render/lamps.gdshaderinc"
#endif
