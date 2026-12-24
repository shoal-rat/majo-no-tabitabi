// The lands of the island (docs/systems/lands.md; data/map/lands.json, systems/world/lands.gd) and the meadow painted from
// them: what the ground, its blades and the small plants share. For the shaders that stand on it only, since the map takes a
// texture unit; include it after look.gdshaderinc.
// mv_land, one layer per question, blended over ~70 m between lands, colours stored as square roots:
// 0 land, neighbour, share, blade height / 2 · 1 ground, level of its second tone · 2 second tone, level of its bare earth
// · 3 rock, stones · 4 blade tips, swell (0 a hollow .. 1 a crown) · 5 density / 2, droop / 2, dry stalks, clover · 6 flower a,
// level of its drifts · 7 flower b. A level is what the noise below has to reach.
global uniform sampler2DArray mv_land : filter_linear, repeat_disable;

// where to read it for the ground at p: a little to the side by the slow noises (g1 = the terrain noise at p / 270 + 0.31,
// two mips down, .g; lie = mv_lie), so a border runs in soft tongues. Never by a fine noise: that tears the swell to rags.
vec2 mv_land_uv(vec2 p, float g1, vec4 lie) {
	return (p + vec2(g1 - 0.42, lie.a - 0.5) * vec2(28.0, 18.0) + 2560.0) / 5120.0;
}
const vec2 MV_HOME = vec2(0.916, 0.508);   // the home meadow: what a chapter's season (mv_season) is painted over
// The lie of the grass: the long strokes a field is painted in, laid down by the prevailing wind, four times as long as
// wide, swaying to either side of it by some 20 deg. .r swaths of 150 x 37 m, .b of 85 x 21 m, .a of 70 x 17 m. Read
// three mips down: calm outlines, as a broad brush leaves them.
const vec2 MV_LEE = vec2(0.83, 0.56);
vec2 mv_laid(vec2 p, vec2 size) {
	p += 26.0 * vec2(sin(p.y / 67.0 + 1.3), sin(p.x / 73.0));
	return vec2(dot(p, MV_LEE), dot(p, vec2(-MV_LEE.y, MV_LEE.x))) / size;
}
vec4 mv_lie(sampler2D noise, vec2 p) {
	return textureLod(noise, mv_laid(p, vec2(620.0, 155.0)) + 0.13, 3.0);
}
// The ground's own colour, shared by the terrain and the roots of its blades: the land's two tones in swaths (the second
// where the land swells), then value: sun-dried crowns over cooler, deeper hollows. a, b = layers 1, 2; lie = mv_lie;
// n3 = noise at p / 9.1 .r, n4 = at p / 23 + 0.45 .g.
vec3 mv_meadow(vec4 a, vec4 b, float swell, vec4 lie, float g1, float n3, float n4) {
	vec3 c = mix(a.rgb, b.rgb, smoothstep(a.a - 0.02, a.a + 0.05, 0.36 * g1 + 0.4 * lie.r + 0.24 * swell + 0.11 * (n4 - 0.42)));
	c *= c;
	float v = clamp(0.47 + 1.3 * (swell - 0.5) + 0.26 * (lie.b - 0.5) + 0.34 * (g1 - 0.42) + 0.16 * (n4 - 0.42), 0.0, 1.0);
	c *= mix(vec3(0.46, 0.66, 0.84), vec3(1.16, 1.12, 0.92), v) * (0.94 + 0.08 * n3 + 0.05 * n4);
	return c * mix(vec3(1.0), vec3(0.84, 0.926, 1.16), mv_sky.z);
}
// Bare earth showing through, in patches of 1-5 m with a ragged rim: level = layer 2 a.
float mv_bald(float level, float g2, float n3, float n4) {
	return smoothstep(level - 0.03, level + 0.05, 0.18 * g2 + 0.37 * n4 + 0.45 * n3);
}
// The salt flats in the west (systems/regions/places/glass_flats.gd): no surf reaches them, so glasswort grows down to the
// water's edge, and what dries there leaves a white rim. 1 on them.
float mv_flats(vec2 p, float wob) {
	return p.x < -1650.0 && p.y > -30.0 && p.y < 690.0 ? 1.0 - smoothstep(296.0, 326.0, length(p - vec2(-2020.0, 330.0)) + 34.0 * (wob - 0.5)) : 0.0;
}
// A river's gravel: its bed and a strip 1-6 m wide above the water, in tongues between the turf's. 0..1 at height h over the
// water, river m from its line.
float mv_gravel(float h, float river, float g2, float n3, float n4) {
	float top = 0.35 + 0.9 * g2 + 1.5 * (n4 - 0.42) + 0.9 * (n3 - 0.5);
	return max(1.0 - smoothstep(8.0, 11.5 + g2 * 3.0, river), (1.0 - smoothstep(20.0, 34.0, river)) * (1.0 - smoothstep(top - 0.1, top + 0.2, h)));
}
// How high the sea's sand reaches (m), in tongues between the turf's.
float mv_sand(float g2, float n3, float n4) {
	return clamp(0.5 + 3.0 * g2 + 1.9 * (n3 - 0.5) + 1.2 * (n4 - 0.42), 0.8, 3.6);
}
// The same field from afar: its blades' tips (tip = layer 4) over the ground colour c, deep in the hollows, pale on the
// crowns. The terrain turns to it from 8 m on, the blades with it.
vec3 mv_meadow_far(vec3 c, vec3 tip, float swell, vec4 lie, float n4) {
	float k = smoothstep(0.24, 0.76, swell + 0.28 * (lie.b - 0.5) + 0.12 * (n4 - 0.42));
	vec3 t = tip * tip * mix(vec3(0.5, 0.68, 0.84), vec3(1.09, 1.07, 0.92), k);
	return mix(c, t * mix(1.0, 0.85, mv_sky.z), 0.22 + 0.26 * k + 0.1 * smoothstep(0.55, 0.8, lie.a));
}
// The light (linear) of a flower the lands' map holds. A petal is never one pure ink: there is a little white in it, the most
// in the blues (systems/world/lands.gd petal() is the same).
vec3 mv_petal(vec3 kept) {
	vec3 p = kept * kept;
	return mix(p, vec3(1.0), 0.05 + 0.10 * p.b);
}
// Petals seen over green, k of them: a plain blend of two opposite hues would turn brown between them.
vec3 mv_petals(vec3 c, vec3 petal, float k) {
	vec3 m = mix(c, petal, k);
	return max(mix(vec3(mv_lum(m)), m, 1.0 + 0.6 * k * (1.0 - k)), vec3(0.0));
}
// The tussocks of a sward, 0.5-2 m across, deep ones among light ones: the dabs one sees from the path and the broom.
vec3 mv_tussock(float k) {
	return mix(vec3(0.66, 0.8, 0.9), vec3(1.12, 1.06, 0.92), smoothstep(0.12, 0.88, k));
}
// The flower drifts: bands of 8 x 20 to 30 x 80 m where one flower of the land stands thick, thinning out toward their
// rim (systems/world/lands.gd drift() is the same field for the planter). level = layer 6 a. x = how far inside a drift,
// y = the share of the land's second flower in it: one of the two alone almost everywhere, mingled where they meet.
vec2 mv_drift(sampler2D noise, vec2 p, float level, float g1) {
	vec4 n = textureLod(noise, mv_laid(p, vec2(215.0, 86.0)) + 0.2, 2.0);
	return vec2(smoothstep(level - 0.02, level + 0.17, 0.6 * n.b + 0.4 * n.r), smoothstep(0.35, 0.49, g1));
}
// The wind on the grass: crests ~40 m apart run over the field with the wind, ragged, in gusts that come and go.
// 0..1; the blades bend and turn their pale side up in it, the far ground takes the same light.
float mv_wind_wave(sampler2D noise, vec2 p) {
	float along = dot(p, mv_wind.xy), across = dot(p, vec2(-mv_wind.y, mv_wind.x));
	vec4 n = textureLod(noise, vec2(along - TIME * 5.0, across * 0.6) / 260.0 + 0.4, 0.0);
	float w = sin((along - TIME * 9.0) / 40.0 * TAU + 5.0 * (n.r - 0.5) + across * 0.016);
	return smoothstep(0.1, 0.95, w) * smoothstep(0.24, 0.7, n.g) * clamp(mv_wind.z * 0.55 + 0.3, 0.0, 1.2);
}
