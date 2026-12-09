// Shared look code for every lit client shader (render/*.gdshader). Port of the web edition's lighting hook
// (web src/render/veilhook.js mvSun + the ambient block, src/render/atmo.js palette rows) — see docs/systems/look.md.
//
// The globals below are declared in project.godot [shader_globals] and written every frame by systems/sky/sky.gd.
// Units follow the web: mv_sun_col is the sun's colour x intensity (three's directLight.color), the hemisphere rows
// are already multiplied by the hemisphere intensity. The DirectionalLight3D (the key) carries the same colour with
// energy = intensity / PI, so LIGHT_COLOR in light() equals three's directLight.color.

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
global uniform vec4 mv_cloud;        // x cover threshold, y cloud base (m), z shadow strength, w cloud shadows on (0/1)
global uniform vec4 mv_cloud_flow;   // lower deck xz offset, upper deck xz offset (m)
global uniform vec4 mv_cloud_pocket; // the City of Magic's dry pocket: centre xz, moisture loss, width scale (web)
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
global uniform sampler2D mv_season_map;  // r zone weight (ragged soft edge), g fallen-leaf litter, b roof underside code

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
#define MV_FILL_SHADE 0.12

float mv_lum(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

// How much the night Moon is out, 0..1: night x above the horizon, none in an eclipse (systems/sky moon_k).
float mv_moon_k() { return mv_sky.x * smoothstep(-0.02, 0.10, mv_moon.y) * (1.0 - step(0.0005, mv_moon.w)); }

// four tileable gradient-noise octaves in one fetch (render/tex/noise4.png, the web's noise.js)
float mv_fbm4(sampler2D n, vec2 uv) { return dot(texture(n, uv), vec4(0.5, 0.25, 0.125, 0.0625)) * 1.0666667; }

// The cloud deck's coarse moisture over a world point (web cloud-field.js mvCloudMacroFiltered, with the dry pocket
// over the City of Magic): the same field the sky's clouds are built on, so the shadows drift under the clouds.
float mv_cloud_pocket_cut(vec2 xz, float large, float small) {
	vec2 plateau = (xz - mv_cloud_pocket.xy) * vec2(1.0 / 146.0, 1.0 / 111.0) * mv_cloud_pocket.w;
	if (mv_cloud_pocket.z <= 0.001 || abs(plateau.x) >= 1.6 || abs(plateau.y) >= 1.6) return 0.0;
	float edge = length(plateau) + (small - 0.5) * 0.85 + (large - 0.5) * 0.55;
	return mv_cloud_pocket.z * (1.0 - smoothstep(0.20, 1.26, edge));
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

// The sunlit meadow's ground colour at a world point (web terrain/shader.js MEADOW + trGroundTint's sun row, grass.js
// gSun): five greens in patches of 1300 / 270 / 57 / 23 m over the bake's terrain noise (the web's gNoise), the tone
// drift of 9 m, then broad swells of lush cool and sun-dried warm green, deeper cool green in hollows, warm knolls.
// n0..n4 = ground noise at xz / 1300 .r, / 270 + 0.31 .g, / 57 + 0.77 .b, / 9.1 .r, / 23 + 0.45 .g; curv = mean ground
// height 8 m round the point minus its own (m). The terrain and the blades both use it.
const vec3 MV_MEADOW_SUN = vec3(0.2623, 0.5457, 0.0823);     // 0x8cc351
const vec3 MV_MEADOW_DARK = vec3(0.1620, 0.3864, 0.1046);    // 0x70a75b
const vec3 MV_MEADOW_LIGHT = vec3(0.4678, 0.6172, 0.1413);   // 0xb6ce69
const vec3 MV_MEADOW_DEEP = vec3(0.0908, 0.3712, 0.1779);    // 0x55a475
const vec3 MV_MEADOW_TEAL = vec3(0.1384, 0.4179, 0.2051);    // 0x68ad7d
const vec3 MV_MEADOW_DRY = vec3(0.4735, 0.5210, 0.1329);     // 0xb7bf66
vec3 mv_meadow(float n0, float n1, float n2, float n3, float n4, float curv) {
	vec3 c = mix(MV_MEADOW_DARK, MV_MEADOW_SUN, smoothstep(0.36, 0.64, n1));
	c = mix(c, MV_MEADOW_LIGHT, smoothstep(0.58, 0.8, n2) * 0.55);
	c = mix(c, MV_MEADOW_DEEP, smoothstep(0.55, 0.78, n0) * 0.45);
	c = mix(c, MV_MEADOW_TEAL, smoothstep(0.55, 0.72, n4) * 0.35);
	c = mix(c, MV_MEADOW_LIGHT, smoothstep(0.62, 0.75, n4 * 0.5 + n2 * 0.5) * 0.25);
	c *= 0.9 + 0.12 * n3 + 0.08 * n4;
	float hollow = smoothstep(0.12, 0.8, curv + (n2 - 0.5) * 0.4);
	float knoll = smoothstep(0.15, 0.8, -curv + (n2 - 0.5) * 0.4);
	float dry = smoothstep(0.56, 0.72, n1 * 0.55 + n0 * 0.45 + knoll * 0.22);
	float lush = smoothstep(0.3, 0.72, n2 * 0.6 + n1 * 0.4);
	c *= mix(vec3(1.06, 1.04, 0.92), vec3(0.83, 1.01, 1.04), lush);
	c = mix(c, c * vec3(0.68, 0.86, 0.84), hollow * 0.7);
	c = mix(c, c * vec3(1.12, 1.08, 0.86), knoll * 0.5);
	return mix(c, MV_MEADOW_DRY * (0.9 + 0.2 * n3), dry * 0.3);
}

// The baked flora's albedo (web src/world/flora/material.js FRAG_MAP). col = the part's colour (vertex colour x its
// instance colour: the tint c0 on tinted parts, the land multiplier c1 on the others), col2 = the second colour where
// the atlas' tint mask is off. mode 1: the painted foliage atlas, linear data (R shade, G tint mask, B glow, A cover):
// the tint and the shade come from the instance, never the texel's own hue; painted = the broadleaf crowns' pigment
// (web canopyBrush.js canopyPigment: cool, lighter shade -> warm lit leaves). mode 2: a map whose luma lights the part
// (the birch bark). mode 0: a colour map (source_color) times the colour.
vec3 mv_canopy_pigment(float p) {
	float warm = smoothstep(0.37, 0.86, p);
	return mix(vec3(0.64, 0.92, 1.46), vec3(1.14, 1.06, 0.85), warm) * (0.47 + 0.81 * p * p);
}
vec3 mv_flora_albedo(int mode, vec4 tx, vec3 col, vec3 col2, bool painted) {
	if (mode == 1) return mix(col2, col, tx.g) * (painted ? mv_canopy_pigment(tx.r) : vec3(0.25 + tx.r));
	if (mode == 2) return col * dot(tx.rgb, vec3(0.3, 0.59, 0.11)) * 2.4;
	return col * tx.rgb;
}
// web flora/meadowPattern.js: the meadow's flower ribbons and the petal colour by region (the terrain's flecks
// in the lawn, the grass rings' flower sprays)
float meadow_ribbon(vec2 p, float broad, float detail) {
	float band = sin(dot(p, vec2(0.78, 0.62)) * 0.175 + 2.5 * sin(dot(p, vec2(-0.61, 0.79)) * 0.069) + 2.6 * broad);
	return smoothstep(-0.55, 0.64, band + (broad - 0.5) * 1.4 + (detail - 0.5) * 0.8);
}
vec3 meadow_petal(float pc, float forest, float wet, vec2 p) {
	vec3 open = mix(vec3(0.055, 0.28, 0.85), vec3(0.93, 0.96, 0.99), smoothstep(0.16, 0.67, pc));
	vec3 base = mix(open, mix(vec3(0.18, 0.21, 0.76), vec3(0.48, 0.68, 0.98), pc), max(0.72 * forest, wet));
	float patchy = 0.5 + 0.5 * sin(p.x * 0.0061 + 1.7 * sin(p.y * 0.0047)) * sin(p.y * 0.0053 - 0.8 + 1.3 * sin(p.x * 0.0029));
	vec3 yellow = mix(vec3(0.93, 0.72, 0.10), vec3(0.95, 0.93, 0.84), smoothstep(0.3, 0.75, pc));
	vec3 red = mix(vec3(0.83, 0.16, 0.08), vec3(0.95, 0.93, 0.86), smoothstep(0.45, 0.85, pc));
	vec3 violet = mix(vec3(0.42, 0.26, 0.78), vec3(0.86, 0.52, 0.70), smoothstep(0.35, 0.7, pc));
	float east = smoothstep(700.0, 1300.0, p.x), mid = smoothstep(-450.0, 100.0, p.x) * (1.0 - east);
	float west = 1.0 - smoothstep(-1300.0, -800.0, p.x);
	vec3 c = mix(base, yellow, east * smoothstep(0.25, 0.65, patchy));
	c = mix(c, red, mid * smoothstep(0.45, 0.8, patchy) * 0.85);
	c = mix(c, violet, west * smoothstep(0.3, 0.7, patchy));
	return mix(c, base, max(0.72 * forest, wet));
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
const vec3 MV_FOG_DAY = vec3(0.1937, 0.4276, 0.5601);   // the web's day fog row (atmo.js fog 0x77abc1 x1.05)
#define MV_MIRROR_LAYERS 917504u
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
	vec3 c = mix(mv_fog_col, MV_FOG_DAY, 0.75 * ov) + mv_sun_col * pow(max(dot(rd / max(d, 1e-3), mv_fog.xyz), 0.0), 8.0) * MV_FOG_SCATTER;
	vec4 air = vec4(c, base + (1.0 - base) * aerial);
	if ((layers & MV_MIRROR_LAYERS) == 0u) {
		// the mirror: the reflected camera's distance is the reflected ray's whole path (eye -> water -> surface), so
		// the banks and trees in the water take the air of that path (the web's mirror draws its fog); under the plane
		// the clip marker. The aerial share at the web's own weight (veilhook.js FOG: mvAer x 0.48): the view's full
		// share also stands in for the web's light shafts, which never reach its mirror (round 14: the island in the
		// sea, the far river banks were a teal haze)
		air.a = base + (1.0 - base) * aerial * 0.48;
		return mix(air, vec4(8.0, 0.0, 8.0, 1.0), 1.0 - exp(min(0.0, (inv_view[3].y + rd.y - mv_fog_clip) * 400.0)));
	}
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

// The season map at a world point: x zone weight 0..1, y fallen-leaf litter 0..1, z the underside of a roof over the
// point (m; -1e4 where open sky), w 1 under a roof. Zero outside the map. Callers test mv_season.x + mv_season.y first.
vec4 mv_season_at(vec2 xz) {
	vec2 uv = (xz - mv_season_rect.xy) * mv_season_rect.zw;
	if (uv.x <= 0.0 || uv.y <= 0.0 || uv.x >= 1.0 || uv.y >= 1.0) return vec4(0.0, 0.0, -1e4, 0.0);
	vec4 m = textureLod(mv_season_map, uv, 0.0);
	float roof = step(0.004, m.b);
	return vec4(m.r, m.g, mix(-1e4, mv_season.w + m.b * 32.0, roof), roof);
}
// fresh snow (the story props' snow, f3f6fa) in linear light
const vec3 MV_SNOW = vec3(0.896, 0.922, 0.955);

// Soft roll-off of the brightest channel above a knee (web mvRollK): hue kept, never clips to white.
float mv_roll_k(vec3 c, float knee, float lim) {
	float m = max(max(c.r, c.g), c.b);
	if (m <= knee) return 1.0;
	float r = knee + (lim - knee) * (1.0 - exp(-(m - knee) / (lim - knee)));
	return r / m;
}

// The surface shaders' ambient, mv_ambient_at(): the sky fill x the City of Magic's street canyons + the night lamp
// pools (web veilhook.js mvCanyonSky and light r3).
#include "res://render/canyon.gdshaderinc"
#include "res://render/lamps.gdshaderinc"
