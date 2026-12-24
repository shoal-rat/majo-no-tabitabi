// Old rafters: no ridge runs quite straight. How far a roof's tiles lie over their boards at a point of the world, never
// under them. The tiles (toon.gdshader) and their shadow (roof_shadow.gdshader) bend alike.
float mv_sag(vec3 at) {
	float wave = sin(at.x * 0.83 + 1.7 * sin(at.z * 0.31)) * sin(at.z * 0.71 + 1.3 * sin(at.x * 0.27));
	return 0.04 + 0.04 * wave;
}
