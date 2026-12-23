// The light on water in the air: spray, splashes, beads (render/water_plume.gdshader, render/water_drop.gdshader). They
// are too small and too clear for a lit surface, so they take the sky's fill, a share of the sun, and what shines through
// them when the sun stands behind.
global uniform vec3 mv_sun_dir;
global uniform vec3 mv_sun_col;
global uniform vec3 mv_hemi_sky;
global uniform vec4 mv_sky;

vec3 mv_drop_light(vec3 eye) {
	float through = pow(clamp(dot(eye, mv_sun_dir), 0.0, 1.0), 6.0);
	return mv_hemi_sky * 0.88 + mv_sun_col * (0.19 + 0.24 * through) * (1.0 - 0.5 * mv_sky.z);
}

// One bead in eight flares for a twentieth of a second when it turns the right way: brighter toward the sun.
float mv_drop_spark(vec3 eye, float seed) {
	float n = floor(TIME * 17.0 + seed * 31.0);
	float h = fract(sin(n * 12.9898 + seed * 78.233) * 43758.5453);
	float toward = clamp(dot(eye, mv_sun_dir) * 0.5 + 0.5, 0.0, 1.0);
	return step(0.88, h) * (0.35 + 1.9 * toward * toward) * (1.0 - mv_sky.x) * (1.0 - mv_sky.z);
}
