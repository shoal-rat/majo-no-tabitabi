shader_type spatial;
// The fog that hides the skerry until its bell has rung (trails.gd veil): staggered cards, each a heap of soft billows on the
// sea, crisp at the crown and torn at the foot. It has the hour's own light: the sun (or the Moon) on the billows that face it,
// the sky's colour in its folds, a glow at thin edges against the light. opening 0..1: the banks part sideways and sink.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://render/look.gdshaderinc"

uniform float opening = 0.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
varying vec2 v_tile;       // -1..1 over the card
varying vec3 v_wp;
varying flat vec4 v_card;  // half its size (m), a number of its own, how much of it is there

void vertex() {
	float i = UV.x, f = float(VERTEX_ID % 4), t = mv_wind.w;
	vec3 s = fract(vec3(i * 0.61803, i * 0.75488, i * 0.56984));
	v_tile = vec2((f == 1.0 || f == 2.0) ? 1.0 : -1.0, UV.y * 2.0 - 1.0);
	vec3 org = MODEL_MATRIX[3].xyz, pos = org;
	float k = smoothstep(0.0, 1.0, opening), flank = s.y > 0.5 ? 1.0 : -1.0;
	vec2 shore = normalize(CAMERA_POSITION_WORLD.xz - org.xz + vec2(1e-4, 0.0)), across = vec2(-shore.y, shore.x);
	pos.xz += across * ((s.y - 0.5) * 174.0 + flank * 137.0 * k + sin(i + t * 0.19) * 6.0) + shore * (12.0 + s.x * 32.0);
	pos.y += (10.0 + 21.0 * s.z) * (1.0 - k);
	vec2 size = vec2(76.0 + s.x * 26.0, 36.0 + 14.0 * s.y - 25.0 * k);
	// upright, turned to the eye about the vertical: it stands on the sea however one looks at it
	vec3 to = normalize(vec3(CAMERA_POSITION_WORLD.x - pos.x, 0.0, CAMERA_POSITION_WORLD.z - pos.z) + vec3(1e-4, 0.0, 0.0));
	v_wp = pos + cross(vec3(0.0, 1.0, 0.0), to) * v_tile.x * size.x + vec3(0.0, v_tile.y * size.y, 0.0);
	v_card = vec4(size, s.x * 7.0 + s.z, 0.92 * (1.0 - k) * smoothstep(46.0, 139.0, distance(CAMERA_POSITION_WORLD, org)));
	VERTEX = (VIEW_MATRIX * vec4(v_wp, 1.0)).xyz;
}

// how far inside the heap a point of the card lies: a round mass with billows of three sizes on it, small ones on the crests
float heap(vec2 v, vec2 m, float own) {
	vec2 q = m + own * 37.0, drift = vec2(mv_wind.w * 0.9, -mv_wind.w * 0.35);
	float a = textureLod(look_noise, (q + drift) / 230.0, 0.0).r, b = textureLod(look_noise, (q + 1.6 * drift) / 105.0, 0.0).g;
	float c = textureLod(look_noise, (q + 2.4 * drift) / 46.0, 0.0).b;
	v.y = v.y < 0.0 ? v.y * 0.72 : v.y;      // flat at the foot, domed above
	return 1.0 - length(v) + 1.15 * (a - 0.5) + 0.85 * (b - 0.5) + 0.42 * (c - 0.5) * smoothstep(0.35, 0.6, b);
}

void fragment() {
	vec2 m = v_tile * v_card.xy;
	float h = heap(v_tile, m, v_card.z), a = smoothstep(0.10, 0.46, h);
	a *= smoothstep(0.0, 9.0, v_wp.y + 5.0 * (texture(look_noise, vec2(m.x / 60.0 + v_card.z, mv_wind.w * 0.01)).r - 0.35)) * v_card.w;
	if (a < 0.004) discard;
	vec3 dir = normalize(v_wp - CAMERA_POSITION_WORLD), key = mv_fog.xyz;
	vec3 right = normalize(cross(dir, vec3(0.0, 1.0, 0.0)));
	vec2 l = vec2(dot(key, right), key.y);        // the light in the card's plane: the billows turn from it or to it
	float turn = h - heap(v_tile + l * 15.0 / v_card.xy, m + l * 15.0, v_card.z);
	float front = dot(key, -dir), lit = smoothstep(-0.20, 0.34, turn + 0.16 * front + 0.12 * v_tile.y);
	float thin = (1.0 - smoothstep(0.12, 0.62, h)) * pow(max(dot(dir, key), 0.0), 3.0);
	vec3 sky = mv_dome(normalize(vec3(dir.x, 0.10, dir.z)));
	vec3 shade = mix(mv_hemi_sky * mv_shadow_tint * 1.25, sky, 0.45);
	vec3 crown = mv_hemi_sky * 1.15 + mv_sun_col * 0.50;
	vec3 c = mix(shade * (0.78 + 0.22 * smoothstep(-0.9, 0.3, v_tile.y)), crown, 0.88 * lit) + mv_sun_col * 0.35 * thin;
	ALBEDO = mv_surface_out(mix(c, sky, 0.18 + 0.30 * smoothstep(300.0, 1100.0, length(VERTEX))));
	ALPHA = a;
}
