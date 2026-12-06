// Warm lit windows (systems/life/ambient.gd; web city-ambient.js warmWindows()): a flat warm pane in front of each
// window, faded in by u_opacity as the light falls. Pulled 0.05 % toward the camera (the web's polygon offset).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, skip_vertex_transform, shadows_disabled;

uniform vec3 warm_col = vec3(1.0, 0.54, 0.2);
uniform float u_opacity = 0.0;

void vertex() {
	vec4 mv = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	mv.xyz *= 0.9995;
	VERTEX = mv.xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	ALBEDO = warm_col;
	ALPHA = u_opacity;
}
