extends RefCounted
## What hangs, stands and grows on the houses (systems/world/house_parts.gd): every piece of the kit, and in the real
## scene that the things by the walls stand on the ground, have their wall behind them and nothing inside them.
const Kit := preload("res://systems/world/house_kit.gd")
const Parts := preload("res://systems/world/house_parts.gd")
const MEASURE := {"stack": 1.05, "dormer": 1.0, "pipe": 12.0, "wash": 6.0, "flags": 7.5, "creeper": 4.0, "footing": 4.0, "pennon": 7.5, "stair": 9.0}
const STANDS := ["crates", "barrels", "tubs", "logs", "bench"]
const FARMS := {"13_8": 0.24, "14_10": 0.24, "14_11": 0.24, "3_11": 0.24, "6_6": 0.24}      # the chunks of the farms, and how deep things are let into their slopes
const U := Vector3.UP
const STREET := Vector3(-2223, 31.7, -536)      # the busiest street of the City, and the way it runs
const DOWN := Vector3(-2235, 38, -572)
const AVENUE := Vector3(-1792.5, 31.9, -530)     # the avenue of the eastern town, whose houses the client builds itself
const SOUTH := Vector3(-1794, 35.5, -612)
const MARKET := Vector3(-2154.5, 31.7, -514)
const ACROSS := Vector3(-2174, 34.5, -540)
const TOPS := Vector3(-2205.56, 67.4, -524.66)   # from a broom over the roofs
const YONDER := Vector3(-2160, 60, -678)


func run(t) -> void:
	_kit(t)
	await t.boot()
	var g = t.root.get_node("G")
	var p = g.sys("player")
	var w = g.sys("world")
	await t.frames(6)
	var parts = w.trim.fronts.parts
	_fronts(t, w.trim.fronts)
	_steps(t, w)
	t.eq(parts._rows.size(), 17 + FARMS.size(), "house parts for six chunks of the City, three villages, four farms and the eight outer walls of the two inns")
	var inns := {}
	for rows: Array in w._parts.values():
		for row: Dictionary in rows:
			if row.get("cat") == "shell":
				inns[row.id] = row.tris
	var stood := 0
	var sunk := []
	var loose := []
	var stuck := []
	for key: String in parts._rows:
		var rows: Dictionary = parts._rows[key]
		if w._chunks.has(key):
			t.ok(parts._hash[key] == w._chunks[key].hash, key + ": placed on the bake that ships")
		else:
			t.eq(parts._hash.get(key), inns.get(key), key + ": placed on the inn that stands there")
		for piece: String in rows:
			t.ok(Parts.PIECES.has(piece) and rows[piece].size() % Parts.ROW == 0, "%s: whole rows of a known piece (%s)" % [key, piece])
		if not w._chunks.has(key):
			continue
		var mid := Vector3(w._chunks[key].centre[0], 0.0, w._chunks[key].centre[1])
		var some: Array = rows.get("crates", rows.get("barrels", rows.get("bench", [])))
		if some.is_empty():
			continue
		mid.y = some[1] + 0.2
		p.teleport(Vector3(some[0], mid.y, some[2]) + Basis(U, some[3]).z * 1.6, false)
		w.settle(mid)
		w.settle(p.pos)
		await t.frames(3)
		w.trim.prepare(true)
		await t.frames(1)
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
		var fitted := true                                     # and nothing the tier leaves out hangs there unseen
		for layer in [Parts.LIFE, Parts.FINE, Parts.SHADE]:
			var hung: bool = tiers.has(Parts.NAMES[layer])
			fitted = fitted and (hung == (parts._reach[layer] > 0.0) or (layer == Parts.FINE and FARMS.has(key)))
		t.ok(fitted, "%s is lived in %s" % [key, tiers])
		var body = local.get_node_or_null("HouseThings")
		t.ok(body and not body.get_meta("climb", true), key + ": her hands do not climb crates")
		if body == null:
			continue
		var space: PhysicsDirectSpaceState3D = w.root.get_world_3d().direct_space_state
		var out: Array[RID] = [body.get_rid(), p.body.get_rid()]
		var slope: float = FARMS.get(key, 0.0)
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
					if hit.is_empty() or hit.position.y - at.origin.y < -0.09 or hit.position.y - at.origin.y > 0.09 + slope:
						sunk.append([who, hit.get("position", Vector3.INF).y - at.origin.y])
				var a := at * Vector3(0, 0.62, 0.9)
				var back := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, at * Vector3(0, 0.62, -0.45), 0xffffffff, out))
				if back.is_empty():
					loose.append(who)
				var shape := BoxShape3D.new()
				shape.size = box[0] - Vector3(0.12, 0.24 + slope, 0.16)
				var ask := PhysicsShapeQueryParameters3D.new()
				ask.shape = shape
				ask.transform = at.translated_local(box[1] + Vector3(0, 0.10 + slope * 0.5, 0.03))
				ask.exclude = out
				for met: Dictionary in space.intersect_shape(ask, 6):
					var own := PhysicsServer3D.body_get_shape(met.rid, met.shape)
					if met.collider == null and PhysicsServer3D.shape_get_type(own) == PhysicsServer3D.SHAPE_BOX and PhysicsServer3D.shape_get_data(own).y > 1.7:
						continue            # the bake's broad box round a house, as wide as its upper storeys
					stuck.append([who, str(met.collider)])
	t.ok(stood > 200, "%d things by the walls looked at" % stood)
	t.eq(sunk.size(), 0, "each stands on the ground %s" % str(sunk.slice(0, 6)))
	# tools/world/city_parts.py casts the rays that count, at the walls one sees; a few of those have no collider
	t.ok(loose.size() * 50 <= stood, "each has its wall behind it (%d not) %s" % [loose.size(), str(loose.slice(0, 6))])
	t.eq(stuck.size(), 0, "nothing stands in another thing %s" % str(stuck.slice(0, 6)))
	await _budget(t, w, p, "the eastern avenue", AVENUE, SOUTH)
	await _budget(t, w, p, "the market", MARKET, ACROSS)
	await _budget(t, w, p, "the roofs from a broom", TOPS, YONDER)
	await _budget(t, w, p, "the longest street", STREET, DOWN)
	_squares(t, parts)


