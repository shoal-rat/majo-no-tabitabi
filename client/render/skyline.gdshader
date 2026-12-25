// The woods beyond the grove's last tier (systems/world/skyline.gd): one opaque hull of 18 or 30 triangles for every tree,
// reshaped here to its species' crown, in the crown's colours and light (render/crown.gdshader) so the two never part. A real
// crown is half shade between its leaves: the hull, which has none, wears the mean of both.
// UV.x 0 = stem, 2 = leaves; UV.y = the shade painted into the hull. INSTANCE_CUSTOM = the crown's radii and its height
// (negative: a conifer).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/key_light.gdshaderinc"

uniform vec2 skyline = vec2(900.0, 1638.0);   // where the hulls take over and where they end (m)
varying vec3 pigment;
varying float v_sky;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float seed = fract(sin(dot(base.xz, vec2(12.9898, 78.233))) * 43758.5453), bias = seed - 0.5;
	float d = distance(CAMERA_POSITION_WORLD, base);
	float show = smoothstep(skyline.x * 0.72, skyline.x * 0.91, d) * (1.0 - smoothstep(skyline.y - 245.0, skyline.y, d + 67.0 * seed));
	bool leaf = UV.x > 0.5, pine = INSTANCE_CUSTOM.w < 0.0;
	float cy = abs(INSTANCE_CUSTOM.w), h = VERTEX.y;
	if (leaf) {
		if (pine) {
			VERTEX.xz *= (0.82 + 0.14 * bias) * (1.0 - 0.58 * smoothstep(0.25, 0.60, VERTEX.y));
			VERTEX.y -= 0.48 * (1.0 - abs(VERTEX.y));
		} else {
			VERTEX.y += dot(VERTEX.xz, vec2(0.39, -0.22)) * bias;
			VERTEX.xz = VERTEX.xz * 0.90 + vec2(bias, -bias) * max(VERTEX.y, 0.0) * 0.38;
		}
		VERTEX = VERTEX * INSTANCE_CUSTOM.xyz * vec3(1.13, 1.0, 1.13) + vec3(0.0, cy, 0.0);
	} else {
		VERTEX.y = mix(-0.26, cy, VERTEX.y);
	}
	VERTEX *= vec3(show, min(1.0, show * 1.32), show);

	vec3 wood = vec3(0.136, 0.078, 0.065);
	vec3 tint = leaf ? COLOR.rgb : wood;
	v_sky = clamp(0.62 + 0.38 * h, 0.2, 1.0);
	if (leaf && COLOR.a > -0.5) {
		float turned = clamp((tint.r - tint.g * 0.85) / max(tint.r, 0.02) * 2.2, 0.0, 1.0);
		vec3 cool = pine ? vec3(0.08, 0.34, 0.76) : mix(vec3(0.20, 0.54, 1.02), vec3(0.70, 0.46, 0.74), turned);
		vec3 warm = pine ? vec3(0.22, 0.50, 0.60) : mix(vec3(0.56, 0.80, 0.62), vec3(1.00, 1.02, 0.74), turned);
		pigment = tint * mix(cool, warm, smoothstep(-0.55, 0.85, h)) * UV.y * (0.93 + 0.14 * seed);
	} else {
		pigment = tint * UV.y;
	}
	if (mv_season.x + mv_season.y > 0.001) {
		float zone = mv_season_at(base.xz).x, winter = zone * mv_season.x;
		if (leaf && !pine) {
			vec3 copper = mix(vec3(0.92, 0.67, 0.09), vec3(0.62, 0.12, 0.04), seed);
			pigment = mix(pigment, copper * (mv_lum(tint) / mv_lum(copper)), mv_season.y * zone);
			float bare = smoothstep(0.0, 0.48, winter - seed * 0.35);
			VERTEX.xz *= 1.0 - 0.82 * bare;
			pigment = mix(pigment, wood, bare);
		}
		pigment = mix(pigment, MV_SNOW, smoothstep(0.12, 0.65, NORMAL.y) * winter);
	}
}

void fragment() {
	ALBEDO = pigment;
	ROUGHNESS = 1.0;
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, vec3(0.0));
	FOG = vec4(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ndl = dot(NORMAL, LIGHT);
		float form = smoothstep(-0.46, 0.66, ndl);
		float plane = 0.20 + 0.36 * smoothstep(-0.10, 0.12, ndl) + 0.44 * smoothstep(0.34, 0.60, ndl);
		float sun = mix(form, plane, 0.38) * mix(0.62, 1.0, v_sky) * ATTENUATION;
		vec3 nw = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		DIFFUSE_LIGHT += (mv_ambient(nw, sun, 1.0) * mix(0.34, 1.06, v_sky) + LIGHT_COLOR * sun) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	}
}
