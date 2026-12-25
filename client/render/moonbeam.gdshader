shader_type spatial;
// Moonlight on its way from slate to slate (systems/regions/places/chain_slates.gd): a round beam without a rim, a little
// dust in it. Drawn on an open tube that stands along its y.
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.76, 0.86, 1.0, 1.0);
uniform float k = 0.0;        // how bright, 0 = dark
uniform float open = 0.0;     // 1: it comes out of the sky, nothing at its upper end
varying float along;
varying vec3 side;            // away from its middle line, in view space
varying vec3 way;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }

void vertex() {
	along = VERTEX.y + 0.5;
	way = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	side = (MODELVIEW_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 0.0)).xyz;
}

void fragment() {
	vec3 v = normalize(VIEW - way * dot(VIEW, way));
	float core = clamp(dot(normalize(side), v), 0.0, 1.0);      // 1 in the middle of what one sees, 0 at its edge
	float soft = pow(core, 2.6) * 0.55 + pow(core, 14.0) * 0.75;
	vec2 cell = vec2(along * 46.0 - TIME * 0.35, core * 5.0);
	float dust = step(0.90, hash(floor(cell))) * smoothstep(0.5, 0.1, length(fract(cell) - 0.5)) * core;
	float ends = mix(smoothstep(0.0, 0.02, along), smoothstep(0.0, 0.95, along), open) * smoothstep(1.0, 0.985, along);
	ALBEDO = tint.rgb * k * ends * (soft + dust * 0.5);
}
