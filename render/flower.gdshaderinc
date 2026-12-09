// Shared by the flower sea's heads and loose petals (render/flower_head.gdshader, render/flower_petal.gdshader;
// systems/look/flower_sea.gd): which flower a band colour is, and the petal light. Include after the shader's own
// uniforms look_a / look_b / look_noise and varyings v_wp, v_thin, v_gloss (light() reads them).

// The flower of a band colour (linear instance / particle colour): 0 poppy (red), 1 cornflower (blue, violet),
// 2 buttercup (yellow), 3 ox-eye daisy (the pale heads). world.set_fade mixes the heads 0.8 toward grey and dims them
// 12 % for the grey return; the classes hold at both ends (tools/look/gen-flowers.mjs has the palette).
int fl_species(vec3 c) {
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = (mx - mn) / max(mx, 1e-4);
	if (sat < 0.42) return mx > 0.36 ? 3 : 1;   // pale (bright or greyed) | greyed blue and violet
	if (c.b >= mx) return 1;
	return (c.g - c.b) / max(c.r - c.b, 1e-4) < 0.45 ? 0 : 2;
}

// 0 the bright sea .. 1 the grey return, from the same colour (the centres the band colour does not tint dull with it).
float fl_dull(vec3 c, int sp) {
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = (mx - mn) / max(mx, 1e-4);
	return sp == 3 ? 1.0 - smoothstep(0.5, 0.75, mx) : 1.0 - smoothstep(0.58, 0.66, sat);
}

vec3 fl_rot(vec3 v, vec3 ax, float a) {
	return v * cos(a) + cross(ax, v) * sin(a) + ax * dot(ax, v) * (1.0 - cos(a));
}

// The world toon light (render/toon.gdshader) for petals: wrapped, banded, a rim toward the sun, the sun shining
// through thin petals from behind (v_thin: 1 a thin petal, 0 a flower's centre), a small lacquer glint (v_gloss > 0).
// v_gloss < 0 dims the rim (-1: none): the grey sea's heads and stalks are the web's plain toon (trans 0, rim 0).
void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
	float ndl = dot(N, L);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float lit = smoothstep(-0.03, 0.09, ndl) * sh;
		float wrap = look_a.z;
		float soft = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
		float inc = clamp(ndl, 0.0, 1.0);
		float planes = 0.27 + 0.32 * smoothstep(0.16, 0.35, inc) + 0.41 * smoothstep(0.57, 0.79, inc);
		vec3 col = LIGHT_COLOR;
		DIFFUSE_LIGHT += col * (lit * mix(0.17 + 0.83 * inc, planes, 0.62) + (1.0 - lit) * soft * 0.11 * sh) / PI;
		float ndv = clamp(dot(N, V), 0.0, 1.0);
		float fres = (1.0 - ndv) * (1.0 - ndv); fres *= fres;
		float back = 0.4 + 0.6 * clamp(dot(-V, L), 0.0, 1.0);
		SPECULAR_LIGHT += col * mix(ALBEDO, vec3(1.0), 0.35) * (1.7 * look_a.x * clamp(1.0 + v_gloss, 0.0, 1.0) * fres * clamp(ndl * 0.6 + 0.55, 0.0, 1.0) * back * sh * mv_light.z) / PI;
		if (v_gloss > 0.01) {
			vec3 H = normalize(L + V);
			float s = pow(clamp(dot(N, H), 0.0, 1.0), 18.0);
			SPECULAR_LIGHT += col * (0.55 * v_gloss * smoothstep(0.35, 0.6, s) * lit);
		}
		float bt = clamp(dot(-V, L), 0.0, 1.0); bt *= bt;
		DIFFUSE_LIGHT += col * (look_b.x * v_thin * (0.2 + 0.9 * bt) * (0.4 + 0.6 * sh) * clamp(0.75 - ndl * 0.6, 0.0, 1.0)) / PI;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		DIFFUSE_LIGHT += mv_ambient(nw, lit, look_a.w) / PI;
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(abs(ndl) * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
