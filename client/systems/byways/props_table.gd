extends "res://systems/byways/props.gd"
## props_table — the old crossroads (a pot that has not gone cold for sixty-one years, the long table with its eight bowls, the
## signpost, and what grows round about only when it is asked nicely), and the meadow of a dog nobody can see.

const Hearth := preload("res://systems/fx/hearth.gd")
const LEAD := Color("4a4650")
const CLAY := Color("c7a487")

const BROTH := """shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;
uniform vec3 broth : source_color = vec3(0.9, 0.86, 0.68);
uniform float boil = 0.3;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9, 78.2))) * 43758.5); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + TIME * 0.35 + 1.4 * (1.0 - r);
	float swirl = 0.5 + 0.5 * sin(a * 3.0 + r * 9.0);
	float ring = 0.0;
	for (int i = 0; i < 7; i++) {
		float s = floor(TIME * (0.7 + boil) + float(i) * 0.37);
		vec2 c = (vec2(h(vec2(s, float(i))), h(vec2(float(i), s + 3.0))) * 2.0 - 1.0) * 0.72;
		float age = fract(TIME * (0.7 + boil) + float(i) * 0.37);
		float d = length(p - c) - 0.05 - 0.13 * age * (0.4 + boil);
		ring += smoothstep(0.035, 0.0, abs(d)) * (1.0 - age) * step(float(i), 1.0 + boil * 6.0);
	}
	vec3 c = mix(broth, broth * 1.22, swirl * 0.35) + ring * 0.30;
	ALBEDO = c * mix(1.0, 0.72, smoothstep(0.82, 1.0, r));
	EMISSION = c * 0.16;
}"""
const STEAM := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float k = 0.5;
varying float seed;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9, 78.2))) * 43758.5); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void vertex() {
	seed = MODEL_MATRIX[3].x;
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	float a = atan(to.x, to.z);
	mat3 turn = mat3(vec3(cos(a), 0.0, -sin(a)), vec3(0.0, 1.0, 0.0), vec3(sin(a), 0.0, cos(a)));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(turn[0], 0.0), vec4(turn[1], 0.0), vec4(turn[2], 0.0), vec4(at, 1.0));
}
void fragment() {
	float up = 1.0 - UV.y;
	float x = (UV.x - 0.5) / (0.34 + 0.62 * up) + 0.16 * sin(up * 4.0 - TIME * 0.9 + seed) * up;
	float w = n(vec2(x * 3.0 + seed, up * 3.2 - TIME * 0.75)) * 0.6 + n(vec2(x * 7.0, up * 7.0 - TIME * 1.3)) * 0.4;
	float a = smoothstep(0.42, 0.78, w) * smoothstep(0.62, 0.05, abs(x)) * smoothstep(0.0, 0.10, up) * smoothstep(1.0, 0.35, up);
	ALBEDO = vec3(1.0, 0.97, 0.92);
	ALPHA = a * 0.46 * k;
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


# ---- the pot ---------------------------------------------------------------------------------------------------------

## An iron pot as wide as a cartwheel hanging from three poles over its fire, wood stacked beside it. Children: "Fire", "Soup",
## "Steam"; set_pot() drives them. "Goods" is a filled bowl on the stump (marks/stall.gd).
static func soup_pot() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("soup_pot", func(k):
		for i in 13:                      # the hearth
			var a := TAU * i / 13.0
			var p: Vector3 = k.radial(a) * (0.86 + 0.03 * sin(i * 2.7))
			k.bead(p + U * 0.06, 0.16 + 0.03 * sin(i * 1.9), 0.13 + 0.03 * sin(i * 3.1), Color("8d857c").darkened(0.18 * absf(sin(i * 2.3))), ROCK)
		k.lathe(U * -0.02, PackedVector2Array([Vector2(0.84, 0.03), Vector2(0.50, 0.05), Vector2(0.004, 0.06)]), Color("4b423d"), 20, ROCK)
		for i in 6:
			var a := TAU * i / 6.0 + 0.3
			k.beam(k.radial(a) * 0.62 + U * 0.10, k.radial(a + 2.8) * 0.12 + U * 0.20, 0.085, Color("5c4437").darkened(0.12 * (i % 3)), WOOD)
		var top := Vector3(0, 2.46, 0)
		for i in 3:                       # the poles, crossed and tied
			var a := TAU * i / 3.0 + 0.5
			var foot: Vector3 = k.radial(a) * 1.28
			k.beam(foot, top + (top - foot).normalized() * (0.42 + 0.07 * i) + k.radial(a + 1.6) * 0.05, 0.085, BEAM.darkened(0.12 * i), WOOD)
		for i in 4:
			k.hoop(top + U * (0.03 * i - 0.04), 0.105, 0.022, k.ROPE, Basis(R, 0.12 * sin(i * 2.0)), 12, k.BASE)
		for i in 9:                       # the chain
			k.hoop(top - U * (0.10 + 0.075 * i), 0.030, 0.012, k.IRON, Basis(U, PI * 0.5 * (i % 2)) * Basis(R, PI * 0.5), 8)
		var bail := PackedVector3Array()
		for i in 13:
			var a := PI * i / 12.0
			bail.append(Vector3(cos(a) * 0.60, 1.10 + sin(a) * 0.62, 0))
		k.cord(bail, 0.020, k.IRON, k.BRASS, 6)
		k.lathe(U * 0.40, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.26, 0.015), Vector2(0.48, 0.12), Vector2(0.60, 0.32), Vector2(0.615, 0.50), Vector2(0.57, 0.64), Vector2(0.575, 0.69), Vector2(0.635, 0.72), Vector2(0.635, 0.76), Vector2(0.56, 0.755), Vector2(0.535, 0.60)]), LEAD, 26, k.BRASS)
		k.hoop(U * 0.78, 0.622, 0.030, LEAD.lightened(0.10), Basis.IDENTITY, 24)
		for s in [-1.0, 1.0]:
			k.hoop(Vector3(0.60 * s, 1.10, 0), 0.050, 0.020, k.IRON, Basis(U, PI * 0.5) * Basis(R, PI * 0.5), 10)
		# a long spoon, a stump to put a bowl on, the wood somebody is always asked to add to
		k.beam(Vector3(0.18, 0.95, 0.14), Vector3(0.70, 1.72, 0.48), 0.030, BEAM.lightened(0.12), WOOD)
		k.bead(Vector3(0.725, 1.757, 0.497), 0.034, 0.05, BEAM.lightened(0.18), WOOD)
		k.lathe(Vector3(1.52, 0, 0.62), PackedVector2Array([Vector2(0.30, 0.0), Vector2(0.255, 0.06), Vector2(0.245, 0.50), Vector2(0.004, 0.505)]), Color("8b6a4d"), 14, WOOD)
		k.lathe(Vector3(1.52, 0.506, 0.62), PackedVector2Array([Vector2(0.225, 0.0), Vector2(0.004, 0.004)]), Color("dcb98a"), 14, WOOD)
		for j in 3:
			for i in 6 - j:
				var p := Vector3(-1.62 + 0.10 * j, 0.10 + 0.165 * j, -0.62 + 0.21 * i + 0.10 * j)
				k.lathe(p, PackedVector2Array([Vector2(0.004, -0.42), Vector2(0.092, -0.42), Vector2(0.098, 0.0), Vector2(0.092, 0.42), Vector2(0.004, 0.42)]), Color("7d5b43").lightened(0.10 * absf(sin(i * 1.7 + j))), 8, WOOD, k.axis_basis(R))
				for s in [-1.0, 1.0]:
					k.lathe(p + R * 0.421 * s, PackedVector2Array([Vector2(0.084, 0.0), Vector2(0.004, 0.003)]), Color("dcb98a"), 8, WOOD, k.axis_basis(R * s)), 160.0))
	var broth := MeshInstance3D.new()
	broth.name = "Soup"
	var disc := PlaneMesh.new()
	disc.size = Vector2(1.09, 1.09)
	var round_disc := SurfaceTool.new()
	round_disc.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 24:
		for q in [Vector2.ZERO, Vector2.from_angle(TAU * i / 24.0), Vector2.from_angle(TAU * (i + 1) / 24.0)]:
			round_disc.set_normal(U)
			round_disc.set_uv(q * 0.5 + Vector2(0.5, 0.5))
			round_disc.add_vertex(Vector3(q.x, 0, q.y) * 0.545)
	broth.mesh = round_disc.commit()
	broth.position = U * 1.045
	broth.material_override = shader("broth", BROTH)
	broth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	broth.visibility_range_end = 60.0
	n.add_child(broth)
	var steam := MeshInstance3D.new()
	steam.name = "Steam"
	var card := QuadMesh.new()
	card.size = Vector2(1.7, 2.3)
	card.center_offset = Vector3(0, 1.10, 0)
	steam.mesh = card
	steam.position = U * 1.06
	steam.material_override = shader("steam", STEAM)
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steam.visibility_range_end = 90.0
	n.add_child(steam)
	var fire := Hearth.new({"size": 0.62, "smoke": 0.5, "embers": 3})
	fire.name = "Fire"
	fire.position = U * 0.16
	n.add_child(fire)
	var bowl := soup_bowl(true)
	bowl.name = "Goods"
	bowl.position = Vector3(1.52, 0.51, 0.62)
	n.add_child(bowl)
	set_pot(n, 0.0, 0.3)
	return n


