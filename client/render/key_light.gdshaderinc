// The Compatibility renderer encodes the base pass (fog, emission) and
// shadowed light independently before adding them. Keep those terms with
// our one directional light until their sum is ready to encode. The key
// also carries the hemisphere at night. Local lamps never repeat the layer.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
varying vec4 mv_key_layer;

vec4 mv_key_terms(vec4 air, vec3 glow_) {
	return vec4(mix(glow_, air.rgb, air.a), 1.0 - air.a);
}

void mv_composite_key(vec4 layer_, inout vec3 diffuse, inout vec3 specular_light) {
	diffuse *= layer_.a;
	specular_light = specular_light * layer_.a + layer_.rgb;
}
#endif
