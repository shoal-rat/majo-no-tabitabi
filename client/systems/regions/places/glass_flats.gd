extends "res://systems/regions/place.gd"
## 镜滩, the Glass Flats: salt flats behind a low scarp, a hand of water on level sand between lawns of crimson glasswort
## (docs/systems/regions.md). In the middle stands the Tree Below: bare silver wood over the water, and in the water the
## same tree in full leaf. At night some stars lie down in three of the pans. Whoever walks from one to the next, every line
## once and in one stroke, wakes a constellation: it goes back up into the sky and a third of the lamps in the tree below
## take fire. After the third the tree above wears leaves of light every night.
## Learnt from the red beach of Panjin, the salt pans and heaps of Uyuni, the tide mirrors of Fukutsu, the lamp posts of
## the sea-bed road at Nagabeta, and the pine islets of Matsushima.

const F := Forms
const Silver := preload("res://systems/regions/silver_tree.gd")
const Walk := preload("res://systems/regions/star_walk.gd")
const Mirror := preload("res://systems/water/mirror.gd")
const Crowns := preload("res://systems/world/tree_kit.gd")
const U_ := Vector3.UP
const TREE := Vector2(-2060, 372)
const PANS := [Vector3(-2132, 262, 0.35), Vector3(-1868, 170, 2.75), Vector3(-1984, 450, -0.55)]     # where a figure lies, and how it is turned
const REACH := [27.0, 32.0, 42.0]              # m: she is in it …
const LEFT := 13.0                             # … until she is so much further out
const SKIES := [Vector3(-2830, 560, 130), Vector3(-2900, 760, 520), Vector3(-2640, 830, 900)]        # where each belongs
const RISEN := 5.6                             # how much larger it is up there
const DUSK := 18.4
const DAWN := 5.6
const STEP_ON := 1.9                           # m
const NOTES := [0.75, 0.84, 0.945, 1.125, 1.26, 1.5, 1.68, 1.89, 2.25, 2.52, 3.0, 3.36, 3.78]
const LAMPS := 150

const HUT := Vector2(-2180, 200)
const HUT_YAW := 0.61
const DECK := 1.74
const BOATS := Vector2(-2000, 560)
const SALT := Vector2(-1838, 428)
# the boards from the foot of the scarp past the islet to the tree
const WAY := [[-1757, 320], [-1775, 327], [-1800, 337], [-1826, 348], [-1852, 360], [-1874, 377], [-1893, 389], [-1920, 393], [-1950, 389], [-1978, 386], [-2004, 387], [-2017, 383]]
const SPUR := [[-1893, 389], [-1896, 381], [-1899, 373]]                 # to the stair up the islet
# lamp posts standing in the water, on from the boards round the tree to the hut
const POSTS := [[-2019, 372], [-2017, 354], [-2025, 337], [-2040, 324], [-2057, 314], [-2074, 305], [-2089, 294], [-2099, 279], [-2102, 262], [-2106, 245], [-2117, 231], [-2132, 221], [-2147, 213], [-2162, 208]]
const SILVER_DRIFT := Color("a9a29a")
const SALTY := Color("f4f1ee")
const SAMPHIRE := Color("b8434e")

var bark: ShaderMaterial
var leaf: ShaderMaterial                       # the leaves in the water
var light: ShaderMaterial                      # the leaves of light
var lamps: ShaderMaterial
var stars: Array[ShaderMaterial] = []          # a figure on the water …
var high: Array[ShaderMaterial] = []           # … and in the sky
var walk := Walk.new()
var boards := PackedVector3Array()
var _spur := PackedVector3Array()
var _twin: MeshInstance3D
var _leaves: Node3D
var _figures: Array[Node3D] = [null, null, null]
var _skies: Array[Node3D] = [null, null, null]
var _thread: MeshInstance3D
var _on := -1                                  # the figure she is in
var _under := -1                               # the star she stands on
var _undo := PackedInt32Array()                # lines that still have to be let go
var _pause := 0.0
var _fails := PackedInt32Array([0, 0, 0])
var _hint := 0.0
var _show := 0.0
var _flash := 0.0
var _lift := -1                                # the figure on its way up
var _lift_t := 0.0
var _lit := 0.0
var _open := 0.0
var _night := -1.0
var _wait := -1.0
var _mounted := 0.0


func make_materials() -> void:
	var noise := load("res://render/tex/noise4.png")
	bark = _new("silver_bark", noise)
	leaf = _new("mirror_leaf", noise)
	light = _new("mirror_leaf", noise)
	for m: ShaderMaterial in [leaf, light]:
		m.set_shader_parameter("atlas", Crowns.atlas())
		m.set_shader_parameter("heart", _tree_at() + Silver.HEART)
	light.set_shader_parameter("shine", 1.0)
	light.set_shader_parameter("open", 0.0)
	lamps = _new("star_thread", noise)
	lamps.set_shader_parameter("lamps", 1.0)
	lamps.set_shader_parameter("show", 1.0)
	for i in 3:
		stars.append(_new("star_thread", noise))
		var m := _new("star_thread", noise)
		m.set_shader_parameter("whole", 1.0)
		m.set_shader_parameter("even", 0.0)
		m.set_shader_parameter("size", 3.4)
		m.set_shader_parameter("width", 0.9)
		high.append(m)


