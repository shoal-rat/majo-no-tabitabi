extends "res://systems/regions/place.gd"
## 盐橇场, where the salt-makers' sledges used to be unloaded, in the White Combs (docs/systems/regions.md): the three courses
## of the sand sledges end here, on a dune over the sea, under a gate of poles with a bell. Salt stands about in white cones
## as on the pans it comes from, old sledges lean against each other, and a bench looks at the comb.

const F := Forms
const U_ := Vector3.UP
const Sail := preload("res://systems/regions/sand_sail.gd")
const GATE := Vector2(905, 908)
const LOOKS := -0.30                                          # the gate's yaw: across the way the sledges come
const HUES := [Color("d9574a"), Color("e9b13c"), Color("3f8fb8")]

var _canvas: ShaderMaterial
var _bell: Node3D
var _swing := 0.0
var _push := 0.0


func make_materials() -> void:
	_canvas = ShaderMaterial.new()
	_canvas.shader = load("res://render/sand_sail.gdshader")
	_canvas.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))


func far() -> void:
	var k := part("gate", {"to": 700.0})
	k.rng.seed = 3
	var way := Basis(U_, PI * 0.5 + LOOKS)                        # +x along the course
	var side := Vector3(sin(LOOKS), 0, cos(LOOKS))
	# four tall poles with a beam, ribbons from it
	for s: float in [-1.0, 1.0]:
		var foot := on_ground(GATE.x + side.x * 6.4 * s, GATE.y + side.z * 6.4 * s, -0.7)
		var head := Vector3(GATE.x, 0, GATE.y) + side * 5.9 * s
		head.y = ground(GATE.x, GATE.y) + 7.6
		k.limb(foot, foot.lerp(head, 0.5) + side * 0.10 * s, head, 0.16, 0.10, 8, F.DRIFT.darkened(0.08))
		var stay := on_ground(foot.x + way.z.x * 0.0 + side.x * 2.6 * s, foot.z + side.z * 2.6 * s, 0.0)
		k.cord(PackedVector3Array([head - U_ * 0.6, stay]), 0.03, F.ROPE_PALE, 0, 4)
		k.bead(head + U_ * 0.35, 0.20, 0.34, Color("dfa855"), 4)
	var c := Vector3(GATE.x, ground(GATE.x, GATE.y) + 7.1, GATE.y)
	k.beam(c - side * 6.7, c + side * 6.7, 0.24, F.DRIFT, F.WOOD, 0.20)
	k.beam(c - side * 6.1 - U_ * 0.9, c + side * 6.1 - U_ * 0.9, 0.13, F.DRIFT.darkened(0.1), F.WOOD, 0.12)
	var saltk := part("salt", {"to": 700.0})
	saltk.rng.seed = 9
	for q in [[921.0, 893.5, 2.3], [925.4, 896.6, 1.9], [919.6, 888.6, 1.7], [924.2, 890.2, 2.0], [929.0, 892.4, 1.5], [923.0, 884.8, 1.35]]:
		_salt(saltk, q[0], q[1], q[2])


## A cone of raked salt: not quite round, a little slid on one side, a few lumps at its foot.
func _salt(k, x: float, z: float, r: float) -> void:
	var foot := on_ground(x, z, -0.25)
	var n := 14
	var high := r * 1.02
	var rings: Array = []
	for j in 6:
		var t := j / 5.0
		var ring := PackedVector3Array()
		for i in n:
			var a := TAU * i / n
			var e := r * (1.0 - pow(t, 1.12)) * (1.0 + 0.07 * sin(a * 3.0 + x) + 0.05 * sin(a * 7.0 + z + t * 4.0))
			ring.append(foot + Vector3(sin(a) * e, 0.25 * (1.0 - t) + high * t, cos(a) * e))
		rings.append(ring)
	for j in 5:
		for i in n:
			var i2 := (i + 1) % n
			var white := Color("f8f4ef").lerp(Color("e6e4ee"), 0.35 + k.jitter(-0.3, 0.3))
			if j == 4:
				F.tri(k, rings[4][i], rings[4][i2], rings[5][0], white)
			else:
				k.face(rings[j][i], rings[j][i2], rings[j + 1][i2], rings[j + 1][i], white)
	for i in 7:
		var a: float = k.rng.randf() * TAU
		var p := on_ground(x + sin(a) * r * 1.12, z + cos(a) * r * 1.12, 0.02)
		k.bead(p, 0.06 + 0.09 * k.rng.randf(), 0.10, Color("f3f0ee"))