## done 0 (radish water) … 1 (a soup), heat 0 … 1 (the fire under it).
static func set_pot(n: Node3D, done: float, heat: float) -> void:
	var m: ShaderMaterial = n.get_node(^"Soup").material_override
	m.set_shader_parameter("broth", Color("e8dfb8").lerp(Color("d08a3e"), done))
	m.set_shader_parameter("boil", heat)
	n.get_node(^"Steam").material_override.set_shader_parameter("k", 0.35 + 0.35 * done + 0.75 * heat)
	n.get_node(^"Fire").heat = 0.25 + 0.95 * heat


static func soup_bowl(full = false) -> Node3D:
	return node("soup_bowl_%d" % int(full), func(k): _bowl(k, Vector3.ZERO, 0, bool(full)), 50.0)


static func _bowl(k, p: Vector3, i: int, full: bool) -> void:
	var c := CLAY.darkened(0.10 * (i % 3)).lerp(Color("7f9a9c"), 0.35 if i % 4 == 1 else 0.0)
	k.lathe(p, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.052, 0.0), Vector2(0.050, 0.014), Vector2(0.105, 0.052), Vector2(0.122, 0.092), Vector2(0.114, 0.094), Vector2(0.092, 0.054), Vector2(0.004, 0.022)]), c, 16, k.BRASS)
	if full:
		k.lathe(p + U * 0.074, PackedVector2Array([Vector2(0.108, 0.0), Vector2(0.004, 0.001)]), Color("d08a3e"), 16, k.BRASS)
		for j in 4:
			k.bead(p + U * 0.078 + k.radial(j * 1.9) * 0.05, 0.022, 0.014, [Color("f3e6c4"), Color("7fa05a"), Color("8a5f9a"), Color("f3e6c4")][j])


