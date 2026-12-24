shader_type spatial;
// The sea fog that hides the skerry until its bell has rung (trails.gd _fog): a heap of round billows, great heads and
// smaller ones on their crowns, in the colours of the clouds over it (cloud_look.gdshaderinc). The heads shade one another
// and the creases between them; the outline frays, the foot melts into the haze on the water. Before a rider's face the
// billows shrink away one by one; opening 0..1: they part, sink and are gone.
render_mode unshaded, cull_back, alpha_to_coverage, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://render/look.gdshaderinc"
#include "res://systems/weather/cloud_look.gdshaderinc"

const int HEADS = 14;
uniform vec4 heads[HEADS];      // the great ones: middle (world), radius (m)
uniform vec3 middle;            // of the whole bank
uniform float opening = 0.0;
uniform sampler3D cloud_billow : filter_linear_mipmap, repeat_enable;
varying vec3 v_wp;
varying vec3 v_n;               // outward from its own billow
varying vec3 v_form;            // and from the greater mass it sits on: the light goes by that, or the heap falls apart into balls
varying vec4 v_state;           // the light the other heads let through, how open it lies, how much of the billow is there,
                                // how far its growth stands out

// the finer growth on a billow (m), as on the clouds in the sky (cloud_density.gdshaderinc LOBES_FINE)
float growth(vec3 p, float lod) {
	return dot(textureLod(cloud_billow, (p + vec3(0.6, -0.25, 0.3) * mv_wind.w) / 158.0, lod).rgb - 0.70, vec3(9.0, 6.0, 3.0));
}

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz, u = NORMAL;
	float r = length(MODEL_MATRIX[0].xyz), own = fract(dot(c, vec3(0.61, 0.37, 0.83)));
	float d = distance(CAMERA_POSITION_WORLD, c), k = smoothstep(0.0, 1.0, opening * 1.5 - 0.5 * own);
	float there = (1.0 - k) * smoothstep(16.0, 72.0, d - r) * (1.0 - smoothstep(820.0, 950.0, distance(CAMERA_POSITION_WORLD, middle)));
	vec2 out_way = normalize(c.xz - middle.xz + vec2(1e-3, 0.0));
	vec3 at = vec3(c.x, c.y * there - 5.0, c.z) + vec3(out_way.x * 74.0, -24.0, out_way.y * 74.0) * k + vec3(1.5, 1.0, 1.5) * sin(mv_wind.w * vec3(0.11, 0.17, 0.13) + own * 40.0);
	u = normalize(mat3(MODEL_MATRIX) * u);
	float lumps = clamp(r / 11.0, 0.5, 2.8);
	// (the smaller growth shapes the puffs too, or they would sit on the heads like balls)
	v_wp = at + u * vec3(1.0, 0.9, 1.0) * there * (r + growth(c + u * r, 0.5) * lumps + growth((c + u * r) * 3.3 + 71.0, 0.5) * clamp(r / 18.0, 0.24, 0.55));
	// (its foot runs out over the water; without that a round billow stands in the sea like a post)
	float low = 1.0 - smoothstep(-6.0, 26.0, v_wp.y);
	v_wp.xz += normalize(v_wp.xz - middle.xz + vec2(1e-3, 0.0)) * 30.0 * low * low * there;
	vec3 key = mv_fog.xyz, p = c + u * r;
	float free = 1.0, open = 1.0, close = 1e9, head = 0.0;
	vec3 hub = middle;
	for (int i = 0; i < HEADS; i++) {
		vec3 v = heads[i].xyz - p;
		float R = heads[i].w, far = dot(v, key), off = length(v);
		if (distance(heads[i].xyz, c) < 0.5) {   // its own
			head = 1.0;
			continue;
		}
		if (off - R < close) {
			close = off - R;
			hub = heads[i].xyz;
		}
		if (far > 0.0) free *= mix(1.0, smoothstep(0.55, 1.10, length(v - key * far) / R), smoothstep(0.0, 0.5 * R, far));
		open *= mix(0.42, 1.0, smoothstep(-0.10 * R, 0.42 * R, off - R));
	}
	v_state = vec4(free, open, there, lumps);
	v_n = u;
	v_form = normalize(mix(u, normalize(p - mix(hub, middle - vec3(0.0, 30.0, 0.0), head) + vec3(0.0, 1e-3, 0.0)), 0.60 - 0.20 * head));
	VERTEX = (VIEW_MATRIX * vec4(v_wp, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * u);
}

