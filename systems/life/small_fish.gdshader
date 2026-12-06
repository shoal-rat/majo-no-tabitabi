// small life: fish shadows / light-fish (web life/meshes.js fishMaterial): an unlit decal just above the water surface,
// drawn after the water (render_priority 0 > the water's -1). Flat in XZ, unit long; UV.y 0 on the spine, 1 at the rim.
// Instance: COLOR = (linear colour, HDR for light-fish; opacity)  INSTANCE_CUSTOM = (swim phase, tail amplitude, light, -)
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

varying vec4 v_c;
varying float v_light;

void vertex() {
	vec4 an = INSTANCE_CUSTOM;
	vec3 p = VERTEX;
	float bend = sin(an.x - p.z * 5.0) * an.y * (0.25 + 1.0 - smoothstep(-0.5, 0.3, p.z));
	p.x += bend * 0.22;
	VERTEX = p;
	v_c = COLOR;
	v_light = an.z;
}

void fragment() {
	float e = clamp(1.0 - UV.y, 0.0, 1.0);
	ALBEDO = v_c.rgb * (1.0 + v_light * (1.0 - UV.y) * 0.8);
	ALPHA = v_c.a * (0.35 + 0.65 * e);
}
