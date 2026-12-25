// The ink line of a thing made for a story (systems/story/kit/handwork.gd), the next_pass of its material. The piece again,
// one line wider and a few millimetres farther from the eye, in a dark tone of its own colours: what shows of it is the
// outline of every layer, petal before petal. CUSTOM0 says which way "wider" is: out of a solid piece (w 1; there only the
// side that is turned away is drawn, as in every inverted hull), out over the free edge of a petal or a page (w 0), which
// has no far side. Width and reach: the people's (outline.gdshader).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"

varying vec3 v_tone;
varying float v_solid;
varying float v_facing;

void vertex() {
	v_tone = COLOR.rgb;
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v_solid = CUSTOM0.w;
	v_facing = dot((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz, -seen.xyz);
	float away = -seen.z;
	vec3 wide = (MODELVIEW_MATRIX * vec4(CUSTOM0.xyz, 0.0)).xyz;
	float size = length(wide);
	if (size > 1e-6 && away > 0.0) {
		float high = max(VIEWPORT_SIZE.y, 200.0);
		float px = mv_look.x * (high / 900.0) * mix(1.0, 0.5, smoothstep(2.0, 14.0, away));
		float line = min(px * 2.0 * away / (abs(PROJECTION_MATRIX[1][1]) * high), 0.0045) * (1.0 - smoothstep(mv_look.y * 0.55, mv_look.y, away));
		vec3 off = vec3(wide.xy / size, 0.0) * line + normalize(seen.xyz) * (0.0035 + line);
		mat3 m = mat3(MODEL_MATRIX);
		VERTEX += transpose(m) * (INV_VIEW_MATRIX * vec4(off, 0.0)).xyz / max(dot(m[0], m[0]), 1e-8);
	}
}

void fragment() {
	if (v_solid > 0.2 && v_facing > 0.0) discard;
	if (PROJECTION_MATRIX[3][3] < 0.5 && (CAMERA_VISIBLE_LAYERS & MV_MIRROR_LAYERS) != 0u && mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.z)) discard;
	float bright = max(v_tone.r, max(v_tone.g, v_tone.b));
	vec3 hue = v_tone / max(bright, 1e-3);
	ALBEDO = hue * hue * mix(0.028, 0.075, smoothstep(2.5, 12.0, -VERTEX.z)) + vec3(0.006, 0.002, 0.006);
	ROUGHNESS = 1.0;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 up = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		DIFFUSE_LIGHT += (mv_ambient(up, 1.0, 1.0) + LIGHT_COLOR * 0.5 * ATTENUATION) / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.5 / PI;
	}
}
