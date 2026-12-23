// City of Magic street canyons: port of the web edition's mvCanyonSky (web src/render/veilhook.js, uniforms set in
// src/world/sky.js from src/data/bellcrown.js). The share of the open sky a point at the bottom of a tall-house street
// can still see (1 = open sky): the lower town's streets keep about a third of the sky fill at street level, full again
// by balcony height (26 m up); the raised core counts from its own level; the five squares stay open. Multiplies the
// ambient (mv_ambient) only, never the sun. Included by render/look.gdshaderinc; see docs/systems/look.md.

const vec4 MV_CANYON_BOX = vec4(-2157.0, -609.0, 234.0, 157.0); // centre x, z, half width, half depth (BELL box)
const vec4 MV_CANYON_Y = vec4(30.0, 46.0, 0.68, 24.0);          // street y, core y, strength, box edge fade (m)
const vec3 MV_CANYON_CORE = vec3(-2160.0, -670.0, 78.0);        // raised core centre x, z, radius
const vec3 MV_CANYON_OPEN[5] = {                                // squares: centre x, z, radius
	vec3(-2165.0, -516.0, 11.0),  // market
	vec3(-2163.0, -550.0, 9.0),   // stair foot
	vec3(-2308.0, -564.0, 12.0),  // west
	vec3(-2010.0, -560.0, 12.0),  // east
	vec3(-2160.0, -630.0, 16.0)   // parvis
};

float mv_canyon(vec3 p) {
	vec2 d = abs(p.xz - MV_CANYON_BOX.xy) - MV_CANYON_BOX.zw;
	float inside = 1.0 - smoothstep(-MV_CANYON_Y.w, 0.0, max(d.x, d.y));
	if (inside <= 0.0) {
		return 1.0;
	}
	float core = 1.0 - smoothstep(MV_CANYON_CORE.z - 4.0, MV_CANYON_CORE.z + 2.0, length(p.xz - MV_CANYON_CORE.xy));
	float street = mix(MV_CANYON_Y.x, MV_CANYON_Y.y, core);
	float bare_sky = 0.0;
	for (int i = 0; i < 5; i++) {
		vec3 s = MV_CANYON_OPEN[i];
		bare_sky = max(bare_sky, 1.0 - smoothstep(s.z * 0.7, s.z + 6.0, length(p.xz - s.xy)));
	}
	float low = 1.0 - smoothstep(street + 2.0, street + 26.0, p.y);
	return 1.0 - MV_CANYON_Y.z * inside * low * (1.0 - 0.75 * bare_sky);
}
