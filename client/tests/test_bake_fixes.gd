extends RefCounted
## What data/world_fixes.json corrects in the bake (systems/world/bake_fixes.gd, world.gd), seen where she walks: no field
## stones in the quarry's rubble heap, no oriel roof coming up through a balcony, nobody walking through a market stall, a
## fountain's pillar, a flower pot or a banner's pole, no fence hanging over a slope, and the globes of the street lamps are
## glass instead of flat discs, and the roofs of the country's houses hold her where they are drawn.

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
	_numbers()
	_written()
	_stalls()
	_fountain()
	_posts_and_pots(g.data("world_fixes", {}).get("solids", {}))
	await _town_pieces(g)
	_fences(g.data("world_fixes", {}).get("fit", {}))
	await _roofs(g.data("world_fixes", {}).get("roofs", {}))
	await _landmarks()
	W.settle(home)
	await t.settle_crowds()


## What the landmarks of the country draw stops her: from a few steps off to the middle of the thing, at her chest. She walked
## through every one of these.
const LANDMARKS := {
	"a rock of the great falls": [Vector3(-306, 96, -740), Vector3(-306.4, 96, -758)],
	"the sheep's wall": [Vector3(-1381.5, 32.6, -524.6), Vector3(-1386.4, 32.7, -529.2)],
	"the hermit's woodpile": [Vector3(-743.5, 49.1, -571.0), Vector3(-740.1, 48.9, -574.7)],
	"a haystack": [Vector3(-1018.3, 28.2, -876.5), Vector3(-1018.3, 28.2, -871.6)],
	"a pier of the aqueduct": [Vector3(-1146.6, 36, 268.0), Vector3(-1146.6, 36, 261.4)],
	"a rock of the west tor": [Vector3(-1073.0, 37.4, -120.0), Vector3(-1079.2, 37.2, -120.9)],
	"the trestle of the cove's boathouse": [Vector3(-1200.0, 2.0, 599), Vector3(-1200.0, 2.0, 592)],
	"the rack in the bee garden": [Vector3(-1618, 32.4, -38), Vector3(-1618, 32.4, -22)],
	"the stack on the sea pier": [Vector3(2366, 3.2, 347), Vector3(2360, 3.2, 347)],
}


func _landmarks() -> void:
	var through: Array = []
	for name: String in LANDMARKS:
		if name == "the stack on the sea pier" and t.root.get_node("G").quality.get("name") == "low":
			continue                                          # countryside.gd does not build it there
		var a: Vector3 = LANDMARKS[name][0]
		var b: Vector3 = LANDMARKS[name][1]
		W.reach(b)
		W.settle(b)
		await t.frames(2)
		var land: float = W.height_at(a.x, a.z)
		a.y = maxf(a.y, land + 0.6)
		if P.ray(a, b).is_empty():
			through.append(name)
	t.ok(through.is_empty(), "the landmarks of the country are solid (%s)" % ("through " + ", ".join(through) if through else "all %d" % LANDMARKS.size()))


## Over every slope, a third and two thirds of the way down: what stops a fall is the drawn roof, not the air over it.
func _roofs(rows: Dictionary) -> void:
	t.ok(rows.size() >= 9, "country houses with a roof of their own (%d chunks)" % rows.size())
	for key: String in rows:
		var bake = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/colliders/%s.json" % key))
		for r: Dictionary in rows[key]:
			var b: Array = bake.boxes.filter(func(q): return Vector2(q[0], q[3]).distance_to(Vector2(r.at[0], r.at[1])) < 0.02)[0]
			W.reach(Vector3(b[0], b[2], b[3]))
			W.settle(Vector3(b[0], b[2], b[3]))
			await t.frames(2)
			var off := 0.0
			for v: float in [-0.66, -0.33, 0.33, 0.66]:
				var p := Vector3(b[0], 0, b[3]) + Basis(Vector3.UP, b[6]) * Vector3(b[4] * 0.3, 0, b[5] * v)
				var want: float = r.top if r.has("top") else r.ridge - r.slope * absf(b[5] * v)
				var hit: Dictionary = P.ray(Vector3(p.x, b[2] + 6.0, p.z), Vector3(p.x, b[1], p.z))
				off = maxf(off, absf(hit.get("position", Vector3.ZERO).y - want))
			t.ok(off < 0.06, "the roof at (%d, %d) holds her where it is drawn (%.2f m off)" % [b[0], b[3], off])