## The long table, two benches, eight bowls, a basket of radishes. The rule is cut into the board along its near edge; carved = 2:
## with the line that was added.
static func soup_table(carved = 1) -> Node3D:
	var n := Node3D.new()
	n.add_child(node("soup_table", func(k):
		for i in 5:
			k.block(Vector3(0, 0.76, -0.40 + 0.20 * i), Vector3(3.30 - 0.04 * (i % 2), 0.065, 0.190), GREYED.darkened(0.12 * absf(sin(i * 2.1))).lerp(BEAM, 0.25), Basis.IDENTITY, WOOD)
		for x in [-1.25, 1.25]:
			for s in [-1.0, 1.0]:
				k.beam(Vector3(x, 0.73, 0.10 * s), Vector3(x, 0.0, 0.42 * s), 0.085, BEAM.darkened(0.15), WOOD)
			k.beam(Vector3(x, 0.66, -0.42), Vector3(x, 0.66, 0.42), 0.075, BEAM.darkened(0.2), WOOD)
		k.beam(Vector3(-1.25, 0.32, 0), Vector3(1.25, 0.32, 0), 0.060, BEAM.darkened(0.2), WOOD)
		for s in [-1.0, 1.0]:
			k.block(Vector3(0, 0.44, 0.86 * s), Vector3(3.0, 0.055, 0.28), GREYED.darkened(0.08).lerp(BEAM, 0.35), Basis.IDENTITY, WOOD)
			for x in [-1.2, 1.2]:
				k.beam(Vector3(x, 0.42, 0.78 * s), Vector3(x, 0.0, 0.72 * s), 0.060, BEAM.darkened(0.2), WOOD)
				k.beam(Vector3(x, 0.42, 0.94 * s), Vector3(x, 0.0, 1.0 * s), 0.060, BEAM.darkened(0.2), WOOD)
		for i in 8:
			var p := Vector3(-1.32 + 0.88 * (i % 4), 0.793, -0.17 if i < 4 else 0.13)
			_bowl(k, p, i, false)
			k.beam(p + Vector3(0.17, 0.008, 0.08), p + Vector3(0.20, 0.010, -0.09), 0.014, BEAM.lightened(0.15), WOOD)
			k.bead(p + Vector3(0.166, 0.010, 0.10), 0.022, 0.014, BEAM.lightened(0.15), WOOD)
		# two winters of radishes
		var b := Vector3(-1.95, 0.0, 0.35)
		k.lathe(b, PackedVector2Array([Vector2(0.004, 0.02), Vector2(0.24, 0.0), Vector2(0.31, 0.16), Vector2(0.33, 0.34), Vector2(0.30, 0.34), Vector2(0.27, 0.20), Vector2(0.004, 0.18)]), Color("b98f5a"), 16, WOOD)
		for j in 3:
			k.hoop(b + U * (0.08 + 0.12 * j), 0.262 + 0.030 * j, 0.022, Color("8f6a40"), Basis.IDENTITY, 16, k.BASE)
		for i in 9:
			var a := i * 2.4
			var p: Vector3 = b + k.radial(a) * (0.06 + 0.13 * (i % 3) * 0.6) + U * 0.30
			var d: Vector3 = (U * (0.5 + 0.2 * sin(i)) + k.radial(a) * 0.7).normalized()
			k.lathe(p, PackedVector2Array([Vector2(0.004, -0.17), Vector2(0.030, -0.06), Vector2(0.044, 0.08), Vector2(0.040, 0.15), Vector2(0.004, 0.17)]), Color("faf6ec"), 9, k.BASE, k.axis_basis(d))
			for j in 4:
				k.leaf(p + d * 0.16, (d + k.radial(a + j * 1.6) * 0.5).normalized() * 0.20, 0.050, Color("6f9a4a").lightened(0.10 * (j % 2)), k.radial(a + j)), 120.0))
	for i in mini(int(carved), 2):
		var l := word(G.t("byways.crossroad_soup.table" + ("2" if i else "")), 0.080, Color("5a3d2c"), "title", 16.0)
		l.rotation.x = -PI * 0.5
		l.position = Vector3(0, 0.796, 0.31 + 0.115 * i)
		n.add_child(l)
	return n


