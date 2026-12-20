// The arc is driven by the very same fraction as the swept quest check.
// All vertices on a blade have one seed. The two sides pick up different
// amounts of transmitted skylight as the folded margins roll over.
shader_type spatial;
render_mode cull_disabled, unshaded;
#include "res://render/look.gdshaderinc"
uniform float lift = 0.0;
uniform float scorch = 0.0;
uniform vec2 grade = vec2(0.0);
varying vec3 tint;
void vertex() {
	vec3 base = vec3(UV.x,COLOR.a,UV.y);
	VERTEX.y += dot(grade,base.xz);
	if (lift > 0.001) {
		float s = fract(dot(base,vec3(3.972,21.5,9.813)));
		float q = fract(dot(base,vec3(31.5,-17.4,8.1)));
		float a = lift*(7.8*s-3.1);
		mat2 turn = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
		VERTEX.xy = base.xy + turn*(VERTEX.xy-base.xy);
		NORMAL.xy = turn*NORMAL.xy;
		VERTEX.yz = base.yz + turn*(VERTEX.yz-base.yz);
		NORMAL.yz = turn*NORMAL.yz;
		VERTEX.xz += lift*(base.xz*(q+0.22)+0.19*vec2(s-0.5,q-0.5));
		VERTEX.y += lift*(0.09+0.77*q-0.28*s);
	}
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float key = max(0.08,0.75*dot(n,mv_sun_dir)+0.25);
	vec3 amb = mv_ambient(n,key,0.48);
	tint = COLOR.rgb * (amb*0.77+0.328*mv_sun_col*key+vec3(0.244,0.129,0.151));
	float fleck = smoothstep(0.28,0.87,scorch + (0.32-base.y)*0.77);
	tint = mix(tint,vec3(0.073,0.047,0.053)+vec3(0.78,0.126,0.012)*4.0*fleck*(1.0-fleck),fleck);
}
void fragment() {
	ALBEDO = mv_surface_out(tint);
	FOG = mv_air(VERTEX,INV_VIEW_MATRIX,CAMERA_VISIBLE_LAYERS);
}
