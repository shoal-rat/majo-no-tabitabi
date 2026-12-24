shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://render/local.gdshaderinc"
MV_LOCAL float progress = 0.0;
// Positive for a swept path (length in half-widths), negative for a fan.
MV_LOCAL float lane = 0.0;
// A band between two circles: the inner radius as a part of the outer one.
MV_LOCAL float hollow = 0.0;
MV_LOCAL vec4 tint : source_color = vec4(1.0);

float stroke(float d, float half_width) {
	float aa = clamp(fwidth(d) * 0.68, 0.0025, 0.05);
	return 1.0 - smoothstep(max(0.0, half_width - aa * 0.36), half_width + aa, abs(d));
}

// Three tapered claw marks or a forked ice crystal, carried down the
// centre of the trail. Keep the centre open for the actual feet.
float crest(vec2 p, float cold) {
	vec2 claw = vec2(p.x + p.y * (.31 - p.y * .24), p.y);
	float id = clamp(floor(claw.x * 5.0 + .5), -1.0, 1.0);
	float fade = max(0.0, 1.0 - abs(claw.y * (1.66 + abs(id) * .63) - id * .13));
	float scratch = stroke(claw.x - .185 * id, .056 * fade) * smoothstep(0.0, .28, fade);
	vec2 q = vec2(abs(p.x), p.y);
	float needle = stroke(q.x, .038 * fade) * (1.0 - smoothstep(.12, .60, abs(q.y)));
	float fork = stroke(q.x - .70 * (q.y + .22), .030) * smoothstep(-.28, -.16, q.y) * (1.0 - smoothstep(.19,.28,q.y));
	float wing = stroke(q.x - .66 * (q.y - .04), .017) * smoothstep(.035,.12,q.y) * (1.0 - smoothstep(.30,.39,q.y));
	return mix(scratch, max(max(fork, wing), needle), cold);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float t = clamp(progress, 0.0, 1.0);
	float beat = smoothstep(.70, .98, t);
	float cold = smoothstep(.06, .37, tint.b - tint.r);
	float r;
	float accent;
	float fill;
	float thin;
	float needle;
	if (lane > 0.0) {
		// Coordinates in metres relative to the half-width. A swept
		// circle gives the arrival mark a rounded toe even on a slope.
		vec2 trail = vec2(p.x, UV.y * lane);
		float goal = max(.5 * lane, lane - 1.0);
		float start = min(.5 * lane, 1.0);
		float y = clamp(trail.y, start, goal);
		float u = abs(p.x);
		float v = trail.y - mix(start, goal, t * (.73 + .27 * t));
		r = length(vec2(p.x, trail.y - y));
		float edge = .86 - .075 * sin(UV.y * 3.14159);
		float sweep = max(0.0, 1.0 - abs(v * .47));
		thin = stroke(r - edge, .005 + .016 * sweep) * (.2 + sweep);
		float curl = stroke(r - (.84 - .26 * sweep * sweep), .016) * sweep * smoothstep(.1,.7,u);
		float vein = stroke(u - (.45 + .22 * cos(UV.y * 5.6)), .012)
			* smoothstep(.05,.4,UV.y) * (1.0 - smoothstep(.67,.89,UV.y));
		needle = crest(vec2(p.x, v), cold);
		// Feathers outside the central silhouette stay visible behind
		// a player standing directly on the line of approach.
		float leaf = abs(v * 1.95 + .3);
		float vane = stroke(u - .71 + .088 * sin(v * 4.7), .036 * max(0.,1.0 - leaf));
		needle = max(needle,vane * (1.0 - smoothstep(.28,1.0,leaf)));
		accent = max(curl, vein * .54);
		float flow = .24 * (1.0 - smoothstep(0.0, .76, abs(v + u * u * .36)));
		fill = .065 + .085 * (1. - smoothstep(-.32,.32,v)) + flow + .05 * beat;
	} else if (lane < 0.0) {
		float side = abs(p.x);
		r = max(UV.y, side);
		thin = stroke(UV.y - .881, .0055);
		float tooth = abs(side - .48);
		float root = clamp((UV.y - .46) / .40, 0.0, 1.0);
		float fang = stroke(tooth - .126 * root * root, .041 * root) * (1.0 - smoothstep(.79,.88,UV.y));
		accent = fang + stroke(side - .91, .009) * smoothstep(.22,.82,UV.y);
		float phase = .21 + .73 * t;
		needle = stroke(UV.y - phase + .11 * side * side, .013 + .008 * beat);
		fill = .095 + .12 * smoothstep(UV.y - .08,UV.y + .08,phase);
	} else if (hollow > 0.0) {
		// Tongues of heat that lean along the band, and a front that runs from the inner rim to the outer one.
		r = length(p);
		float v = (r - hollow) / (1.0 - hollow);
		float turn = atan(p.y, p.x + .00001) / TAU;
		float s = abs(fract(turn * 18.0 + .55 * v) - .5);
		float body = smoothstep(.03, .25, v) * (1.0 - smoothstep(.62, .92, v));
		accent = stroke(s - .27 * (1.0 - v), .030) * body + .7 * stroke(s, .022) * smoothstep(.2, .35, v) * (1.0 - smoothstep(.35, .55, v));
		thin = stroke(r - hollow - .012, .008);
		needle = stroke((v - t) * (1.0 - hollow), .008 + beat * .008);
		fill = .07 + .20 * smoothstep(v - .10, v + .03, t);
	} else {
		// Petals on a compass rose, each with a separate cut-out.
		r = length(p);
		float sector = atan(p.y, p.x + .00001) * 6.0 / TAU;
		float arc = abs(fract(sector + .5) - .5);
		float tip = abs(r - .785) * 6.7 + arc * 4.85;
		accent = stroke(tip - .81, .066) * smoothstep(.55,.70,r);
		float dash = smoothstep(.63,.98,cos(sector * TAU * 8.0));
		thin = stroke(r - .909, .005) + dash * stroke(r - .945, .013);
		float tick = stroke(arc, .015) * smoothstep(.57,.74,r) * (1.0 - smoothstep(.8,.96,r));
		float phase = .12 + .85 * t;
		needle = stroke(r - phase, .009 + beat * .008) + tick;
		fill = .07 + .13 * smoothstep(r - .14, r + .02, phase);
	}
	float rim = stroke(r - .970, .015);
	float g = smoothstep(.68, .99, r);
	float line = clamp(rim + .69 * thin + .82 * accent + needle, 0.0, 1.0);
	float fringe = stroke(r - .95, .064);
	float pigment = clamp(fill + .30 * g + .29 * fringe + .14 * beat, 0.0, .67);
	vec3 stain = mix(vec3(.27,.019,.027), vec3(.022,.082,.177), cold);
	vec3 dye = mix(vec3(1.,.153,.036), vec3(.055,.43,1.),cold);
	vec3 shine = mix(vec3(1.,.59,.23), vec3(.63,.95,1.), cold);
	vec3 paper = mix(stain, tint.rgb, .09 + .24 * g);
	vec3 edge = mix(dye, shine, clamp(.81 * needle + .57 * rim + .21 * beat,0.,1.));
	ALBEDO = mix(paper, edge * (1.56 + .75 * beat), line) + vec3(.34,.26,.12) * rim * beat;
	ALPHA = min(.99, pigment + line) * smoothstep(0., .051, t) * (1.0 - smoothstep(.989,1.016,r));
	ALPHA *= hollow > 0.0 ? smoothstep(hollow - .006, hollow + .010, r) : 1.0;
	if (progress > 1.0) {
		float ahead = (UV.y + 1.0 - progress) * lane;
		ALPHA *= .68 * smoothstep(-.24, .38, ahead);
	}
}