func _globes() -> void:
	var m := W.material(37) as ShaderMaterial
	t.ok(m != null and m.shader.resource_path.get_file() in ["glow.gdshader", "glow_glass.gdshader"], "a witch light is lit glass")   # the look's lamp glass, else the world's own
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


## What the game would have to read back from the streamed meshes is written down, and each mesh gets its own notes.
func _written() -> void:
	const Tool := preload("res://tools/world/mesh_notes.gd")
	var now: Dictionary = Tool.table(W.bake_fixes)
	t.ok(var_to_bytes(now) == var_to_bytes(W._notes._rows), "data/mesh_notes.bin is of these chunks and parts (tools/world/mesh_notes.gd)")
	var kinds := {}
	for file: String in now:
		var scene: Node3D = (load(Tool.Notes.DIR + file) as PackedScene).instantiate()
		W._notes.hand_out(Tool.Notes.DIR + file, scene)
		for at: String in now[file]:
			for what: String in now[file][at]:
				kinds[what] = kinds.get(what, 0) + int(scene.get_node(at).get_meta(what) == now[file][at][what])
		scene.free()
	t.ok(kinds.get("parcel", 0) >= 25 and kinds.get("moss", 0) >= 7 and kinds.get("lantern_spots", 0) >= 10, "fields, moss and lanterns are among them (%s)" % kinds)


## What the cuts take is known by number, for the mesh and for the welded one its shadow is drawn from.
func _numbers() -> void:
	const Runs := preload("res://tools/world/cut_runs.gd")
	var now: Dictionary = Runs.table(W.bake_fixes)
	t.eq(JSON.stringify(now, "", true), FileAccess.get_file_as_string(W.bake_fixes.RUNS).strip_edges(), "data/cut_runs.json is of these cuts and chunks (tools/world/cut_runs.gd)")
	var seen := 0
	for key: String in now:
		for name: String in now[key]:
			var row: Dictionary = now[key][name]
			var many := [0, 0]
			for k in 2:
				for r: Array in row[["runs", "shade"][k]]:
					many[k] += int(r[1]) / 3
			seen += many[0]
			t.eq(many[1], many[0], "%s %s loses the same triangles in its shadow" % [key, name])
	t.ok(seen > 700, "%d triangles go" % seen)


## Straight down onto each balcony: its boards, not the ridge of a roof.
func _balconies(cuts: Dictionary) -> void:
	var seen := 0
	var bare := 0
	for key: String in cuts:
		if not cuts[key].any(func(r): return int(r.wm) == 46):
			continue
		var first: Array = cuts[key][0].box
		W.settle(Vector3(first[0], first[1], first[2]))
		var chunk: Node3D = W._static[key]   # the picture goes again with the next frame, the solids stay a few seconds
		var drawn: PackedVector3Array = _points(chunk, "wm46", chunk.transform)
		await t.frames(2)
		t.ok(not drawn.is_empty(), "%s keeps its other little roofs" % key)
		for r: Dictionary in cuts[key]:
			if int(r.wm) != 46:
				continue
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


