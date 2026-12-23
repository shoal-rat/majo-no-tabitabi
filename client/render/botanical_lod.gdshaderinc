// Match Group.distance_squared in botany.gd. Tall trees need their close
// crown on flybys. Expanding in XZ as well would draw entire groves at once.
float botanical_distance(vec3 delta, vec3 up, int kind) {
	if (kind == 1 || kind == 2 || kind == 4) {
		delta.y /= clamp(length(up), 1.0, 2.35);
	}
	return length(delta);
}

// One world displacement for wood and leaves, including the lower-detail
// crowns. Using a different time base or an unscaled offset can pull entire
// clusters off the ends of small or leaning trunks.
vec3 botanical_sway(vec3 origin, float y, float scale) {
	float phase = dot(origin.xz, mv_wind.xy) * 0.061 - mv_wind.w * 1.33;
	float height_ = max(0.0, y);
	float lever = min(height_ * height_ * 0.136, height_);
	float swing = (0.56 + 0.31 * sin(phase) + 0.12 * sin(phase * 2.31 + origin.z * 0.17));
	return vec3(mv_wind.x, 0.0, mv_wind.y) * (mv_wind.z * scale * lever * swing * 0.024);
}
