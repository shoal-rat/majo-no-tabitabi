// The sand of the White Combs (docs/systems/regions.md): dunes that walk with the island's wind. Used by
// render/terrain.gdshader where a land's row says "strata" and the ground lies west of the coloured clay.
// Cream where the wind blows it up the long back, rosy and smooth where it slides down the lee; the wind writes ripples on
// it, dark heavy grains gather in their troughs; round the rain water it is dark and firm.
const vec2 MV_BLOWS = vec2(0.8645, 0.5026);       // where the wind goes (mv_wind.xy, which a gust may turn)
const float MV_RAIN = 4.6;                         // m: how high the rain water stands between the dunes

// one wave of the wind, 0..1 along its way: a long rise, a short fall, both rounded. x height, y slope along the wind
vec2 mv_ripple(float u) {
	u = fract(u);
	return u < 0.70 ? vec2(0.5 - 0.5 * cos(u / 0.70 * PI), -1.12 * sin(u / 0.70 * PI)) : vec2(0.5 + 0.5 * cos((u - 0.70) / 0.30 * PI), 2.62 * sin((u - 0.70) / 0.30 * PI));
}

// n: the ground's normal, slow: noise over ~270 m, px: metres in a pixel, stroke: the painter's; bend: what to add to the normal
vec3 mv_dunes(sampler2D noise, vec3 p, vec3 n, float slow, float px, float stroke, out vec3 bend) {
	vec2 q = vec2(dot(p.xz, MV_BLOWS), dot(p.xz, vec2(-MV_BLOWS.y, MV_BLOWS.x)));
	float lee = smoothstep(0.12, 0.40, dot(n.xz, MV_BLOWS));
	vec4 a = texture(noise, q / vec2(11.0, 17.0)), b = texture(noise, q / vec2(47.0, 90.0) + 0.3);
	vec3 c = mix(vec3(0.850, 0.735, 0.555), vec3(0.815, 0.635, 0.505), smoothstep(0.30, 0.70, slow + 0.35 * (b.r - 0.5) + 0.42 * lee));
	// ripples a hand and a half apart, and waves of 5 m that carry them
	float fine = (1.0 - smoothstep(0.045, 0.15, px)) * (1.0 - lee) * smoothstep(0.30, 0.52, 0.6 * a.r + 0.4 * b.g);
	float broad = (1.0 - smoothstep(0.5, 1.5, px)) * (1.0 - lee);
	vec2 r = mv_ripple((q.x + 1.3 * (a.g - 0.5) + 0.05 * sin(q.y * 2.3 + 6.0 * a.b)) / 0.33);
	vec2 w = mv_ripple((q.x + 7.0 * (b.r - 0.5) + 0.8 * sin(q.y * 0.21 + 5.0 * b.g)) / 5.4);
	c *= 1.0 + 0.10 * fine * (r.x - 0.5) + 0.05 * broad * (w.x - 0.5);
	c = mix(c, c * vec3(0.76, 0.72, 0.78), 0.30 * fine * smoothstep(0.45, 0.0, r.x) + 0.12 * broad * smoothstep(0.55, 0.0, w.x));
	bend = vec3(MV_BLOWS.x, 0.0, MV_BLOWS.y) * (0.105 * fine * r.y + 0.040 * broad * w.y);
	// on the lee it has slid in tongues
	float slid = texture(noise, vec2(q.y / 9.0, p.y / 34.0)).g;
	c *= 1.0 + 0.16 * lee * (slid - 0.5) * (1.0 - smoothstep(0.3, 1.2, px)) + 0.30 * stroke;
	// the rain water's edge (not the beach: that has its own)
	float beach = smoothstep(926.0, 918.0, p.z - 18.0 * sin(p.x / 130.0) - 12.0 * sin(p.x / 47.0));
	float deep = p.y - MV_RAIN;
	float wet = smoothstep(0.85, 0.20, deep + 0.5 * (b.g - 0.5)) * smoothstep(-1.6, -0.2, deep) * beach;
	c = mix(c, c * vec3(0.63, 0.57, 0.55), 0.85 * wet);
	bend *= 1.0 - wet;
	return c;
}