## A house chunk is fitted out over many frames, and one that was dropped meanwhile gets nothing more.
func _steps(t, w) -> void:
	w.trim.prepare(true)
	var up := Node3D.new()
	var local := Node3D.new()
	local.name = "chunk_1_7"
	up.add_child(local)
	w.trim.attach(up, w._chunks["1_7"], w.material_factory, w.details.material())
	var waits: int = w.trim.pending()
	w.trim.prepare()
	t.ok(waits >= 8 and w.trim.pending() >= waits - 1 and local.get_child_count() <= 2, "one thing a frame of %d" % waits)
	up.free()
	w.trim.prepare(true)
	t.eq(w.trim.pending(), 0, "nothing waits for a chunk that is gone")


## Every house of the City has a front of its own, the same one each time, and no window onto a neighbour's wall.
func _fronts(t, fronts) -> void:
	var n: int = fronts.houses.size()
	t.ok(n > 520, "%d houses" % n)
	var many := {}
	var twins := 0
	var close := 0
	for i in n:
		var a: Dictionary = fronts.recipe(i)
		many[a.name] = many.get(a.name, 0) + 1
		var at := Vector2(fronts.houses[i].p[0], fronts.houses[i].p[1])
		for j in range(i + 1, n):
			if at.distance_to(Vector2(fronts.houses[j].p[0], fronts.houses[j].p[1])) < 9.0:
				var b: Dictionary = fronts.recipe(j)
				close += 1
				twins += int(a.name == b.name and a.up.is_equal_approx(b.up))
	t.eq(many.size(), fronts.RECIPES.size(), "every kind of house stands somewhere %s" % many)
	t.ok(many.values().max() < n * 0.25, "no kind rules the City")
	t.ok(close > 200 and twins < close * 0.05, "neighbours differ (%d alike of %d)" % [twins, close])
	var changed := 0
	var windows := 0
	var dark := []
	for i in n:
		var h: Dictionary = fronts.houses[i]
		var q: Dictionary = fronts.recipe(i)
		fronts._house(i, Vector3.ZERO)
		var before: PackedByteArray = fronts.plan.get_region(Rect2i(0, i, fronts.COLS, 1)).get_data()
		fronts._house(i, Vector3.ONE)
		changed += int(before != fronts.plan.get_region(Rect2i(0, i, fronts.COLS, 1)).get_data())
		for f in 4:
			var first := -int(h.has("low"))
			for b: Array in ([h.a] if h.b == null else [h.a, h.b]):
				var bays: int = fronts._bays(i, h, q, f, b, fronts.PLASTER)
				for s in range(maxi(first, 0), first + int(b[2])):
					var c: Color = fronts.plan.get_pixel(f * 11 + s + 1, i)
					for k in bays:
						if ((c.r8 | (c.g8 & 63) << 8) >> (2 * k)) & 3:
							windows += 1
							if fronts._room(h, f, s, bays, k) < 1.15:
								dark.append([h.c, i, f, s, k])
				first += int(b[2])
	t.eq(changed, 0, "a house looks the same each time")
	t.ok(windows > 6000 and dark.is_empty(), "every window of %d looks at the open, none at a neighbour's wall (%d do) %s" % [windows, dark.size(), dark.slice(0, 5)])
	# stair towers: no window behind them
	t.ok(fronts.parts.towers.size() >= 15, "%d stair towers" % fronts.parts.towers.size())
	var blind := 0
	for id: String in fronts.parts.towers:
		var i := int(id)
		var h: Dictionary = fronts.houses[i]
		var first := 0
		fronts._house(i, Vector3.ZERO)
		for b: Array in ([h.a] if h.b == null else [h.a, h.b]):
			var bays: int = fronts._bays(i, h, fronts.recipe(i), 2, b, fronts.PLASTER)
			for s in range(first, first + int(b[2])):
				var c: Color = fronts.plan.get_pixel(2 * 11 + s + 1, i)
				var row := c.r8 | (c.g8 & 63) << 8
				for k in bays:
					var x: float = ((k + 0.5) / bays - 0.5) * b[0]
					blind += int((row >> (2 * k)) & 3 != 0 and absf(x - fronts.parts.towers[id]) < 1.7)
			first += int(b[2])
	t.eq(blind, 0, "no window looks into a stair tower")


