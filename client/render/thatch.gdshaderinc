// Straw thatch (finish 22 of render/ornament.gdshader): courses with ragged ends one over the other, strands down the
// slope, weather in patches. p in the world, n the slope's normal, px metres a pixel.
#include "res://render/drystone.gdshaderinc"

vec3 mv_thatch(vec3 p, vec3 n, vec3 tint, float px) {
	float steep = max(length(n.xz), 0.25);
	vec2 side = normalize(vec2(-n.z, n.x) + vec2(1e-4, 0.0));
	float run = dot(p.xz, side), fall = -p.y / steep;
	float rag = 0.050 * sin(run * 6.7) + 0.034 * sin(run * 17.3 + 1.0) + 0.022 * sin(run * 43.0 + 2.0);
	float c = (fall + rag) / 0.52, row = floor(c), f = c - row;
	float near = 1.0 - smoothstep(0.012, 0.045, px), mid = 1.0 - smoothstep(0.06, 0.20, px);
	float strand = mv_stone_hash(vec2(floor(run * 46.0 + 3.0 * sin(fall * 1.7 + row)), row * 3.0 + floor(f * 2.2)));
	float sheaf = mv_stone_hash(vec2(floor(run * 6.3 + mv_stone_hash(vec2(row, 7.0)) * 9.0), row));
	float shade = mix(1.0, mix(0.56, 1.0, smoothstep(0.0, 0.16, f)) * (1.0 + 0.16 * smoothstep(0.62, 1.0, f)), mid);
	float old = 0.5 + 0.3 * sin(run * 0.71 + fall * 0.43) + 0.2 * sin(run * 1.9 - fall * 1.1 + 1.3);
	vec3 col = tint * shade * mix(1.0, 0.84 + 0.32 * strand, near) * mix(1.0, 0.92 + 0.16 * sheaf, mid);
	return mix(col, col * vec3(0.72, 0.86, 0.62), 0.55 * smoothstep(0.55, 0.95, old));
}
