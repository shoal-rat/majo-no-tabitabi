// The spikes of a frost stag's fence (stock.gd spike()): faceted ice, dark and clear at the foot, white with frost at the
// tip, a light of its own along the edges so that they read at night. COLOR.r = height 0-1, COLOR.g = the facet's shade.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://systems/life/small_lit.gdshaderinc"
#include "res://render/local.gdshaderinc"

MV_LOCAL float rise = 1.0;                // 0 in the ground .. 1 up
MV_LOCAL float melt = 0.0;                // 0 whole .. 1 gone
MV_LOCAL float glow = 0.0;                // about to break or to hurt

varying vec3 mineral;
varying vec3 lp;

void vertex() {
	mineral = COLOR.rgb;
	vec3 p = VERTEX;
	p.xz *= 1.0 - 0.45 * melt;
	p.y = p.y * (1.0 - 0.72 * melt) - (1.0 - rise) * 2.9;
	VERTEX = p;
	lp = p;
	v_col = vec3(0.0);
	v_wp = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	float h = mineral.r;
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.5);
	// two families of seams frozen into the body, one deeper than the other
	vec3 q = lp + 0.10 * VIEW;
	float seam = abs(fract(q.y * 1.7 + 0.35 * sin(q.x * 9.0 + q.z * 7.0)) - 0.5);
	float vein = abs(fract(q.x * 3.1 + q.z * 2.3 + 0.4 * sin(q.y * 4.0)) - 0.5);
	float line = 1.0 - smoothstep(0.015, 0.060 + fwidth(q.y) * 2.0, min(seam, vein));
	vec3 deep = vec3(0.03, 0.20, 0.42);
	vec3 clear = vec3(0.30, 0.70, 0.92);
	vec3 frost = vec3(0.86, 0.97, 1.0);
	vec3 c = mix(deep, clear, smoothstep(0.0, 0.55, h) * 0.75 + 0.25 * mineral.g);
	c = mix(c, frost, smoothstep(0.45, 1.0, h) * 0.72 + 0.30 * line);
	c *= 0.72 + 0.40 * mineral.g;
	ALBEDO = mv_surface_out(c);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	EMISSION = mv_surface_out(c * 0.10 + vec3(0.35, 0.85, 1.0) * (0.32 * rim + 0.14 * line + glow * (0.35 + 0.5 * rim)));
}
