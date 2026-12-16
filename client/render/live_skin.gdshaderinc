// GL already exposes the original 4 x u16 indices and normalized weights.
// The filtered character pass and its ink hull must use the same final
// bind transforms. Rows 0..2 of mv_pose carry affine matrices. Row 3 holds
// normalized target weights, across all corrective panels in this skin.
uniform highp sampler2D mv_pose : filter_nearest, repeat_disable;
#ifdef MV_EXPRESS
uniform highp sampler2D mv_shape : filter_nearest, repeat_disable;
uniform int mv_first = 0;

void mv_morph(inout vec3 p, inout vec3 n, highp vec2 range_data) {
	highp int first = int(range_data.x);
	int count = int(range_data.y);
	for (int i = 0; i < count; i++) {
		highp int address = first + i;
		ivec2 texel = ivec2((address % 256) * 2, address / 256);
		vec4 d = texelFetch(mv_shape, texel, 0);
		float w = texelFetch(mv_pose, ivec2(mv_first + int(d.w), 3), 0).r;
		if (w != 0.0) {
			p += d.xyz * w;
			n += texelFetch(mv_shape, texel + ivec2(1, 0), 0).xyz * w;
		}
	}
}
#endif

highp mat4 mv_joint(int slot) {
	return mat4(texelFetch(mv_pose, ivec2(slot, 0), 0),
		texelFetch(mv_pose, ivec2(slot, 1), 0),
		texelFetch(mv_pose, ivec2(slot, 2), 0), vec4(0.0, 0.0, 0.0, 1.0));
}

void mv_draw_skin(inout vec3 p, inout vec3 n, ivec4 ids, vec4 weights) {
	highp mat4 m = mv_joint(ids.x) * weights.x;
	if (weights.y > 0.0) m += mv_joint(ids.y) * weights.y;
	if (weights.z > 0.0) m += mv_joint(ids.z) * weights.z;
	if (weights.w > 0.0) m += mv_joint(ids.w) * weights.w;
	p = (vec4(p, 1.0) * m).xyz;
	vec3 bent = (vec4(n, 0.0) * m).xyz;
	n = dot(bent, bent) > 1e-14 ? normalize(bent) : n;
}
