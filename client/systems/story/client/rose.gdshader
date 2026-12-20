// The same little enamel wind rose in the sky and against the chalk ground.
// Closed leaves are blue-grey. Gold, the white wick and the broad silhouette
// belong to the one that is listening. Animation stops on the scene clock.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://render/local.gdshaderinc"
#include "res://render/colour_space.gdshaderinc"
MV_LOCAL vec4 wind; // time, opening, time since contact (seconds), a travelling answer
varying vec3 enamel;

void vertex() {
	float t = wind.x;
	float cup = 1.0-wind.y;
	vec3 albedo = COLOR.rgb;
	if (wind.w > .5) {
		enamel = albedo*1.35;
	} else {
		float kind = UV.x;
		float hit = max(wind.z,0.);
		float kick = smoothstep(0.,.089,hit)*(1.-smoothstep(.089,.34,hit));
		float phase = .07*sin(t*2.9);
		vec3 p = VERTEX;
		if (kind > 4.5) {
			phase += .73*t + 1.69*hit;
			p.xy *= (.87 + .13*wind.y + .05*sin(t*4.8) + kick*.39);
		} else if (kind > 3.5) {
			phase += -.12*sin(t*1.74) + .84*hit;
			p.xy *= 1.-cup*.46;
		} else if (kind < 1.5) {
			float fold = clamp((length(p.xy)-.14)*2., 0., 1.);
			p.z -= fold*cup*.39;
			p.xy *= 1.-cup*.54*fold;
			p.xy *= 1.+.19*kick;
		}
		float s = sin(phase);
		float c = cos(phase);
		p.xy = mat2(vec2(c,s),vec2(-s,c))*p.xy;
		VERTEX = p;
		float gleam = pow(max(0., sin(4.19*p.x+3.46*p.y-t*2.99)),19.);
		float light = .81 + abs(dot(NORMAL,vec3(-.29,.49,.76)))*.38;
		float gold = smoothstep(.3,.72,albedo.r);
		enamel = albedo*light + vec3(1.,.88,.59)*gold*gleam*.53;
		if (kind > 2.5 && kind < 3.5) enamel += vec3(.76,.97,.74)*1.12;
		enamel = mix(enamel, vec3(.034,.12,.19)+enamel.bgr*vec3(.11,.34,.47),cup);
		enamel += kick*vec3(.49,1.,.85)*1.16;
	}
}

void fragment() {
	ALBEDO = mv_surface_out(enamel);
}