## The signpost where the two old roads meet: nobody has painted it since the new road.
static func old_signpost() -> Node3D:
	return node("old_signpost", func(k):
		var grey := GREYED.darkened(0.12)
		k.beam(Vector3(0, -0.6, 0), Vector3(0.10, 2.75, 0.02), 0.15, grey, WOOD)
		k.lathe(Vector3(0.10, 2.74, 0.02), PackedVector2Array([Vector2(0.13, 0.0), Vector2(0.10, 0.07), Vector2(0.004, 0.13)]), grey.darkened(0.15), 8, WOOD)
		var arm := func(y: float, yaw: float, tilt: float, l: float, c: Color):
			var b := Basis(U, yaw) * Basis(F, tilt)
			var p := Vector3(0.08, y, 0.02)
			k.block(p + b * Vector3(l * 0.5, 0, 0.09), Vector3(l, 0.20, 0.035), c, b, WOOD)
			k.face(p + b * Vector3(l, 0.10, 0.10), p + b * Vector3(l, -0.10, 0.10), p + b * Vector3(l + 0.17, 0.0, 0.10), p + b * Vector3(l + 0.17, 0.0, 0.10), c, WOOD)
			k.bead(p + b * Vector3(0.0, 0, 0.115), 0.018, 0.018, k.IRON, k.BRASS)
			for i in 5:                   # what is left of the names
				k.block(p + b * Vector3(0.22 + 0.15 * i, 0.01 * sin(i * 2.0), 0.109), Vector3(0.09 - 0.012 * i, 0.055, 0.003), c.darkened(0.35), b)
		arm.call(2.42, 0.35, 0.02, 1.05, grey.lightened(0.10))
		arm.call(2.12, 2.75, -0.03, 0.95, grey.lightened(0.05))
		arm.call(1.84, -1.15, -1.18, 0.90, grey)
		for i in 9:
			k.bead(Vector3(0.02 + 0.07 * sin(i * 2.0), 0.03 + 0.05 * i, 0.07 * cos(i * 2.4)), 0.07, 0.05, k.MOSS.lightened(0.10 * (i % 3)))
		for i in 7:
			var a := i * 0.9
			k.bead(k.radial(a) * 0.26 + U * 0.03, 0.12, 0.10, Color("8d857c").darkened(0.12 * (i % 3)), ROCK), 140.0)


# ---- what will not show itself ---------------------------------------------------------------------------------------

## A mushroom like a small umbrella, ribs and all.
static func _cap(k, p: Vector3, h: float, r: float, i: int) -> void:
	var c: Color = [Color("e0b89a"), Color("c98f86"), Color("d9c49a")][i % 3]
	var bend: Vector3 = k.radial(i * 2.3) * h * 0.16
	var top := p + bend + U * h
	k.cord(PackedVector3Array([p, p + U * h * 0.45 + bend * 0.25, top - U * r * 0.2]), 0.016 + h * 0.022, Color("f4ead8"), k.BASE, 7)
	k.lathe(p + U * h * 0.60 + bend * 0.45, PackedVector2Array([Vector2(0.018, 0.0), Vector2(0.050, -0.030), Vector2(0.020, 0.012)]), Color("fbf3e2"), 10)
	k.lathe(top, PackedVector2Array([Vector2(r, -r * 0.42), Vector2(r * 0.90, -r * 0.14), Vector2(r * 0.62, r * 0.12), Vector2(r * 0.25, r * 0.27), Vector2(0.004, r * 0.36)]), c, 16, k.SILK, Basis(F, 0.10 * sin(i * 1.9)))
	k.lathe(top, PackedVector2Array([Vector2(0.02, -r * 0.05), Vector2(r * 0.96, -r * 0.40)]), Color("f4e2c8"), 16)
	for j in 8:
		var a := TAU * j / 8.0
		var d: Vector3 = k.radial(a)
		k.cord(PackedVector3Array([top + U * r * 0.355, top + d * r * 0.62 + U * r * 0.135, top + d * r * 0.92 - U * r * 0.13, top + d * r * 1.03 - U * r * 0.46]), 0.0045, c.darkened(0.32), k.BASE, 4)
	k.bead(top + U * r * 0.40, 0.014, 0.022, c.darkened(0.25))


## A leek with a chime of little bells.
static func _onion(k, p: Vector3, h: float, i: int) -> void:
	var lean: Vector3 = k.radial(i * 2.1) * 0.10 * h
	var top := p + U * h + lean
	k.cord(PackedVector3Array([p, p + U * h * 0.5 + lean * 0.2, top]), 0.013, Color("8fb86a"), k.BASE, 6)
	k.lathe(p, PackedVector2Array([Vector2(0.004, -0.03), Vector2(0.034, 0.0), Vector2(0.036, 0.030), Vector2(0.014, 0.075)]), Color("f7f3e4"), 10)
	for j in 5:
		var d: Vector3 = k.radial(j * TAU / 5.0 + i)
		var a: Vector3 = top + d * 0.085 + U * 0.015
		k.cord(PackedVector3Array([top, top + d * 0.050 + U * 0.045, a]), 0.005, Color("8fb86a"), k.BASE, 4)
		k.lathe(a - U * 0.062, PackedVector2Array([Vector2(0.040, 0.0), Vector2(0.031, 0.014), Vector2(0.025, 0.044), Vector2(0.004, 0.064)]), Color("f3efd8").lerp(Color("cfe3a4"), 0.3 * (j % 2)), 10, k.BRASS)
		k.bead(a - U * 0.066, 0.009, 0.010, Color("e2b456"), k.BRASS)