## The square's fountain: no trough in its basin, and nobody stands in its pillar.
func _fountain() -> void:
	var at := Vector3(-2165, 30, -516)
	W.settle(at)
	var chunk: Node3D = W._static["1_8"]
	var trough := AABB(Vector3(-2168.0, 30.05, -515.4), Vector3(0.8, 1.0, 2.1))
	var left := Array(_points(chunk, "wm15", chunk.transform)) + Array(_points(chunk, "wm16", chunk.transform))
	t.ok(left.size() > 3000 and not left.any(trough.has_point), "no flower trough stands in the fountain's basin")
	for i: int in [0, 1, 2, 3, 4, 6, 7]:   # 5: the other trough, outside the rim
		var d := Vector3(sin(i * TAU / 8.0), 0, cos(i * TAU / 8.0))
		var rim: Dictionary = P.ray(at + d * 5.0 + Vector3.UP * 0.4, at + Vector3.UP * 0.4)
		t.ok(absf(rim.position.distance_to(at + Vector3.UP * 0.4) - 3.75) < 0.1, "the basin alone stops her at %d" % i)
	for other: Vector3 in [at, Vector3(-2308, 30, -564), Vector3(-2010, 30, -560)]:
		W.settle(other)
		t.ok(not W.fit(other + Vector3(0.7, 0.97, 0), 0.2, 1.4) and W.fit(other + Vector3(1.9, 0.97, 0), 0.2, 1.2), "the pillar of the fountain at %s is solid" % other)
	# its lanterns hang on crooks from the rim (1.0 m up) on: no height between rim and lantern without a piece of iron
	var kit = W.details._kit(["fountain", at.x, at.z, 0.0, at.y], func(_x, _z): return at.y)
	t.eq(kit._lamps.size(), 4, "four lanterns stand round the basin")
	for lamp: Vector3 in kit._lamps:
		var high: Array = [0.95, lamp.y]
		for v: Vector3 in kit._p:
			if Vector2(v.x - lamp.x, v.z - lamp.z).length() < 0.5 and v.y > 0.95 and v.y < lamp.y:
				high.append(v.y)
		high.sort()
		var gap := 0.0
		for k in high.size() - 1:
			gap = maxf(gap, high[k + 1] - high[k])
		t.ok(gap < 0.45, "a lantern of the fountain does not hang in the air (%.2f m of nothing)" % gap)


## Banner poles and flower pots stop her where they are drawn. Phones leave the banners and the lane's pots out.
func _posts_and_pots(solids: Dictionary) -> void:
	var drawn: bool = not t.root.get_node("G").quality.get("compact_world", false)
	W.settle(Vector3(-2160, 30, -500))
	for q: Array in [[-2164.75, -497.0], [-2155.25, -497.0], [-2164.75, -486.2], [-2155.25, -475.4], [-2170.59, -510.41], [-2159.41, -521.59]]:
		var hit: Dictionary = P.ray(Vector3(q[0], 31.4, q[1] + 1.0), Vector3(q[0], 31.4, q[1]))
		t.ok(not hit.is_empty() and absf(hit.position.z - q[1] - 0.1) < 0.03 if drawn else hit.is_empty(), "the banner's pole at %s stops her where it is drawn" % [q])
	var pots := 0
	for key: String in solids:
		var here: Array = solids[key].filter(func(r): return r.get("kit") == "pot")
		if here.is_empty():
			continue
		W.settle(Vector3(here[0].at[0], here[0].at[1], here[0].at[2]))
		for r: Dictionary in here:
			pots += 1
			var at := Vector3(r.at[0], r.at[1] + 0.3, r.at[2])
			var open := 0
			for i in 8:
				var from := at + Vector3(sin(i * TAU / 8.0), 0, cos(i * TAU / 8.0)) * 0.34
				var hit: Dictionary = P.ray(from, at)
				if not hit.is_empty() and absf(hit.position.distance_to(at) - 0.24) < 0.03:
					open += 1
			t.ok(open >= 4, "the pot at %s stops her from the street" % at)
	t.eq(pots, 13, "flower pots at the doors")
	W.settle(Vector3(-1250, 50, 430))
	t.ok(W.fit(Vector3(-1253.37, 50.02, 422.86), 0.2, 1.2) != drawn, "nor does she walk through a pot of the flower lane")


