extends RefCounted
## What hangs, stands and grows on the houses (systems/world/house_parts.gd): every piece of the kit, and in the real
## scene that the things by the walls stand on the ground, have their wall behind them and nothing inside them.
const Kit := preload("res://systems/world/house_kit.gd")
const Parts := preload("res://systems/world/house_parts.gd")
const MEASURE := {"stack": 1.05, "dormer": 1.0, "pipe": 12.0, "wash": 6.0, "flags": 7.5, "creeper": 4.0, "footing": 4.0, "pennon": 7.5}
const STANDS := ["crates", "barrels", "tubs", "logs", "bench"]
const U := Vector3.UP
const STREET := Vector3(-2223, 31.7, -536)      # the busiest street of the City, and the way it runs
const DOWN := Vector3(-2235, 38, -572)


func run(t) -> void:
	_kit(t)
	await t.boot()
	var g = t.root.get_node("G")
	var p = g.sys("player")
	var w = g.sys("world")
	await t.frames(6)
	var parts = w.trim.fronts.parts
	t.eq(parts._rows.size(), 9, "house parts for six chunks of the City and three villages")
	var stood := 0
	var sunk := []
	var loose := []
	var stuck := []
	for key: String in parts._rows:
		var rows: Dictionary = parts._rows[key]
		t.ok(parts._hash[key] == w._chunks[key].hash, key + ": placed on the bake that ships")
		for piece: String in rows:
			t.ok(Parts.PIECES.has(piece) and rows[piece].size() % Parts.ROW == 0, "%s: whole rows of a known piece (%s)" % [key, piece])
		var mid := Vector3(w._chunks[key].centre[0], 0.0, w._chunks[key].centre[1])
		var some: Array = rows.get("crates", rows.get("barrels", rows.get("bench", [])))
		if some.is_empty():
			continue
		mid.y = some[1] + 0.2
		p.teleport(Vector3(some[0], mid.y, some[2]) + Basis(U, some[3]).z * 1.6, false)
		w.settle(mid)
		w.settle(p.pos)
		await t.frames(3)
		var chunk = w._static.get(key)
		var local = chunk.get_node_or_null("chunk_" + key) if chunk is Node3D else null
		t.ok(local != null, key + " streamed in")
		if local == null:
			continue
		var tiers := {}
		for n in local.get_children():
			var layer := str(n.name).get_slice("_", 0)
			if layer in Parts.NAMES:
				tiers[layer] = tiers.get(layer, 0) + 1
				t.ok(n.visibility_range_end > 0.0 and n.material_override != null, "%s %s leaves with distance" % [key, n.name])
		t.ok(tiers.has("Lived") and tiers.has("Shade") and tiers.has("Fine"), "%s is lived in %s" % [key, tiers])
		var body = local.get_node_or_null("HouseThings")
		t.ok(body and not body.get_meta("climb", true), key + ": her hands do not climb crates")
		if body == null:
			continue
		var space: PhysicsDirectSpaceState3D = w.root.get_world_3d().direct_space_state
		var out: Array[RID] = [body.get_rid(), p.body.get_rid()]
		for piece: String in STANDS:
			var v: Array = rows.get(piece, [])
			var box: Array = Parts.SOLID[piece]
			for k in range(0, v.size(), Parts.ROW):
				var at := Transform3D(Basis(U, v[k + 3]), Vector3(v[k], v[k + 1], v[k + 2]))
				if Vector2(at.origin.x - p.pos.x, at.origin.z - p.pos.z).length() > 110.0:
					continue
				stood += 1
				var who := "%s %s %s" % [key, piece, at.origin]
				for x: float in [-0.5, 0.5]:
					var q := at * Vector3(x, 1.1, 0.38)
					var ray := PhysicsRayQueryParameters3D.create(q, q - U * 2.2, 0xffffffff, out)
					var hit := space.intersect_ray(ray)
					if hit.is_empty() or absf(hit.position.y - at.origin.y) > 0.09:
						sunk.append([who, hit.get("position", Vector3.INF).y - at.origin.y])
				var a := at * Vector3(0, 0.62, 0.9)
				var back := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, at * Vector3(0, 0.62, -0.45), 0xffffffff, out))
				if back.is_empty():
					loose.append(who)
				var shape := BoxShape3D.new()
				shape.size = box[0] - Vector3(0.12, 0.24, 0.16)
				var ask := PhysicsShapeQueryParameters3D.new()
				ask.shape = shape
				ask.transform = at.translated_local(box[1] + Vector3(0, 0.10, 0.03))
				ask.exclude = out
				var met := space.intersect_shape(ask, 2)
				if not met.is_empty():
					stuck.append([who, met[0].collider.name])
	t.ok(stood > 200, "%d things by the walls looked at" % stood)
	t.eq(sunk.size(), 0, "each stands on the ground %s" % str(sunk.slice(0, 6)))
	t.eq(loose.size(), 0, "each has its wall behind it %s" % str(loose.slice(0, 6)))
	t.eq(stuck.size(), 0, "nothing stands in another thing %s" % str(stuck.slice(0, 6)))
	await _budget(t, w, p)


func _kit(t) -> void:
	var kit = Kit.new()
	for piece: String in Parts.PIECES.keys() + ["box"]:
		for v: int in (Parts.PIECES[piece][1] if piece != "box" else 5):
			var made: Array = kit.make(piece, v, MEASURE.get(piece, 0.0))
			var ok: bool = made.size() == 4 and not made[0][4].is_empty()
			for part: Array in made.slice(0, 3):
				var n: int = part[0].size()
				ok = ok and part[1].size() == n and part[2].size() == n and part[3].size() == n and part[4].size() % 3 == 0
				for i in n:
					ok = ok and part[0][i].is_finite() and part[0][i].length() < 20.0 and absf(part[1][i].length() - 1.0) < 0.02
				for i: int in part[4]:
					ok = ok and i < n
			t.ok(ok, "%s %d is whole" % [piece, v])
			t.ok(made[0][4].size() < 3 * 1300 and made[2][4].size() < 3 * 420, "%s %d is light (%d, shadow %d)" % [piece, v, made[0][4].size() / 3, made[2][4].size() / 3])


## Down the longest street at the high tier: what this adds to one view.
func _budget(t, w, p) -> void:
	p.teleport(STREET - U * 1.6, false)
	w.settle(STREET)
	await t.frames(3)
	var eye := Camera3D.new()
	eye.fov = 50.0
	eye.far = 900.0
	w.root.add_child(eye)
	eye.look_at_from_position(STREET, DOWN)
	var draws := 0
	var tris := 0
	for chunk in w._static.values():
		if not (chunk is Node3D):
			continue
		for n in chunk.find_children("*", "MeshInstance3D", true, false):
			if not str(n.name).get_slice("_", 0) in Parts.NAMES.slice(0, 4):
				continue
			var box: AABB = n.global_transform * n.get_aabb()
			if box.get_center().distance_to(STREET) > n.visibility_range_end:
				continue
			var seen := true
			for plane: Plane in eye.get_frustum():
				seen = seen and plane.distance_to(box.get_support(-plane.normal)) <= 0.0
			if seen:
				draws += 1
				tris += n.mesh.surface_get_array_index_len(0) / 3
	eye.free()
	t.ok(draws > 20 and draws <= 60 and tris <= 250000, "the longest street adds %d draws, %d triangles" % [draws, tris])
