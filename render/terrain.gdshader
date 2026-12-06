// Ground: biome colouring from the baked world fields + the shared toon light. Field texture layout = the web's
// terrain data texture as the bake exports it (r height m, g distance to the nearest path m, b distance to the
// nearest river m, a wall mask 0..1), mapped by field_rect (origin x, z, size x, z in metres). Without a field the
// colour comes from height and slope alone. Colours: web core/mats.js PAL (grassSun, grassSunDark, dirt, sand, rock,
// rockDark) and terrain/shader.js GRASS_TOP; steep ground (> ~35 deg) turns to stratified rock.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://render/look.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;
uniform bool has_field = false;
uniform vec4 field_rect = vec4(-2560.0, -2560.0, 5120.0, 5120.0);
uniform vec3 grass_col : source_color = vec3(0.549, 0.812, 0.353);
uniform vec3 grass_dark : source_color = vec3(0.373, 0.682, 0.282);
uniform vec3 dirt_col : source_color = vec3(0.725, 0.580, 0.408);
uniform vec3 sand_col : source_color = vec3(0.941, 0.875, 0.682);
uniform vec3 rock_col : source_color = vec3(0.541, 0.529, 0.569);
uniform vec3 rock_dark : source_color = vec3(0.333, 0.322, 0.373);
uniform float sea_level = 0.0;
uniform float path_width = 1.4;
uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;
varying vec3 v_wn;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 xz = v_wp.xz;
	float n1 = mv_fbm4(look_noise, xz / 23.0);
	float n2 = mv_fbm4(look_noise, xz / 6.1 + 0.37);
	float nb = mv_fbm4(look_noise, xz / 97.0 + 0.71);
	vec4 f = vec4(v_wp.y, 99.0, 99.0, 0.0);
	if (has_field) f = texture(field, (xz - field_rect.xy) / field_rect.zw);
	float h = v_wp.y - sea_level;
	// meadow: two greens in big soft patches, a little warm / cool drift
	vec3 c = mix(grass_dark, grass_col, smoothstep(0.3, 0.7, n1 * 0.7 + nb * 0.5 - 0.1));
	c *= vec3(1.0 + 0.06 * (nb - 0.5), 1.0, 1.0 - 0.06 * (nb - 0.5));
	// open grass reads as the blade tops from afar (GRASS_TOP)
	float dist = length(v_wp - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	c = mix(c, c * vec3(1.07, 1.1, 0.98), smoothstep(3.0, 32.0, dist) * 0.6);
	// paths: packed earth with a ragged edge
	float path = 1.0 - smoothstep(path_width * 0.6, path_width + 0.5 * n2, f.g);
	c = mix(c, dirt_col * (0.9 + 0.2 * n2), path);
	// beach / river bank: sand near the water line and along rivers
	float bank = (1.0 - smoothstep(0.6, 2.2 + n1, h)) + (1.0 - smoothstep(2.0, 5.0 + 2.0 * n1, f.b)) * (1.0 - smoothstep(1.0, 4.0, h));
	c = mix(c, sand_col * (0.92 + 0.12 * n2), clamp(bank, 0.0, 1.0));
	// wet sand / damp ground at the water line and along walls
	float wet = (1.0 - smoothstep(0.0, 0.5, h)) + f.a * 0.5;
	c = mix(c, c * vec3(0.66, 0.69, 0.72), clamp(wet, 0.0, 1.0) * 0.85);
	// steep ground: rock strata
	float slope = 1.0 - v_wn.y;
	float rock = smoothstep(0.16, 0.27, slope + (n2 - 0.5) * 0.08);
	float strata = 0.5 + 0.5 * sin(v_wp.y / 5.5 * TAU + n1 * 3.0);
	vec3 rc = mix(rock_dark, rock_col, 0.35 + 0.5 * strata * n2 + 0.3 * n1);
	c = mix(c, rc, rock);
	// sea bed below the water line
	c = mix(c, c * vec3(0.62, 0.72, 0.74), 1.0 - smoothstep(-1.5, 0.0, h));
	// showers (systems/weather, mv_weather.y): the ground darkens as it soaks, and puddles gather in flat hollows and
	// in the ruts of the paths (the web's dusk-wood puddles: dark water film, the sky shows in it)
	float soak = mv_weather.y;
	float puddle = 0.0;
	if (soak > 0.002 && dist < 140.0) {
		float pz = texture(look_noise, xz / 7.0 + 0.83).g;
		float flat_k = 1.0 - smoothstep(0.04, 0.1, slope);
		float site = max((1.0 - smoothstep(0.35, 0.6, n1)) * flat_k, path * 0.9);
		puddle = smoothstep(0.64, 0.69, pz + site * 0.25 - (1.0 - site) * 0.35) * smoothstep(0.35, 0.9, soak)
			* (1.0 - rock) * (1.0 - smoothstep(0.3, 0.8, bank)) * smoothstep(-0.2, 0.3, h) * (1.0 - smoothstep(90.0, 140.0, dist));
	}
	c *= mix(vec3(1.0), vec3(0.74, 0.75, 0.79), soak * (1.0 - 0.5 * rock));
	c = mix(c, c * vec3(0.34, 0.31, 0.36), puddle);
	ALBEDO = c;
	vec3 vd = normalize(v_wp - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	EMISSION = mix(mv_fog_col, mv_hemi_sky * 0.35, 0.4) * puddle * (0.06 + 0.3 * pow(clamp(1.0 + vd.y, 0.0, 1.0), 3.0));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

void light() {
	vec3 N = NORMAL, L = LIGHT, V = VIEW;
	float ndl = dot(N, L);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = ATTENUATION * mv_cloud_shadow(look_noise, v_wp);
		float lit = smoothstep(-0.03, 0.09, ndl) * sh;
		float soft = clamp((ndl + 0.4) / 1.4, 0.0, 1.0);
		float inc = clamp(ndl, 0.0, 1.0);
		float planes = 0.27 + 0.32 * smoothstep(0.16, 0.35, inc) + 0.41 * smoothstep(0.57, 0.79, inc);
		DIFFUSE_LIGHT += LIGHT_COLOR * (lit * mix(0.17 + 0.83 * inc, planes, 0.62) + (1.0 - lit) * soft * 0.075 * sh) / PI;
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
		DIFFUSE_LIGHT += mv_ambient(nw, lit, 1.0) / PI;
	} else {
		vec3 e = LIGHT_COLOR * ATTENUATION * clamp(ndl * 0.75 + 0.25, 0.0, 1.0) / PI;
		DIFFUSE_LIGHT += e * mv_roll_k(e, 0.9, 1.6);
	}
}
