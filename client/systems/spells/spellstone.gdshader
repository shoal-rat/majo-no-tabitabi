// Basalt cleaves in columns. Finer bands and pyrite follow the object,
// including the recessed copper compass and the lightning channels.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://render/look.gdshaderinc"
#include "res://render/local.gdshaderinc"
MV_LOCAL vec2 life = vec2(1.0,0.0);
varying vec3 local_p;
varying vec3 mineral;

void vertex() {
	local_p = VERTEX;
	mineral = COLOR.rgb;  // split face, cavity exposure, top plane
}

float seam(float x, float width, float footprint) {
	return 1.0 - smoothstep(max(0.,width - footprint),width + footprint,abs(x));
}

float fracture(vec2 p) {
	return sin(p.x + sin(p.y*1.63))*0.5 + cos(2.5*p.y + p.x*0.86)*0.27
		+ sin(4.26*p.x - p.y*3.2)*0.16 + cos(p.x*7.75 + p.y*2.7)*0.07;
}

void fragment() {
	vec2 q = local_p.xz;
	float y = local_p.y;
	float top = mineral.b;
	float r = length(q);
	float ang = atan(q.y,q.x+0.00001);
	float px = clamp(length(fwidth(local_p)),.00036,.022);
	float detail = 1.0 - smoothstep(.007,.021,px);
	float h = mix(y,r*0.34+1.0,top);
	float grain = fracture(q*4.3 + vec2(h*3.4,h*1.21));
	float cut = h + .048*q.x + .028*q.y + .008*grain;
	float bed = 0.53 + 0.22*sin(59.1*cut) + 0.16*cos(114.1*cut) + 0.09*sin(217.0*cut);
	float lamina = abs(fract(11.9*cut + .086*sin(cut*23.4 + q.x*5.7)) - .5);
	float cracks = (1.0 - smoothstep(.014,.025 + 6.0*px,lamina)) * detail;
	// Cold shadows, warmer faces, fine ochre silt on fresh chips.
	float hue = clamp(0.11 + 0.34*mineral.r + 0.27*bed + 0.23*grain,0.,1.);
	vec3 rock = mix(vec3(.044,.045,.089),vec3(.383,.213,.126),hue);
	float chips = fracture(vec2(35.*(q.x+q.y*1.3),49.*cut)+grain*.7);
	float silt = (1.-smoothstep(.1,.23+1.6*px,abs(chips)))*detail;
	float mica = smoothstep(.71,.98,chips+.34*grain)*detail;
	rock *= (1.-.103*silt-.089*chips*detail);
	rock += vec3(.111,.057,.024)*mica;
	float up = max(0.,(INV_VIEW_MATRIX * vec4(NORMAL,0.)).y);
	float lit = smoothstep(.04,.62,up);
	rock = mix(rock,vec3(.409,.321,.23),lit*(0.16 + .28*bed));
	float split = smoothstep(.46,.79,grain + 0.14*bed);
	rock *= (0.82 + .19*bed + .09*detail*split)*(1.0-.33*cracks)*mineral.g;
	rock += vec3(.026,.017,0.009)*detail*smoothstep(.72,.79,bed + .15*grain);
	float rim = smoothstep(.882,.902,UV.y)*(1.0-top);
	float patina = 0.67 + 0.12*grain + .22*mineral.r;
	rock = mix(rock,vec3(.064,.056,.075)*patina, rim*.69);
	float panel = abs(UV.x - .5);
	float side = 1.-top;
	// Tapered channel, sunward fork, diamond inset and a second wire
	// circling the capital. The shape folds with the joint relief.
	float taper = smoothstep(.18,.69,UV.y);
	float stem = abs(panel + .004*grain) - (.011 + .015*taper);
	float line = seam(stem,.012,px*2.1)*.79*smoothstep(.16,.33,UV.y)*(1.-smoothstep(.62,.67,UV.y));
	float fork = abs(panel*.30 + abs(UV.y-.734) - .093);
	float wire = seam(fork,.0046,px*.71);
	float foil = seam(fork-.015,.0018,px*.56)*step(UV.y,.742)*.67;
	float leaf = panel*.31 + abs(UV.y-.734)*.70;
	float gem = 1.-smoothstep(.027,.031+px,leaf);
	float belt = max(seam(UV.y-.919,.0053,px*.6),seam(UV.y-.968,.0025,px*.52)*.64);
	float decor = max(max(gem,foil),max(wire,max(line,belt)))*side;
	float light_path = UV.y;
	float chisel = 0.;
	if (top > .5) {
		// Inset wayfinder in the tread. Anti-aliased in object metres.
		vec2 quadr = abs(q);
		float diagonal = abs(quadr.x-quadr.y)*.71;
		float axis = min(quadr.x,quadr.y);
		float tip = min(axis*4.1 + r,diagonal*4.3 + r + .112);
		float rose = seam(tip-.676,.012,px*1.42)*smoothstep(.13,.21,r);
		float rail = max(seam(r-.781,.012,px),seam(r-.884,.005,px));
		float ticks = (1.-smoothstep(.13,.23+px*21.,abs(sin(ang*32.))))*seam(r-.826,.019,px);
		float stud = 1.-smoothstep(.042,.056+px,axis+abs(r-.82));
		float joint = (1.-smoothstep(.012,.021+px*4.,abs(sin(ang*6.)))) * smoothstep(.86,.89,r);
		rock *= (1.0 - .41*joint - .21*seam(r-.73,.019,px));
		rock = mix(rock,vec3(.08,.063,.078),0.23+0.33*smoothstep(.64,.77,r));
		float needle = (1.-smoothstep(.65-px,.65+px,tip))*smoothstep(.131,.136+px,r);
		float face = smoothstep(-.01,.01+px*1.5,sin(8.*ang));
		chisel = needle*(.33+.67*face);
		rock = mix(rock,vec3(.62,.226,.069)*patina,needle*(.12+.31*face));
		float pin = max(seam(r-.124,.008,px), 1.-smoothstep(.05,.068+px,r));
		decor = max(max(rose,pin),max(stud,max(rail,.68*ticks)));
		light_path = 1.13-r*.15;
	}
	float k = clamp(life.y, 0., 1.);
	vec3 metal = mix(vec3(.96,.465,.081),vec3(.38,.115,.96),k);
	vec3 accent = mix(metal, vec3(1.,.88,.59), .19*lit);
	ALBEDO = mv_surface_out(mix(rock,accent*patina,decor));
	float wave = exp(-16.*abs(light_path - (fract(life.x*1.26)*1.62-.23)));
	float start = 1.34*(1.-smoothstep(.23,1.3,life.x));
	float power = start + k*(.57 + 2.92*wave);
	float spill = side*(.5*seam(fork,.014,px) + .27*seam(leaf,.067,px));
	vec3 glow = accent * (decor*(.29+power) + spill*power*.53 + .22*chisel*power);
	EMISSION = mv_surface_out(rock*.21 + glow);
	FOG = mv_air(VERTEX,INV_VIEW_MATRIX,CAMERA_VISIBLE_LAYERS);
}
