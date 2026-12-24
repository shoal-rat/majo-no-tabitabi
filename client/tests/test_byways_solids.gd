extends RefCounted
## byways: what stands beside her way for good holds her. The cottages of the shade's yard and of the dog's meadow have walls,
## and a roof where it is drawn; the slabs of the standing line are stone as long as they stand still; the soup's tripod and the
## choir's stand are solid up to a face.

const Play := preload("res://tests/byways/play.gd")
const Places := preload("res://systems/byways/places.gd")

var t
var H
var B
var P
var W


func run(tt) -> void:
	t = tt
	await t.boot()
	var g = t.root.get_node("G")
	B = g.sys("byways")
	P = g.sys("player")
	W = g.sys("world")
	H = Play.new(t)
	await H.begin()
	var n := 0
	for id: String in ["shade_yard", "wheres_meadow"]:
		for piece in await _raised(id):
			if piece.d.get("fn", "") == "cottage":
				_cottage(id, piece)
				n += 1
		B.marks.drop(id)
	t.eq(n, 4, "three cottages in the yard and one in the meadow")
	await _slabs()
	await _tall("old_pot", "soup_pot", 1.5)
	await _tall("tide_seals", "music_stand", 1.25)
	await H.finish()


func _raised(id: String) -> Array:
	var at: Vector3 = Places.at(B.marks.defs[id].at)
	P.teleport(at + Vector3(2, 0.5, 2), true)
	W.settle(at)
	await H.R.f(2)
	B.bstate().marks[id] = {"n": 1, "t": 0.0, "v": ""}
	B.marks._clear(id)
	B.marks._build(id)
	await H.R.f(3)
	return B.marks.live.get(id, [])


func _cottage(id: String, piece) -> void:
	var to: Transform3D = piece._node.global_transform
	var x := float(piece.d.house[0]) * 0.5
	var z := float(piece.d.house[1]) * 0.5
	var open := []
	for way: Vector3 in [Vector3(x, 0, 0), Vector3(-x, 0, 0), Vector3(0, 0, z), Vector3(0, 0, -z)]:
		var from := way + way.normalized() * 1.5
		if P.ray(to * (from + Vector3.UP), to * (way * 0.6 + Vector3.UP)).is_empty():
			open.append(way)
	t.ok(open.is_empty(), "%s: nobody walks through the walls (%s)" % [piece._node.name, open])
	var drawn: PackedVector3Array = _faces(piece._node)
	var worst := 0.0
	for u: float in [-0.7, 0.0, 0.7]:
		for v: float in [-0.9, -0.5, 0.5, 0.9]:
			var p := Vector3(x * u, 6.0, z * v)
			var hit: Dictionary = P.ray(to * p, to * Vector3(p.x, 0.5, p.z))
			var y: float = (to.affine_inverse() * hit.position).y if hit else 0.0
			worst = maxf(worst, absf(y - _top(drawn, p)))
	t.ok(worst < 0.3, "%s: its roof holds her where it is drawn (%.2f m off)" % [piece._node.name, worst])
	var door: float = [-0.9, 0.55, 0.7][int(piece.d.arg)]
	var foot := 1.0
	for v in drawn:
		if absf(v.x - door) < 0.7 and v.z > z + 0.25 and v.z < z + 0.8:
			foot = minf(foot, v.y)
	var step: Vector3 = to * Vector3(door, foot, z + 0.55)
	t.ok(step.y < W.height_at(step.x, step.z), "%s: the stone before its door stands on the ground" % piece._node.name)


func _faces(n: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for m in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
		var rel: Transform3D = n.global_transform.affine_inverse() * m.global_transform
		for p in m.mesh.get_faces():
			out.append(rel * p)
	return out


func _top(faces: PackedVector3Array, p: Vector3) -> float:
	var y := -10.0
	for i in range(0, faces.size(), 3):
		var hit = Geometry3D.ray_intersects_triangle(p, Vector3.DOWN, faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			y = maxf(y, hit.y)
	return y


func _slabs() -> void:
	var soft := 0
	for piece in await _raised("standing_walkers"):
		for w in piece._w:
			var at: Vector3 = w.n.global_position + Vector3.UP * 0.8
			for a in 4:
				var side := Vector3(cos(PI * 0.5 * a), 0, sin(PI * 0.5 * a))
				soft += int(P.ray(at + side * 1.2, at).is_empty())
		t.ok(soft == 0 and piece._w.size() == 4, "the four slabs of the standing line are stone (%d ways through)" % soft)
		piece._w[0].up = 0.5
		piece.tick(0.0)
		t.ok(piece._w[0].solid.disabled, "one that is awake pushes nobody")
	B.marks.drop("standing_walkers")


## Whoever stands behind it is behind something solid: the lens of a talk goes round it.
func _tall(id: String, fn: String, up: float) -> void:
	var stood := 0
	for piece in await _raised(id):
		if piece.d.get("fn", "") != fn:
			continue
		var at: Vector3 = piece._node.global_position + Vector3.UP * up
		for way: Vector3 in [Vector3(1.6, 0, 0), Vector3(0, 0, 1.6)]:
			stood += int(not P.ray(at + way, at - way).is_empty())
	t.eq(stood, 2, "%s: %s is solid as high as a face" % [id, fn])
	B.marks.drop(id)
