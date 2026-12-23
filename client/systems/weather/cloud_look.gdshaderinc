// The clouds' picture (cloud_view.gdshader) turned into colour, at the full resolution of whoever draws it: the dome
// (render/sky.gdshader) and the clouds in front of the land (cloud_veil.gdshader). Needs render/look.gdshaderinc.

// The picture stores a distance (m) so that half floats and bytes both keep it to a few percent, 0 .. 1.
float cloud_code(float m) { return log2(1.0 + m / 50.0) / 8.0; }
float cloud_metres(float code) { return (exp2(code * 8.0) - 1.0) * 50.0; }
const float FOG_M = 38.0;   // how far one sees inside a cloud

uniform sampler2D cloud_view : filter_linear, repeat_disable, hint_default_transparent;
uniform vec3 cloud_lit = vec3(4.4, 4.2, 3.6);        // the sunlit crown
uniform vec3 cloud_mid = vec3(1.5, 1.95, 2.85);      // the turn from light to shade
uniform vec3 cloud_sh = vec3(0.47, 0.66, 1.14);      // its shade under the open sky
uniform vec3 cloud_belly = vec3(0.24, 0.35, 0.68);   // the flat foot
uniform vec3 cloud_rim = vec3(3.2, 2.6, 1.9);        // light coming through a thin edge toward the sun

// tone: light, sky, distance code as the picture holds them (not premultiplied); dir the view ray
vec3 cloud_colour(vec3 tone, vec3 dir) {
	float sun = tone.x * 2.0;
	vec3 c = mix(cloud_belly, cloud_sh, tone.y);
	c = mix(c, cloud_mid, smoothstep(0.10, 0.48, sun));
	c = mix(c, cloud_lit, smoothstep(0.44, 0.92, sun));
	c += cloud_rim * (max(sun - 1.0, 0.0) * 0.6);
	return mix(c, mv_dome(dir), 1.0 - exp(-pow(cloud_metres(tone.z) / 5600.0, 1.6)));
}

// The clouds at a point of the screen: colour, cover; at = their distance (m).
vec4 cloud_seen(vec2 uv, vec3 dir, out float at) {
	at = 1e6;
	vec4 g = textureLod(cloud_view, uv, 0.0);
	// a crown's outline, two of the picture's pixels wide, is drawn in one of the screen's; soft feet and fog stay soft
	float cover = mix(g.a, smoothstep(0.24, 0.76, g.a), smoothstep(0.03, 0.12, fwidth(g.a)));
	if (cover < 0.002) return vec4(0.0);
	g.rgb /= max(g.a, 1e-3);
	at = cloud_metres(g.b);
	return vec4(cloud_colour(g.rgb, dir), cover);
}
