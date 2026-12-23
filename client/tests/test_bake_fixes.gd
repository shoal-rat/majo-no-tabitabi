extends RefCounted
## What data/world_fixes.json corrects in the bake (systems/world/bake_fixes.gd, world.gd), seen where she walks: no field
## stones in the quarry's rubble heap, no oriel roof coming up through a balcony, nobody walking through a market stall, no
## fence hanging over a slope, and the globes of the street lamps are glass instead of flat discs.

var t
var W
var P


func run(tt) -> void:
	t = tt
	await t.boot()
	var g = t.root.get_node("G")
	W = g.sys("world")
	P = g.sys("player")
	var home: Vector3 = P.pos
	_globes()
	_quarry(g.data("wilds_sites", {}).puzzles)
	await _solved(g.sys("wilds").puzzles)
	await _balconies(g.data("world_fixes", {}).get("cuts", {}))
	_stalls()
	_fences(g.data("world_fixes", {}).get("fit", {}))
	W.settle(home)
	await t.settle_crowds()


func _globes() -> void:
	var m := W.material(37) as ShaderMaterial
	t.ok(m != null and m.shader.resource_path.ends_with("glow_glass.gdshader"), "a witch light is lit glass")
	t.ok(W.material(68) is StandardMaterial3D, "a glow one sees through keeps its blending")