func near() -> void:
	var k := part("yard", {"to": 320.0})
	k.rng.seed = 14
	# sledges that have done their work: two against each other, one with its load
	for q in [[914.6, 896.0, 0.5, 0.0], [916.0, 899.6, 0.95, 0.0], [912.4, 918.6, 2.2, 0.0]]:
		var b := lying(normal_at(q[0], q[1]), q[2])
		Sail.sledge(k, Transform3D(b, on_ground(q[0], q[1], 0.0)), false)
		solid_box(Transform3D(b, on_ground(q[0], q[1], 0.25)), Vector3(1.0, 0.5, 3.1))
	for i in 5:                                                    # sacks of salt on the first
		F.sack(k, on_ground(914.6 + 0.3 * sin(i * 2.1), 896.0 - 0.8 + 0.42 * i, 0.62 + 0.22 * (i % 2)), Vector3(0.28, 0.17, 0.22), Basis(U_, i * 1.7), Color("e6d7b6"), 60 + i)
	# rakes and a shovel in the sand, a barrel of brine, baskets
	for i in 3:
		var p := on_ground(918.4 + 0.5 * i, 902.4 + 0.35 * i, -0.1)
		k.limb(p, p + Vector3(0.12, 0.9, 0.05), p + Vector3(0.24 + 0.05 * i, 1.75, 0.10), 0.022, 0.018, 5, F.PALE_WOOD)
		k.beam(p + Vector3(0.0, 1.75, 0.10), p + Vector3(0.52, 1.72, 0.12), 0.05, F.OAK, F.WOOD, 0.05)
	F.basket(k, on_ground(920.4, 900.6), 0.3, 1.1)
	F.basket(k, on_ground(921.5, 901.2), 1.4, 0.9)
	var seat := on_ground(903.5, 921.5)
	F.bench(k, seat, 0.35 + PI, 2.0, Color("3f8fb8"))                 # looks west by south: at the comb
	for i in 3:                                                    # a post with the three courses' rings
		k.hoop(on_ground(909.6, 916.8, 1.9 + 0.24 * i), 0.10, 0.04, HUES[i], Basis(), 10, 0)
	var post := on_ground(909.6, 916.8, -0.5)
	k.limb(post, post + U_ * 1.6, post + U_ * 3.1, 0.08, 0.055, 8, F.DRIFT)
	F.path_lamp(k, on_ground(901.6, 919.0), 1.1)
	var side := Vector3(sin(LOOKS), 0, cos(LOOKS))
	for s: float in [-1.0, 1.0]:
		var foot := on_ground(GATE.x + side.x * 6.4 * s, GATE.y + side.z * 6.4 * s, -0.5)
		solid_cylinder(foot, 0.22, 7.5)
	for q in [[921.0, 893.5, 2.3], [925.4, 896.6, 1.9], [919.6, 888.6, 1.7], [924.2, 890.2, 2.0], [929.0, 892.4, 1.5], [923.0, 884.8, 1.35]]:
		solid_cylinder(on_ground(q[0], q[1], -0.4), float(q[2]) * 0.62, float(q[2]) * 0.9)
	# ribbons along the gate's beam
	var rows: Array = []
	for i in 23:
		rows.append(Vector3(GATE.x, ground(GATE.x, GATE.y) + 7.0, GATE.y) + side * (-5.6 + 0.51 * i))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = _ribbon()
	mm.instance_count = rows.size()
	for i in rows.size():
		mm.set_instance_transform(i, Transform3D(Basis(), rows[i]))
		mm.set_instance_custom_data(i, Color(fmod(i * 0.37, 1.0), 1.5 + 0.5 * sin(i * 1.9), 0, 0))
		mm.set_instance_color(i, HUES[i % 3] if i % 2 else Color("f6ecd6"))
	_parts.append(["ribbons", mm, {"finish": _canvas, "to": 420.0, "shadow": false, "margin": 3.0}])


static func _ribbon() -> ArrayMesh:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var tri := PackedInt32Array()
	for i in 13:
		for e: float in [0.0, 1.0]:
			p.append(Vector3(0, (e - 0.5) * 0.15, i / 12.0))
			n.append(Vector3.RIGHT)
			uv.append(Vector2(i / 12.0 + 2.0, e))
	for i in 12:
		var a := i * 2
		tri.append_array(PackedInt32Array([a, a + 2, a + 3, a, a + 3, a + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = tri
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func wake() -> void:
	_bell = Node3D.new()
	near_root.add_child(_bell)
	_bell.position = Vector3(GATE.x, ground(GATE.x, GATE.y) + 6.15, GATE.y)
	_bell.rotation.y = LOOKS
	var k := Kit.new()
	k.cord(PackedVector3Array([Vector3.ZERO, Vector3(0, -0.4, 0)]), 0.02, F.ROPE_PALE, 0, 5)
	k.lathe(Vector3(0, -1.0, 0), PackedVector2Array([Vector2(0.30, 0.0), Vector2(0.34, 0.0), Vector2(0.27, 0.10), Vector2(0.21, 0.36), Vector2(0.17, 0.54), Vector2(0.0, 0.62)]), Color("c8923f"), 14, 4)
	k.bead(Vector3(0, -1.03, 0), 0.055, 0.12, F.IRON, 4)
	var m := MeshInstance3D.new()
	m.mesh = k.build()
	m.material_override = paint()
	_bell.add_child(m)
	hotspot(on_ground(909.6, 916.8, 1.4), 2.0, "regions.salt_sledges.read", _times)
	guests("gulls", PackedVector2Array([Vector2(900, 940), Vector2(925, 930)]), 5.0, 19.0)
	guests("songbirds", PackedVector2Array([Vector2(921, 902)]), 6.0, 17.0)


func sleep() -> void:
	_bell = null


## The best times of the three courses, from the region's own book.
func _times() -> void:
	var combs = sys.place("white_combs")
	var st: Dictionary = combs.state() if combs else {}
	var out := {}
	var some := false
	for c in ["high", "mid", "low"]:
		var best := float(st.get("best_" + c, 0.0))
		some = some or best > 0.0
		out[c] = "%.1f" % best if best > 0.0 else "—"
	say("times" if some else "empty", out, 6.0)


## A sledge has come in.
func ring() -> void:
	_push = 1.0
	sound("bell_small", Vector3(GATE.x, ground(GATE.x, GATE.y) + 5.4, GATE.y), 0.75, 1.1)


func tick(dt: float, _her: Vector3) -> void:
	_push = maxf(0.0, _push - dt * 0.2)
	_swing += dt * 5.1
	if _bell:
		_bell.rotation.x = sin(_swing) * 0.75 * _push * _push + 0.04 * sin(_swing * 0.27)
