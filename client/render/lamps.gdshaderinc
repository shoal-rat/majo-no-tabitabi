// Lamp pools by night: port of the web edition's light r3 block (web src/render/veilhook.js, map baked by
// src/world/sky.js updateLampPools; here systems/world/lamps.gd). Every lantern near the view, read from a
// camera-centred 128 x 128 m map: r how much flame and g how much witch light falls on a spot of the ground plan, b and a
// the first and second moment of its height. Fixed cost, no per-lamp loop. Mean and spread give two heights the light
// comes from, half of it from each: a post pools on the paving though strings of lanterns hang over it, while roofs far
// above a lantern and floors far below stay dark. The gradient of the map points at the lamps, so walls facing them catch
// more light. Faded out beyond 40-56 m; mv_lamp_box.w = the night fade (0 by day: one compare). Included by
// render/look.gdshaderinc after mv_roll_k; mv_ambient_at() is the ambient of the surface shaders: sky fill x street
// canyon + lamp pools.

global uniform sampler2D mv_lamp_map;   // RGBA half float, linear filter (systems/world/lamps.gd)
global uniform vec4 mv_lamp_box;        // origin x, origin z, the height the lamps are counted from, night k

const float MV_LAMP_SIZE = 128.0;
const vec3 MV_FLAME = vec3(1.0, 0.54, 0.22), MV_WITCH = vec3(0.34, 0.68, 1.0);

vec3 mv_lamp_pool(vec3 wp, vec3 nw, vec3 cam) {
	if (mv_lamp_box.w <= 0.0) {
		return vec3(0.0);
	}
	vec2 u = (wp.xz - mv_lamp_box.xy) / MV_LAMP_SIZE;
	if (u.x < 0.0 || u.y < 0.0 || u.x > 1.0 || u.y > 1.0) {
		return vec3(0.0);
	}
	vec4 t = textureLod(mv_lamp_map, u, 0.0);
	float l = t.r + t.g;
	if (l <= 3e-3) {
		return vec3(0.0);
	}
	float mean = t.b / l, spread = sqrt(max(t.a / l - mean * mean, 0.0));
	vec2 over = mean + vec2(-spread, spread) - (wp.y - mv_lamp_box.z);          // how high the lower and the upper half hang over this
	// a lantern on a post pools below it, the strings overhead less; on a wall its light stays a round pool
	vec2 lh = clamp(1.0 - over * over * mix(0.040, 0.011, smoothstep(0.35, 0.80, abs(nw.y))), 0.0, 1.0);
	float gs = 0.75 / MV_LAMP_SIZE;
	vec2 g = vec2(dot(textureLod(mv_lamp_map, u + vec2(gs, 0.0), 0.0).rg, vec2(1.0)), dot(textureLod(mv_lamp_map, u + vec2(0.0, gs), 0.0).rg, vec2(1.0))) - l;
	g *= 1.6 / max(length(g), 0.16 * l);             // right under a lamp, or half way between two, it comes from above
	vec2 up = max(over, vec2(-1.0)) + 0.3;
	vec2 ln = clamp((dot(nw.xz, g) + nw.y * up) / sqrt(dot(g, g) + up * up) * 0.8 + 0.2, 0.0, 1.0);
	float far = 1.0 - smoothstep(40.0, 56.0, length(wp.xz - cam.xz));
	vec2 won = t.rg * t.rg * (1.3 / (l + 0.7));      // the stronger light has the spot: pale under a post, golden by a door, dusk between
	vec3 c = (won.x * MV_FLAME + won.y * MV_WITCH) * (dot(lh * lh * (0.25 + 0.75 * ln), vec2(0.5)) * far * mv_lamp_box.w);
	// overlapping pools (a string of lanterns) roll off toward the lantern hue instead of adding up to white
	return c * mv_roll_k(c, 3.2, 5.2);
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
