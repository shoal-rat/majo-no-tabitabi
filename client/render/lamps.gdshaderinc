// Lamp pools by night: port of the web edition's light r3 block (web src/render/veilhook.js, map baked by
// src/world/sky.js updateLampPools; here systems/world/lamps.gd). Every lantern near the view, read from a
// camera-centred 128 x 128 m map (rgb = summed pool colour on the ground plane, a = pool luminance x lamp height):
// fixed cost, no per-lamp loop. The lamp height comes back from the alpha, so roofs high above a lantern and floors
// far below stay dark; the gradient of the map points at the lamps, so walls facing them catch more light. Faded out
// beyond 40-56 m; mv_lamp_box.w = the night fade (0 by day: one compare). Included by render/look.gdshaderinc after
// mv_roll_k; mv_ambient_at() is the ambient of the surface shaders: sky fill x street canyon + lamp pools.

global uniform sampler2D mv_lamp_map;   // RGBA half float, linear filter (systems/world/lamps.gd)
global uniform vec4 mv_lamp_box;        // origin x, origin z, 1 / size (m), night k

const vec3 MV_LUM = vec3(0.2126, 0.7152, 0.0722);

vec3 mv_lamp_pool(vec3 wp, vec3 nw, vec3 cam) {
	if (mv_lamp_box.w <= 0.0) {
		return vec3(0.0);
	}
	vec2 u = (wp.xz - mv_lamp_box.xy) * mv_lamp_box.z;
	if (u.x < 0.0 || u.y < 0.0 || u.x > 1.0 || u.y > 1.0) {
		return vec3(0.0);
	}
	vec4 t = textureLod(mv_lamp_map, u, 0.0);
	float l = dot(t.rgb, MV_LUM);
	if (l <= 2e-3) {
		return vec3(0.0);
	}
	float ly = t.a / l;
	float dy = wp.y - ly;
	float lh = clamp(1.0 - dy * dy * 0.018, 0.0, 1.0);   // a lantern on a post pools below it; the strings overhead much less
	float gs = mv_lamp_box.z * 0.75;
	float lx = dot(textureLod(mv_lamp_map, u + vec2(gs, 0.0), 0.0).rgb, MV_LUM);
	float lz = dot(textureLod(mv_lamp_map, u + vec2(0.0, gs), 0.0).rgb, MV_LUM);
	vec2 g = vec2(lx - l, lz - l);
	vec2 gd = dot(g, g) > 1e-8 ? normalize(g) : vec2(0.0);
	vec3 ld = normalize(vec3(gd.x * 1.6, max(ly - wp.y, -1.0) + 0.3, gd.y * 1.6));
	float ln = clamp(dot(nw, ld) * 0.8 + 0.2, 0.0, 1.0);
	float far = 1.0 - smoothstep(40.0, 56.0, length(wp.xz - cam.xz));
	vec3 c = t.rgb * (lh * lh * far * mv_lamp_box.w * (0.25 + 0.75 * ln));
	// overlapping pools (a string of lanterns) roll off toward the lantern hue instead of adding up to white
	return c * mv_roll_k(c, 2.4, 4.0);
}

// The surface ambient (web: irradiance += mvAmb x contact x mvCanyonSky + the lamp pools): wp = world position,
// cam = camera position (INV_VIEW_MATRIX[3].xyz in light()).
vec3 mv_ambient_at(vec3 nw, float lit_, float tint_k_, vec3 wp, vec3 cam) {
	float visible = mv_canyon(wp);
	// Skylight reflected back from the opposite row of pale houses.
	// Keeps the depth of the alley without crushing the first two floors.
	// Separate blue sky reflected by paving from the warmer bounce on a
	// vertical facade. The sky's intensity already tracks weather and time.
	float up = smoothstep(-0.15, 0.9, nw.y);
	vec3 day = mix(vec3(0.405, 0.432, 0.546), vec3(0.306, 0.504, 0.843), up);
	vec3 fill_ = mix(day * mv_light.x, vec3(0.079, 0.113, 0.206), max(mv_sky.x, mv_sky.w));
	float reflected = (1.0 - visible) * (1.0 - lit_ * 0.68) * clamp(nw.y + 1.12, 0.14, 1.0);
	return mv_ambient(nw, lit_, tint_k_) * visible + fill_ * reflected + mv_lamp_pool(wp, nw, cam);
}
