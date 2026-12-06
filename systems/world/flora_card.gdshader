shader_type spatial;
// systems/world placeholder for the web's camera-facing foliage cards (src/world/flora/material.js FLORA_BILL). The bake
// moved every card corner by its offset in the object XY plane and kept the offset in UV2; here the corner goes back to
// the card centre and the offset is applied in view space, scaled by the instance scale, so each card faces the camera.
render_mode cull_disabled, skip_vertex_transform;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool has_tex = false;
uniform float alpha_cut = 0.5;

void vertex() {
	vec2 off = UV2;
	vec3 centre = VERTEX - vec3(off, 0.0);
	float sc = length(MODEL_MATRIX[0].xyz);
	vec4 v = MODELVIEW_MATRIX * vec4(centre, 1.0);
	v.xy += off * sc;
	VERTEX = v.xyz;
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec4 t = has_tex ? texture(albedo_tex, UV) : vec4(1.0);
	ALBEDO = albedo.rgb * t.rgb * COLOR.rgb;
	ALPHA = t.a * albedo.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
}