## A potato baked by its own temper.
static func _root(k, p: Vector3, r: float, i: int) -> void:
	var b := Basis(U, i * 1.7) * Basis(F, PI * 0.5 + 0.25 * sin(i * 2.0))
	k.lathe(p + U * r * 0.6, PackedVector2Array([Vector2(0.004, -r * 1.55), Vector2(r * 0.55, -r * 1.25), Vector2(r * 0.92, -r * 0.45), Vector2(r * 0.86, r * 0.40), Vector2(r * 0.50, r * 1.15), Vector2(0.004, r * 1.45)]), Color("54404a"), 12, ROCK, b)
	for j in 4:
		var pts := PackedVector3Array()
		for q in 5:
			var t := q / 4.0 - 0.5
			var a := j * 1.5 + 0.35 * sin(q * 2.3 + j)
			pts.append(p + U * r * 0.6 + b * Vector3(cos(a) * r * 0.90 * sqrt(maxf(0.1, 1.0 - 2.4 * t * t)), t * r * 1.9, sin(a) * r * 0.90 * sqrt(maxf(0.1, 1.0 - 2.4 * t * t))))
		k.cord(pts, 0.011, Color("ff9a4a"), k.LENS, 4)


## Damp moss under a stone; "Up": the umbrellas that open when it is watered.
static func bed_cap() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("bed_cap", func(k):
		for i in 15:
			var a := i * 2.4
			var r := 0.13 * sqrt(float(i) + 0.4)
			k.bead(k.radial(a) * r + U * 0.01, 0.15 - 0.004 * i, 0.075, k.MOSS.lightened(0.10 * (i % 3)))
		for i in 5:
			k.bead(k.radial(i * 1.4 + 0.4) * 0.60 + U * 0.03, 0.13 + 0.03 * sin(i * 2.0), 0.11, Color("8d938b").darkened(0.10 * (i % 2)), ROCK), 60.0))
	var up := node("bed_cap_up", func(k):
		for i in 7:
			_cap(k, k.radial(i * 2.4) * (0.10 + 0.055 * i) + U * 0.05, 0.36 - 0.03 * i + 0.05 * sin(i * 2.0), 0.155 - 0.010 * i, i), 90.0)
	up.name = "Up"
	n.add_child(up)
	return n


## A tuft of grass that keeps its mouth shut; "Up": the bells in it once the wind has been through.
static func bed_onion() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("bed_onion", func(k):
		for i in 34:
			var a := i * 2.4
			var r := 0.055 * sqrt(float(i))
			var h := 0.34 + 0.22 * absf(sin(i * 1.7))
			k.leaf(k.radial(a) * r, (U + k.radial(a) * (0.35 + 0.8 * r)).normalized() * h, 0.034, Color("7fa556").lightened(0.10 * (i % 4)).darkened(0.12 * (i % 2)), k.radial(a)), 60.0))
	var up := node("bed_onion_up", func(k):
		for i in 6:
			_onion(k, k.radial(i * 2.4) * (0.05 + 0.05 * i), 0.62 - 0.035 * i, i), 90.0)
	up.name = "Up"
	n.add_child(up)
	return n


## Bare ground with a crack in it; "Up": what pushes through once it is warm.
static func bed_root() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("bed_root", func(k):
		for i in 16:
			var a := i * 2.4
			var r := 0.13 * sqrt(float(i) + 0.3)
			k.block(k.radial(a) * r + U * (0.045 - 0.05 * r), Vector3(0.23 - 0.005 * i, 0.07, 0.19), Color("8f6d52").darkened(0.14 * absf(sin(i * 1.9))), Basis(U, a) * Basis(R, 0.35 * r), ROCK), 60.0))
	var up := node("bed_root_up", func(k):
		for i in 4:
			_root(k, k.radial(i * 1.9) * (0.05 + 0.10 * i) + U * 0.06, 0.125 - 0.014 * i, i), 90.0)
	up.name = "Up"
	n.add_child(up)
	return n


static func food_cap() -> Node3D:
	return node("food_cap", func(k):
		for i in 3:
			_cap(k, k.radial(i * 2.1) * 0.07, 0.20, 0.10, i), 40.0, false)


static func food_onion() -> Node3D:
	return node("food_onion", func(k):
		for i in 3:
			_onion(k, k.radial(i * 2.1) * 0.04, 0.34, i), 40.0, false)


static func food_root() -> Node3D:
	return node("food_root", func(k): _root(k, Vector3.ZERO, 0.12, 1), 40.0, false)


# ---- the dog's meadow ------------------------------------------------------------------------------------------------