void fragment() {
	const vec3 K[4] = vec3[](vec3(1.0, -1.0, -1.0), vec3(-1.0, -1.0, 1.0), vec3(-1.0, 1.0, -1.0), vec3(1.0, 1.0, 1.0));
	vec3 u = normalize(v_n), form = normalize(v_form), to = v_wp - CAMERA_POSITION_WORLD, key = mv_fog.xyz, g = vec3(0.0);
	float far = length(to), e = max(0.7, far * 0.004), lod = clamp(log2(far / 260.0), 0.0, 3.0);
	vec3 dir = to / far;
	for (int i = 0; i < 4; i++) g += K[i] * growth(v_wp + K[i] * e, lod);
	g /= 4.0 * e;
	float near = 1.0 - smoothstep(140.0, 420.0, far), grey = mv_sky.z;
	if (near > 0.01) {      // close by the billows carry smaller ones
		vec3 f = vec3(0.0);
		for (int i = 0; i < 4; i++) f += K[i] * growth((v_wp + K[i] * e * 0.4) * 3.3 + 71.0, lod);
		g += f * (0.30 * near / (4.0 * e * 0.4 * 3.3));
	}
	vec3 n = normalize(form - 0.95 * min(v_state.w, 2.0) * (1.0 - 0.45 * grey) * (g - u * dot(g, u)));
	float rim = dot(u, -dir), crest = clamp(0.86 + growth(v_wp, lod) * 0.075, mix(0.40, 0.70, grey), 1.0);
	float sun = smoothstep(-0.20, 1.16, mix(dot(form, key), dot(n, key), 0.55)) * v_state.x * crest * mix(0.72, 1.0, v_state.y);
	float behind = max(dot(dir, key), 0.0);
	sun += 0.75 * behind * behind * (1.0 - smoothstep(0.05, 0.55, rim)) * v_state.x * smoothstep(0.55, 0.95, v_state.y);      // against the light its outline glows
	float sky = mix(v_state.y, 1.0, 0.5 * grey) * (0.62 + 0.38 * n.y) * crest * mix(0.62, 1.0, smoothstep(0.0, 34.0, v_wp.y)) + 0.22 * grey;
	vec3 air = mv_dome(normalize(vec3(dir.x, max(dir.y, 0.03), dir.z)));
	vec3 c = cloud_colour(vec3(0.5 * sun * (1.0 - 0.5 * grey), clamp(sky, 0.0, 1.0), cloud_code(far)), air);
	// (close by one looks into it, not at it: hardly a shade left)
	c = mix(c, cloud_colour(vec3(0.24 * v_state.x * (1.0 - 0.5 * grey), 0.80, cloud_code(far)), air), 0.62 * (1.0 - smoothstep(50.0, 240.0, far)));
	// its foot stands in the haze it sheds over the sea
	float foot = 1.0 - smoothstep(-2.0, 22.0, v_wp.y + 0.8 * growth(v_wp * vec3(1.0, 0.4, 1.0) + 60.0, lod));
	ALBEDO = mv_surface_out(mix(c, air, mix(0.18, 0.62, smoothstep(160.0, 520.0, far)) * foot + 0.25 * grey * (1.0 - foot)));
	// (and is gone in rags before it touches it)
	ALPHA = smoothstep(0.05, 0.38 + 0.20 * near, dot(normalize(u + 0.7 * near * n), -dir)) * smoothstep(-0.5, 6.5, v_wp.y + 0.7 * growth(v_wp * vec3(1.0, 0.5, 1.0) + 31.0, lod));
	ALPHA_SCISSOR_THRESHOLD = 0.18;
	ALPHA_ANTIALIASING_EDGE = 0.55;
}
