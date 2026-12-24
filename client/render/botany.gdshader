// Solid folded leaf blades, petal cups, branchlets and pollen. Only the
// original, coarser silhouette casts into the cascades.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"
#include "res://render/sightline.gdshaderinc"
#include "res://render/bark.gdshaderinc"
#include "res://render/key_light.gdshaderinc"
#include "res://render/botanical_lod.gdshaderinc"

#include "res://render/meadow.gdshaderinc"
#include "res://render/marks.gdshaderinc"
#include "res://render/wake.gdshaderinc"

uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;
uniform float reach = 39.0;
uniform float height = 6.0;
uniform int season_kind = 2;
uniform float season_hue = 0.5;
uniform bool site = false;
uniform bool floating = false;
varying vec3 pigment;
varying vec3 wp;
varying float soft;
varying float bloom;
varying vec2 leaf_uv;
varying vec3 volume_n;

void vertex() {
	leaf_uv = CUSTOM1.xy;
	volume_n = MODELVIEW_NORMAL_MATRIX * NORMAL;
	vec3 org = MODEL_MATRIX[3].xyz;
	if (leaf_uv.x < -0.5 && leaf_uv.y > 0.0) {
		// At human scale the thin outer roots sit below a boot, even on
		// unusually large trees. Keep the centre at its imported radius.
		float metre = max(0.001, length(MODEL_MATRIX[1].xyz));
		float outside = (length(VERTEX.xz) - 1.13 * leaf_uv.y) * metre;
		float root_flat = smoothstep(0.045, 0.36, outside);
		VERTEX.y = mix(VERTEX.y, min(VERTEX.y, 0.083 / metre), root_flat);
		volume_n = MODELVIEW_NORMAL_MATRIX * normalize(NORMAL + vec3(0.0, 0.28 * root_flat, 0.0));
	}
	float cam_dist = length(CAMERA_POSITION_WORLD - org);
	float d = botanical_distance(CAMERA_POSITION_WORLD - org, MODEL_MATRIX[1].xyz, season_kind);
	float keep = 1.0 - smoothstep(0.71, 1.0, d / reach);
	float seed = CUSTOM0.w;
	bool herb = season_kind >= 5;
	bool leaf = UV.x < 0.5;
	bloom = float(UV.x > 1.5 && UV.x < 2.5 || UV.x > 3.5);
	soft = float(leaf || UV.x > 1.5);
	float h = clamp(VERTEX.y / height, 0.0, 1.25);
	vec3 tint = site ? (INSTANCE_CUSTOM.w > 0.5 ? INSTANCE_CUSTOM.rgb : vec3(0.159, 0.521, 0.078)) : COLOR.rgb;
	pigment = vec3(UV2, UV.y);
	if (leaf || (UV.x > 1.5 && UV.x < 2.5)) {
		pigment *= tint;
	} else if (!site) {
		pigment *= INSTANCE_CUSTOM.rgb;
	}
	if (mv_season.x + mv_season.y > 0.001) {
		vec4 sm = mv_season_at(org.xz);
		float th = fract(sin(dot(org.xz, vec2(12.9898, 78.233))) * 43758.5453);
		float w = sm.x * mv_season.x;
		float a = sm.x * mv_season.y;
		if (herb) {
			if (season_kind == 5) {
				if (th <= w * 0.85) keep = 0.0;
				pigment = mix(pigment, vec3(0.5, 0.2, 0.05) * (0.8 + 0.4 * th), a);
			} else if (th <= max(w * 0.97, a * 0.6)) keep = 0.0;
		} else {
			bool tree = season_kind == 2;
			float bare = tree ? clamp((w - th * 0.35) * 3.0, 0.0, 1.0) : w;
			if (season_kind > 1 && season_kind != 4 && soft > 0.5 && seed < bare * (tree ? 0.93 : 0.3)) keep = 0.0;
			if (leaf && season_kind > 1) {
				float t = clamp(season_hue * 0.6 + (th - 0.5) * 0.7 + (seed - 0.5) * 0.18 + 0.2, 0.0, 1.0);
				vec3 pal = mix(vec3(0.71,0.58,0.05), vec3(0.61,0.085,0.023), t);
				pigment = mix(pigment, pal * mv_lum(pigment) / mv_lum(pal), a * (tree ? 1.0 : step(th, 0.5)));
				if (tree) pigment = mix(pigment, vec3(0.3,0.16,0.06), bare);
			}
			float up = (MODEL_NORMAL_MATRIX * NORMAL).y;
			pigment = mix(pigment, MV_SNOW, smoothstep(0.16, 0.67, up + seed * 0.15) * w * (tree ? 1.0 - 0.75 * bare : 1.0));
		}
	}
	vec3 pressure = vec3(0.0);
	if (herb) {
		vec4 marks = mv_marks_at(org.xz);
		keep *= mv_marks_keep(marks);
		pigment = mv_marks_frost(mv_marks_wet(pigment, marks), marks, h, height, cam_dist);
		float flat_k = 0.0;
		vec4 wake = mv_wake_read(org.xz, false);
		pressure.xy = mv_marks_bend(org.xz, flat_k) + wake.xy;
		pressure.z = max(flat_k, wake.z);
	}
	VERTEX = mix(CUSTOM0.xyz, VERTEX, keep);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (keep > 0.0) {
		float t = mv_wind.w;
		float wave = sin(dot(wp.xz, vec2(0.51,0.27)) - t * 2.22 + wp.y * 0.36);
		float flutter = sin(dot(wp, vec3(3.9,1.1,2.4)) - t * 5.4);
		float amp = (herb ? 0.092 * h * h : 0.058 * h) * mv_wind.z * keep;
		if (season_kind == 4) amp *= 0.16;
		if (!herb) amp *= soft * min(length(MODEL_MATRIX[1].xyz), 1.0);
		vec3 move = vec3(mv_wind.x, 0.0, mv_wind.y) * amp * (0.63 + 0.55 * wave + 0.18 * flutter);
		move.y = flutter * amp * (herb ? 0.035 : 0.21);
		if (!herb) move += botanical_sway(org, VERTEX.y, length(MODEL_MATRIX[1].xyz));
		if (floating) {
			float phase = dot(org.xz, vec2(0.87, 1.13)) - 1.45 * t;
			move = vec3(0.007 * sin(phase), 0.004 * cos(phase), 0.004 * sin(phase * 0.91)) * mv_wind.z;
		} else if (herb || season_kind == 3) {
			vec3 response = meadow_contact(org.xz, org.y);
			response.xy += pressure.xy;
			response.xy /= max(1.0, length(response.xy));
			response.z = max(pressure.z, response.z);
			float spring = (herb ? 0.79 : 0.29) * h * h * height * keep * length(MODEL_MATRIX[1].xyz);
			move.xz += spring * response.xy;
			move.y -= spring * response.z * 0.58;
			volume_n += mat3(VIEW_MATRIX) * vec3(response.x, 0.0, response.y) * (h * 0.46);
		}
		VERTEX += transpose(mat3(MODEL_MATRIX)) * move / max(0.0001, dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz));
		wp += move;
	}
}