func _new(shader: String, noise: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://render/%s.gdshader" % shader)
	m.set_shader_parameter("look_noise", noise)
	return m


# ---- the tree --------------------------------------------------------------------------------------------------------
func _grown():
	var t = Silver.new()
	t.grow(19, 150 if low else 230)
	return t


func _tree_at() -> Vector3:
	return on_ground(TREE.x, TREE.y)


func far() -> void:
	var t = _grown()
	var at := _tree_at()
	var arrays: Array = t.arrays()
	var p: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in p.size():
		p[i] += at
	arrays[Mesh.ARRAY_VERTEX] = p
	surface("tree", arrays, {"finish": bark})
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = Silver.spray(5, 5 if low else 6)
	mm.instance_count = t.sprays.size()
	var where := PackedVector3Array()
	for i in t.sprays.size():
		var xf: Transform3D = t.sprays[i]
		xf.origin += at
		mm.set_instance_transform(i, xf)
		mm.set_instance_custom_data(i, Color(dice.randf(), 0, 0, 0))
		where.append(xf.origin)
	_parts.append(["leaves below", mm, {"finish": leaf, "shadow": false, "margin": 1.0}])
	_parts.append(["leaves of light", mm, {"finish": light, "shadow": false, "margin": 1.0}])
	# lamps hang under the sprays, the lowest first in the list and lit in no order
	var card := _card()
	var lm := MultiMesh.new()
	lm.transform_format = MultiMesh.TRANSFORM_3D
	lm.use_custom_data = true
	lm.mesh = card
	lm.instance_count = LAMPS
	for i in LAMPS:
		var q := where[(i * 53) % where.size()]
		q += Vector3(dice.randf_range(-1.6, 1.6), -1.6 - dice.randf() * 1.2, dice.randf_range(-1.6, 1.6))
		lm.set_instance_transform(i, Transform3D(Basis(), q))
		lm.set_instance_custom_data(i, Color((i + 0.5) / LAMPS, dice.randf(), dice.randf_range(1.5, 2.5), 0))
	_parts.append(["lamps below", lm, {"finish": lamps, "shadow": false, "margin": 3.0}])


static func _card() -> ArrayMesh:
	return _mesh_of([[Vector3.ZERO, 0.0, 0.5]], [])


## Stars [place, number, a number of its own] and threads [from, to, number] in one mesh (render/star_thread.gdshader).
static func _mesh_of(dots: Array, ways: Array, loose := false) -> ArrayMesh:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var tri := PackedInt32Array()
	for d: Array in dots:
		var o := p.size()
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			p.append(d[0])
			n.append(Vector3.UP)
			c.append(Color(d[2], 0, 0, 1))
			uv.append(q)
			uv2.append(Vector2(0.0, d[1]))
		tri.append_array(PackedInt32Array([o, o + 1, o + 2, o, o + 2, o + 3]))
	for w: Array in ways:
		var a: Vector3 = w[0]
		var b: Vector3 = w[1]
		var long := a.distance_to(b)
		var rows := maxi(1, int(long / 3.0))
		var o := p.size()
		for r in rows + 1:
			for s in [-1.0, 1.0]:
				p.append(a.lerp(b, float(r) / rows))
				n.append((b - a).normalized())
				c.append(Color(fposmod(w[2] * 0.37, 1.0), 0, 0, 1))
				uv.append(Vector2(s, long * r / rows))
				uv2.append(Vector2(2.0 if loose else 1.0, w[2]))
			if r < rows:
				var q := o + r * 2
				tri.append_array(PackedInt32Array([q, q + 1, q + 2, q + 1, q + 3, q + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = tri
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## A figure flat on the ground of its own node: x to the right, -z away from the reader.
static func figure_mesh(i: int) -> ArrayMesh:
	var f: Dictionary = Walk.FIGURES[i]
	var at := []
	for q: Array in f.stars:
		at.append(Vector3(q[0], 0.0, -float(q[1])))
	var dots := []
	for s in at.size():
		dots.append([at[s], float(s), fposmod(s * 0.618 + i * 0.27, 1.0)])
	var ways := []
	for l in f.lines.size():
		ways.append([at[f.lines[l][0]], at[f.lines[l][1]], float(l)])
	return _mesh_of(dots, ways)


func water_at(i: int) -> Transform3D:
	return Transform3D(Basis(U_, PANS[i].z), Vector3(PANS[i].x, 0.05, PANS[i].y))


## Up there it faces the flats, its far side up.
func sky_at(i: int) -> Transform3D:
	var o: Vector3 = SKIES[i]
	var to := (Vector3(TREE.x, 40, TREE.y) - o).normalized()
	var x := U_.cross(to).normalized()
	return Transform3D(Basis(x, to, x.cross(to)).scaled(Vector3.ONE * RISEN), o)


func star_at(i: int, s: int) -> Vector3:
	var q: Array = Walk.FIGURES[i].stars[s]
	return water_at(i) * Vector3(q[0], 0.0, -float(q[1]))


# ---- what stands on the flats ----------------------------------------------------------------------------------------
static func _smooth(line: Array, step: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q: Array in line:
		p.append(Vector2(q[0], q[1]))
	for turn in 2:
		var r := PackedVector2Array([p[0]])
		for i in p.size() - 1:
			r.append(p[i].lerp(p[i + 1], 0.25))
			r.append(p[i].lerp(p[i + 1], 0.75))
		r.append(p[-1])
		p = r
	var out := PackedVector2Array([p[0]])
	var left := step
	for i in p.size() - 1:
		var a := p[i]
		var long := a.distance_to(p[i + 1])
		var at := left
		while at < long:
			out.append(a.lerp(p[i + 1], at / long))
			at += step
		left = at - long
	if out[-1].distance_to(p[-1]) < step * 0.4:
		out[-1] = p[-1]
	else:
		out.append(p[-1])
	return out


## The boards lie a hand over the water, and over the lawns where these are higher.
func _laid(line: Array) -> PackedVector3Array:
	var way := PackedVector3Array()
	for q in _smooth(line, 3.8):
		way.append(Vector3(q.x, maxf(0.36, maxf(ground(q.x, q.y), maxf(ground(q.x + 0.8, q.y), ground(q.x - 0.8, q.y))) + 0.16), q.y))
	for turn in 3:                                    # no step where it goes from one to the other
		for i in range(1, way.size() - 1):
			way[i].y = maxf(way[i].y, (way[i - 1].y + way[i + 1].y) * 0.5)
	return way


func near() -> void:
	boards = _laid(WAY)
	_spur = _laid(SPUR)
	var k := part("boards", {"to": 340.0})
	for way: PackedVector3Array in [boards, _spur]:
		for q: Array in F.walkway(k, way, 1.35, false, 1.1):
			solid_box(q[0], q[1])
	# a round of planks where they end, before the tree
	var e := boards[-1]
	for i in 9:
		var x := (i - 4) * 0.42
		k.block(e + Vector3(x, 0.02, 0), Vector3(0.40, 0.05, sqrt(maxf(0.1, 4.1 - x * x)) * 2.0), F.DRIFT.darkened(k.jitter(0.0, 0.2)), Basis(), F.WOOD)
	solid_cylinder(e - U_ * 0.35, 1.95, 0.40)
	_posts(part("posts", {"to": 520.0}))
	_hut(part("hut", {"to": 420.0}))
	_salt(part("salt", {"to": 300.0}))
	_boats(part("boats", {"to": 260.0}))
	var t = _grown()
	var at := _tree_at()
	var hull: PackedVector3Array = t.hull
	for i in hull.size():
		hull[i] += at
	solid_faces(hull)


## Lamp posts beside the boards and on through the water, a cable from one to the next.
func _posts(k) -> void:
	var feet := PackedVector2Array()
	for i in range(4, boards.size() - 1, 5):
		var d := (boards[i + 1] - boards[i]).normalized()
		feet.append(Vector2(boards[i].x + d.z * 1.7, boards[i].z - d.x * 1.7))
	for q: Array in POSTS:
		feet.append(Vector2(q[0], q[1]))
	var last := Vector3.INF
	for i in feet.size():
		var p := on_ground(feet[i].x, feet[i].y, -0.7)
		var on := (feet[mini(i + 1, feet.size() - 1)] - feet[maxi(i - 1, 0)]).normalized()
		var side := Vector3(on.y, 0, -on.x)
		var lean: Vector3 = side * k.jitter(-0.20, 0.20) + Vector3(on.x, 0, on.y) * k.jitter(-0.22, 0.22)
		var top: Vector3 = p + U_ * (4.9 + k.jitter(-0.15, 0.25)) + lean
		k.limb(p, p.lerp(top, 0.5) + lean * 0.12, top, 0.105, 0.075, 7, SILVER_DRIFT.darkened(k.jitter(0.12, 0.32)))
		var arm: Vector3 = top - U_ * 0.30
		k.beam(arm + side * 0.22, arm - side * 0.86, 0.075, SILVER_DRIFT.darkened(0.3), F.WOOD, 0.075)
		k.beam(arm - U_ * 0.42, arm - side * 0.50, 0.05, SILVER_DRIFT.darkened(0.35), F.WOOD, 0.05)
		k.lamp(arm - side * 0.74 - U_ * 0.42, 1.25)
		k.cord(PackedVector3Array([arm - side * 0.74, arm - side * 0.74 - U_ * 0.10]), 0.012, F.IRON, 0, 4)
		if last != Vector3.INF:
			k.swag(last, top + side * 0.05, 0.62, 0.016, F.IRON)
		last = top + side * 0.05
		solid_cylinder(p, 0.13, 4.9)


func hut_at() -> Transform3D:
	return Transform3D(F.basis(HUT_YAW), Vector3(HUT.x, DECK, HUT.y))


## The star-picker's hut: a deck on piles, a room with a thatch, glasswort drying, a bench towards the tree.
func _hut(k) -> void:
	var xf := hut_at()
	var b := xf.basis
	for i in 26:
		k.block(xf * Vector3(k.jitter(-0.05, 0.05), -0.03, -3.75 + i * 0.30), Vector3(9.0 + k.jitter(-0.10, 0.18), 0.055, 0.275), F.DRIFT.darkened(k.jitter(0.0, 0.2)), b.rotated(U_, k.jitter(-0.008, 0.008)), F.WOOD)
	for x in [-3.9, -1.3, 1.3, 3.9]:
		k.beam(xf * Vector3(x, -0.17, -3.9), xf * Vector3(x, -0.17, 3.9), 0.18, F.OAK, F.WOOD)
		for z in [-3.5, 0.0, 3.5]:
			var q := xf * Vector3(x, 0, z)
			k.beam(Vector3(q.x, ground(q.x, q.z) - 0.8, q.z), q - U_ * 0.10, 0.22, F.DRIFT.darkened(0.3), F.WOOD, 0.22)
	solid_box(xf * Transform3D(Basis(), Vector3(0, -0.13, 0)), Vector3(9.0, 0.26, 7.8))
	var at := xf * Vector3(-1.3, -0.30, -1.6)
	for q: Array in F.hut(k, at, HUT_YAW, Vector3(5.2, 2.35, 3.6), F.THATCH, false, 0.02):
		solid_box(q[0], q[1])
	k.block(at + U_ * 0.14, Vector3(6.0, 0.36, 4.4), F.OAK, b, F.WOOD)                                    # a sill of oak: no stone out here
	# steps down to the lawn
	var foot := ground((xf * Vector3(-3.1, 0, 5.4)).x, (xf * Vector3(-3.1, 0, 5.4)).z)
	var down := DECK - foot
	var many := maxi(3, ceili(down / 0.19))
	for i in many:
		k.block(xf * Vector3(-3.1, -down * (i + 1.0) / (many + 1.0), 3.98 + i * 0.31), Vector3(1.35, 0.06, 0.32), F.DRIFT.darkened(k.jitter(0.0, 0.2)), b, F.WOOD)
	for s in [-0.62, 0.62]:
		k.beam(xf * Vector3(-3.1 + s, -0.16, 3.8), xf * Vector3(-3.1 + s, -down - 0.1, 3.98 + many * 0.31), 0.15, F.OAK, F.WOOD)
	var run := many * 0.31 + 0.1
	solid_box(xf * Transform3D(Basis(Vector3.RIGHT, atan2(down, run)), Vector3(-3.1, -down * 0.5 - 0.06, 3.9 + run * 0.5)), Vector3(1.4, 0.14, Vector2(down, run).length() + 0.1))
	# a rail along the other half of the front, a lamp on its end
	for x in [-2.2, -0.2, 1.4, 3.0, 4.35]:
		k.beam(xf * Vector3(x, 0, 3.75), xf * Vector3(x, 0.92, 3.75), 0.10, F.OAK, F.WOOD, 0.10)
	k.beam(xf * Vector3(-2.3, 0.94, 3.75), xf * Vector3(4.45, 0.94, 3.75), 0.07, F.DRIFT, F.WOOD, 0.13)
	k.beam(xf * Vector3(-2.2, 0.50, 3.75), xf * Vector3(4.35, 0.50, 3.75), 0.05, F.DRIFT.darkened(0.1), F.WOOD, 0.05)
	solid_box(xf * Transform3D(Basis(), Vector3(1.08, 0.5, 3.75)), Vector3(6.7, 1.0, 0.14))
	k.beam(xf * Vector3(4.35, 0.9, 3.75), xf * Vector3(4.35, 2.35, 3.75), 0.10, F.OAK, F.WOOD, 0.10)
	k.beam(xf * Vector3(4.40, 2.28, 3.75), xf * Vector3(3.75, 2.28, 3.75), 0.06, F.OAK, F.WOOD, 0.06)
	k.lamp(xf * Vector3(3.85, 1.98, 3.75), 0.95)
	# the bench, its back to the wall
	for q: Array in F.bench(k, xf * Vector3(0.9, 0, 0.95), HUT_YAW, 1.9, F.INDIGO):
		solid_box(q[0], q[1])
	# the night's log on its nail, between the door and the window
	var log_ := xf * Vector3(-1.34, 1.42, 0.36)
	k.block(log_, Vector3(0.34, 0.46, 0.05), Color("5c6f9a"), b)
	k.block(log_ + b * Vector3(0.0, -0.01, 0.032), Vector3(0.29, 0.40, 0.012), Color("f3ead2"), b)
	k.cord(PackedVector3Array([log_ + b * Vector3(-0.12, 0.23, 0.0), log_ + b * Vector3(0.0, 0.40, -0.02), log_ + b * Vector3(0.12, 0.23, 0.0)]), 0.010, F.ROPE_PALE, 0, 4)
	# a spyglass on three legs
	var eye := xf * Vector3(3.2, 1.25, 2.3)
	var way := (Vector3(TREE.x, 60, TREE.y) - eye).normalized()
	for i in 3:
		var d: Vector3 = k.radial(i * TAU / 3.0 + 0.4)
		k.beam(eye - U_ * 0.06, eye + d * 0.46 - U_ * 1.24, 0.045, F.OAK, F.WOOD, 0.045)
	k.cord(PackedVector3Array([eye - way * 0.55, eye + way * 0.20]), 0.050, F.BRASS_KNOB, k.BRASS, 10)
	k.cord(PackedVector3Array([eye + way * 0.15, eye + way * 0.85]), 0.070, F.INDIGO.darkened(0.2), 0, 10)
	k.cord(PackedVector3Array([eye + way * 0.80, eye + way * 0.90]), 0.082, F.BRASS_KNOB, k.BRASS, 10)
	solid_cylinder(xf * Vector3(3.2, 0, 2.3), 0.32, 1.3)
	# glasswort hung up to dry, baskets of it, salt in sacks
	for s in [-1.0, 1.0]:
		k.beam(xf * Vector3(3.55, 0, -1.9 + s * 1.35), xf * Vector3(3.55, 2.1, -1.9 + s * 1.35), 0.10, F.OAK, F.WOOD, 0.10)
	for y in [1.1, 1.6, 2.05]:
		k.beam(xf * Vector3(3.55, y, -3.4), xf * Vector3(3.55, y, -0.4), 0.05, F.DRIFT, F.WOOD, 0.05)
		for i in 7:
			var from := xf * Vector3(3.55, y - 0.03, -3.1 + i * 0.40 + k.jitter(-0.05, 0.05))
			for q in 4:
				k.leaf(from, b * Vector3(k.jitter(-0.10, 0.10), k.jitter(-0.44, -0.30), k.jitter(-0.12, 0.12)), 0.045, SAMPHIRE.lerp(Color("d9877a"), k.jitter(0.0, 0.7)))
	solid_box(xf * Transform3D(Basis(), Vector3(3.55, 1.05, -1.9)), Vector3(0.24, 2.1, 2.9))
	for q: Array in [[2.4, -3.1, 1.15], [2.95, -0.1, 1.0], [2.35, -2.4, 0.9]]:
		F.basket(k, xf * Vector3(q[0], 0, q[1]), 0.4 + q[2], q[2])
		for i in 9:
			var a := i * 2.39996
			k.leaf(xf * Vector3(q[0] + cos(a) * 0.10, 0.22, q[1] + sin(a) * 0.10), Vector3(cos(a) * 0.16, 0.26, sin(a) * 0.16), 0.05, SAMPHIRE.lerp(Color("e09a86"), k.jitter(0.0, 0.6)))
	for i in 3:
		F.sack(k, xf * Vector3([-3.75, -4.0, -3.85][i], [0.30, 0.30, 0.78][i], [0.7, 1.5, 1.1][i]), Vector3(0.34, 0.30, 0.42), b.rotated(U_, i * 0.6), Color("e6dcc4"), 11 + i)
	solid_box(xf * Transform3D(Basis(), Vector3(-3.85, 0.4, 1.1)), Vector3(0.9, 0.8, 1.5))


## Salt raked up in rows to drain, white over their own white pictures.
func _salt(k) -> void:
	var b := F.basis(0.32)
	for i in 5:
		for j in 5:
			if (i * 7 + j * 3) % 11 == 5:                # some have been fetched already
				continue
			var p := on_ground(SALT.x + (b * Vector3((i - 2) * 7.6 + k.jitter(-0.6, 0.6), 0, (j - 2) * 7.2 + k.jitter(-0.6, 0.6))).x, SALT.y + (b * Vector3((i - 2) * 7.6, 0, (j - 2) * 7.2 + k.jitter(-0.6, 0.6))).z)
			var s: float = k.jitter(0.85, 1.2)
			k.lathe(p, PackedVector2Array([Vector2(1.62, -0.2) * s, Vector2(1.48, 0.16) * s, Vector2(1.02, 0.60) * s, Vector2(0.52, 1.04) * s, Vector2(0.16, 1.30) * s, Vector2(0.004, 1.36) * s]), SALTY.darkened(k.jitter(0.0, 0.05)), 13, 0, F.basis(k.jitter(0.0, TAU)))
			solid_cylinder(p - U_ * 0.2, 1.05 * s, 0.95 * s)
	var r := SALT + Vector2(-7, 4)
	var g := on_ground(r.x, r.y)
	var head := g + Vector3(1.5, 1.05, 0.3)
	k.beam(g + Vector3(-0.9, 0.0, 0.0), head, 0.055, F.PALE_WOOD, F.WOOD, 0.055)                         # a rake left leaning
	k.beam(head - Vector3(0.1, 0, 0.55), head + Vector3(-0.1, 0, 0.55), 0.10, F.OAK, F.WOOD, 0.05)


## Two boats the last great tide has left behind.
func _boats(k) -> void:
	var p := on_ground(BOATS.x, BOATS.y)
	F.skiff(k, p - U_ * 0.14, F.basis(0.9) * Basis(Vector3(0, 0, 1), 0.34), 6.0, 1.9, Color("dfe6e4"), Color("3f6f8f"))
	solid_box(Transform3D(F.basis(0.9) * Basis(Vector3(0, 0, 1), 0.34), p + U_ * 0.26), Vector3(1.5, 0.8, 5.2))
	var q := on_ground(BOATS.x + 9.0, BOATS.y + 6.0)
	F.skiff(k, q + U_ * 0.84, F.basis(-0.4) * Basis(Vector3(0, 0, 1), PI - 0.10), 5.2, 1.75, Color("c9584c"), F.CREAM)
	solid_box(Transform3D(F.basis(-0.4), q + U_ * 0.32), Vector3(1.6, 0.95, 4.7))
	var line := PackedVector3Array()
	for i in 14:
		var t := i / 13.0
		var x := p.x + 2.2 + t * 7.5 + 0.7 * sin(i * 1.1)
		var z := p.z - 1.6 - t * 5.0 + 0.8 * cos(i * 0.9)
		line.append(on_ground(x, z, 0.05))
	k.cord(line, 0.035, F.ROPE_PALE, F.STRAW, 5)
	var a := line[-1]
	k.beam(a + Vector3(-0.1, -0.2, 0.0), a + Vector3(0.5, 0.95, 0.1), 0.09, F.IRON)                        # its anchor, one arm in the sand
	k.beam(a + Vector3(0.1, 0.86, -0.45), a + Vector3(0.72, 0.86, 0.45), 0.07, F.IRON)
	k.hoop(a + Vector3(0.56, 1.05, 0.11), 0.12, 0.030, F.IRON, F.basis(0.4), 10, 0)
	for i in 7:                                       # glass floats, green and blue
		var s := 0.13 + 0.05 * (i % 3)
		var at := on_ground(p.x - 2.4 + 0.6 * cos(i * 2.4) + 0.2 * i, p.z + 1.6 + 0.6 * sin(i * 2.4))
		k.bead(at + U_ * s * 0.8, s, s, [Color("5fae9a"), Color("4f8fb0"), Color("8fc4a0")][i % 3], 4)


# ---- in the world ----------------------------------------------------------------------------------------------------
func wake() -> void:
	for i in 3:
		var m := MeshInstance3D.new()
		m.name = "figure %d" % i
		m.mesh = figure_mesh(i)
		m.material_override = stars[i]
		m.transform = water_at(i)
		m.layers = Mirror.FX_LAYER                    # it lies on the water: its picture there is itself
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.extra_cull_margin = 6.0
		near_root.add_child(m)
		_figures[i] = m
	_thread = MeshInstance3D.new()
	_thread.name = "loose thread"
	_thread.mesh = _mesh_of([], [[Vector3.ZERO, Vector3(0, 0, 1), 0.0]], true)
	_thread.layers = Mirror.FX_LAYER
	_thread.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_thread.extra_cull_margin = 4.0
	_thread.visible = false
	near_root.add_child(_thread)
	_on = -1
	_show = 0.0
	var xf := hut_at()
	hotspot(xf * Vector3(-1.34, 1.35, 0.75), 1.5, "regions.glass_flats.log", _log)
	hotspot(xf * Vector3(3.0, 1.2, 1.9), 1.5, "regions.glass_flats.scope", _scope)
	hotspot(xf * Vector3(0.9, 0.8, 1.4), 1.5, "regions.glass_flats.wait", _sit, func() -> bool: return not _dark() and _wait < 0.0)
	guests("cranes", PackedVector2Array([Vector2(-2090, 180), Vector2(-1960, 130), Vector2(-1830, 280), Vector2(-1890, 500), Vector2(-2160, 400)]), 5.5, 19.0)
	guests("gulls", PackedVector2Array([Vector2(-2230, 330), Vector2(-2060, 560), Vector2(-2240, 180)]), 6.0, 19.0)
	guests("glowmoths", PackedVector2Array([Vector2(-1920, 345), Vector2(-2204, 304)]), 19.0, 5.0)


func sleep() -> void:
	_on = -1
	_thread = null
	_figures = [null, null, null]
	if _lift >= 0:                                    # it had set out already
		_lift = -1
	if _wait >= 0.0:
		_wait = -1.0
		var ui = G.sys("ui")
		if ui:
			ui.fade(0.0, 0.4)


func drawn(i: int) -> bool:
	return (int(state().get("drawn", 0)) >> i) & 1 == 1


func count() -> int:
	return int(drawn(0)) + int(drawn(1)) + int(drawn(2))


## The state of a save: which figures are up, how many lamps burn.
func begin() -> void:
	if far_ready and _twin == null:
		_doubles()
	_lift = -1
	_on = -1
	_fails = PackedInt32Array([0, 0, 0])
	_lit = _want_lit()
	_open = 1.0 if count() == 3 else 0.0
	_night = -1.0


func _want_lit() -> float:
	return 0.04 + 0.32 * count()


## The tree the water shows, and the figures' places in the sky.
func _doubles() -> void:
	var tree: MeshInstance3D = root.get_node_or_null("tree")
	if tree == null:
		return
	tree.layers = Mirror.SKIP_LAYER                   # the water does not show this one …
	_twin = MeshInstance3D.new()
	_twin.name = "tree below"
	_twin.mesh = tree.mesh
	_twin.material_override = bark
	_twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(_twin)
	for n: String in ["tree below", "leaves below", "lamps below"]:
		(root.get_node(n) as VisualInstance3D).layers = Mirror.BELOW_LAYER      # … but these, which nothing else shows
	_leaves = root.get_node("leaves of light")
	_leaves.visible = false
	for i in 3:
		var m := MeshInstance3D.new()
		m.name = "sky %d" % i
		m.mesh = figure_mesh(i)
		m.material_override = high[i]
		m.transform = sky_at(i)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.extra_cull_margin = 40.0
		m.visible = false
		root.add_child(m)
		_skies[i] = m


func _dark() -> bool:
	var sky = G.sys("sky")
	if sky == null:
		return false
	var h: float = sky.hour()
	return h > DUSK or h < DAWN


## Does the water carry pictures at all (not on the low settings)?
func mirrored() -> bool:
	return float(G.quality.get("water_mirror", 0.0)) > 0.0


# ---- always ----------------------------------------------------------------------------------------------------------
func drift(dt: float) -> void:
	if _twin == null:
		return
	var sky = G.sys("sky")
	var night: float = clampf(sky.weather.get("night", 0.0), 0.0, 1.0) if sky else 0.0
	var lit := move_toward(_lit, _want_lit(), dt * 0.09)
	var open := move_toward(_open, 1.0 if count() == 3 and _lift < 0 else 0.0, dt * 0.16)
	if absf(night - _night) > 0.004 or lit != _lit or open != _open or _lift >= 0:
		_night = night
		_lit = lit
		_open = open
		lamps.set_shader_parameter("lit", lit)
		bark.set_shader_parameter("awake", clampf((lit - 0.04) / 0.96, 0.0, 1.0))
		light.set_shader_parameter("open", open)
		_leaves.visible = open > 0.0 and night > 0.03
		for i in 3:
			var up := drawn(i) and i != _lift
			_skies[i].visible = up and night > 0.03 or i == _lift
			if up:
				high[i].set_shader_parameter("show", 0.85 * smoothstep(0.1, 0.8, night))


# ---- a night on the flats --------------------------------------------------------------------------------------------
func tick(dt: float, her: Vector3) -> void:
	_waiting(dt)
	_mounted = maxf(0.0, _mounted - dt)
	var want := 1.0 if _dark() else 0.0
	if _show != want:
		_show = move_toward(_show, want, dt * 0.35)
		for i in 3:
			stars[i].set_shader_parameter("show", _show)
	for i in 3:
		_figures[i].visible = _show > 0.0 and not drawn(i)
	if _flash > 0.0 and _on >= 0:
		_flash = maxf(0.0, _flash - dt * 1.4)
		stars[_on].set_shader_parameter("flash", _flash)
	if _lift >= 0:
		_rise(dt)
	var flat := Vector2(her.x, her.z)
	if not bool(state().get("tree", false)) and flat.distance_to(TREE) < 62.0:
		state()["tree"] = true
		say("tree" if mirrored() else "tree_bare", {}, 6.0)
	if _on < 0:
		if want > 0.5 and _show > 0.4 and _lift < 0:
			for i in 3:
				if not drawn(i) and flat.distance_to(Vector2(PANS[i].x, PANS[i].y)) < REACH[i]:
					_enter(i)
		return
	if want < 0.5 or flat.distance_to(Vector2(PANS[_on].x, PANS[_on].y)) > REACH[_on] + LEFT:
		_leave()
		return
	var P = G.sys("player")
	if P == null:
		return
	if not _undo.is_empty():
		_let_go(dt)
	elif P.on_broom:
		if _mounted <= 0.0 and her.y < 5.0 and _star_under(her) >= 0:
			_mounted = 40.0
			say("on_foot")
	elif P.grounded and not P.dead:
		var s := _star_under(her)
		if s != _under:
			_under = s
			if s >= 0:
				_step(s)
	_follow(her)


func _enter(i: int) -> void:
	_on = i
	_under = -1
	walk.begin(i)
	_undo = PackedInt32Array()
	_paint_walk()
	if not bool(state().get("stars", false)):
		state()["stars"] = true
		say("stars", {}, 6.0)


func _leave() -> void:
	walk.again()
	_undo = PackedInt32Array()
	_paint_walk()
	if _thread:
		_thread.visible = false
	_on = -1


## The hint: rings round the stars one can begin at. Faint for whoever has read the log, plain after two dead ends.
func _paint_walk() -> void:
	var m := stars[_on]
	_hint = 1.0 if _fails[_on] >= 2 else 0.30 if bool(state().get("read", false)) else 0.0
	m.set_shader_parameter("walked", walk.walked)
	m.set_shader_parameter("here", walk.at)
	m.set_shader_parameter("heads", walk.heads())
	m.set_shader_parameter("hint", _hint if walk.walked == 0 else 0.0)


func _star_under(her: Vector3) -> int:
	for s in walk.stars.size():
		var q := star_at(_on, s)
		if Vector2(her.x - q.x, her.z - q.z).length_squared() < STEP_ON * STEP_ON:
			return s
	return -1


func _step(s: int) -> void:
	var at := star_at(_on, s)
	var what: String = walk.step(s)
	match what:
		"start":
			_ring(at, 0, 0.45)
		"line":
			_ring(at, walk.path.size() - 1, 0.62)
			_flash = 0.7
			if walk.whole():
				_complete(at)
				return
			if walk.stuck():
				_dead_end(at)
				return
		"twice":
			sound("glass", at, 0.35, 0.6)
			say("twice", {}, 2.6)
		_:
			return
	_paint_walk()


func _ring(at: Vector3, note: int, vol: float) -> void:
	sound("crystal_chime", at, vol, NOTES[mini(note, NOTES.size() - 1)])
	var ws = G.sys("water")
	if ws:
		ws.ripple(at.x, at.z, 0.6)
	var fx = G.sys("fx")
	if fx:
		fx.ring(at + U_ * 0.06, {"radius": 3.4, "color": 0xffe0a0, "dur": 0.9, "width": 0.4, "intensity": 0.7})


func _dead_end(at: Vector3) -> void:
	_fails[_on] += 1
	_paint_walk()
	sound("glass", at, 0.5, 0.5)
	say("hint" if _fails[_on] == 2 or _fails[_on] % 4 == 0 else "stuck", {}, 5.0)
	_undo = PackedInt32Array()
	for i in walk.path.size() - 1:
		_undo.append(walk.between(walk.path[i], walk.path[i + 1]))
	_pause = 1.4


## The thread is let go, line by line from the last one back.
func _let_go(dt: float) -> void:
	_pause -= dt
	if _pause > 0.0:
		return
	_pause = 0.13
	var line := _undo[-1]
	_undo.remove_at(_undo.size() - 1)
	walk.walked &= ~(1 << line)
	stars[_on].set_shader_parameter("walked", walk.walked)
	sound("crystal_chime", star_at(_on, walk.lines[line][0]), 0.25, NOTES[mini(_undo.size(), NOTES.size() - 1)] * 0.5)
	if _undo.is_empty():
		walk.again()
		_under = -1
		_paint_walk()


## The loose end runs from the last star to her feet.
func _follow(her: Vector3) -> void:
	if _thread == null:
		return
	var on := walk.at >= 0 and _undo.is_empty() and _lift < 0
	if on:
		var from := star_at(_on, walk.at)
		var to := Vector3(her.x, maxf(0.06, her.y + 0.12), her.z)
		var d := to - from
		var long := d.length()
		on = long > 0.6
		if on:
			d /= long
			var x := U_.cross(d).normalized()
			_thread.material_override = stars[_on]
			_thread.transform = Transform3D(Basis(x, d.cross(x), d * long), from)
	_thread.visible = on


# ---- a constellation goes home ---------------------------------------------------------------------------------------
func _complete(at: Vector3) -> void:
	var i := _on
	state()["drawn"] = int(state().get("drawn", 0)) | (1 << i)
	stars[i].set_shader_parameter("walked", walk.walked)
	stars[i].set_shader_parameter("whole", 1.0)
	_thread.visible = false
	var n: int = walk.path.size()
	for q in n:
		sound("crystal_chime", star_at(i, walk.path[q]), 0.5, NOTES[mini(q, NOTES.size() - 1)], 0.35 + 0.11 * q)
	sound("shrine_bell", at, 0.4, 1.0, 0.5 + 0.11 * n)
	var fx = G.sys("fx")
	if fx:
		for s in walk.stars.size():
			fx.burst("sparkle_hang", star_at(i, s) + U_ * 0.4, {"scale": 1.4, "count": 14, "color": 0xffe6b0})
	walk.again()
	_on = -1
	_lift = i
	_lift_t = 0.0
	high[i].set_shader_parameter("show", 1.0)
	high[i].set_shader_parameter("flash", 1.0)
	_skies[i].transform = water_at(i)
	_skies[i].visible = true
	var cam = G.sys("camera")
	if cam:
		cam.angle(Vector3(SKIES[i].x, 120.0, SKIES[i].z).lerp(at, 0.55) + U_ * 40.0, {"hold": 5.2, "fly": 1.2})


## It lifts off the water, slowly at first, and is in its place after eight seconds.
func _rise(dt: float) -> void:
	_lift_t += dt
	var i := _lift
	var k := clampf((_lift_t - 0.8) / 7.2, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	e *= e
	var a := water_at(i)
	var b := sky_at(i)
	var from := a.basis.get_rotation_quaternion()
	var to := b.basis.get_rotation_quaternion()
	var o := a.origin.lerp(b.origin, e) + U_ * sin(k * PI) * 46.0 * (1.0 - e)
	_skies[i].transform = Transform3D(Basis(from.slerp(to, smoothstep(0.05, 0.9, k))).scaled(Vector3.ONE * lerpf(1.0, RISEN, e)), o)
	high[i].set_shader_parameter("flash", 1.0 - k)
	high[i].set_shader_parameter("size", lerpf(1.5, 3.4, k))
	high[i].set_shader_parameter("width", lerpf(0.3, 0.9, k))
	if k >= 1.0:
		_lift = -1
		_night = -1.0
		say("drawn_%d" % i if mirrored() else "up_%d" % i, {}, 5.5)
		if count() == 3:
			_crowned()


func _crowned() -> void:
	var at := _tree_at()
	sound("shrine_bell", at + U_ * 20.0, 0.7, 0.75, 1.0)
	for q in 9:
		sound("wind_chime", at + Vector3(sin(q * 2.4) * 18.0, 26.0 + q * 3.0, cos(q * 2.4) * 18.0), 0.6, 0.8 + 0.07 * q, 1.2 + 0.45 * q)
	var cam = G.sys("camera")
	if cam:
		cam.angle(at + U_ * 38.0, {"hold": 6.0, "fly": 1.4})
	say("done", {}, 7.0)
	done()


# ---- the hut ---------------------------------------------------------------------------------------------------------
func _log() -> void:
	var dialogue = G.sys("story").dialogue if G.sys("story") else null
	if dialogue == null:
		return
	var lines: Array = []
	if not bool(state().get("read", false)):
		for i in 5:
			lines.append({"who": "nightlog", "text": G.t("regions.glass_flats.log_%d" % i)})
		lines.append({"who": "elaina", "text": G.t("regions.glass_flats.log_her"), "expr": "think"})
		state()["read"] = true
	elif count() < 3:
		lines.append({"who": "nightlog", "text": G.t("regions.glass_flats.log_3")})
	else:
		lines.append({"who": "nightlog", "text": G.t("regions.glass_flats.log_last")})
		lines.append({"who": "elaina", "text": G.t("regions.glass_flats.log_last_her"), "expr": "smile"})
	dialogue.play(lines, {"id": "flats_log", "skippable": true})


func _scope() -> void:
	var gone := []
	for i in 3:
		if not drawn(i):
			gone.append(G.t("regions.glass_flats.gone_%d" % i))
	if gone.is_empty():
		say("scope_full")
	else:
		say("scope_gone", {"what": "、".join(gone)}, 6.0)


## She sits down and lets the light go.
func _sit() -> void:
	var P = G.sys("player")
	var ui = G.sys("ui")
	if _wait >= 0.0 or P == null or ui == null or G.sys("sky") == null:
		return
	_wait = 0.0
	if P.has_method("act"):
		P.act("sit_ground")
	ui.fade(1.0, 1.0)


func _waiting(dt: float) -> void:
	if _wait < 0.0:
		return
	var was := _wait
	_wait += dt
	if was < 1.2 and _wait >= 1.2:
		G.sys("sky").set_hour(20.2)
	if _wait >= 1.9:
		_wait = -1.0
		G.sys("ui").fade(0.0, 1.4)
		say("waited")