## A puddle where the prints end: they go round in a ring there and stop.
static func dog_puddle() -> Node3D:
	return node("dog_puddle", func(k):
		k.lathe(Vector3(0.9, 0.015, 0.3), PackedVector2Array([Vector2(0.95, 0.0), Vector2(0.6, 0.012), Vector2(0.004, 0.014)]), Color("8fa9b4"), 22, 25)
		k.lathe(Vector3(1.6, 0.012, -0.35), PackedVector2Array([Vector2(0.55, 0.0), Vector2(0.004, 0.010)]), Color("8fa9b4"), 18, 25)
		for i in 11:
			var a := -1.1 - i * 0.42
			var c: Vector3 = k.radial(a) * (0.95 - 0.045 * i) + k.radial(a + PI * 0.5) * (0.06 if i % 2 else -0.06) + U * 0.02
			var b := Basis(U, a - PI * 0.5)
			var tone := Color("4a3a2c") if i % 4 != 2 else Color("7a6a50")      # one of the four is hardly there
			k.lathe(c, PackedVector2Array([Vector2(0.050, 0.0), Vector2(0.004, 0.006)]), tone, 10)
			for t in [[-0.052, 0.045], [-0.020, 0.074], [0.020, 0.074], [0.052, 0.045]]:
				k.lathe(c + b * Vector3(t[0], 0, t[1]), PackedVector2Array([Vector2(0.021, 0.0), Vector2(0.002, 0.005)]), tone, 8), 60.0, false)


## The stick, well chewed.
static func stick() -> Node3D:
	return node("stick", func(k):
		k.cord(PackedVector3Array([Vector3(-0.36, 0.02, 0), Vector3(-0.12, 0.03, 0.015), Vector3(0.14, 0.02, -0.01), Vector3(0.38, 0.035, 0.01)]), 0.024, Color("8a6244"), WOOD, 7)
		k.cord(PackedVector3Array([Vector3(0.14, 0.02, -0.01), Vector3(0.22, 0.05, -0.08), Vector3(0.27, 0.06, -0.11)]), 0.013, Color("8a6244"), WOOD, 5)
		for i in 6:
			k.bead(Vector3(-0.09 + 0.035 * i, 0.034, 0.018), 0.010, 0.012, Color("e2c49a"))
		for x in [-0.365, 0.385]:
			k.bead(Vector3(x, 0.022, 0), 0.022, 0.022, Color("e2c49a")), 70.0)


## A brass bell on a red cord, the size of a dog's neck.
static func dog_bell() -> Node3D:
	return node("dog_bell", func(k):
		k.hoop(Vector3(0, 0.0, -0.12), 0.125, 0.022, Color("b8433f"), Basis(R, 0.95), 18, k.BASE)
		k.lathe(Vector3(0, -0.125, -0.02), PackedVector2Array([Vector2(0.052, 0.0), Vector2(0.044, 0.010), Vector2(0.036, 0.045), Vector2(0.020, 0.066), Vector2(0.004, 0.070)]), Color("e6b14e"), 14, k.BRASS)
		k.bead(Vector3(0, -0.128, -0.02), 0.013, 0.015, k.IRON, k.BRASS), 70.0)


static func dog_sign() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("dog_sign", func(k):
		k.beam(Vector3(0, -0.4, 0), Vector3(0.02, 1.02, 0), 0.075, BEAM.darkened(0.1), WOOD)
		k.block(Vector3(0, 0.98, 0.05), Vector3(0.86, 0.46, 0.04), GREYED, Basis(F, 0.05), WOOD)
		k.block(Vector3(0, 0.98, 0.072), Vector3(0.80, 0.40, 0.006), PAPER.darkened(0.05), Basis(F, 0.05))
		for x in [-0.36, 0.36]:
			k.bead(Vector3(x, 0.98 + x * 0.05, 0.082), 0.014, 0.014, k.IRON, k.BRASS)
		for i in 5:                       # gnawed at one corner
			k.bead(Vector3(0.40 + 0.02 * sin(i * 2.0), 0.79 + 0.03 * i, 0.055), 0.022, 0.02, Color("e2c49a")), 90.0))
	var l := word(G.t("byways.unseen_dog.sign"), 0.105, INK, "title", 24.0)
	l.position = Vector3(0, 0.98, 0.080)
	l.rotation.z = 0.05
	n.add_child(l)
	return n


