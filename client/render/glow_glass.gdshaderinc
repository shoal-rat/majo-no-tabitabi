// A ball of glass or paper with a light in it. One flat colour makes it look like a disc cut out of card: here the light
// stands in the middle, and the rim, where the eye looks along the skin, keeps the deeper colour. Over the whole ball it
// is about as bright as the flat colour was. mv_lamp: linear, above 1 where it is brighter than white.
vec3 mv_glow_glass(vec3 mv_lamp, vec3 mv_n, vec3 mv_eye) {
	float mv_facing = clamp(dot(mv_n, mv_eye), 0.0, 1.0);
	vec3 mv_rim = mv_lamp / max(mv_lamp.r, max(mv_lamp.g, mv_lamp.b)) * 0.62;
	vec3 mv_heart = mix(min(mv_lamp, vec3(1.0)), vec3(1.0), 0.3) * 1.35;
	return mix(mv_rim, mv_heart, mv_facing * mv_facing);
}