## What the second episode sets up in the city, here without its journey.
func _town_pieces(g) -> void:
	g.sys("story").beats.build()
	var stage = load("res://systems/story/client/ep2_lib.gd").stage()
	var alone: bool = stage.area("town") == null
	stage.ensure("town")
	await t.frames(3)
	var gate: Vector3 = g.sys("story").anchor("signs")
	var inn: Vector3 = stage.place("c_e2_terrace")
	var ground := Vector3(1, 0, 1)
	# [what, where it stands, from there to a place where nothing is in her way]
	for q: Array in [["a sign by the gate", gate + Vector3(-0.8, 0.02, 0), Vector3(0, 0, 1.2)], ["the other sign", gate + Vector3(0.8, 0.02, 0), Vector3(0, 0, 1.2)],
			["the terrace's table", inn + Vector3(0, 0.02, 0), Vector3(0, 0, 1.4)], ["its chair", inn + Vector3(0.9, 0.02, -0.3), Vector3(0, 0, 1.7)],
			["an awning's pole", stage.place("c_e2_awning1") * ground + Vector3(0, 30.1, 0), Vector3(0.8, 0, 0)],
			["the kitchen's sill", stage.place("c_e2_kitchen") * ground + Vector3(stage.HATCH - 0.25, 30.1, 0), Vector3(-1.2, 0, 0)],
			["the copyist's desk", stage.place("c_e2_scribeSeat") + Vector3(stage.WALL - 0.35, 0.02, 0), Vector3(-1.0, 0, 0)]]:
		W.settle(q[1])
		t.ok(not W.fit(q[1], 0.2, 1.4), "%s is solid" % q[0])
		t.ok(W.fit(q[1] + q[2], 0.2, 1.4), "she can stand beside %s" % q[0])
	# neither stands off its house: the hatch hung in the lane, the balcony a metre before the wall
	for q: Array in [["the kitchen hatch", stage.place("c_e2_kitchen") + Vector3(0, 1.6, 0), stage.HATCH],
			["the copyist's balcony", stage.place("c_e2_scribeSeat") + Vector3(0, 0.3, 1.0), stage.WALL]]:
		W.settle(q[1])
		await t.frames(2)
		var hit: Dictionary = P.get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q[1], q[1] + Vector3(4, 0, 0)))
		var off: float = float(hit.position.x) - float(q[1].x) - float(q[2]) if hit else INF
		t.ok(absf(off) < 0.12, "%s stands at its wall (%.2f m off)" % [q[0], off])
	var edge: Vector3 = stage.place("c_e2_scribeSeat") + Vector3(stage.WALL - 0.1, 0.5, 1.0)
	var floor_hit: Dictionary = P.get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(edge, edge + Vector3(0, -1, 0)))
	t.ok(not floor_hit.is_empty(), "and its floor reaches the wall")
	# the laundry's lines run from wall to wall (they began in the air over the balcony)
	var lb := Transform3D(Basis(Vector3.UP, float(stage.S.layer.face("c_e2_laundry")) - PI), stage.place("c_e2_laundrySeat"))
	W.settle(lb.origin)
	await t.frames(2)
	for k in 3:
		var from := lb * Vector3(-3.0 + k * 3.0, 1.95 + 0.3 * k, -1.0)
		for way: Array in [[1.0, 1.0 + stage.LAUNDRY_LINES[k][0]], [-1.0, stage.LAUNDRY_LINES[k][1] - 1.0]]:
			var wall: Dictionary = P.get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + lb.basis.z * way[0] * 12.0))
			var gap: float = from.distance_to(wall.position) - float(way[1]) if wall else INF
			t.ok(absf(gap) < 0.15, "line %d of the laundry is tied to a wall (%.2f m off)" % [k, gap])
	# the notice of the third chapter hangs on the belfry with its whole width (it stood out past the corner)
	var note: Vector3 = g.sys("story").anchor("c_e3_notice")
	W.settle(note)
	await t.frames(2)
	for z: float in [-0.6, 0.6]:
		var before := Vector3(note.x - 0.5, W.height_at(note.x, note.z) + 1.6, note.z + z)
		var behind: Dictionary = P.get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(before, before + Vector3(0.9, 0, 0)))
		t.ok(not behind.is_empty(), "the town's notice has the belfry behind it at %.1f m" % z)
	if alone:
		stage._drop("town")
	await _vine_walls(g.sys("story").layer.module("ep3"))


## The trunks the vines of the grey lane are strung on stand on its shoulders (one hung 0.4 m over the grass), and they stay
## when the vines have burnt.
func _vine_walls(X) -> void:
	X.wood._build2()
	await t.frames(3)
	for w: Dictionary in X.wood.walls:
		W.settle(w.pos)
		X.wood._wall_whole(w, false)
		await t.frames(2)
		var trunks: Array = w.node.get_children().filter(func(n): return n is MeshInstance3D)
		t.eq(trunks.size(), 2, "a wall of vines has two trunks")
		for trunk: Node3D in trunks:
			var at := trunk.global_position
			var land: float = W.height_at(at.x, at.z)
			t.ok(at.y - trunk.scale.y * 0.5 < land, "a trunk stands on the land (%.2f m)" % (at.y - trunk.scale.y * 0.5 - land))
			t.ok(not W.fit(Vector3(at.x, land + 0.3, at.z), 0.2, 1.4), "and is solid without its vines")
	X.props.stand(X.wood.g2, false)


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
