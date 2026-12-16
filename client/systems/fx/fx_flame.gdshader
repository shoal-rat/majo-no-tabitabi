// Three wind-bent closed tongues, a faceted spark and the residual vapour / glow card.
// All instances share the same mesh. Heat and wobble run entirely on the GPU.
// Instance transform: origin = cell foot, basis scale = source size (m). Custom data: x strength 0..1 (0 hides), y seed,
// z layer + 1 (0: picked by seed), w height / width (0: the height follows the strength). A tongue with z and w set is
// the web's tongue(w, h, heat, layer): width = size, height = size x w, heat = strength.
// The web's other effects share the draw (custom z = kind): 10 ember and 11 smoke, stateless loops (born at a
// random spot of the source, rising, drifting downwind, reborn: web emberLoop / smokeLoop), and 12 the firelight pooled
// on the ground. Their basis columns carry numbers, not a rotation: x = (spread m, rise m, puff size m), y = (wind x,
// wind z m/s, rate 1/s; a negative rate is the -phase of a timed card the CPU places), z = (swirl m, -, -); a glow
// card's x = (width, depth, -).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, skip_vertex_transform;

uniform float now = 0.0;
global uniform vec4 mv_wind;
global uniform vec4 mv_sky;      // x night
global uniform vec3 mv_hemi_sky;
global uniform vec3 mv_sun_col;
varying vec4 v_d;      // strength (heat), seed, layer, near fade
varying vec3 v_flow;   // grass / burst, transverse fold, normalized size
varying vec4 v_x;      // kind (0 tongue, 10 ember, 11 smoke, 12 glow), loop phase, card uv

float h11(float n) { return fract(sin(n * 127.1 + 0.37) * 43758.5453); }

// the web's looping ember / smoke and the ground glow (elements/flames.js VS, types 2-4)
vec3 loop_vertex(vec3 vtx, vec3 o, float kind, float seed, mat4 mm, mat4 iv, out float ph, out float near, out vec2 c) {
	vec3 cam_right = iv[0].xyz;
	vec3 cam_up = iv[1].xyz;
	vec3 cam = iv[3].xyz;
	c = vec2(vtx.x, vtx.y + 0.5);   // web position: x -.5..+.5, y 0..1
	vec3 wp;
	ph = 0.0;
	near = 1.0;
	if (kind > 11.5) {   // firelight pooled on the ground: a flat card .35 m up
		wp = o + vec3(c.x * mm[0].x, 0.35, (c.y - 0.5) * mm[0].y);
	} else {
		vec3 a = mm[0].xyz;   // spread, rise, puff size
		vec3 b = mm[1].xyz;   // wind x, wind z, rate (< 0: -phase of a timed card the CPU moves, web emitTimed)
		vec3 p = o;
		if (b.z < 0.0) {
			ph = -b.z;
		} else {
			float life = 1.0 / max(b.z, 1e-3);
			ph = fract(now * b.z + h11(seed * 13.7));
			float a0 = h11(seed * 3.1) * 6.2832;
			float r0 = sqrt(h11(seed * 5.7)) * a.x;
			float sw = mm[2].x;
			if (kind < 10.5 && sw > 0.0) {
				float ang = a0 + ph * 5.5;
				float rr = r0 * 0.6 + sw * (0.5 + ph);
				p = o + vec3(cos(ang) * rr, 0.0, sin(ang) * rr);
			} else {
				p = o + vec3(cos(a0) * r0, 0.0, sin(a0) * r0);
			}
			p.xz += b.xy * (0.5 * ph * life);
			p.y += a.y * ph * (1.45 - 0.45 * ph);
		}
		if (kind < 10.5) {   // ember: a hot speck, a little taller than wide
			p.x += sin(ph * 9.0 + seed * 20.0) * 0.3 * ph;
			p.z += cos(ph * 7.0 + seed * 11.0) * 0.3 * ph;
			float s = 0.1 * (1.0 - 0.45 * ph) * (0.7 + 0.6 * h11(seed));
			wp = p + vec3(vtx.x, (vtx.y - 0.5) * 3.0, vtx.z) * s * 0.68;
			if (mm[2].x < 0.0) {
				wp.z = o.z + 0.031 * tanh((wp.z - o.z) * 5.0);
			}
			c = vec2(0.0,0.5);
		} else {   // smoke: a turning puff that swells as it rises
			float s = a.z * mix(0.55, 1.35, ph);
			float rot = seed * 6.2832 + ph * (h11(seed * 2.3) - 0.5) * 2.4;
			vec2 l = vec2(c.x, c.y - 0.5);
			l = vec2(l.x * cos(rot) - l.y * sin(rot), l.x * sin(rot) + l.y * cos(rot));
			wp = p + (cam_right * l.x + cam_up * l.y) * s;
			near = smoothstep(0.5, 1.2, length(cam - p) / max(s, 0.5));
		}
	}
	return wp;
}