func _kit(t) -> void:
	var kit = Kit.new()
	var board: Array = kit.make("board", 3)[0]
	var sides := {}
	for i: int in board[4]:
		if int(board[3][i].x) == Kit.PRINT:
			sides[signf(board[1][i].z)] = true
	t.eq(sides.size(), 2, "a shop board over the street carries its picture on both sides")
	for piece: String in Parts.PIECES.keys() + ["box"]:
		for v: int in (Parts.PIECES[piece][1] if piece != "box" else 5):
			var made: Array = kit.make(piece, v, MEASURE.get(piece, 0.0))
			var ok: bool = made.size() == 6 and made[4].size() == made[5].size() and not made[0][4].is_empty()
			for part: Array in made.slice(0, 4):
				var n: int = part[0].size()
				ok = ok and part[1].size() == n and part[2].size() == n and part[3].size() == n and part[4].size() % 3 == 0
				for i in n:
					ok = ok and part[0][i].is_finite() and part[0][i].length() < 20.0 and absf(part[1][i].length() - 1.0) < 0.02
				for i: int in part[4]:
					ok = ok and i < n
			t.ok(ok, "%s %d is whole" % [piece, v])
			var share := 2 if piece in ["front", "crown_gate", "inn"] else 1      # a whole house front, a town's gate: two of each
			t.ok(made[0][4].size() < 3 * 1300 * share and made[2][4].size() < 3 * 420 * share, "%s %d is light (%d, shadow %d)" % [piece, v, made[0][4].size() / 3, made[2][4].size() / 3])
			if piece != "box" and Parts.PIECES[piece][0] == Parts.ROOF:
				t.ok(made[3][4].size() < 3 * 540 * share, "%s %d is lighter still from over the way (%d)" % [piece, v, made[3][4].size() / 3])


## Down a street at the high tier: what this adds to one view.
func _budget(t, w, p, name: String, from: Vector3, to: Vector3) -> void:
	p.teleport(from - U * 1.6, false)
	w.settle(from)
	await t.frames(3)
	w.trim.prepare(true)
	await t.frames(1)
	var eye := Camera3D.new()
	eye.fov = 50.0
	eye.far = 900.0
	w.root.add_child(eye)
	eye.look_at_from_position(from, to)
	var draws := 0
	var tris := 0
	var by := {}
	for n in w.root.find_children("*", "MeshInstance3D", true, false):
		var layer: int = Parts.NAMES.find(str(n.name).get_slice("_", 0))
		if layer < 0 or layer == Parts.SHADE or not n.is_visible_in_tree():
			continue
		var box: AABB = n.global_transform * n.get_aabb()
		var far := box.get_center().distance_to(from)
		if far > n.visibility_range_end or far < n.visibility_range_begin:
			continue
		var seen := true
		for plane: Plane in eye.get_frustum():
			seen = seen and plane.distance_to(box.get_support(-plane.normal)) <= 0.0
		if seen:
			var some: int = n.mesh.surface_get_array_index_len(0) / 3
			draws += 1
			tris += some
			by[Parts.NAMES[layer]] = by.get(Parts.NAMES[layer], 0) + some
	eye.free()
	t.ok(draws > (10 if w.trim.fronts.parts._reach[Parts.TRIM] > 0.0 else 4) and draws <= 60 and tris <= 250000, "%s adds %d draws, %d triangles %s" % [name, draws, tris, by])


## A square of trim or of roofs is there while the camera is near enough to see it, and no longer; where a square of roofs
## ends its crest begins.
func _squares(t, parts) -> void:
	var up := []
	for at: Vector3 in [STREET, STREET + Vector3(150, 0, 40), STREET]:
		parts.prepare(true, at)
		var here := 0
		var missing := 0
		var idle := 0
		for lot in parts._lots:
			var roofs := {}
			for q in lot.squares:
				var d: float = at.distance_to(at.clamp(q.lo, q.hi)) - parts._reach[q.layer]
				here += int(q.node != null)
				missing += int(q.node == null and d < 0.0)
				idle += int(q.node != null and d > 2.0 * Parts.AHEAD)
				if q.layer == Parts.ROOF:
					roofs[q.lo] = q
			for q in lot.squares:
				if q.layer == Parts.CREST and q.node and roofs.has(q.lo) and roofs[q.lo].node:
					var near: MeshInstance3D = roofs[q.lo].node
					missing += int(q.hi != roofs[q.lo].hi or q.node.visibility_range_begin != near.visibility_range_end)
		t.ok(missing == 0 and idle == 0, "round %s: %d squares are up, %d missing, %d too many" % [at, here, missing, idle])
		up.append(here)
	t.ok(up[0] == up[2] or absi(up[0] - up[2]) < 40, "the same squares after a walk round the block %s" % [up])
