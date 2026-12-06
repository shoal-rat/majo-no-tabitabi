// Character / creature cel shader: port of the web CelMaterial (web src/actors/celmat.js RE_Direct_Toon + the
// ambient split). Works on skinned meshes (Godot skins before vertex()). One material per source material; the kind
// presets and the shade tint are filled by systems/look/look.gd (Look.cel_material).
//   cel_p = (terminator, softness, rim, shadow weight)   cel_q = (warm band / sss, hair spec, sheen, self light)
//   cel_g = (grain, -, garment 0/1, -)                   kind: 0 cloth 1 skin 2 face 3 hair 4 eye 5 line 6 fur
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool use_vertex_color = false;
uniform float alpha_scissor = 0.0;
uniform int kind = 0;
uniform vec4 cel_p = vec4(0.5, 0.05, 0.55, 1.0);
uniform vec4 cel_q = vec4(0.0, 0.0, 0.12, 0.0);
uniform vec4 cel_g = vec4(0.07, 0.0, 0.0, 0.0);
uniform vec3 shade_tint = vec3(0.39, 0.41, 0.5);
uniform float tint_k = 1.0;          // how much the shade takes the land's shadow colour (skin / face 0.35)
uniform vec3 emission_col : source_color = vec3(0.0);
uniform float emission_k = 0.0;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 shade_col(vec3 a) {
	float l = mv_lum(a);
	if (cel_g.z > 0.5) {
		// garments: light cloth keeps a light blue-grey shade, strong colours go deeper, warm reds lean crimson
		vec3 g = max(mix(vec3(l), a, 1.15), vec3(0.0)) * shade_tint * mix(0.9, 1.32, smoothstep(0.3, 0.85, l));
		g.b += g.r * 0.06;
		return g;
	}
	return max(mix(vec3(l), a, 1.3), vec3(0.0)) * shade_tint;
}

void fragment() {
	vec4 c = albedo * texture(albedo_tex, UV);
	if (use_vertex_color) c *= COLOR;
	if (cel_g.z > 0.5) {
		// very saturated garment colours lose 10 % chroma (web FRAG_COLOR)
		float hi = max(c.r, max(c.g, c.b)), lo = min(c.r, min(c.g, c.b));
		float sat = (hi - lo) / max(hi, 1e-4);
		c.rgb = mix(vec3(mv_lum(c.rgb)), c.rgb, 1.0 - 0.1 * smoothstep(0.75, 0.98, sat));
	}
	ALBEDO = c.rgb;
	if (alpha_scissor > 0.0) { ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = alpha_scissor; }
	vec3 e = emission_col * emission_k;
	if (kind == 4) e += c.rgb * cel_q.w * (cel_q.w > 0.3 ? 0.55 : 0.25);          // eyes stay bright and glossy
	if (kind == 2) e += c.rgb * vec3(1.0, 0.9, 0.86) * 0.04 / PI;                 // face: warm lift in the shade
	EMISSION = e;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
	vec3 a = ALBEDO;
	float ndl = dot(N, L);
	vec3 Lc = LIGHT_COLOR;
	float shadow = 1.0;
	if (LIGHT_IS_DIRECTIONAL) shadow = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
	else Lc *= ATTENUATION;
	float h = ndl * 0.5 + 0.5;
	float r = smoothstep(cel_p.x - cel_p.y, cel_p.x + cel_p.y, h);
	float sh = mix(1.0, smoothstep(0.2, 0.8, shadow), cel_p.w);
	r *= sh;
	float gm = step(0.5, cel_g.z);
	vec3 col = mix(shade_col(a), a * mix(vec3(1.0), vec3(1.035, 1.0, 0.94), gm), r);
	float band = r * (1.0 - r) * 4.0;
	col += a * vec3(1.0, 0.36, 0.22) * band * (cel_q.x + gm * 0.1);
	if (kind <= 3) Lc *= min(1.0, 3.2 / max(mv_lum(Lc), 1e-4));   // no single light past full sun on cloth / skin
	float ndv = clamp(dot(N, V), 0.0, 1.0);
	vec3 add = col;
	float rim = smoothstep(0.58, 0.74, 1.0 - ndv);
	float toL = clamp(ndl * 0.75 + 0.4, 0.0, 1.0) * (0.45 + 0.55 * clamp(-dot(V, L) * 0.5 + 0.5, 0.0, 1.0));
	add += mix(mix(a, vec3(1.0), 0.5), mix(a, vec3(1.0, 0.95, 0.86), 0.6), gm) * rim * toL * cel_p.z * sh;
	add += a * pow(1.0 - ndv, 2.0) * cel_q.z * r;
	if (kind <= 3) {
		// thin rim on the light's side of the silhouette, also back-lit or in cast shadow (never melts into the ground)
		float nl = length(N.xy), ll = length(L.xy);
		float side = (nl > 1e-4 && ll > 1e-4) ? dot(N.xy / nl, L.xy / ll) : 0.0;
		float thin = smoothstep(0.66, 0.82, 1.0 - ndv) * smoothstep(0.05, 0.55, side);
		float back = 0.6 + 0.4 * clamp(-dot(V, L), 0.0, 1.0);
		add += mix(a, vec3(1.0, 0.95, 0.86), 0.7) * thin * back * (0.55 + 0.45 * sh) * min(1.3, 2.2 * cel_p.z) / max(mv_lum(Lc), 0.6) * step(1e-3, mv_lum(Lc));
	}
	if (kind == 3 && cel_q.y > 0.0) {
		// hair: a soft sheen band where the view (lifted toward the light) grazes the strands
		vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		vec3 T = normalize(up - N * dot(N, up) + vec3(1e-5));
		vec3 Hh = normalize(V * 0.7 + L * 0.3 + up * 0.22);
		float th = dot(normalize(T + N * 0.1), Hh);
		float s = pow(sqrt(max(0.0, 1.0 - th * th)), 48.0);
		s = smoothstep(0.3, 0.62, s) * (0.3 + 0.7 * r) * smoothstep(0.05, 0.35, dot(N, up) + 0.25);
		add += mix(a * 2.5 + 0.1, vec3(1.0, 0.96, 0.9), 0.5) * s * cel_q.y * 0.6;
	}
	SPECULAR_LIGHT += Lc * add / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		vec3 amb = mv_ambient(nw, r, tint_k);
		// the sky / bounce light splits with the sun's terminator too, so the two tones read under a bright sky
		float sunK = smoothstep(0.04, 0.6, mv_lum(Lc));
		vec3 amb_shade = mix(vec3(1.0), shade_tint * 1.15, 0.8);
		amb *= mix(vec3(1.0), mix(amb_shade, vec3(1.0), r), sunK);
		// soft sky rim on every silhouette (readable against dark ground and at night)
		amb += amb * smoothstep(0.76, 0.91, 1.0 - ndv) * cel_p.z * 0.9;
		DIFFUSE_LIGHT += amb / PI;
	}
}