## The apothecary's outdoor table: jars, a mortar, a bowl put down to cool. One of its four legs has had some of the potion.
static func elixir_table() -> Node3D:
	return node("elixir_table", func(k):
		k.block(Vector3(0, 0.78, 0), Vector3(1.55, 0.06, 0.72), BEAM.lightened(0.06), Basis.IDENTITY, WOOD)
		k.block(Vector3(0, 0.71, 0), Vector3(1.42, 0.08, 0.60), BEAM.darkened(0.15), Basis.IDENTITY, WOOD)
		for q in [Vector2(-0.66, -0.27), Vector2(-0.66, 0.27), Vector2(0.66, -0.27)]:
			k.beam(Vector3(q.x, 0.70, q.y), Vector3(q.x * 1.04, 0.0, q.y * 1.06), 0.070, BEAM.darkened(0.2), WOOD)
		k.beam(Vector3(0.66, 0.70, 0.27), Vector3(0.667, 0.52, 0.275), 0.070, BEAM.darkened(0.2), WOOD)     # the fourth, as far as one can see it
		for i in 6:
			var p := Vector3(-0.62 + 0.20 * i, 0.81, -0.20 + 0.03 * sin(i * 2.0))
			var c: Color = [Color("7fb0a0"), Color("c98a5a"), Color("8d86b8"), Color("d8c06a"), Color("b8645c"), Color("9ab87a")][i]
			var h := 0.17 + 0.06 * absf(sin(i * 1.9))
			k.lathe(p, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.062, 0.0), Vector2(0.066, h * 0.7), Vector2(0.034, h), Vector2(0.036, h + 0.035), Vector2(0.004, h + 0.035)]), c, 12, k.BRASS)
			k.lathe(p + U * (h + 0.030), PackedVector2Array([Vector2(0.030, 0.0), Vector2(0.026, 0.040), Vector2(0.004, 0.044)]), Color("b98c5e"), 8, WOOD)
			k.block(p + Vector3(0, h * 0.36, 0.064), Vector3(0.062, 0.056, 0.004), PAPER)
		_bowl(k, Vector3(0.10, 0.81, 0.14), 1, false)
		k.lathe(Vector3(0.10, 0.862, 0.14), PackedVector2Array([Vector2(0.088, 0.0), Vector2(0.004, 0.001)]), Color("cfe2ea"), 14, k.BRASS)
		k.lathe(Vector3(0.52, 0.81, 0.10), PackedVector2Array([Vector2(0.07, 0.0), Vector2(0.05, 0.03), Vector2(0.11, 0.13), Vector2(0.12, 0.18), Vector2(0.10, 0.18), Vector2(0.06, 0.09), Vector2(0.004, 0.08)]), Color("b9b2a6"), 14)
		k.beam(Vector3(0.52, 0.90, 0.10), Vector3(0.64, 1.14, 0.06), 0.032, Color("d8d2c6"))
		for i in 7:                       # drying on a string along the front
			var p := Vector3(-0.60 + 0.20 * i, 0.735, 0.375)
			for j in 6:
				k.leaf(p, (-U + k.radial(j * 1.1) * 0.30).normalized() * (0.19 + 0.04 * sin(i + j)), 0.040, [Color("7f9a56"), Color("a8a45c"), Color("8e7fb4")][i % 3].lightened(0.08 * (j % 3)), k.radial(j * 1.1)), 90.0)


## Six years of what a dog has brought home: sticks, a glove, a hat, half a cartwheel, somebody's umbrella.
static func fetched_pile() -> Node3D:
	return node("fetched_pile", func(k):
		for i in 46:
			var a := i * 2.4
			var h := 0.62 * (1.0 - float(i) / 46.0)
			var r := 0.62 * (1.0 - h / 0.80)
			var p: Vector3 = k.radial(a) * r + U * (h + 0.03)
			var d: Vector3 = (k.radial(a + 1.4 + 0.5 * sin(i * 1.3)) + U * 0.22 * sin(i * 2.1)).normalized()
			var l := 0.26 + 0.16 * absf(sin(i * 1.7))
			k.beam(p - d * l, p + d * l, 0.022 + 0.016 * absf(sin(i * 2.9)), Color("7d5a40").lerp(Color("b99a72"), absf(sin(i * 1.1))), WOOD)
		for i in 7:                       # the half of a wheel
			var a := PI * (0.06 + 0.88 * i / 6.0)
			var b := PI * (0.06 + 0.88 * (i + 1) / 6.0)
			var c := Vector3(-0.62, 0.06, -0.10)
			if i < 6:
				k.beam(c + Vector3(cos(a) * 0.50, sin(a) * 0.50, 0), c + Vector3(cos(b) * 0.50, sin(b) * 0.50, 0), 0.055, BEAM.darkened(0.2), WOOD)
			k.beam(c, c + Vector3(cos(a) * 0.48, sin(a) * 0.48, 0), 0.030, BEAM, WOOD)
		k.lathe(Vector3(0.10, 0.70, 0.05), PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.13, 0.035), Vector2(0.115, 0.13), Vector2(0.05, 0.16), Vector2(0.004, 0.15)]), Color("d9bd7a"), 16, WOOD, Basis(F, 0.25))
		k.hoop(Vector3(0.095, 0.745, 0.05), 0.128, 0.03, Color("a8483f"), Basis(F, 0.25), 16, k.SILK)
		k.beam(Vector3(0.62, 0.02, 0.35), Vector3(0.36, 0.92, -0.05), 0.022, k.IRON, k.BRASS)      # the umbrella, shut for good
		k.lathe(Vector3(0.56, 0.24, 0.26), PackedVector2Array([Vector2(0.03, 0.0), Vector2(0.075, 0.22), Vector2(0.055, 0.45), Vector2(0.012, 0.58)]), Color("4d6a8a"), 9, k.SILK, k.axis_basis((Vector3(0.36, 0.92, -0.05) - Vector3(0.62, 0.02, 0.35)).normalized()))
		for i in 4:                       # a glove
			k.cord(PackedVector3Array([Vector3(-0.10, 0.52, 0.40), Vector3(-0.13 + 0.035 * i, 0.47, 0.47), Vector3(-0.15 + 0.045 * i, 0.40, 0.51)]), 0.018, Color("b8645c"), k.BASE, 6), 90.0)


