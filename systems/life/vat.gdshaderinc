// Instanced skinning from a bone texture (port of web src/world/life/skinned.js SKIN): one row per baked frame, three
// RGBA32F texels per bone (the rows of the bone's 3x4 matrix in model space, bind pose folded in). Vertices carry four
// bone indices in CUSTOM0 and four weights in CUSTOM1 (systems/life/vat.gd). Each instance blends two rows:
// INSTANCE_CUSTOM.x = row A, .y = row B, .z = mix (two frames of a clip, or the old clip's frame and the new one's
// during a cross-fade).
uniform sampler2D vat_bones : filter_nearest, repeat_disable;

mat4 vat_bone(float b, float row) {
	int x = int(b + 0.5) * 3, y = int(row + 0.5);
	vec4 a = texelFetch(vat_bones, ivec2(x, y), 0);
	vec4 c = texelFetch(vat_bones, ivec2(x + 1, y), 0);
	vec4 d = texelFetch(vat_bones, ivec2(x + 2, y), 0);
	return mat4(vec4(a.x, c.x, d.x, 0.0), vec4(a.y, c.y, d.y, 0.0), vec4(a.z, c.z, d.z, 0.0), vec4(a.w, c.w, d.w, 1.0));
}

mat4 vat_skin(vec4 idx, vec4 w, vec3 anim) {
	mat4 m = mat4(0.0);
	for (int k = 0; k < 4; k++) {
		float wk = w[k];
		if (wk <= 0.0) continue;
		mat4 b0 = vat_bone(idx[k], anim.x);
		mat4 b1 = vat_bone(idx[k], anim.y);
		m += wk * (b0 + (b1 - b0) * anim.z);
	}
	return m;
}

// per-instance tint packed into one float: r + 256 g + 65536 b, each byte / 128 (128 = 1.0, up to ~2.0)
vec3 vat_tint(float packed) {
	uint p = uint(max(packed, 0.0) + 0.5);
	if (p == 0u) return vec3(1.0);
	return vec3(float(p & 255u), float((p >> 8u) & 255u), float((p >> 16u) & 255u)) / 128.0;
}
