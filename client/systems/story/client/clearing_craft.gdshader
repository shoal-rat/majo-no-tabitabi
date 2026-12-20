shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://render/colour_space.gdshaderinc"
varying vec3 pigment;
varying float kind;
varying float sun;

void vertex() {
	pigment = COLOR.rgb;
	kind = UV.x;
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	sun = .38 + .62 * abs(dot(n,vec3(-.368,.820,.438)));
}

void fragment() {
	vec3 colour = pigment * (.42 + .61*sun);
	if (kind > 5.5) {
		float rim = pow(1.0-abs(dot(normalize(NORMAL),VIEW)),3.);
		colour = mix(pigment * (.66+.57*sun),vec3(.69,1.08,1.47),.42*rim);
	} else if (kind > 1.5 && kind < 3.5) {
		colour = pigment * (kind < 2.5 ? 2.24 : 1.41);
	}
	ALBEDO = mv_surface_out(colour);
}
