// How far a giant rush leans at t of its length (m, x and z): slow, each in its own time (lamp_rush, cold_flame;
// systems/regions/places/lampwick_fen.gd sway() is the same).
vec2 rush_sway(float which, float t) {
	float ph = which * 2.399, k = t * t * (0.5 + 0.5 * t);
	vec2 w = mv_wind.xy * (0.30 + 0.55 * mv_wind.z) * (0.75 + 0.45 * sin(mv_wind.w * 0.52 + ph));
	return k * (w + 0.34 * vec2(sin(mv_wind.w * 0.71 + ph * 1.7), cos(mv_wind.w * 0.63 + ph)));
}