void vertex() {
	float piece = floor(UV.x + 0.5);
	float kind = INSTANCE_CUSTOM.z;
	float heat = INSTANCE_CUSTOM.x;
	float seed = INSTANCE_CUSTOM.y;
	vec3 o = MODEL_MATRIX[3].xyz;
	bool gas = kind > 10.5;
	bool spark = kind > 9.5 && !gas;
	bool shape = gas ? piece == 0.0 : (spark ? piece == 4.0 : piece > 0.5 && piece < 3.5);
	v_d = vec4(0.0);
	v_flow = vec3(0.0);
	v_x = vec4(0.0);
	if (!shape || heat <= 0.001) {
		VERTEX = vec3(0.0, 0.0, 10.0);
	} else if (kind > 9.5) {
		float ph;
		float near;
		vec2 c;
		vec3 wp = loop_vertex(VERTEX, o, kind, seed, MODEL_MATRIX, INV_VIEW_MATRIX, ph, near, c);
		VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
		v_d = vec4(heat, seed, 1.0, near);
		v_x = vec4(kind, ph, c);
	} else {
		float sz = length(MODEL_MATRIX[0].xyz);
		// Layers 5..7 are open grass. Keep hearths and spell flames separate.
		bool grass = kind > 4.5;
		bool burst = kind < -.5;
		float layer = kind > 0.5 ? kind - (grass ? 5.0 : 1.0) : floor(h11(seed * 7.31) * 2.999);
		if (burst) { layer = -2.0-kind; }
		// A negative aspect selects a domestic grate. It is sheltered
		// from the travelling wind and constrained by the irons in Z.
		bool enclosed = INSTANCE_CUSTOM.w < 0.0;
		float aspect = abs(INSTANCE_CUSTOM.w);
		float w = aspect > 0.0 ? sz : sz * (1.25 - layer * 0.2);
		float h = aspect > 0.0 ? w * aspect : w * (0.85 + 0.9 * min(heat, 1.2));
		float t = now * (0.92 + 0.17 * h11(seed * 7.0)) + seed * 37.0;
		float phase = t * 5.3 + piece * 2.39;
		float y = VERTEX.y;
		float wing = step(1.5, piece);
		float turn = seed * 37.0 + piece * 2.48 + 0.54 * sin(t * 2.3 + piece);
		vec2 side = vec2(cos(turn), sin(turn));
		float lift = mix(0.92, 0.57, wing) + 0.12 * sin(phase) + 0.055 * sin(t * 12.2 + piece);
		float radius = (0.75 - 0.32 * wing) * (1.0 + 0.19 * sin(phase - 8.5 * y));
		vec2 whorl = vec2(sin(phase - 5.3 * y), cos(t * 3.6 - y * 4.2 + piece));
		vec2 offset = whorl * (0.032 + 0.12 * y) * y + side * wing * (0.145 + 0.22 * y);
		if (grass || burst) {
			float pulse = .5+.5*sin(phase*1.27 - y*7.1 + 1.24*sin(phase*.47 + 2.7*piece));
			float draw = (1.-.53*wing)*y;
			radius *= mix(.64,1.05,pulse) * (1.-.14*draw);
			float gust = .5+.5*sin(phase*1.27 + 1.24*sin(phase*.47 + 2.7*piece));
			lift *= burst ? .77+.12*gust : .84+.21*gust+.10*wing;
			vec2 carry = vec2(cos(seed*39.),sin(seed*39.));
			offset += (carry * sin(phase-8.*y) + side*.53) * (.17+.09*wing)*y;
			offset += .087*whorl*draw + side*wing*y*y*.115;
			// A vertex on the far face still contributes the base light.
			v_flow = vec3(grass?1.:2.,dot(VERTEX.xz,carry)*1.58,sz);
		}
		vec3 wp = o + vec3(0.0, lift * y * h, 0.0);
		wp.xz += (VERTEX.xz * radius + offset) * w;
		vec2 lean = mv_wind.xy * (0.4 + mv_wind.z) * 0.22 * h;
		wp.xz += lean * y * y * lift;
		wp.y -= length(lean) * y * y * 0.24;
		if (enclosed) {
			wp.x -= lean.x * y * y * lift;
			wp.z = o.z + 0.031 * tanh((VERTEX.z * radius + offset.y) * w * 8.0);
			wp.y += length(lean) * y * y * 0.24;
		}
		vec3 eye = INV_VIEW_MATRIX[3].xyz - wp;
		float facing = abs(dot(normalize(vec3(VERTEX.x, (y - 0.28) * 0.39, VERTEX.z)), normalize(eye + vec3(1e-5))));
		float fade = smoothstep(0.04, max(0.16, h * 0.55), length(eye));
		VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
		if (grass) {
			fade *= mix(0.025, 0.94, smoothstep(1.05, 5.2, length(eye)));
			fade *= 1.0 - 0.27 * smoothstep(0.40, 0.92, y);
		}
		v_d = vec4(heat, seed, layer, fade);
		v_x = vec4(wing, y, facing, sin(phase - 7.5 * y + 3.0 * whorl.x));
	}
}

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
// a tileable-texture stand-in: value noise, contrast pushed so it spans 0..1 like the web noise texture
float tn(vec2 p) {
	float v = vn(p) * 0.65 + vn(p * 2.03 + 11.0) * 0.35;
	return clamp((v - 0.5) * 1.6 + 0.5, 0.0, 1.0);
}

