shader_type spatial;
// systems/world placeholder ground: the web terrain's day palette (src/world/terrain/shader.js, colours in sRGB here)
// driven by the baked data texture. It covers grass by noise, the alpine tint and snow on the northern peak, woodland
// floor, river banks, the shore, slope rock and worn footpaths. The look system replaces it with the full painted
// ground (blade strokes, paving, plazas, farm plots, dusk/night lands).
render_mode cull_back;

uniform float half_extent = 2560.0;
uniform sampler2D data_tex : filter_linear, repeat_disable;        // R height, G path dist, B river dist, A wall shade
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable; // R/G/B fbm, A ridged
uniform sampler2D wood_tex : filter_linear, repeat_disable;         // R forest floor
uniform bool has_wood = false;
uniform vec4 mountain = vec4(-20.0, -540.0, 250.0, 165.0);         // centre xz, radii xz (霜见岳)

varying vec3 w_pos;
varying vec3 w_nrm;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

#include "res://render/lake_front.gdshaderinc"

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bank = mv_lake_bank(w_pos.xz, UV2);
	VERTEX.y += bank;
	w_pos.y += bank;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

#include "res://render/lee_snow.gdshaderinc"

void fragment() {
	vec2 p = w_pos.xz;
	vec2 uv = (p + half_extent) / (2.0 * half_extent);
	vec4 d = texture(data_tex, uv);
	float h = w_pos.y;
	float road = d.g;
	float river = d.b;
	float n0 = texture(noise_tex, p / 1300.0).r;
	float n1 = texture(noise_tex, p / 270.0 + 0.31).g;
	float n2 = texture(noise_tex, p / 57.0 + 0.77).b;
	float n3 = texture(noise_tex, p / 9.1).r;
	float n4 = texture(noise_tex, p / 23.0 + 0.45).g;
	vec3 n = normalize(w_nrm);
	float slope = 1.0 - n.y;

	// grass (sunny meadow)
	vec3 g = mix(lin(vec3(0.439, 0.655, 0.357)), lin(vec3(0.549, 0.765, 0.318)), smoothstep(0.36, 0.64, n1));
	g = mix(g, lin(vec3(0.714, 0.808, 0.412)), smoothstep(0.58, 0.8, n2) * 0.55);
	g = mix(g, lin(vec3(0.333, 0.643, 0.459)), smoothstep(0.55, 0.78, n0) * 0.45);
	g = mix(g, lin(vec3(0.408, 0.678, 0.490)), smoothstep(0.55, 0.72, n4) * 0.35);
	g *= 0.9 + 0.12 * n3 + 0.08 * n4;
	float lush = smoothstep(0.3, 0.72, n2 * 0.6 + n1 * 0.4);
	g *= mix(vec3(1.06, 1.04, 0.92), vec3(0.83, 1.01, 1.04), lush);
	// alpine meadow on the mountain
	vec2 md = (p - mountain.xy) / mountain.zw;
	float mm = exp(-dot(md, md));
	float alp = smoothstep(0.1, 0.32, mm) * smoothstep(30.0, 75.0, h + (n1 - 0.5) * 30.0);
	g = mix(g, mix(lin(vec3(0.490, 0.549, 0.369)), lin(vec3(0.639, 0.620, 0.455)), smoothstep(0.4, 0.62, n2)), alp * 0.8);
	vec3 col = g;
	// woodland floor
	if (has_wood) {
		float wf = smoothstep(0.24, 0.86, texture(wood_tex, uv).r) * smoothstep(2.4, 5.0, road);
		col = mix(col, mix(lin(vec3(0.447, 0.388, 0.298)), lin(vec3(0.471, 0.510, 0.361)), smoothstep(0.35, 0.73, n3)) * (0.88 + 0.18 * n4), wf * 0.82);
	}
	// river banks
	float bank = 1.0 - smoothstep(8.0, 11.5 + n2 * 3.0, river);
	float damp = (1.0 - smoothstep(10.0, 24.0, river)) * (1.0 - bank);
	col = mix(col, col * vec3(0.8, 0.9, 0.84), damp * 0.7);
	col = mix(col, mix(lin(vec3(0.639, 0.604, 0.525)), lin(vec3(0.788, 0.741, 0.627)), n3), bank);
	// the shore
	float sl = 0.9 + n2 * 1.8;
	float sand = (1.0 - smoothstep(sl, sl + 1.1, h)) * smoothstep(30.0, 60.0, river);
	col = mix(col, mix(lin(vec3(0.863, 0.776, 0.565)), lin(vec3(0.941, 0.875, 0.682)), n3), sand);
	col = mix(col, lin(vec3(0.369, 0.549, 0.525)), smoothstep(-0.2, -2.5, h)); // seabed
	// slope rock
	float rock = smoothstep(0.32, 0.5, slope + (n2 - 0.5) * 0.12);
	col = mix(col, mix(lin(vec3(0.486, 0.522, 0.510)), lin(vec3(0.722, 0.714, 0.671)), smoothstep(0.2, 0.8, n2 * 0.6 + n3 * 0.4)), rock);
	// snow on the northern peak
	float snow = smoothstep(0.35, 0.6, mm) * smoothstep(150.0, 190.0, h + (n1 - 0.5) * 40.0);
	snow *= 1.0 - smoothstep(0.35, 0.6, slope) * 0.7;
	col = mix(col, mix(lin(vec3(0.867, 0.910, 0.980)), lin(vec3(0.957, 0.973, 1.0)), n3), snow);
	// worn footpaths
	float path = 1.0 - smoothstep(1.4 + n3 * 0.8, 3.0 + n3 * 0.8, road);
	col = mix(col, mix(lin(vec3(0.647, 0.549, 0.424)), lin(vec3(0.776, 0.671, 0.525)), n3), path * (1.0 - rock) * 0.9);
	// shade along walls (street canyons)
	col *= mix(vec3(1.0), vec3(0.8, 0.8, 0.84), d.a * 0.5);
	col = mix(col, vec3(0.74, 0.86, 0.96), lee_snow(p, n2));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.15;
}