## Where it sleeps: a flat cushion with a hollow in it.
static func dog_basket() -> Node3D:
	return node("dog_basket", func(k):
		k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.004, 0.02), Vector2(0.44, 0.0), Vector2(0.54, 0.14), Vector2(0.56, 0.24), Vector2(0.50, 0.25), Vector2(0.45, 0.13)]), Color("b98f5a"), 22, WOOD)
		for j in 3:
			k.hoop(U * (0.05 + 0.075 * j), 0.475 + 0.035 * j, 0.024, Color("8f6a40"), Basis.IDENTITY, 22, k.BASE)
		k.lathe(U * 0.02, PackedVector2Array([Vector2(0.46, 0.05), Vector2(0.45, 0.15), Vector2(0.36, 0.19), Vector2(0.20, 0.12), Vector2(0.004, 0.10)]), Color("6f8fae"), 20, k.SILK)
		for i in 9:                       # yellow hairs all over it
			var a := i * 2.4
			k.cord(PackedVector3Array([k.radial(a) * 0.12 * sqrt(i * 0.8) + U * 0.165, k.radial(a) * 0.12 * sqrt(i * 0.8) + U * 0.172 + k.radial(a + 1.0) * 0.05]), 0.003, Color("e8c069"), k.BASE, 3), 60.0)


# ---- the day's work --------------------------------------------------------------------------------------------------

## The board with the day's papers: two posts, planks, a little roof with a lantern hook, a flour hand in one corner.
static func day_board() -> Node3D:
	return node("day_board", func(k):
		for x: float in [-0.78, 0.78]:
			k.beam(Vector3(x, -0.4, 0), Vector3(x, 2.16, 0), 0.085, BEAM.darkened(0.12), WOOD)
			k.beam(Vector3(x, 1.86, 0), Vector3(x, 2.10, 0.26), 0.05, BEAM, WOOD)
		for i in 5:
			k.block(Vector3(0, 0.92 + i * 0.205, 0.02), Vector3(1.62, 0.192, 0.045), BEAM.lightened(0.10 + 0.05 * float(i % 2)), Basis(F, 0.006 * sin(i * 2.4)), WOOD)
		k.block(Vector3(0, 0.79, 0.05), Vector3(1.70, 0.055, 0.10), BEAM.darkened(0.2), Basis.IDENTITY, WOOD)
		for s: float in [-1.0, 1.0]:
			k.block(Vector3(0, 2.23, 0.17 * s), Vector3(1.98, 0.045, 0.44), Color("8a4b3a").lightened(0.06 * s), Basis(R, 0.46 * s), WOOD)
			for i in 7:
				k.block(Vector3(-0.84 + i * 0.28, 2.262, 0.17 * s), Vector3(0.20, 0.03, 0.46), Color("a45a44").darkened(0.05 * float(i % 3)), Basis(R, 0.46 * s), WOOD)
		k.beam(Vector3(-1.0, 2.33, 0), Vector3(1.0, 2.33, 0), 0.04, BEAM.darkened(0.25), WOOD)
		for i in 5:                       # half a hand in flour
			var a := -0.55 + i * 0.27
			k.bead(Vector3(0.62 + 0.058 * sin(a), 0.99 + 0.075 * cos(a), 0.047), 0.013, 0.004, Color("f4ecdc"))
		k.bead(Vector3(0.62, 0.985, 0.047), 0.038, 0.004, Color("f4ecdc"))
		for i in 4:                       # pins of the papers that are gone
			k.bead(Vector3(-0.6 + i * 0.37, 1.76 - 0.13 * float(i % 2), 0.050), 0.012, 0.010, k.IRON, k.BRASS), 90.0)


## One of its papers, pinned at the top, the lower edge a little up. arg: which one (its colour and its scribble).
static func day_paper(i := 0.0) -> Node3D:
	return node("day_paper_%d" % int(i), func(k):
		var tone: Color = [Color("f3e6c8"), Color("f7efe0"), Color("ead8b4"), Color("f0dfd0")][int(i) % 4]
		k.block(Vector3(0, -0.02, 0), Vector3(0.40, 0.27, 0.006), tone, Basis(R, -0.05))
		k.block(Vector3(0, -0.170, 0.012), Vector3(0.40, 0.04, 0.005), tone.darkened(0.05), Basis(R, -0.5))
		k.bead(Vector3(0, 0.095, 0.012), 0.017, 0.012, Color("b8433f"))
		for j in 4:
			var w := 0.30 - 0.05 * float((j + int(i)) % 3)
			k.block(Vector3(-0.17 + w * 0.5, 0.055 - j * 0.042, 0.0055 - j * 0.002), Vector3(w, 0.009, 0.004), INK.lightened(0.15), Basis(R, -0.05)), 60.0)