## The heap over the chest is the puzzle's own. Two boulders of the baked meadow stood in it.
func _quarry(puzzles: Array) -> void:
	var heap := Vector3.INF
	for z: Dictionary in puzzles:
		if z.id == "pz_quarry_rubble":
			heap = Vector3(z.pos[0], z.pos[1], z.pos[2])
	var row: Dictionary = W._inst["17_8"]
	var bytes := FileAccess.get_file_as_bytes("res://assets/world/instances/" + str(row.file))
	var cyls: Array = W.placed_cylinders("17_8", JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/colliders/17_8.json")).cyls)
	var seen := 0
	for b: Dictionary in row.blocks:
		if not str(b.proto).begins_with("flora_boulder"):
			continue
		var st := int(b.stride)
		var buf: PackedFloat32Array = W.fix_block("17_8", str(b.proto),
			bytes.slice(int(b.offset), int(b.offset) + int(b.count) * st * 4).to_float32_array(), st)
		var crown: Dictionary = W._protos[b.proto].crown
		for o in range(0, buf.size(), st):
			var at := Vector3(buf[o + 3], buf[o + 7], buf[o + 11])
			if at.distance_to(heap) > 8.0:
				continue
			seen += 1
			var reach := Vector3(buf[o], buf[o + 4], buf[o + 8]).length() * maxf(crown.rx, crown.rz)
			var what := "%s at %s" % [b.proto, at.snappedf(0.01)]
			# circles round uneven stones: they may overlap by a hand's breadth
			t.ok(Vector2(at.x - heap.x, at.z - heap.z).length() > 1.4 + reach, "%s stands clear of the rubble heap" % what)
			var own := 0
			for c: Array in cyls:
				var d := Vector2(at.x - c[0], at.z - c[3]).length()
				if d < 0.02:
					own += 1
				elif int(c[5]) == W._flora_tag:
					t.ok(d > reach + c[4] - 0.2, "%s stands clear of its neighbours (%.2f m)" % [what, d])
			t.eq(own, 1 if b.proto == "flora_boulder4" else 0, "%s is solid where it is drawn" % what)
	t.eq(seen, 6, "all the boulders of the quarry's floor are still there")


## A puzzle brings its own solid and takes it away: where a heap, a thicket or a lantern has gone nothing stops her.
func _solved(puzzles) -> void:
	for p: Dictionary in puzzles.list:
		if not p.kind in ["rubble", "bramble", "lantern"]:
			continue
		var at: Vector3 = p.home if p.kind == "lantern" else p.pos
		W.settle(at)
		await t.frames(2)
		t.eq(_free_sides(at, p.kind), 0, "%s: she cannot walk into it" % p.id)
		puzzles._col_off(p)
		await t.frames(2)
		t.ok(_free_sides(at, p.kind) > 0, "%s: nothing is left of it once it is gone" % p.id)
	puzzles.start()   # all of them as the save has them


## So many of eight places a step from the chest in the middle have room for her. A lantern has nothing in the middle: there.
func _free_sides(at: Vector3, kind: String) -> int:
	var n := 0
	for i in 8:
		var q := at + Vector3(sin(i * TAU / 8.0), 0, cos(i * TAU / 8.0)) * (0.05 if kind == "lantern" else 1.05)
		q.y = W.height_at(q.x, q.z)
		if W.fit(q, 0.3, 1.6):
			n += 1
	return n


## Straight down onto each balcony: its boards, not the ridge of a roof.
func _balconies(cuts: Dictionary) -> void:
	var seen := 0
	var bare := 0
	for key: String in cuts:
		var first: Array = cuts[key][0].box
		W.settle(Vector3(first[0], first[1], first[2]))
		var chunk: Node3D = W._static[key]   # the picture goes again with the next frame, the solids stay a few seconds
		var drawn: PackedVector3Array = _points(chunk, "wm46", chunk.transform)
		await t.frames(2)
		t.ok(not drawn.is_empty(), "%s keeps its other little roofs" % key)
		for r: Dictionary in cuts[key]:
			var b: Array = r.box
			var box := AABB(Vector3(b[0], b[1], b[2]), Vector3(b[3] - b[0], b[4] - b[1], b[5] - b[2]))
			var c := box.get_center()
			var hit: Dictionary = P.ray(Vector3(c.x, box.end.y + 1.0, c.z), Vector3(c.x, box.position.y - 1.0, c.z))
			seen += 1
			if not hit.is_empty() and hit.position.y < box.position.y + 0.12 and not Array(drawn).any(box.grow(-0.02).has_point):
				bare += 1
	t.eq(bare, seen, "every balcony has a flat floor")
	t.eq(seen, 21, "balconies with a roof in them")


static func _points(n: Node, name_: String, to: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var mi := n as MeshInstance3D
	var m: Material = mi.mesh.surface_get_material(0) if mi and mi.mesh else null
	if m and m.resource_name == name_:
		var a := mi.mesh.surface_get_arrays(0)
		for i: int in a[Mesh.ARRAY_INDEX]:
			out.append(to * (a[Mesh.ARRAY_VERTEX][i] as Vector3))
	for c in n.get_children():
		if c is Node3D:
			out.append_array(_points(c, name_, to * (c as Node3D).transform))
	return out


## The three stalls on the square, in their own frame: the counter along x, the customers at +z.
func _stalls() -> void:
	for s: Array in [[Vector3(-2175.5, 30, -516.5), 1.2], [Vector3(-2172.5, 30, -506), 0.4], [Vector3(-2156.5, 30, -505), -0.5]]:
		var to := Transform3D(Basis(Vector3.UP, s[1]), s[0])
		for q: Array in [["a post", Vector3(1.3, 1.8, 1.6), Vector3(1.3, 1.8, 0), 0.9], ["a sack", Vector3(-2.7, 0.3, 0.25), Vector3(-1.6, 0.3, 0.25), 0.61],
				["the barrel", Vector3(2.7, 0.4, -0.3), Vector3(1.6, 0.4, -0.3), 0.63], ["the crate", Vector3(-1.25, 0.2, 1.7), Vector3(-1.25, 0.2, 0.8), 0.55],
				["the awning", Vector3(0.0, 4.0, 0.15), Vector3(0.0, 1.5, 0.15), 1.46]]:
			var hit: Dictionary = P.ray(to * q[1], to * q[2])
			t.ok(not hit.is_empty() and absf((to * q[1]).distance_to(hit.position) - q[3]) < 0.08, "%s of the stall at %s stops her" % [q[0], s[0]])
		var before: Vector3 = to * Vector3(0.4, 0.0, 1.15)
		before.y = P.ground_y_at(before.x, before.z, 31.0)
		t.ok(W.fit(before, 0.3, 1.6), "she can step up to the counter at %s" % s[0])


## Panels of fences and field walls follow the land under both ends, on the new relief too.
func _fences(fit: Dictionary) -> void:
	var seen := 0
	for key: String in W._inst:
		var row: Dictionary = W._inst[key]
		for b: Dictionary in row.blocks:
			if not str(b.proto) in ["flora_fence", "flora_drywall"]:
				continue
			var st := int(b.stride)
			var bytes := FileAccess.get_file_as_bytes("res://assets/world/instances/" + str(row.file))
			var buf: PackedFloat32Array = W.fix_block(key, str(b.proto), bytes.slice(int(b.offset), int(b.offset) + int(b.count) * st * 4).to_float32_array(), st)
			var half: float = float(W._protos[b.proto].box.max[0]) * 0.9
			var worst := 0.0
			for o in range(0, buf.size(), st):
				seen += 1
				for s: float in [-half, half]:
					worst = maxf(worst, buf[o + 7] + buf[o + 4] * s - W.height_at(buf[o + 3] + buf[o] * s, buf[o + 11] + buf[o + 8] * s))
			t.ok(worst < 0.3, "%s of %s: no end hangs in the air (%.2f m)" % [b.proto, key, worst])
	t.ok(fit.has("flora_fence") and seen > 2500, "panels of fences and field walls: %d" % seen)
