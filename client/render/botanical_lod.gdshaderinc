// Match Group.distance_squared in botany.gd. Tall trees need their close
// crown on flybys. Expanding in XZ as well would draw entire groves at once.
float botanical_distance(vec3 delta, vec3 up, int kind) {
	if (kind == 1 || kind == 2 || kind == 4) {
		delta.y /= clamp(length(up), 1.0, 2.35);
	}
	return length(delta);
}

// Whether a whole plant stands outside the picture that is drawn just now: the eye's, the water mirror's, or one of the sun's
// four shadow maps. bulk = the middle and the radius of all its corners (model). The grove hands over cells of 64 m, and every
// shadow map gets all of them, so without this look most of the corners of a wood are worked out for nothing.
bool botanical_unseen(mat4 model, vec4 bulk, mat4 view, mat4 proj) {
	vec4 mid = view * (model * vec4(bulk.xyz, 1.0));
	float r = 1.0 + bulk.w * sqrt(max(dot(model[0].xyz, model[0].xyz), max(dot(model[1].xyz, model[1].xyz), dot(model[2].xyz, model[2].xyz))));
	vec4 x = vec4(proj[0].x, proj[1].x, proj[2].x, proj[3].x), y = vec4(proj[0].y, proj[1].y, proj[2].y, proj[3].y);
	vec4 w = vec4(proj[0].w, proj[1].w, proj[2].w, proj[3].w);
	vec4 a = w + x, b = w - x, c = w + y, d = w - y;      // the sides of the picture, inward
	return any(lessThan(vec4(dot(a, mid), dot(b, mid), dot(c, mid), dot(d, mid)), -r * vec4(length(a.xyz), length(b.xyz), length(c.xyz), length(d.xyz))));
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
