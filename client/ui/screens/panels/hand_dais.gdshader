shader_type spatial;
render_mode unshaded, cull_back;
varying vec2 tile;

void vertex() {
	tile = VERTEX.xz;
}

float line(float d, float half_width) {
	float px = max(fwidth(d),0.0001);
	return 1.0 - smoothstep(half_width-px*0.5,half_width+px*0.5,abs(d));
}

void fragment() {
	float r = length(tile);
	float a = atan(tile.x,tile.y+0.0001);
	float light = smoothstep(-1.5,4.6,-tile.y+tile.x*0.4);
	vec3 teal = mix(vec3(0.055,0.17,0.24),vec3(0.18,0.53,0.57),light);
	vec3 brass = vec3(1.0,0.84,0.54);
	// A twelve-point wind rose inlaid in translucent blue enamel.
	float lobes = 0.5+0.5*cos(12.0*a);
	float star = 1.18+0.78*lobes*lobes;
	teal += vec3(0.06,0.15,0.14) * (1.0-smoothstep(star,star+0.03,r));
	teal = mix(teal,brass,0.55*line(r-star,0.009));
	float petals = 2.85+0.62*cos(12.0*a);
	teal += vec3(0.04,0.09,0.09)*smoothstep(2.2,3.8,r)*(0.5+0.5*cos(24.0*a));
	teal = mix(teal,vec3(0.53,0.89,0.83),0.42*line(r-petals,0.011));
	teal = mix(teal,brass,0.74*line(r-4.19+0.115*cos(36.0*a),0.013));
	float arc = (0.5+0.5*cos(a*3.0+TIME*0.7))*exp(-abs(r-1.0)*9.0);
	teal += vec3(0.19,0.65,0.56)*arc;
	teal *= 1.0-0.44*exp(-dot(tile*vec2(1.7,1.4),tile*vec2(1.7,1.4)));
	ALBEDO = OUTPUT_IS_SRGB ? teal : pow(teal,vec3(2.2));
}
