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
global uniform vec4 mv_cloud;        // x cover threshold, y cloud base (m), z shadow strength, w cloud shadows on (0/1)
global uniform vec4 mv_cloud_flow;   // lower deck xz offset, upper deck xz offset (m)
global uniform vec4 mv_cloud_pocket; // the City of Magic's dry pocket: centre xz, moisture loss, width scale (web)
global uniform vec4 mv_weather;      // x rain rings on water (at the camera, 0..1), y wet ground 0..1 (systems/weather)
global uniform vec4 mv_wind;         // x,y wind direction (world xz, unit), z strength (0..2), w gust phase (s)
global uniform vec4 mv_look;         // x outline px at 900 lines, y outline fade depth (m), z viewport height, w time

#define MV_FILL_LIT 0.045
#define MV_FILL_SHADE 0.095

float mv_lum(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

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

// Direct-sun transmission through the cloud deck at a world point (1 = clear). Projected along the sun to the deck.
float mv_cloud_shadow(sampler2D n, vec3 wp) {
	if (mv_cloud.w < 0.5 || mv_sun_dir.y < 0.02) return 1.0;
	float h = mv_cloud.y + 26.0 - wp.y;
	vec2 at = wp.xz + mv_sun_dir.xz / max(mv_sun_dir.y, 0.15) * max(h, 0.0);
	float m = mv_cloud_macro(n, at);
	// web: shadow strength 0.6, soft edge cover -0.12 .. +0.24 around the threshold
	float d = smoothstep(-0.12, 0.24, m - mv_cloud.x);
	return 1.0 - mv_cloud.z * d;
}

// Ambient irradiance of the web hook: sky / ground hemisphere + scattered sunlight in the shade + coloured shadow +
// warm bounce from below. lit = how much direct sun reaches the fragment (cel band x shadow).
vec3 mv_ambient(vec3 nw, float lit, float tint_k) {
	float w = 0.5 * nw.y + 0.5;
	vec3 amb = mix(mv_hemi_gnd, mv_hemi_sky, w);
	amb += mv_sun_col * (MV_FILL_LIT + MV_FILL_SHADE * (1.0 - lit)) * mv_light.x;
	amb *= mix(vec3(1.0), mv_shadow_tint, (1.0 - lit * mv_light.y) * tint_k);
	float down = clamp(0.55 - 0.5 * nw.y, 0.0, 1.0);
	amb += mv_sun_col * mv_bounce * down * down * (0.18 + 0.55 * mv_light.w) * mv_light.x;
	return amb;
}

// Soft roll-off of the brightest channel above a knee (web mvRollK): hue kept, never clips to white.
float mv_roll_k(vec3 c, float knee, float lim) {
	float m = max(max(c.r, c.g), c.b);
	if (m <= knee) return 1.0;
	float r = knee + (lim - knee) * (1.0 - exp(-(m - knee) / (lim - knee)));
	return r / m;
}