void fragment() {
	if (leaf_uv.x >= -0.5 && mv_leaf_cut(VERTEX, FRAGCOORD.xy, CAMERA_VISIBLE_LAYERS)) discard;
	if (mv_near_cut(VERTEX, FRAGCOORD.xy, mv_near.y) || mv_drowned(wp.y, CAMERA_VISIBLE_LAYERS)) discard;
	NORMAL = normalize(volume_n);
	ALBEDO = pigment;
	if (leaf_uv.x < -0.5 && length(VERTEX) < 43.0) {
		ALBEDO = mv_bark(look_noise, wp, MODEL_MATRIX[3].y, length(VERTEX), ALBEDO);
	}
	// A fine midrib and staggered secondary veins, softened at pixel scale.
	if (leaf_uv.x > 0.0 && -VERTEX.z < 15.0) {
		float x = leaf_uv.x;
		float y = abs(leaf_uv.y);
		float f = (1.0 - smoothstep(3.0, 15.0, -VERTEX.z)) * (1.0 - smoothstep(0.08, 0.34, fwidth(x)));
		float rib = 1.0 - smoothstep(0.013, 0.053, y);
		float branch = abs(fract(x * 5.7 - y * 0.68 + leaf_uv.y * 0.14) - 0.5);
		float veins = (1.0 - smoothstep(0.002, 0.068, branch)) * (1.0 - y);
		if (bloom > 0.5) {
			float flutes = cos(15.7 * y + 1.18 * x) * smoothstep(0.12, 0.62, x);
			ALBEDO *= 1.0 + f * (0.065 * flutes + 0.15 * y - 0.12) * vec3(0.72, 1.0, 1.18);
		} else {
			ALBEDO *= 1.0 + f * (rib * 0.19 + veins * 0.135 + 0.11 * smoothstep(0.85, 1.0, y)) * vec3(1.28, 1.0, 0.65);
		}
	}
	ROUGHNESS = 0.96;
	AO_LIGHT_AFFECT = mv_ao_affect(ALBEDO, length(VERTEX));
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mv_key_layer = mv_key_terms(FOG, vec3(0.0));
	FOG = vec4(0.0);
#endif
	ALBEDO = mv_surface_out(ALBEDO);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, wp);
		float wrap = smoothstep(-0.31, 0.37, ndl);
		float planes = 0.31 * wrap + 0.30 * smoothstep(0.24, 0.53, ndl) + 0.39 * smoothstep(0.57, 0.88, ndl);
		float rim = 1.0 - abs(dot(NORMAL, VIEW));
		float back = pow(max(dot(LIGHT, -VIEW), 0.0), 3.0);
		float glow = soft * (0.11 + 0.19 * bloom + 0.56 * back) * (0.52 + 0.48 * sh);
		vec3 ambient = mv_ambient_at((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz, wrap * sh, 1.0, wp, INV_VIEW_MATRIX[3].xyz);
		DIFFUSE_LIGHT += (LIGHT_COLOR * (planes * sh + glow) + ambient) / PI;
		SPECULAR_LIGHT += LIGHT_COLOR * (rim * rim * rim * soft * (0.041 + 0.22 * back) * sh) * mix(ALBEDO, vec3(1.0), 0.3) / PI;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		mv_composite_key(mv_key_layer, DIFFUSE_LIGHT, SPECULAR_LIGHT);
#endif
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * (abs(ndl) * 0.74 + 0.26) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e * ALBEDO, 0.9, 1.6);
	}
}