// web uAmbient (fx/fx.js updateAmbientLight): roughly the light on the ground, hemi x .55 + sun x .32, floored
vec3 web_ambient() {
	return max(mv_hemi_sky / 0.92 * 0.55 + mv_sun_col * 0.32, vec3(0.1, 0.11, 0.16));
}

void fragment() {
	float heat = v_d.x;
	float seed = v_d.y;
	if (v_x.x > 9.5) {
		vec2 uv = v_x.zw;   // web vUv: x 0..1, y 0..1 up
		uv.x += 0.5;
		float ph = v_x.y;
		float night = mv_sky.x;
		if (v_x.x > 11.5) {   // firelight on the ground: light only
			float g = max(0.0, 1.0 - length(uv - 0.5) * 2.0);
			g *= g;
			float fl = 0.85 + 0.15 * sin(now * 11.0 + seed * 40.0);
			ALBEDO = vec3(1.0, 0.42, 0.1) * g * heat * (0.02 + 0.24 * night) * fl;   // web glowK: an HDR budget, pools overlap
			ALPHA = 0.0;
		} else if (v_x.x < 10.5) {   // ember: twinkles and cools as it rises
			float g = 1.0 - smoothstep(0.0, 1.0, length((uv - 0.5) * 2.0));
			g *= g;
			float tw = 0.6 + 0.4 * sin(now * 17.0 + seed * 50.0);
			float fade = smoothstep(0.0, 0.08, ph) * (1.0 - smoothstep(0.5, 1.0, ph));
			vec3 col = mix(vec3(1.5, 0.36, 0.05), vec3(1.7, 0.9, 0.32), g * (1.0 - ph)) * heat * (1.0 - 0.25 * night);
			ALBEDO = col * g * tw * fade;
			ALPHA = 0.0;
		} else {   // smoke: a soft rolling puff lit like the ground, warm underneath while it is near the flames
			float n = tn((uv * 0.55 + vec2(seed * 3.7, seed * 1.3 - ph * 0.25)) * 4.0);
			float m2 = tn((uv * 1.2 + vec2(seed * 1.9, -ph * 0.6)) * 8.0 + 23.0);
			float d = length(uv - 0.5) * 2.0 + (n - 0.5) * 0.8 + (m2 - 0.5) * 0.3;
			float m = 1.0 - smoothstep(0.4, 1.0, d);
			float env = smoothstep(0.0, 0.18, ph) * pow(1.0 - ph, 1.4);
			float a = m * env * heat * v_d.w;
			if (a < 0.004) {
				discard;
			}
			vec3 col = mix(vec3(0.1, 0.094, 0.092), vec3(0.36, 0.34, 0.335), clamp(n * 0.8 + uv.y * 0.45 - 0.15, 0.0, 1.0)) * web_ambient();
			col += vec3(0.3, 0.07, 0.008) * pow(1.0 - ph, 3.0) * (1.0 - uv.y) * (0.4 + 0.8 * night);
			ALBEDO = col * a;
			ALPHA = a;
		}
	} else if (v_flow.x > .5) {
		// Hot gases spiral up from a narrow, pale root, leaving ragged
		// red outer edges. The advancing sheet breaks up first.
		float x = v_flow.y;
		float y = v_x.y;
		float flame = v_x.z;
		float ph = seed*23. + now*6.4 - y*10.1 + x*6.3;
		float fold = .16*v_x.w + .09*sin(ph + 1.2*sin(ph*.59 + 3.8*y));
		float wing = v_x.x;
		float layer = v_d.z;
		float eddy = .5+.5*cos(ph*.71 - x*3.2 + sin(1.33*ph));
		float envelope = y - fold*.94 - .19*flame + wing*.05;
		float core = smoothstep(.47,.69,flame) * (1.-smoothstep(.15,.43,envelope));
		float bright = 1.-smoothstep(.15,.57,envelope);
		vec3 red = mix(vec3(.71,.012,.017),vec3(1.4,.116,.002),1.-smoothstep(.32,.68,envelope));
		vec3 col = mix(red,vec3(1.87,.42,.009),bright);
		col = mix(col,vec3(2.26,.94,.11),core * (.44+.48*eddy));
		col += vec3(.34,.11,.008)*smoothstep(.76,.92,eddy)*bright;
		float fringe = 1.-smoothstep(.57,.84,envelope+.12*cos(3.21*ph));
		float holes = smoothstep(.09,.84,y)*smoothstep(.36,.93,.8*eddy+.2*(1.-flame));
		float alpha = clamp(heat*1.15,0.,1.) * v_d.w * (.56 + .23*flame);
		alpha *= smoothstep(.0,.13,y)*fringe*(1.-.82*holes);
		alpha *= .86+.07*layer;
		if (v_flow.x > 1.5) {
			// The larger centre of a blast rises and tears open early,
			// so the target shows through the lower half on recovery.
			alpha *= (.92-.31*smoothstep(1.5,5.,v_flow.z));
			alpha *= 1.-smoothstep(.84,1.,y);
		}
		ALBEDO = col*alpha*(.92-.22*mv_sky.x);
		ALPHA = alpha;
	} else {
		// A cool rim and a white-gold seam inside a hot, folded surface.
		float y = v_x.y;
		float fold = v_x.w * 0.105 + v_x.z * 0.39;
		float energy = 0.60 - 0.68 * y + fold + v_d.z * 0.073 - v_x.x * 0.07;
		float core = smoothstep(0.71, 0.81, energy) * smoothstep(0.05, 0.76, heat);
		vec3 col = mix(vec3(0.57,0.032,0.009), vec3(1.27,0.23,0.012), smoothstep(0.17,0.33,energy));
		col = mix(col, vec3(1.72,0.65,0.046), smoothstep(0.46,0.57,energy));
		col = mix(col, vec3(2.12,1.31,0.39), core);
		float fade = (1.0 - smoothstep(0.78,1.02,y)) * smoothstep(0.0,0.09,y);
		float alpha = fade * v_d.w * clamp(heat * 1.22,0.0,1.0) * (0.41 + 0.24 * v_x.z);
		ALBEDO = col * alpha * (0.79 + 0.15 * core) * (1.0 - 0.21 * mv_sky.x);
		ALPHA = alpha;
	}
}
