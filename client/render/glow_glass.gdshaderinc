// A ball of glass or paper with a light in it. One flat colour makes it look like a disc cut out of card: here the light
// stands in the middle, and the rim, where the eye looks along the skin, keeps the deeper colour. Over the whole ball it
// is about as bright as the flat colour was. glow: linear, above 1 where it is brighter than white.
vec3 mv_glow_glass(vec3 glow, vec3 normal, vec3 view) {
	float facing = clamp(dot(normal, view), 0.0, 1.0);
	vec3 rim = glow / max(glow.r, max(glow.g, glow.b)) * 0.62;
	vec3 heart = mix(min(glow, vec3(1.0)), vec3(1.0), 0.3) * 1.35;
	return mix(rim, heart, facing * facing);
}
