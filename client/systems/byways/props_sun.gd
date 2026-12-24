extends "res://systems/byways/props.gd"
## props_sun — the village under the great rock that gets the sun once a year (the mirror on the rim, the small one in the yard, the
## shaft of light between them, cottages, a washing line, the shadow of a boy who has never had one) and the choir at the river mouth
## (stand, pail of herrings, the listener's place on the far bank).

const GLASS := 25                # ornament finish: enamel that carries the moving sky
const STONE := Color("a29b90")

const SHAFT := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
uniform float ra = 0.5;
uniform float rb = 2.0;
uniform float k = 1.0;
varying float along;
varying vec3 wp;
void vertex() {
	along = VERTEX.y + 0.5;
	VERTEX.xz *= mix(rb, ra, along);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float core = pow(clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 2.4);
	float dust = 0.72 + 0.28 * sin(wp.x * 2.1 + wp.y * 0.7 + TIME * 0.5) * sin(wp.z * 1.7 - wp.y * 0.9 - TIME * 0.37);
	float ground = smoothstep(0.0, 0.0025, along);
	ALBEDO = vec3(1.0, 0.86, 0.60);
	ALPHA = core * dust * ground * k * 0.17;
}"""
const BOY := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform float k = 1.0;
uniform float hop = 0.0;
uniform vec2 hand_l = vec2(-0.30, 0.52);
uniform vec2 hand_r = vec2(0.30, 0.52);
uniform float tilt = 0.0;
float cap(vec2 p, vec2 a, vec2 b, float r0, float r1) { vec2 q = b - a; float h = clamp(dot(p - a, q) / dot(q, q), 0.0, 1.0); return length(p - a - q * h) - mix(r0, r1, h); }
float un(float a, float b, float s) { float h = clamp(0.5 + 0.5 * (b - a) / s, 0.0, 1.0); return mix(b, a, h) - s * h * (1.0 - h); }
void fragment() {
	vec2 sheet = vec2((UV.x - 0.5) * 1.34, (1.0 - UV.y) * 1.44);
	vec2 p = (sheet - vec2(0.02, 0.06)) * 1.10;
	p.x += 0.012 * sin(p.y * 7.0 + TIME * 1.7);                                           // the cloth moves a little
	p.y -= hop;
	vec2 q = vec2(p.x + tilt * (p.y - 0.4) * 0.35, p.y);
	float d = length((q - vec2(0.0, 1.05)) * vec2(1.0, 0.94)) - 0.165;                    // a round head
	d = un(d, cap(q, vec2(0.02, 1.18), vec2(0.09, 1.31), 0.030, 0.006), 0.03);            // a tuft that will not lie down
	d = un(d, cap(q, vec2(0.02, 1.18), vec2(-0.03, 1.29), 0.026, 0.005), 0.03);
	d = un(d, cap(q, vec2(0.0, 0.92), vec2(0.0, 0.84), 0.055, 0.075), 0.03);
	d = un(d, cap(q, vec2(0.0, 0.74), vec2(0.0, 0.46), 0.125, 0.165), 0.05);              // a shirt too big for him
	d = un(d, cap(q, vec2(-0.12, 0.78), hand_l, 0.052, 0.036), 0.03);
	d = un(d, cap(q, vec2(0.12, 0.78), hand_r, 0.052, 0.036), 0.03);
	d = un(d, cap(p, vec2(-0.075, 0.40), vec2(-0.085, 0.05), 0.058, 0.046), 0.03);
	d = un(d, cap(p, vec2(0.075, 0.40), vec2(0.085, 0.05), 0.058, 0.046), 0.03);
	float shade = smoothstep(0.022, -0.022, d);
	float folds = 0.94 + 0.06 * sin(sheet.x * 21.0 + sin(sheet.y * 3.0) * 1.4);
	float lit = smoothstep(1.02, 0.62, length((sheet - vec2(0.0, 0.70)) * vec2(1.05, 0.98)));
	float hem = smoothstep(0.0, 0.03, UV.x) * smoothstep(1.0, 0.97, UV.x) * smoothstep(0.0, 0.03, UV.y) * smoothstep(1.0, 0.97, UV.y);
	ALBEDO = mix(vec3(1.0, 0.87, 0.64) * folds, vec3(0.17, 0.13, 0.17), shade * 0.88);
	ALPHA = lit * hem * k * 0.94;
}"""
const BLIND := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float k = 1.0;
uniform float t = 0.0;
float cap(vec2 p, vec2 a, vec2 b, float r0, float r1) { vec2 q = b - a; float h = clamp(dot(p - a, q) / dot(q, q), 0.0, 1.0); return length(p - a - q * h) - mix(r0, r1, h); }
float un(float a, float b, float s) { float h = clamp(0.5 + 0.5 * (b - a) / s, 0.0, 1.0); return mix(b, a, h) - s * h * (1.0 - h); }
void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * vec2(1.15, 1.0);
	float turn = floor(mod(t / 7.0, 3.0));
	float u = fract(t / 7.0);
	float d = 1.0;
	if (turn < 0.5) {                      // a bird of two hands
		vec2 q = p - vec2(mix(-0.75, 0.75, u), 0.06 + 0.10 * sin(u * 12.0));
		float w = 0.17 * sin(t * 7.0);
		d = cap(q, vec2(-0.04, 0.0), vec2(0.07, 0.02), 0.030, 0.026);
		d = un(d, cap(q, vec2(0.07, 0.02), vec2(0.125, 0.035), 0.020, 0.006), 0.02);
		d = un(d, cap(q, vec2(0.0, 0.0), vec2(-0.09, 0.09 + w), 0.026, 0.022), 0.02);
		d = un(d, cap(q, vec2(-0.09, 0.09 + w), vec2(-0.21, 0.06 + w * 1.7), 0.026, 0.008), 0.02);
		d = un(d, cap(q, vec2(0.02, 0.0), vec2(0.08, 0.10 + w), 0.024, 0.020), 0.02);
		d = un(d, cap(q, vec2(0.08, 0.10 + w), vec2(0.17, 0.13 + w * 1.7), 0.022, 0.007), 0.02);
	} else if (turn < 1.5) {               // a hare that thinks at every hop
		float s = u * 5.0;
		vec2 q = p - vec2(mix(-0.70, 0.70, (floor(s) + smoothstep(0.35, 0.95, fract(s))) / 5.0), -0.20 + 0.16 * sin(3.1416 * smoothstep(0.35, 0.95, fract(s))));
		d = cap(q, vec2(-0.07, 0.0), vec2(0.03, 0.02), 0.075, 0.058);
		d = un(d, length(q - vec2(0.10, 0.09)) - 0.045, 0.03);
		d = un(d, cap(q, vec2(0.09, 0.12), vec2(0.06, 0.25 + 0.01 * sin(t * 9.0)), 0.020, 0.012), 0.015);
		d = un(d, cap(q, vec2(0.11, 0.12), vec2(0.13, 0.25 - 0.02 * sin(t * 9.0)), 0.019, 0.011), 0.015);
		d = min(d, length(q - vec2(-0.15, 0.03)) - 0.026);
	} else {                               // a dog with something to say
		vec2 q = p - vec2(-0.12, -0.04);
		float jaw = 0.055 * max(0.0, sin(t * 6.0)) * step(0.0, sin(t * 1.5));
		d = cap(q, vec2(-0.10, -0.05), vec2(0.02, 0.02), 0.115, 0.095);
		d = un(d, cap(q, vec2(0.05, 0.04), vec2(0.27, 0.03), 0.048, 0.030), 0.03);
		d = un(d, cap(q, vec2(0.03, -0.045), vec2(0.23, -0.055 - jaw), 0.036, 0.018), 0.02);
		d = un(d, cap(q, vec2(-0.04, 0.10), vec2(-0.08, 0.21), 0.032, 0.010), 0.02);
		d = max(d, 0.016 - length(q - vec2(0.045, 0.060)));
	}
	float shade = smoothstep(0.014, -0.014, d);
	float edge = smoothstep(0.0, 0.10, UV.x) * smoothstep(1.0, 0.90, UV.x) * smoothstep(0.0, 0.10, UV.y) * smoothstep(1.0, 0.90, UV.y);
	vec3 lit = vec3(1.0, 0.86, 0.60) * (1.02 + 0.10 * edge) - 0.05 * step(0.94, abs(sin(UV.x * 40.0)));
	ALBEDO = mix(vec3(0.45, 0.43, 0.46), mix(lit, vec3(0.20, 0.14, 0.15), shade * 0.86), k);
}"""

static var _shaders: Dictionary = {}


static func shader(key: String, code: String) -> ShaderMaterial:
	if not _shaders.has(key):
		var s := Shader.new()
		s.code = code
		_shaders[key] = s
	var m := ShaderMaterial.new()
	m.shader = _shaders[key]
	return m


# ---- mirrors and what they send --------------------------------------------------------------------------------------

## A dish of facets in a brass rim that looks along +z, ribs behind it.
static func _dish(k, r: float) -> void:
	k.lathe(Vector3(0, 0, -0.10 * r), PackedVector2Array([Vector2(0.004, -0.02), Vector2(r * 0.6, 0.0), Vector2(r * 1.02, 0.07 * r), Vector2(r * 1.02, 0.11 * r)]), Color("6d5a4c"), 24, WOOD, Basis(R, PI * 0.5))
	k.hoop(Vector3.ZERO, r * 1.01, 0.10 * r, k.GILT, Basis(R, PI * 0.5), 30)
	var n := 12
	for ring in 2:
		for i in n:
			var a := TAU * i / n
			var b := TAU * (i + 1) / n
			var r0 := r * (0.0 if ring == 0 else 0.52)
			var r1 := r * (0.51 if ring == 0 else 0.98)
			var z0 := 0.012 * r * sin(i * 2.7 + ring)
			var c := Color("dcebf2").darkened(0.10 * absf(sin(i * 1.9 + ring * 2.0)))
			k.face(Vector3(cos(a) * r0, sin(a) * r0, 0), Vector3(cos(a) * r1, sin(a) * r1, z0), Vector3(cos(b) * r1, sin(b) * r1, -z0), Vector3(cos(b) * r0, sin(b) * r0, 0), c, GLASS)
	for i in n:
		var a := TAU * i / n
		k.beam(Vector3(cos(a) * r * 0.05, sin(a) * r * 0.05, 0.006), Vector3(cos(a) * r, sin(a) * r, 0.006), 0.016 * r + 0.004, k.GILT, k.BRASS)
	k.hoop(Vector3(0, 0, 0.004), r * 0.515, 0.030 * r, k.GILT, Basis(R, PI * 0.5), 24)


## The great mirror on the rim: a turntable bolted to the rock, a fork, a wheel to turn it by; the oilcloth that covered it for five
## years lies beside it. "Disc" turns.
static func sun_mirror() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("sun_mirror", func(k):
		for i in 6:                       # feet let into the rock
			var a := TAU * i / 6.0
			k.beam(k.radial(a) * 1.55 - U * 1.4, k.radial(a) * 1.42 + U * 0.20, 0.17, BEAM.darkened(0.2), WOOD)
			k.bead(k.radial(a) * 1.44 + U * 0.21, 0.065, 0.05, k.IRON, k.BRASS)
		for i in 7:
			k.block(Vector3(-1.32 + 0.44 * i, 0.24, 0), Vector3(0.425, 0.09, 2.0 * sqrt(maxf(0.1, 1.56 * 1.56 - pow(-1.32 + 0.44 * i, 2.0)))), BEAM.darkened(0.12 * absf(sin(i * 1.7))), Basis.IDENTITY, WOOD)
		k.lathe(U * 0.28, PackedVector2Array([Vector2(1.28, 0.0), Vector2(1.28, 0.08), Vector2(1.12, 0.10), Vector2(0.60, 0.12), Vector2(0.50, 0.34), Vector2(0.004, 0.36)]), Color("8b7a52"), 28, k.BRASS)
		for i in 28:                      # the teeth it turns on
			var a := TAU * i / 28.0
			k.block(k.radial(a) * 1.31 + U * 0.33, Vector3(0.10, 0.07, 0.09), Color("9d8b5e"), Basis(U, a), k.BRASS)
		for s in [-1.0, 1.0]:
			k.beam(Vector3(s * 0.45, 0.42, 0), Vector3(s * 1.96, 1.15, 0), 0.17, BEAM, WOOD)
			k.beam(Vector3(s * 1.94, 1.05, 0), Vector3(s * 1.94, 2.55, 0), 0.17, BEAM, WOOD)
			k.lathe(Vector3(s * 1.94, 2.45, 0), PackedVector2Array([Vector2(0.004, -0.14), Vector2(0.15, -0.14), Vector2(0.15, 0.14), Vector2(0.004, 0.14)]), k.GILT, 14, k.BRASS, Basis(F, PI * 0.5))
			k.beam(Vector3(s * 0.40, 0.44, 0.10), Vector3(s * 1.90, 1.70, 0), 0.07, k.IRON, k.BRASS)
		var w := Vector3(2.16, 2.45, 0)    # the wheel
		k.hoop(w, 0.36, 0.045, Color("7d5a40"), Basis(F, PI * 0.5), 20, WOOD)
		for i in 5:
			var a := TAU * i / 5.0
			k.beam(w, w + Vector3(0, sin(a), cos(a)) * 0.35, 0.030, k.GILT, k.BRASS)
		k.beam(w + Vector3(0, 0.30, 0.18), w + Vector3(0.18, 0.30, 0.18), 0.045, Color("7d5a40"), WOOD)
		# the oilcloth in a heap, held down by a stone; a tin box of tools
		for i in 11:
			var a := i * 2.4
			k.lathe(Vector3(-2.35, 0.0, 0.85) + k.radial(a) * 0.12 * sqrt(float(i)), PackedVector2Array([Vector2(0.34, -0.25), Vector2(0.27, 0.10 + 0.05 * sin(i * 2.0)), Vector2(0.13, 0.20 + 0.06 * sin(i * 1.3)), Vector2(0.004, 0.24 + 0.06 * sin(i * 1.3))]), Color("5f6f5a").darkened(0.10 * (i % 3)), 9, k.SILK)
		k.bead(Vector3(-2.35, 0.30, 0.85), 0.17, 0.12, STONE, ROCK)
		k.block(Vector3(2.05, 0.08, 1.15), Vector3(0.52, 0.30, 0.28), Color("8a4a40"), Basis(U, 0.4), k.BRASS)
		k.cord(PackedVector3Array([Vector3(1.90, 0.23, 1.21), Vector3(1.95, 0.33, 1.19), Vector3(2.15, 0.33, 1.11), Vector3(2.20, 0.23, 1.09)]), 0.012, k.IRON, k.BRASS, 5), 420.0))
	var disc := node("sun_mirror_disc", func(k): _dish(k, 1.72), 420.0)
	disc.name = "Disc"
	disc.position = U * 2.45
	n.add_child(disc)
	return n


## The small one by the well: a post, a fork, a hand's breadth of play.
static func yard_mirror() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("yard_mirror", func(k):
		for i in 9:
			var a := TAU * i / 9.0
			k.bead(k.radial(a) * 0.36 + U * 0.03, 0.15, 0.13, STONE.darkened(0.14 * (i % 3)), ROCK)
		k.beam(Vector3(0, -0.5, 0), Vector3(0, 1.02, 0), 0.14, BEAM, WOOD)
		k.lathe(U * 1.0, PackedVector2Array([Vector2(0.11, 0.0), Vector2(0.12, 0.05), Vector2(0.05, 0.09), Vector2(0.004, 0.09)]), k.GILT, 14, k.BRASS)
		var fork := PackedVector3Array()
		for i in 13:
			var a := PI * (1.0 + i / 12.0)
			fork.append(Vector3(cos(a) * 0.70, 1.75 + sin(a) * 0.70, 0))
		k.cord(fork, 0.034, Color("8b7a52"), k.BRASS, 8)
		for s in [-1.0, 1.0]:
			k.bead(Vector3(s * 0.69, 1.75, 0), 0.062, 0.062, k.GILT, k.BRASS)
		k.beam(Vector3(0.69, 1.75, 0), Vector3(0.98, 1.75, 0), 0.030, k.IRON, k.BRASS)
		k.beam(Vector3(0.95, 1.75, 0), Vector3(0.95, 1.52, 0.10), 0.034, Color("7d5a40"), WOOD), 160.0))
	var disc := node("yard_mirror_disc", func(k): _dish(k, 0.60), 160.0)
	disc.name = "Disc"
	disc.position = U * 1.75
	n.add_child(disc)
	return n


## A beam of light seen from the side: a cone from a to b with dust in it.
static func shaft() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Shaft"
	var c := CylinderMesh.new()
	c.top_radius = 1.0
	c.bottom_radius = 1.0
	c.height = 1.0
	c.radial_segments = 24
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	mi.mesh = c
	mi.material_override = shader("shaft", SHAFT)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-4, -0.5, -4), Vector3(8, 1, 8))
	return mi


static func set_shaft(mi: MeshInstance3D, a: Vector3, b: Vector3, ra: float, rb: float, k: float) -> void:
	var y := a - b
	var l := y.length()
	if l < 0.1:
		return
	y /= l
	var x := y.cross(F if absf(y.z) < 0.9 else R).normalized()
	mi.global_transform = Transform3D(Basis(x, y * l, x.cross(y)), (a + b) * 0.5)
	var m: ShaderMaterial = mi.material_override
	m.set_shader_parameter("ra", ra)
	m.set_shader_parameter("rb", rb)
	m.set_shader_parameter("k", k)


# ---- the yard --------------------------------------------------------------------------------------------------------

## A low cottage: stone to the eaves, turf on the roof, a door that has forgotten how to dry. i = 0…2; the second one's door is ajar and it
## has a blind in the window. Looks to +z.
static func cottage(i = 0) -> Node3D:
	var i0 := int(i)
	return node("cottage_%d" % i0, func(k):
		var wide: float = [5.2, 5.8, 4.6][i0]
		var deep := 3.9
		var door: float = [-0.9, 0.55, 0.7][i0]
		var win: float = [1.05, -1.35, -1.05][i0]
		var paint: Color = [Color("6f8a92"), Color("b0694f"), Color("7f8a55")][i0]
		var hw := wide * 0.5
		var hd := deep * 0.5
		for j in 8:
			var y := -1.15 + 0.42 * j
			var n := int(wide / 0.62)
			for q in n:
				var x := -hw + (q + 0.5 + (0.22 if j % 2 else -0.22)) * wide / n
				for s: float in [-1.0, 1.0]:
					if s > 0.0 and y > -0.1 and (absf(x - door) < 0.62 or absf(x - win) < 0.72 and y > 0.65 and y < 1.60):
						continue
					k.block(Vector3(x, y, hd * s), Vector3(wide / n + 0.02, 0.415, 0.42), STONE.darkened(0.20 * absf(sin(q * 2.7 + j * 1.9 + i0))).lerp(k.MOSS, 0.30 if j < 4 and (q + j) % 4 == 0 else 0.0), Basis(U, 0.03 * sin(q * 3.1 + j)), ROCK, 0.1)
			for q in 6:
				var z := -hd + (q + 0.5 + (0.2 if j % 2 else -0.2)) * deep / 6.0
				for s: float in [-1.0, 1.0]:
					k.block(Vector3(hw * s, y, z), Vector3(0.42, 0.415, deep / 6.0 + 0.02), STONE.darkened(0.20 * absf(sin(q * 2.1 + j * 1.3 + i0))), Basis(U, 0.03 * sin(q * 2.1 + j)), ROCK, 0.1)
		for s: float in [-1.0, 1.0]:      # gables of boards
			for q in 14:
				var z := -hd + (q + 0.5) * deep / 14.0
				var hi := 2.0 + 1.45 * (1.0 - absf(z) / (hd + 0.1))
				k.block(Vector3(hw * s, 1.95 + (hi - 1.95) * 0.5, z), Vector3(0.09, hi - 1.90, deep / 14.0 - 0.01), GREYED.darkened(0.14 * absf(sin(q * 2.3))), Basis.IDENTITY, WOOD)
		# the door in its frame, a stone before it
		var ajar := 0.0 if i0 != 1 else 0.42
		k.block(Vector3(door, 0.95, hd - 0.16), Vector3(1.10, 1.95, 0.04), Color("241d22"))
		k.block(Vector3(door, 0, hd + 0.02) + Basis(U, -ajar) * Vector3(0.0, 0.95, 0.06) + Vector3(-0.10 * ajar, 0, 0.42 * ajar), Vector3(0.98, 1.88, 0.07), paint, Basis(U, -ajar), WOOD)
		for x: float in [-0.60, 0.60]:
			k.block(Vector3(door + x, 0.96, hd + 0.05), Vector3(0.16, 2.02, 0.34), BEAM.darkened(0.12), Basis.IDENTITY, WOOD)
		k.block(Vector3(door, 1.98, hd + 0.05), Vector3(1.40, 0.16, 0.36), BEAM.darkened(0.12), Basis.IDENTITY, WOOD)
		k.block(Vector3(door, -0.06, hd + 0.55), Vector3(1.35, 0.16, 0.62), STONE.lightened(0.08), Basis.IDENTITY, ROCK)
		k.block(Vector3(door, -0.62, hd + 0.52), Vector3(1.20, 0.98, 0.54), STONE.darkened(0.12), Basis.IDENTITY, ROCK)      # on a slope it stands on this
		# the window, its shutters open for a sun that does not come
		k.block(Vector3(win, 1.10, hd - 0.10), Vector3(1.04, 0.92, 0.04), Color("3d4350") if i0 != 1 else Color("8d8478"), Basis.IDENTITY, GLASS if i0 != 1 else 0)
		for q in [[Vector3(win, 1.60, hd + 0.10), Vector3(1.24, 0.10, 0.20)], [Vector3(win, 0.60, hd + 0.14), Vector3(1.30, 0.09, 0.30)], [Vector3(win - 0.56, 1.10, hd + 0.10), Vector3(0.09, 0.94, 0.18)], [Vector3(win + 0.56, 1.10, hd + 0.10), Vector3(0.09, 0.94, 0.18)]]:
			k.block(q[0], q[1], BEAM, Basis.IDENTITY, WOOD)
		if i0 != 1:
			k.block(Vector3(win, 1.10, hd + 0.02), Vector3(0.05, 0.90, 0.06), BEAM, Basis.IDENTITY, WOOD)
			k.block(Vector3(win, 1.10, hd + 0.02), Vector3(1.02, 0.05, 0.06), BEAM, Basis.IDENTITY, WOOD)
		for s: float in [-1.0, 1.0]:
			k.block(Vector3(win + s * 0.90, 1.10, hd + 0.24), Vector3(0.52, 0.94, 0.05), paint.lightened(0.10), Basis(U, -0.14 * s), WOOD)
			for y in [0.80, 1.40]:
				k.block(Vector3(win + s * 0.90, y, hd + 0.27), Vector3(0.46, 0.07, 0.03), paint.darkened(0.15), Basis(U, -0.14 * s), WOOD)
		for s: float in [-1.0, 1.0]:      # the roof: boards, turf, moss in the wet corner
			var tilt := Basis(R, 0.62 * s)
			var l := 2.68
			k.block(Vector3(0, 2.72, 1.12 * s), Vector3(wide + 0.62, 0.09, l), BEAM.darkened(0.25), tilt, WOOD)
			var m := 10
			for q in m:
				k.block(Vector3(-hw - 0.25 + (q + 0.5) * (wide + 0.5) / m, 2.86 + 0.015 * (q % 2), 1.12 * s), Vector3((wide + 0.5) / m + 0.02, 0.20, l - 0.04), Color("748e52").darkened(0.14 * absf(sin(q * 2.2 + s + i0))), tilt, k.BASE)
			for q in 44:
				var x := -hw - 0.25 + q * (wide + 0.5) / 43.0
				var e := 0.16 + 0.10 * absf(sin(q * 2.7))
				k.leaf(Vector3(x, 2.13, 2.24 * s), Vector3(0.05 * sin(q * 1.9), e, 0.09 * s), 0.055, Color("8aa659").lightened(0.1 * (q % 3)), Vector3(0, 0, s))
		k.block(Vector3(0, 3.62, 0), Vector3(wide + 0.60, 0.16, 0.42), Color("67834a"))
		var ch := Vector3(-hw + 0.75, 3.05, -0.55)
		for j in 4:
			k.block(ch + U * 0.30 * j, Vector3(0.56 - 0.03 * (j % 2), 0.30, 0.56), STONE.darkened(0.10 * j), Basis(U, 0.05 * sin(j * 2.0)), ROCK, 0.1)
		k.block(ch + U * 1.12, Vector3(0.68, 0.08, 0.68), STONE.darkened(0.3), Basis.IDENTITY, ROCK)
		for q in 5:                       # firewood that never dries, against the wall
			k.lathe(Vector3(hw - 0.45 - 0.17 * q, 0.10, hd + 0.52), PackedVector2Array([Vector2(0.004, -0.34), Vector2(0.080, -0.34), Vector2(0.080, 0.34), Vector2(0.004, 0.34)]), Color("6d5442").lightened(0.06 * (q % 3)), 8, WOOD, k.axis_basis(F))
			if q < 4:
				k.lathe(Vector3(hw - 0.53 - 0.17 * q, 0.24, hd + 0.52), PackedVector2Array([Vector2(0.004, -0.34), Vector2(0.078, -0.34), Vector2(0.078, 0.34), Vector2(0.004, 0.34)]), Color("6d5442"), 8, WOOD, k.axis_basis(F)), 260.0)


## A line of washing, three days wet: sheets, two shirts, stockings, a small pair of trousers.
static func wash_line() -> Node3D:
	return node("wash_line", func(k):
		for s in [-1.0, 1.0]:
			k.beam(Vector3(s * 3.1, -0.5, 0), Vector3(s * 3.18, 2.10, 0), 0.10, BEAM.darkened(0.15), WOOD)
			for q in [-1.0, 1.0]:
				k.beam(Vector3(s * 3.17, 1.92, 0), Vector3(s * 3.17, 2.26, q * 0.16), 0.055, BEAM.darkened(0.15), WOOD)
		var y := func(x: float) -> float: return 2.10 - 0.20 * (1.0 - pow(x / 3.15, 2.0))
		var rope := PackedVector3Array()
		for i in 15:
			var x := -3.15 + 0.45 * i
			rope.append(Vector3(x, y.call(x), 0))
		k.cord(rope, 0.011, k.ROPE, k.BASE, 5)
		var cloth := func(x0: float, x1: float, h: float, c: Color):
			var m := 5
			for i in m:
				var a := lerpf(x0, x1, float(i) / m)
				var b := lerpf(x0, x1, float(i + 1) / m)
				var z0 := 0.035 * sin(i * 1.9)
				var z1 := 0.035 * sin((i + 1) * 1.9)
				var mid := h * 0.5
				k.face(Vector3(a, y.call(a), 0), Vector3(b, y.call(b), 0), Vector3(b, y.call(b) - mid, z1), Vector3(a, y.call(a) - mid, z0), c, k.SILK, 0.0, 0.10)
				k.face(Vector3(a, y.call(a) - mid, z0), Vector3(b, y.call(b) - mid, z1), Vector3(b, y.call(b) - h, z1 * 1.6), Vector3(a, y.call(a) - h, z0 * 1.6), c.darkened(0.03), k.SILK, 0.10, 0.22)
			for x in [x0 + 0.04, x1 - 0.04]:
				k.block(Vector3(x, y.call(x) + 0.01, 0), Vector3(0.022, 0.10, 0.045), BEAM.lightened(0.15), Basis.IDENTITY, WOOD)
		cloth.call(-2.85, -1.50, 1.45, Color("f1ece2"))
		cloth.call(1.35, 2.70, 1.40, Color("dfe6ea"))
		for q in [[-0.95, Color("9fb3c8")], [0.05, Color("d9a48c")]]:       # shirts, hung by the hem
			var x: float = q[0]
			cloth.call(x - 0.30, x + 0.30, 0.66, q[1])
			for s in [-1.0, 1.0]:
				var a: Vector3 = Vector3(x + 0.30 * s, y.call(x) - 0.46, 0)
				k.face(a, a - U * 0.17, a + Vector3(0.13 * s, -0.60, 0.05), a + Vector3(0.27 * s, -0.54, 0.05), (q[1] as Color).darkened(0.05), k.SILK, 0.05, 0.20)
		for i in 2:
			var x := 0.72 + 0.17 * i
			k.face(Vector3(x - 0.05, y.call(x), 0), Vector3(x + 0.05, y.call(x), 0), Vector3(x + 0.06, y.call(x) - 0.46, 0.02), Vector3(x - 0.06, y.call(x) - 0.46, 0.02), Color("a8584a"), k.SILK, 0.0, 0.16)
			k.face(Vector3(x - 0.06, y.call(x) - 0.46, 0.02), Vector3(x + 0.06, y.call(x) - 0.46, 0.02), Vector3(x + 0.17, y.call(x) - 0.55, 0.02), Vector3(x + 0.12, y.call(x) - 0.62, 0.02), Color("a8584a"), k.SILK, 0.16, 0.18)
		for i in 9:                       # and a puddle that knows where to wait
			k.lathe(Vector3(-2.4 + 0.62 * i, 0.012, 0.10 * sin(i * 2.0)), PackedVector2Array([Vector2(0.20 + 0.06 * sin(i * 1.7), 0.0), Vector2(0.004, 0.004)]), Color("7f8f96"), 12, GLASS), 120.0)


static func yard_bench() -> Node3D:
	return node("yard_bench", func(k):
		for i in 3:
			k.block(Vector3(0, 0.46, -0.13 + 0.14 * i), Vector3(1.85, 0.05, 0.13), GREYED.darkened(0.10 * (i % 2)).lerp(BEAM, 0.2), Basis.IDENTITY, WOOD)
		for s in [-1.0, 1.0]:
			k.beam(Vector3(s * 0.76, 0.0, 0.16), Vector3(s * 0.74, 0.45, 0.14), 0.075, BEAM.darkened(0.18), WOOD)
			k.beam(Vector3(s * 0.76, 0.0, -0.18), Vector3(s * 0.74, 0.98, -0.28), 0.075, BEAM.darkened(0.18), WOOD)
		for i in 2:
			k.block(Vector3(0, 0.70 + 0.19 * i, -0.225 - 0.025 * i), Vector3(1.75, 0.13, 0.035), GREYED.lerp(BEAM, 0.2), Basis(R, -0.13), WOOD)
		for i in 5:                       # tallies on the back: whose turn it is
			k.block(Vector3(-0.30 + 0.09 * i, 0.89, -0.226), Vector3(0.012, 0.075, 0.006), BEAM.darkened(0.4), Basis(R, -0.13)), 90.0)


## What came up of itself where the light lies: a ring of small flowers no one there has a name for.
static func sun_flowers() -> Node3D:
	return node("sun_flowers", func(k):
		for i in 26:
			var a := i * 2.4
			var r := 0.95 + 1.05 * absf(sin(i * 1.7))
			k.flowers(k.radial(a) * r, 0.17 + 0.05 * sin(i * 2.3), i, [Color("ffd75e"), Color("fff1d0"), Color("f59a6a"), Color("ffe08a")][i % 4])
		for i in 60:
			var a := i * 2.4
			var r := 0.35 + 1.75 * sqrt(fmod(i * 0.377, 1.0))
			k.leaf(k.radial(a) * r, (U + k.radial(a * 1.3) * 0.5).normalized() * (0.14 + 0.08 * absf(sin(i * 1.3))), 0.030, Color("86b356").lightened(0.10 * (i % 3)), k.radial(a)), 90.0, false)


## The board by the well.
static func sun_sign() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("sun_sign", func(k):
		for s in [-1.0, 1.0]:
			k.beam(Vector3(s * 0.62, -0.4, 0), Vector3(s * 0.62, 1.52, 0), 0.085, BEAM.darkened(0.15), WOOD)
		k.block(Vector3(0, 1.12, 0.02), Vector3(1.46, 0.62, 0.05), GREYED, Basis.IDENTITY, WOOD)
		k.block(Vector3(0, 1.12, 0.048), Vector3(1.36, 0.53, 0.006), Color("33424a"))
		for s in [-1.0, 1.0]:              # a small roof against the wet
			k.block(Vector3(0, 1.60, 0.11 * s), Vector3(1.66, 0.04, 0.30), BEAM, Basis(R, 0.55 * s), WOOD)
		k.lathe(Vector3(-0.52, 1.22, 0.053), PackedVector2Array([Vector2(0.066, 0.0), Vector2(0.004, 0.012)]), Color("f1c55c"), 16, k.BASE, Basis(R, PI * 0.5))
		for i in 8:
			var a := TAU * i / 8.0
			k.beam(Vector3(-0.52 + cos(a) * 0.085, 1.22 + sin(a) * 0.085, 0.056), Vector3(-0.52 + cos(a) * 0.118, 1.22 + sin(a) * 0.118, 0.056), 0.012, Color("f1c55c")), 110.0))
	var l := word(G.t("byways.borrowed_sun.sign"), 0.112, Color("f3ead6"), "title", 30.0)
	l.position = Vector3(0.11, 1.12, 0.056)
	n.add_child(l)
	return n


## The boy's shadow on a sheet with the light behind it, seen from +z only; the origin is the middle of the lower hem. set_child() moves him.
static func child_shadow() -> Node3D:
	return _card("child_shadow", "boy", BOY, Vector2(1.34, 1.44), Basis.IDENTITY, Vector3(0, 0.72, 0))


static func set_child(n: Node3D, t: float, k: float) -> void:
	var m: ShaderMaterial = (n.get_node(^"Card") as MeshInstance3D).material_override
	var turn := int(t / 5.0) % 3
	var u := fmod(t, 5.0)
	var up := 0.5 + 0.5 * sin(t * 6.5)
	var on := smoothstep(0.0, 0.5, u) * smoothstep(5.0, 4.4, u)
	m.set_shader_parameter("k", k)
	m.set_shader_parameter("hop", 0.20 * absf(sin(u * 4.6)) * on if turn == 1 else 0.0)
	m.set_shader_parameter("hand_r", Vector2(0.30, 0.52).lerp(Vector2(0.33 + 0.09 * up, 1.08), on if turn == 0 else 0.0))
	m.set_shader_parameter("hand_l", Vector2(-0.30, 0.52).lerp(Vector2(-0.40, 0.88 + 0.06 * up), on if turn == 1 else 0.0))
	m.set_shader_parameter("tilt", sin(t * 2.0) * on if turn == 2 else 0.0)


## A lit blind with somebody's hands behind it, 0.98 x 0.86 m.
static func puppet_blind() -> Node3D:
	return _card("puppet_blind", "blind", BLIND, Vector2(0.98, 0.86), Basis.IDENTITY, Vector3.ZERO)


static func set_puppets(n: Node3D, t: float, k: float) -> void:
	var m: ShaderMaterial = (n.get_node(^"Card") as MeshInstance3D).material_override
	m.set_shader_parameter("t", t)
	m.set_shader_parameter("k", k)


static func _card(name: String, key: String, code: String, size: Vector2, frame: Basis, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = name.to_pascal_case()
	var mi := MeshInstance3D.new()
	mi.name = "Card"
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.transform = Transform3D(frame, at)
	mi.material_override = shader(key, code)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 120.0
	n.add_child(mi)
	return n


## Apple rings on a string between two sticks, drying at last.
static func apple_rings() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("apple_rack", func(k):
		for s in [-1.0, 1.0]:
			k.beam(Vector3(s * 0.55, -0.2, 0), Vector3(s * 0.52, 1.18, 0), 0.045, BEAM, WOOD)
		k.beam(Vector3(-0.58, 1.12, 0), Vector3(0.58, 1.12, 0), 0.028, BEAM.lightened(0.1), WOOD)
		k.block(Vector3(0, 0.30, 0), Vector3(1.00, 0.04, 0.40), GREYED, Basis.IDENTITY, WOOD), 70.0))
	var g := node("apple_rings", func(k):
		for j in 2:
			var y := 1.02 - 0.32 * j
			k.cord(PackedVector3Array([Vector3(-0.52, y + 0.05, 0), Vector3(0, y - 0.03, 0), Vector3(0.52, y + 0.05, 0)]), 0.004, k.ROPE, k.BASE, 4)
			for i in 11:
				var x := -0.42 + 0.084 * i
				k.hoop(Vector3(x, y - 0.028 + 0.10 * x * x - 0.05, 0), 0.048, 0.026, Color("f0cf8d").darkened(0.08 * (i % 3)), Basis(U, 0.5 + 0.4 * sin(i * 1.9)) * Basis(R, PI * 0.5), 12, k.BASE), 70.0)
	g.name = "Goods"
	n.add_child(g)
	return n


# ---- the choir -------------------------------------------------------------------------------------------------------

## Her stand, the score held down with a pebble against the wind, a pencil in the sand.
static func music_stand() -> Node3D:
	return node("music_stand", func(k):
		for i in 3:
			var a := TAU * i / 3.0
			k.beam(Vector3(0, 0.46, 0), k.radial(a) * 0.34 - U * 0.05, 0.026, k.IRON, k.BRASS)
		k.beam(Vector3(0, 0.40, 0), Vector3(0, 1.10, 0), 0.030, k.IRON, k.BRASS)
		var b := Basis(R, -0.42)
		k.block(Vector3(0, 1.20, -0.02), Vector3(0.70, 0.46, 0.022), BEAM.darkened(0.25), b, WOOD)
		k.block(Vector3(0, 1.20, -0.02) + b * Vector3(0, -0.23, 0.035), Vector3(0.70, 0.024, 0.06), BEAM.darkened(0.25), b, WOOD)
		for s in [-1.0, 1.0]:
			k.block(Vector3(0, 1.20, -0.02) + b * Vector3(0.162 * s, 0.005, 0.016), Vector3(0.310, 0.42, 0.006), PAPER.lightened(0.03 * s), b * Basis(U, 0.03 * s))
			for j in 5:                   # six staves with one voice a little behind
				for q in 2:
					k.block(Vector3(0, 1.20, -0.02) + b * Vector3(0.162 * s, 0.165 - 0.072 * j - 0.011 * q, 0.0205), Vector3(0.262, 0.0022, 0.001), INK, b)
				for q in 5:
					k.bead(Vector3(0, 1.20, -0.02) + b * Vector3(0.162 * s - 0.105 + 0.052 * q + (0.02 if j == 4 else 0.0), 0.160 - 0.072 * j + 0.010 * sin(q * 2.1 + j), 0.022), 0.0065, 0.005, INK)
		k.bead(Vector3(0, 1.20, -0.02) + b * Vector3(0.05, -0.19, 0.045), 0.035, 0.024, Color("9d9a96"), ROCK)
		k.beam(Vector3(0.30, 0.01, 0.28), Vector3(0.44, 0.018, 0.33), 0.012, Color("c98a4a"), WOOD)
		k.beam(Vector3(0.44, 0.018, 0.33), Vector3(0.462, 0.019, 0.338), 0.007, INK), 70.0)


## One herring, as long as a hand and a half, lying on its side.
static func herring() -> Node3D:
	return node("herring", func(k): _herring(k, Transform3D(Basis(F, PI * 0.5), U * 0.03)), 50.0)


static func _herring(k, t: Transform3D) -> void:
	var back := Color("48698a")
	var side := Color("dfe8ee")
	var o := func(z: float, y: float) -> Vector3: return t * Vector3(0, y, z)
	var rows := [[0.165, 0.004, 0.006], [0.13, 0.016, 0.026], [0.07, 0.022, 0.038], [0.0, 0.021, 0.036], [-0.07, 0.014, 0.024], [-0.115, 0.006, 0.010]]
	for j in rows.size() - 1:
		for i in 8:
			var a := TAU * i / 8.0
			var b := TAU * (i + 1) / 8.0
			var p := func(r: Array, w: float) -> Vector3: return t * Vector3(cos(w) * r[1], sin(w) * r[2], r[0])
			var c := side.lerp(back, smoothstep(0.1, 0.8, sin((a + b) * 0.5)))
			k.face(p.call(rows[j], a), p.call(rows[j], b), p.call(rows[j + 1], b), p.call(rows[j + 1], a), c, k.BRASS)
	for s in [-1.0, 1.0]:
		k.face(o.call(-0.11, 0.0), o.call(-0.115, 0.006 * s), o.call(-0.185, 0.050 * s), o.call(-0.155, 0.010 * s), back, k.BRASS)
		k.bead(t * Vector3(0.015 * s, 0.008, 0.130), 0.007, 0.007, Color("16141c"), k.BRASS)


## The choir's pay: a pail of herrings.
static func herring_pail() -> Node3D:
	return node("herring_pail", func(k):
		k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.175, 0.0), Vector2(0.225, 0.36), Vector2(0.235, 0.37), Vector2(0.215, 0.37), Vector2(0.180, 0.12), Vector2(0.004, 0.12)]), Color("a7753f"), 18, WOOD)
		for y in [0.07, 0.28]:
			k.hoop(U * y, 0.187 + 0.13 * y, 0.028, k.IRON, Basis.IDENTITY, 18)
		var bail := PackedVector3Array()
		for i in 9:
			var a := PI * i / 8.0
			bail.append(Vector3(cos(a) * 0.23, 0.36 + sin(a) * 0.20, 0.10 * sin(a)))
		k.cord(bail, 0.008, k.IRON, k.BRASS, 5)
		for i in 9:
			var a := i * 2.4
			var d: Vector3 = (U * 0.9 + k.radial(a) * 0.55).normalized()
			var b := Basis(U, a) * Basis(R, -PI * 0.5 + 0.5)
			_herring(k, Transform3D(b.scaled(Vector3.ONE * 1.15), k.radial(a) * 0.045 * sqrt(float(i)) + U * 0.33 + d * 0.02)), 60.0)


## The far bank: a boat pulled up, a chair with a blanket, a lantern on a pole. Nobody to be seen.
static func far_seat() -> Node3D:
	return node("far_seat", func(k):
		var wood := Color("7a5f4d")
		var hull: Array = []
		for i in 9:
			var t := i / 8.0
			var w := 0.62 * sin(PI * clampf(0.10 + 0.84 * t, 0.0, 1.0))
			hull.append([Vector3(-2.6 + 3.8 * t, 0.34 + 0.20 * pow(absf(t - 0.5) * 2.0, 2.0), 0.6), maxf(0.02, w), 0.34 + 0.05 * absf(t - 0.5), wood, wood.darkened(0.25)])
		for j in hull.size() - 1:
			for s: float in [-1.0, 1.0]:
				var a: Array = hull[j]
				var b: Array = hull[j + 1]
				k.face(a[0] + Vector3(0, -a[2], 0), b[0] + Vector3(0, -b[2], 0), b[0] + Vector3(0, 0.10, b[1] * s), a[0] + Vector3(0, 0.10, a[1] * s), a[4], WOOD)
				k.beam(a[0] + Vector3(0, 0.12, a[1] * s), b[0] + Vector3(0, 0.12, b[1] * s), 0.055, Color("c9b08c"), WOOD)
		k.block(Vector3(-0.6, 0.40, 0.6), Vector3(0.24, 0.04, 1.05), BEAM, Basis.IDENTITY, WOOD)
		k.beam(Vector3(-2.0, 0.44, 0.9), Vector3(0.9, 0.52, 0.3), 0.045, BEAM.lightened(0.1), WOOD)
		var c := Vector3(1.9, 0, -0.5)
		for q in [Vector2(-0.24, -0.22), Vector2(0.24, -0.22), Vector2(-0.24, 0.22), Vector2(0.24, 0.22)]:
			k.beam(c + Vector3(q.x, -0.2, q.y), c + Vector3(q.x, 1.02 if q.y < 0.0 else 0.46, q.y * (1.25 if q.y < 0.0 else 1.0)), 0.050, BEAM.darkened(0.2), WOOD)
		k.block(c + U * 0.47, Vector3(0.56, 0.05, 0.52), BEAM, Basis.IDENTITY, WOOD)
		k.block(c + Vector3(0, 0.86, -0.27), Vector3(0.52, 0.30, 0.04), BEAM, Basis(R, -0.12), WOOD)
		k.face(c + Vector3(-0.25, 1.03, -0.24), c + Vector3(0.20, 1.03, -0.24), c + Vector3(0.22, 0.51, 0.02), c + Vector3(-0.25, 0.51, 0.02), Color("b8564a"), k.SILK, 0.0, 0.02)
		k.face(c + Vector3(-0.25, 0.51, 0.02), c + Vector3(0.22, 0.51, 0.02), c + Vector3(0.24, 0.20, 0.31), c + Vector3(-0.27, 0.18, 0.31), Color("b8564a").darkened(0.08), k.SILK, 0.02, 0.12)
		k.beam(Vector3(2.75, -0.3, -0.2), Vector3(2.80, 1.95, -0.2), 0.060, BEAM.darkened(0.15), WOOD)
		k.beam(Vector3(2.80, 1.90, -0.2), Vector3(2.42, 1.98, -0.2), 0.040, BEAM.darkened(0.15), WOOD)
		k.lamp(Vector3(2.44, 1.62, -0.2), 0.9), 460.0)
