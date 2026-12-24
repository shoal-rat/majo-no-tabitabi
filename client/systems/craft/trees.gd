extends RefCounted
## Fellable trees (web src/world/flora/life.js: onTreeHit, chop, fell, landTree, restoreWreck). The trees are the
## world's baked MultiMesh instances; this reads the same instance files (assets/world/instances*.json), finds a tree
## by position, and when it falls:
##   - hides that instance in the world's MultiMeshes (again whenever the chunk streams back in),
##   - switches its trunk collider off in the world's chunk body,
##   - draws the falling tree as a one-instance copy of the same row (same colour, land multiplier, look),
##   - drops it as a Jolt rigid body hinged at the stump (systems/physics): the blow gives the trunk just the spin that
##     brings it down in the web's time on flat ground, gravity does the rest; it falls further down a slope, sooner
##     up one, its crown strikes the ground, the hinge wood tears and it bounces and settles,
##   - leaves a stump and lays 1–2 `log` parts (craft parts) along the trunk where it lies, moving as it moved,
##   - keeps a wreck record (FELLED / CHARRED) with the fall direction and its logs: the rewind runs it backwards.
## Chopping: her ordinary blows wear a trunk down (CHOP × power, falls at 1 + 2.5 × trunk radius × scale); strong
## blows fell at once. Story places are guarded by `guard_at(x, z)` callables (story registers them).

const FELLED := 2
const CHARRED := 1
const DIR := "res://assets/world/"
const CHAR0 := Color(0.12, 0.1, 0.09)
const CHAR1 := Color(0.35, 0.32, 0.3)
const STUMP_CAP := 192
const HINGE_Y := 0.6              # m: the hinge (the stump's top) above the foot
const FALL_TO := 1.42             # rad: the angle the web's scripted fall ended at (the crown on the ground)
const SETTLE := 0.4               # s the trunk bounces and settles after its crown strikes, before it is logs
const LAYER_PART := 16
const TreeKit := preload("res://systems/world/tree_kit.gd")

var C
var W
var guards: Array = []            # Callable(x, z) -> bool: true = never chopped / felled here (story places)
var wrecks: Dictionary = {}       # tree id -> record
var _protos: Dictionary = {}      # tree proto id -> {h, trunk_r, detail}
var _index: Dictionary = {}       # "<flooded?>|key" -> chunk tree list
var _inst_rows: Dictionary = {}
var _fl_rows: Dictionary = {}
var _chops: Dictionary = {}       # tree id -> {k, t}
var _anims: Array = []
var _hooked := false
var _recheck := 0.0
var _stump_mesh: CylinderMesh
var _stump_top: CylinderMesh


func _init(c) -> void:
	C = c
	W = G.sys("world")
	var pj = _json("protos.json")
	if pj is Dictionary:
		var ids := {}
		for row in pj.get("protos", []):
			ids[str(row.id)] = row
		for id in ids:
			var row: Dictionary = ids[id]
			var d = row.get("def")
			if str(row.get("kind", "")) == "flora" and d is Dictionary and str(d.get("kind", "")) == "tree":
				_protos[id] = {"h": float(row.get("height", 6.0)), "trunk_r": float(d.get("trunkR", 0.3)),
					"detail": id + "_detail" if ids.has(id + "_detail") else ""}
	# the world's own chunk tables (dry and flooded), keyed by chunk
	if W and "_inst" in W:
		_inst_rows = W._inst
		_fl_rows = W._fl_inst
	else:
		var ij = _json("instances.json")
		for row in (ij.get("chunks", []) if ij is Dictionary else []):
			_inst_rows[str(row.key)] = row
	_stump_mesh = CylinderMesh.new()
	_stump_mesh.top_radius = 0.42
	_stump_mesh.bottom_radius = 0.55
	_stump_mesh.height = 0.6
	_stump_mesh.radial_segments = 10
	_stump_top = CylinderMesh.new()
	_stump_top.top_radius = 0.36
	_stump_top.bottom_radius = 0.4
	_stump_top.height = 0.04
	_stump_top.radial_segments = 10


static func _json(rel: String):
	var p := DIR + rel
	if not FileAccess.file_exists(p):
		return {}
	var v = JSON.parse_string(FileAccess.get_file_as_string(p))
	return v if v != null else {}


# ---- the instance index -------------------------------------------------------------------------------------------

func _flooded(key: String) -> bool:
	return W != null and W.has_method("_use_flooded") and W._use_flooded(key) and _fl_rows.has(key)


func _key(x: float, z: float) -> String:
	return W.chunk_key(x, z) if W and W.has_method("chunk_key") else "%d_%d" % [int(floor((x + 2560.0) / 256.0)), int(floor((z + 2560.0) / 256.0))]


## Trees of one chunk: [{id, key, proto, block, i, xf: Transform3D, x, y, z, h, trunk_r, s, detail: [block, i]}]
func _chunk(key: String) -> Array:
	var fl := _flooded(key)
	var ck := ("f|" if fl else "d|") + key
	if _index.has(ck):
		return _index[ck]
	var out := []
	_index[ck] = out
	var row = _fl_rows.get(key) if fl else _inst_rows.get(key)
	if not (row is Dictionary):
		return out
	var bytes := FileAccess.get_file_as_bytes(DIR + ("flooded/" if fl else "") + "instances/" + str(row.file))
	if bytes.is_empty():
		return out
	var details := {}   # proto -> {rounded xz -> [block, i]}
	var blocks: Array = row.get("blocks", [])
	for bi in blocks.size():
		var b: Dictionary = blocks[bi]
		var pid := str(b.proto)
		if not pid.ends_with("_detail"):
			continue
		var f := bytes.slice(int(b.offset), int(b.offset) + int(b.count) * int(b.stride) * 4).to_float32_array()
		var ids := PackedInt32Array()
		f = W.fix_block(key, pid, f, int(b.stride), ids)
		var m := {}
		for i in f.size() / int(b.stride):
			var o := i * int(b.stride)
			var dxf := Transform3D(Basis(Vector3(f[o], f[o + 4], f[o + 8]), Vector3(f[o + 1], f[o + 5], f[o + 9]), Vector3(f[o + 2], f[o + 6], f[o + 10])),
				Vector3(f[o + 3], f[o + 7], f[o + 11]))
			m["%d_%d" % [roundi(f[o + 3] * 10.0), roundi(f[o + 11] * 10.0)]] = [bi, i if ids.is_empty() else ids[i], int(b.count), dxf,
				Color(f[o + 12], f[o + 13], f[o + 14], f[o + 15]), Color(f[o + 16], f[o + 17], f[o + 18], f[o + 19]), pid]
		details[pid] = m
	for bi in blocks.size():
		var b: Dictionary = blocks[bi]
		var pid := str(b.proto)
		if not _protos.has(pid):
			continue
		var pr: Dictionary = _protos[pid]
		var species := TreeKit.species_of(pid)
		var f := bytes.slice(int(b.offset), int(b.offset) + int(b.count) * int(b.stride) * 4).to_float32_array()
		var stride := int(b.stride)
		var ids := PackedInt32Array()
		f = W.fix_block(key, pid, f, stride, ids)
		for row_i in f.size() / stride:
			var i := row_i if ids.is_empty() else ids[row_i]
			var o := row_i * stride
			var bas := Basis(Vector3(f[o], f[o + 4], f[o + 8]), Vector3(f[o + 1], f[o + 5], f[o + 9]), Vector3(f[o + 2], f[o + 6], f[o + 10]))
			var org := Vector3(f[o + 3], f[o + 7], f[o + 11])
			var s := bas.y.length()
			var col := Color(f[o + 12], f[o + 13], f[o + 14], f[o + 15])
			if species != "":   # the tint the grove gives it, so a fallen or rewound tree keeps its colour
				var leaf := TreeKit.leaf(species, org.x, org.z, Vector3(col.r, col.g, col.b))
				col = Color(leaf.x, leaf.y, leaf.z, col.a)
			var det = null
			if pr.detail != "" and details.has(pr.detail):
				det = details[pr.detail].get("%d_%d" % [roundi(org.x * 10.0), roundi(org.z * 10.0)])
			out.append({"id": "%s:%s:%d" % [key, pid, i], "key": key, "proto": pid, "block": bi, "i": i, "count": int(b.count),
				"xf": Transform3D(bas, org), "x": org.x, "y": org.y, "z": org.z, "s": s, "h": pr.h * s,
				"trunk_r": pr.trunk_r * s, "detail": det,
				"col": col, "cus": Color(f[o + 16], f[o + 17], f[o + 18], f[o + 19])})
	return out


## Standing trees within r of pos: [{id, pos, height, trunk_r}].
func near(pos: Vector3, r: float) -> Array:
	var out := []
	for t in _trees_in(pos, r):
		if not wrecks.has(t.id):
			out.append({"id": t.id, "pos": Vector3(t.x, t.y, t.z), "height": t.h, "trunk_r": t.trunk_r})
	return out


func _trees_in(pos: Vector3, r: float) -> Array:
	var out := []
	var seen := {}
	for dx in [-r, 0.0, r]:
		for dz in [-r, 0.0, r]:
			var k := _key(pos.x + dx, pos.z + dz)
			if seen.has(k):
				continue
			seen[k] = true
			for t in _chunk(k):
				if Vector2(t.x - pos.x, t.z - pos.z).length() <= r:
					out.append(t)
	return out


## The standing tree nearest pos (horizontal distance to the trunk ≤ maxd beyond its radius), or {}.
func find(pos: Vector3, maxd := 1.5) -> Dictionary:
	var best := {}
	var bd := INF
	for t in _trees_in(pos, maxd + 3.0):
		if wrecks.has(t.id):
			continue
		var d: float = Vector2(t.x - pos.x, t.z - pos.z).length() - t.trunk_r
		if d < bd and d <= maxd:
			bd = d
			best = t
	return best


func _guarded(x: float, z: float) -> bool:
	for gfn in guards:
		if gfn.is_valid() and gfn.call(x, z):
			return true
	return false


# ---- hits, chopping, felling ----------------------------------------------------------------------------------------

## An element met a trunk (magic calls craft.tree_hit). Strong blows fell at once, weaker player blows chop.
func hit(pos: Vector3, el: String, power: float, info: Dictionary = {}) -> bool:
	var t := find(pos, 1.5)
	if t.is_empty():
		return false
	var strong: bool = (el == "thunder" and (info.get("split", false) or power >= 0.6)) or (el == "earth" and power >= 0.9) \
		or info.get("heavy", false) or (el == "fire" and power >= 2.2) or (el == "wind" and power >= 1.6)
	if not strong:
		return _chop(t, el, power, info)
	var dir := Vector3.ZERO
	if el == "wind" and info.get("dir") is Vector3:
		dir = info.dir
	elif info.get("blast") is Vector3:
		dir = Vector3(t.x, 0, t.z) - Vector3(info.blast.x, 0, info.blast.z)
	return fell(t, dir, {"splinter": el == "thunder" or el == "earth" or info.get("heavy", false), "char": el == "thunder" or el == "fire"})


func _chop(t: Dictionary, el: String, power: float, info: Dictionary) -> bool:
	var base := float(CraftData.CHOP.get(el, 0.0))
	if base <= 0.0 or str(info.get("team", "")) != "player" or _guarded(t.x, t.z):
		return false
	var now: float = C.time
	var c: Dictionary = _chops.get(t.id, {"k": 0.0, "t": now})
	if now - float(c.t) > 20.0:
		c.k = 0.0
	c.t = now
	c.k = float(c.k) + base * clampf(power / 0.35 if el == "sun" else power, 0.4, 1.6)
	var hp := 1.0 + float(t.trunk_r) * 2.5
	var at := Vector3(t.x, t.y + 1.1, t.z)
	C._fx("wood_break", at, {"scale": 0.45})
	C._sfx("hit_wood", at, 0.7)
	if float(c.k) < hp:
		_chops[t.id] = c
		G.emit("flora:chop", {"id": t.id, "k": snappedf(float(c.k) / hp, 0.01)})
		return true
	_chops.erase(t.id)
	var P = G.sys("player")
	var src: Vector3 = info.get("from", P.pos if P else Vector3(t.x, 0, t.z + 1))
	return fell(t, Vector3(t.x - src.x, 0, t.z - src.z), {"splinter": false, "char": false})


func fell_at(pos: Vector3, dir: Vector3, opts: Dictionary = {}) -> bool:
	var t := find(pos, 1.5)
	return not t.is_empty() and fell(t, dir, opts)


## Fell tree t toward dir. opts.splinter: the trunk bursts; opts.char: the stump is burnt black.
func fell(t: Dictionary, dir: Vector3, opts: Dictionary = {}) -> bool:
	if wrecks.has(t.id) or _guarded(t.x, t.z):
		return false
	var d := Vector3(dir.x, 0, dir.z)
	if d.length_squared() < 1e-6:
		var a := randf() * TAU
		d = Vector3(cos(a), 0, sin(a))
	d = d.normalized()
	var rec := {"id": t.id, "t": t, "bits": FELLED | (CHARRED if opts.get("char", false) else 0), "dir": d, "logs": [],
		"node": null, "stump": null, "cols": [], "state": "fell", "body": null, "joint": null, "land_t": -1.0}
	wrecks[t.id] = rec
	_hide(t, true)
	_collider(rec, true)
	rec.node = _tree_node(t, rec.bits & CHARRED)
	var dur := 1.1 + float(t.h) * 0.06
	_fall_body(rec, dur, float(opts.get("push", 1.0)))
	_anims.append({"type": "fell", "rec": rec, "t": 0.0, "dur": dur})
	_add_stump(rec)
	var at := Vector3(t.x, t.y + 1.2, t.z)
	C._fx("wood_break", at, {})
	C._sfx("wood_break", at, 1.0)
	_hook()
	G.emit("flora:fell", {"id": t.id, "pos": Vector3(t.x, t.y, t.z), "dir": d})
	return true


## A standing tree burnt out by ground fire: its colours go black (web CHARRED); the rewind washes it out.
func char_at(pos: Vector3) -> bool:
	var t := find(pos, 1.5)
	if t.is_empty() or _guarded(t.x, t.z):
		return false
	var rec := {"id": t.id, "t": t, "bits": CHARRED, "dir": Vector3.ZERO, "logs": [], "node": null, "stump": null, "cols": [], "state": "char"}
	wrecks[t.id] = rec
	_tint_k(t, 0.0)
	_hook()
	return true


## The standing trees burnt black within r of pos get their colours back over dur seconds. Returns how many.
func unchar(pos: Vector3, r: float, dur: float) -> int:
	var n := 0
	for rec: Dictionary in wrecks.values():
		if rec.state == "char" and Vector2(rec.t.x - pos.x, rec.t.z - pos.z).length() < r:
			restore(rec, dur)
			n += 1
	return n


# ---- the world's instances ------------------------------------------------------------------------------------------

func _holder(key: String) -> Node:
	# the world's own table: a chunk reloaded while its old holder is still being freed gets a renamed node
	if W and "_instances" in W:
		var h = W._instances.get(key)
		return h if h is Node and is_instance_valid(h) and not h.is_queued_for_deletion() else null
	return W.root.get_node_or_null("inst_" + key) if W and "root" in W and W.root else null


## Every MultiMeshInstance of the chunk that draws tree t (its proto parts and the close-up detail parts):
## [[mmi, index, original transform, colour, custom], ...]. Matched by the world's own proto meshes and the block's
## stream index. Only the ancient tree and the dead ones have blocks of their own; the rest stand in the grove.
func _mmis(t: Dictionary) -> Array:
	var out := []
	var h := _holder(t.key)
	if h == null:
		return out
	var main := _meshes(t.proto)
	var det = t.detail
	var dm := _meshes(det[6]) if det != null else []
	for c in h.get_children():
		if not (c is MultiMeshInstance3D):
			continue
		var mm: MultiMesh = (c as MultiMeshInstance3D).multimesh
		if mm == null:
			continue
		if main.has(mm.mesh) and mm.instance_count == int(t.count):
			out.append([c, int(t.i), t.xf, t.col, t.cus])
		elif det != null and dm.has(mm.mesh) and mm.instance_count == int(det[2]):
			out.append([c, int(det[1]), det[3], det[4], det[5]])
	return out


## The tree as the world draws it now: {xf, tint, land}, or {} while its chunk is not here.
func drawn(t: Dictionary) -> Dictionary:
	if _in_grove(t):
		return W.grove.tree(t.key, t.proto, int(t.i))
	for it in _mmis(t):
		var mm: MultiMesh = it[0].multimesh
		return {"xf": mm.get_instance_transform(it[1]), "tint": mm.get_instance_color(it[1]), "land": mm.get_instance_custom_data(it[1])}
	return {}


func _meshes(pid: String) -> Array:
	var out := []
	if W and W.has_method("_proto"):
		for part in W._proto(pid):
			out.append(part[0])
	return out


## The tree kit's species are drawn by world/grove.gd, all others by their own blocks.
func _in_grove(t: Dictionary) -> bool:
	return W != null and "grove" in W and W.grove.takes(str(t.proto))


func _hide(t: Dictionary, on: bool) -> void:
	if _in_grove(t):
		var at: Transform3D = t.xf
		W.grove.change(t.key, t.proto, int(t.i), Transform3D(Basis().scaled(Vector3.ONE * 1e-4), at.origin) if on else at)
		return
	if W and "botany" in W:
		W.botany.invalidate()
	for it in _mmis(t):
		var mm: MultiMesh = it[0].multimesh
		var xf: Transform3D = it[2]
		mm.set_instance_transform(it[1], Transform3D(Basis().scaled(Vector3.ONE * 1e-4), xf.origin) if on else xf)


## Colours toward charred: k 0 = charred, 1 = the instance's own.
func _tint_k(t: Dictionary, k: float) -> void:
	if _in_grove(t):
		var c := _char_k(t.col, t.cus, k)
		W.grove.change(t.key, t.proto, int(t.i), t.xf, c[0], c[1])
		return
	if W and "botany" in W:
		W.botany.invalidate()
	for it in _mmis(t):
		var mm: MultiMesh = it[0].multimesh
		var cu := _char_k(it[3], it[4], k)
		if mm.use_colors:
			mm.set_instance_color(it[1], cu[0])
		if mm.use_custom_data:
			mm.set_instance_custom_data(it[1], cu[1])


## A chunk streamed back in: hide its felled trees again, char its charred ones.
func _hook() -> void:
	if _hooked or W == null or not ("root" in W) or W.root == null:
		return
	_hooked = true
	W.root.child_entered_tree.connect(func(n: Node):
		if not wrecks.is_empty():
			_reapply_node.call_deferred(n))


## The world filed the new node under its chunk key after adding it (hence deferred).
func _reapply_node(n: Node) -> void:
	if not is_instance_valid(n) or not ("_instances" in W):
		return
	for key in W._instances:
		if W._instances[key] == n:
			_reapply(key)
			return


func _reapply(key: String) -> void:
	for id in wrecks:
		var rec: Dictionary = wrecks[id]
		if rec.t.key != key:
			continue
		if rec.bits & FELLED and rec.state != "rise":
			_hide(rec.t, true)
		elif rec.bits & CHARRED:
			_tint_k(rec.t, 0.0)


## Switch the trunk's collider in the world's chunk body off (on = felled) or back on.
func _collider(rec: Dictionary, off: bool) -> void:
	var t: Dictionary = rec.t
	if not off:
		var bodies: Array = W._bodies.values() if W and "_bodies" in W else []
		for c in rec.cols:
			if bodies.has(c[0]):
				PhysicsServer3D.body_set_shape_disabled(c[0], c[1], false)
		rec.cols = []
		return
	var space: PhysicsDirectSpaceState3D = C.root.get_world_3d().direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	q.collision_mask = 1
	q.collide_with_bodies = true
	for y in [0.8, 1.6, 2.6]:
		q.position = Vector3(t.x, t.y + y, t.z)
		for hit in space.intersect_point(q, 8):
			var o = hit.get("collider")
			if o is CraftPart or o is CharacterBody3D:
				continue
			var rid: RID = hit.rid
			var si: int = hit.shape
			var sh := PhysicsServer3D.body_get_shape(rid, si)
			var ty := PhysicsServer3D.shape_get_type(sh)
			if ty != PhysicsServer3D.SHAPE_CYLINDER or W._bodies.get(t.key) != rid:
				continue
			var sxf: Transform3D = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM) * PhysicsServer3D.body_get_shape_transform(rid, si)
			if Vector2(sxf.origin.x - t.x, sxf.origin.z - t.z).length_squared() > W.trunks.EPS * W.trunks.EPS:
				continue
			# A climbable boulder can share the anchor of a pine. Match
			# the tree's full height so cutting it leaves the rock intact.
			var size: Dictionary = PhysicsServer3D.shape_get_data(sh)
			if absf(float(size.height) - t.h - 1.0) > 0.03:
				continue
			PhysicsServer3D.body_set_shape_disabled(rid, si, true)
			rec.cols.append([rid, si])
			return


## The falling / rising tree: one-instance MultiMeshes with the instance's own row, under a pivot at its foot.
func _tree_node(t: Dictionary, charred: bool) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "fallen_" + str(t.id).replace(":", "_")
	C.root.add_child(pivot)
	var foot := Vector3(t.x, t.y, t.z)
	pivot.global_position = foot
	if _in_grove(t):
		for part in W.grove.body(str(t.proto)):
			var one := MultiMesh.new()
			one.transform_format = MultiMesh.TRANSFORM_3D
			one.use_colors = true
			one.use_custom_data = true
			one.mesh = part[0]
			one.instance_count = 1
			one.set_instance_transform(0, Transform3D((t.xf as Transform3D).basis, (t.xf as Transform3D).origin - foot))
			var node := MultiMeshInstance3D.new()
			node.multimesh = one
			node.material_override = part[1]
			node.extra_cull_margin = float(t.h)
			node.set_meta("cu", [t.col, t.cus])
			pivot.add_child(node)
	for it in [] if _in_grove(t) else _mmis(t):
		var src: MultiMeshInstance3D = it[0]
		var sm: MultiMesh = src.multimesh
		var xf: Transform3D = it[2]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = sm.use_colors
		mm.use_custom_data = sm.use_custom_data
		mm.mesh = sm.mesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(xf.basis, xf.origin - foot))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = src.material_override
		mi.extra_cull_margin = float(t.h)
		mi.set_meta("cu", [it[3], it[4]])
		pivot.add_child(mi)
		if W and "botany" in W:
			W.botany.on_pivot(pivot, src, mi)
	_recolour(pivot, 0.0 if charred else 1.0)
	return pivot


## The falling trunk as a rigid body: a capsule from the stump's top to 80 % of the height and a crown sphere, hinged
## to the world at the stump (HingeJoint3D, axis across the fall). Mass from the trunk's wood (craft density .55);
## centre of mass 42 % up, inertia of a rod with a spread crown. The start spin is solved so the pivot fall
## (I θ'' = m g l sin θ) reaches FALL_TO in `dur` on flat ground: the web's timing, real motion. `push` scales it.
func _fall_body(rec: Dictionary, dur: float, push: float) -> void:
	var t: Dictionary = rec.t
	var d: Vector3 = rec.dir
	var H := maxf(2.0, float(t.h))
	var tr := clampf(float(t.trunk_r), 0.08, 1.2)
	var foot := Vector3(t.x, t.y, t.z)
	var b := RigidBody3D.new()
	b.name = "trunk_" + str(t.id).replace(":", "_")
	b.collision_layer = LAYER_PART       # logs and props feel it; she does not (her layer is not in its mask)
	b.collision_mask = 1 | LAYER_PART
	b.continuous_cd = true
	b.can_sleep = false
	b.contact_monitor = true
	b.max_contacts_reported = 4
	b.gravity_scale = CraftData.GRAVITY / 9.8
	b.linear_damp = 0.05
	b.angular_damp = 0.15
	var pm := PhysicsMaterial.new()
	pm.friction = 0.85
	pm.bounce = 0.12
	b.physics_material_override = pm
	var trunk := CapsuleShape3D.new()
	trunk.radius = tr
	trunk.height = maxf(H * 0.8 - (HINGE_Y + 0.15), 2.0 * tr + 0.1)
	var c1 := CollisionShape3D.new()
	c1.shape = trunk
	c1.position = Vector3(0, HINGE_Y + 0.15 + trunk.height * 0.5, 0)
	b.add_child(c1)
	var crown := SphereShape3D.new()
	crown.radius = clampf(H * 0.15, 0.5, 2.8)
	var c2 := CollisionShape3D.new()
	c2.shape = crown
	c2.position = Vector3(0, H * 0.7, 0)
	b.add_child(c2)
	var L := H - HINGE_Y
	var lc := 0.42 * L                                    # centre of mass above the hinge
	b.mass = maxf(20.0, 0.55 * CraftData.MASS_SCALE * PI * tr * tr * H * 1.3)
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = Vector3(0, HINGE_Y + lc, 0)
	var ic := b.mass * L * L * 0.1                        # about the centre of mass: a rod (1/12) with a spread crown
	b.inertia = Vector3(ic, b.mass * tr * tr * 2.0, ic)
	C.root.add_child(b)
	b.global_transform = Transform3D(Basis(), foot)
	var pivot: Node3D = rec.node
	pivot.reparent(b, false)
	pivot.transform = Transform3D()
	# the hinge: its Z axis across the fall, at the stump's top, the trunk joined to the world
	var ax := Vector3(d.z, 0, -d.x).normalized()
	var j := HingeJoint3D.new()
	j.name = "hinge"
	C.root.add_child(j)
	j.global_transform = Transform3D(Basis(Vector3.UP.cross(ax).normalized(), Vector3.UP, ax), foot + Vector3(0, HINGE_Y, 0))
	j.node_a = j.get_path_to(b)
	j.exclude_nodes_from_collision = true
	# the start spin: pivot fall with k = m g l / (I_com + m l²); rotate about ax toward d (right hand: ax × up = d)
	var k := CraftData.GRAVITY * lc / (L * L * 0.1 + lc * lc)
	var w0 := _start_spin(k, dur * 0.97) * clampf(push, 0.5, 2.0)
	if ax.cross(Vector3.UP).dot(d) < 0.0:
		w0 = -w0
	# turning about the hinge, not about its centre of mass: the centre moves with ω × (com − hinge), else the joint
	# takes most of the spin away on its first step
	b.angular_velocity = ax * w0
	b.linear_velocity = (ax * w0).cross(Vector3(0, lc, 0))
	rec.body = b
	rec.joint = j
	rec.land_t = -1.0


## The spin w0 at θ0 = .03 rad that makes a pivot fall with θ'' = k sin θ reach FALL_TO in T seconds.
static func _fall_time(k: float, w0: float) -> float:
	var th0 := 0.03
	var n := 48
	var h := (FALL_TO - th0) / n
	var tt := 0.0
	for i in n:
		var th := th0 + (i + 0.5) * h
		tt += h / sqrt(maxf(1e-6, w0 * w0 + 2.0 * k * (cos(th0) - cos(th))))
	return tt


static func _start_spin(k: float, T: float) -> float:
	if _fall_time(k, 0.0) <= T:
		return 0.05
	var lo := 0.0
	var hi := 8.0
	for i in 24:
		var mid := (lo + hi) * 0.5
		if _fall_time(k, mid) > T:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


## The trunk's crown struck (or it hung up): the hinge tears, it bounces free for SETTLE s, then it is logs.
func _strike(rec: Dictionary) -> void:
	if rec.get("joint") and is_instance_valid(rec.joint):
		rec.joint.queue_free()
	rec.joint = null
	var b: RigidBody3D = rec.get("body")
	if b == null or not is_instance_valid(b):
		return
	var t: Dictionary = rec.t
	var H := float(t.h)
	var tip := b.global_transform * Vector3(0, H * 0.7, 0)
	C._fx("dust", tip, {"scale": 1.6})
	C._fx("leaves", tip, {"scale": clampf(H / 6.0, 0.8, 2.0)})
	C._sfx("rock_fall", tip, 0.7, 0.7)
	var cam = G.sys("camera")
	var P = G.sys("player")
	if cam and "shake" in cam and P:
		var k := clampf(1.0 - P.pos.distance_to(tip) / 40.0, 0.0, 1.0) * 0.25
		cam.shake = Vector3(randf_range(-k, k), randf_range(-k, k), 0)


func _fell_xf(rec: Dictionary, ang: float, sink: float, k: float) -> Transform3D:
	var d: Vector3 = rec.dir
	var ax := Vector3(d.z, 0, -d.x).normalized()
	var t: Dictionary = rec.t
	return Transform3D(Basis(ax, ang).scaled(Vector3.ONE * maxf(k, 0.02)), Vector3(t.x, t.y + 0.3 - sink, t.z))


func _add_stump(rec: Dictionary) -> void:
	var t: Dictionary = rec.t
	var s := clampf(float(t.trunk_r) / 0.45, 0.5, 1.8)
	var n := Node3D.new()
	n.name = "stump"
	var charred: bool = rec.bits & CHARRED
	var bark := CraftModels.mat(Color(0.18, 0.15, 0.13) if charred else Color(0.42, 0.3, 0.2), "wood")
	var ring := CraftModels.mat(Color(0.12, 0.1, 0.09) if charred else Color(0.82, 0.68, 0.46), "wood")
	var a := MeshInstance3D.new()
	a.mesh = _stump_mesh
	a.material_override = bark
	a.position.y = 0.3
	n.add_child(a)
	var b := MeshInstance3D.new()
	b.mesh = _stump_top
	b.material_override = ring
	b.position.y = 0.61
	n.add_child(b)
	C.root.add_child(n)
	var gy := minf(float(t.y), W.height_at(t.x, t.z)) if W else float(t.y)
	n.global_transform = Transform3D(Basis().scaled(Vector3(s, s * 0.9, s)), Vector3(t.x, gy - 0.05, t.z))
	rec.stump = n


func _land(rec: Dictionary) -> void:
	var t: Dictionary = rec.t
	var d: Vector3 = rec.dir
	var H := float(t.h)
	var b: RigidBody3D = rec.get("body")
	var live := b != null and is_instance_valid(b)
	# the trunk's axis and motion where it lies (the scripted angle when there is no body)
	var xf: Transform3D = b.global_transform if live else _fell_xf(rec, FALL_TO, 0.0, 1.0)
	var lv: Vector3 = b.linear_velocity if live else Vector3.ZERO
	var av: Vector3 = b.angular_velocity if live else Vector3.ZERO
	var com: Vector3 = xf * (b.center_of_mass if live else Vector3(0, H * 0.4, 0))
	if not live:
		C._fx("dust", xf * Vector3(0, H * 0.6, 0) + Vector3(0, 0.8, 0), {"scale": 1.6})
		C._sfx("rock_fall", xf * Vector3(0, H * 0.6, 0), 0.7, 0.7)
	# a log lies along its long local axis (z or x, by its model: part_models.gd): that axis along the trunk
	var a := xf.basis.y.normalized()
	var x := Vector3.UP.cross(a)
	x = x.normalized() if x.length_squared() > 1e-4 else Vector3(d.z, 0, -d.x)
	var lb := Basis(x, a.cross(x).normalized(), a)
	var hz = CraftModels.spec("log").get("half")
	if hz is Vector3 and (hz as Vector3).x > (hz as Vector3).z:
		var y := a.cross(x).normalized()
		lb = Basis(a, y, a.cross(y).normalized())
	var n := 2 if H > 7.0 else 1
	for k in n:
		var f := 0.35 if n == 1 else 0.22 + k * 0.32
		var p := xf * Vector3(0, H * f, 0)
		p.y = maxf(p.y, (W.height_at(p.x, p.z) if W else t.y) + 0.35)
		var part: CraftPart = C.spawn("log", p, {"basis": lb, "burning": rec.bits & CHARRED != 0})
		part.linear_velocity = lv + av.cross(p - com)
		part.angular_velocity = av
		rec.logs.append(part)
	C._fx("wood_break", xf * Vector3(0, H * 0.45, 0), {})
	# the drawn tree comes off the body and shrinks into the logs (rec.lay: where it lay, for the rewind)
	var pivot: Node3D = rec.node
	if live:
		b.collision_layer = 0
		b.collision_mask = 0
		if pivot and is_instance_valid(pivot):
			pivot.reparent(C.root, true)
		b.queue_free()
	rec.body = null
	if rec.get("joint") and is_instance_valid(rec.joint):
		rec.joint.queue_free()
	rec.joint = null
	rec.lay = pivot.global_transform if pivot and is_instance_valid(pivot) else xf


# ---- the rewind's side (web wreck API) ------------------------------------------------------------------------------

## Wrecked trees within r of (x, z) (not already rising).
func wrecks_near(x: float, z: float, r: float) -> Array:
	var out := []
	for id in wrecks:
		var rec: Dictionary = wrecks[id]
		if rec.state != "rise" and Vector2(rec.t.x - x, rec.t.z - z).length() <= r:
			out.append(rec)
	return out


## Run a wreck backwards over dur seconds: a felled tree rises (its logs are the rewind's to pull in), a charred one
## gets its colours back. Returns {kind: "rise" | "unchar", x, y, z, h} or {}.
func restore(rec: Dictionary, dur: float) -> Dictionary:
	var t: Dictionary = rec.t
	for i in range(_anims.size() - 1, -1, -1):
		if _anims[i].rec == rec:
			_anims.remove_at(i)
	if rec.bits & FELLED:
		if rec.get("body") and is_instance_valid(rec.body):
			# rewound mid-fall: the trunk stops where it is and rises from there
			if rec.node and is_instance_valid(rec.node):
				rec.node.reparent(C.root, true)
				rec.lay = rec.node.global_transform
			rec.body.queue_free()
		rec.body = null
		if rec.get("joint") and is_instance_valid(rec.joint):
			rec.joint.queue_free()
		rec.joint = null
		if rec.node == null or not is_instance_valid(rec.node):
			rec.node = _tree_node(t, rec.bits & CHARRED)
		rec.node.visible = true
		if rec.stump and is_instance_valid(rec.stump):
			rec.stump.queue_free()
		rec.stump = null
		rec.state = "rise"
		_anims.append({"type": "rise", "rec": rec, "t": 0.0, "dur": dur})
		return {"kind": "rise", "x": t.x, "y": t.y, "z": t.z, "h": t.h, "tree": true}
	rec.state = "rise"
	_anims.append({"type": "unchar", "rec": rec, "t": 0.0, "dur": dur})
	return {"kind": "unchar", "x": t.x, "y": t.y, "z": t.z, "h": t.h, "tree": true}


## The colours from charred (k 0) back to an instance's own (k 1).
func _char_k(col: Color, cus: Color, k: float) -> Array:
	return [Color(CHAR0.r, CHAR0.g, CHAR0.b, 0.0).lerp(col, k), Color(CHAR1.r, CHAR1.g, CHAR1.b, 0.0).lerp(cus, k)]


func _recolour(node: Node3D, k: float) -> void:
	for c in node.get_children():
		if c is MultiMeshInstance3D and c.has_meta("cu"):
			var own: Array = c.get_meta("cu")
			var cu := _char_k(own[0], own[1], k)
			var mm: MultiMesh = c.multimesh
			if mm.use_colors:
				mm.set_instance_color(0, cu[0])
			if mm.use_custom_data:
				mm.set_instance_custom_data(0, cu[1])


func _finish_rise(rec: Dictionary) -> void:
	_hide(rec.t, false)
	_collider(rec, false)
	if rec.node and is_instance_valid(rec.node):
		rec.node.queue_free()
	rec.node = null
	wrecks.erase(rec.id)


# ---- per frame ------------------------------------------------------------------------------------------------------

func update(dt: float) -> void:
	for i in range(_anims.size() - 1, -1, -1):
		var a: Dictionary = _anims[i]
		var rec: Dictionary = a.rec
		a.t += dt
		var u := minf(1.0, a.t / a.dur)
		if a.type == "unchar":
			# a burnt-out tree's colours come back, bark first
			_tint_k(rec.t, u * u * (3.0 - 2.0 * u))
			if u >= 1.0:
				wrecks.erase(rec.id)
				_anims.remove_at(i)
			continue
		var node: Node3D = rec.node
		if node == null or not is_instance_valid(node):
			_anims.remove_at(i)
			continue
		match a.type:
			"fell":
				var b: RigidBody3D = rec.get("body")
				if b == null or not is_instance_valid(b):
					# no body (it went away): the web's scripted fall
					node.global_transform = _fell_xf(rec, u * u * (1.6 - 0.6 * u) * FALL_TO, 0.0, 1.0)
					if u >= 1.0:
						_land(rec)
						_vanish(a)
					continue
				# Jolt moves it: watch for the crown striking the ground (or a hang-up), then settle, then logs
				var ang := b.global_basis.y.angle_to(Vector3.UP)
				if rec.land_t < 0.0 and ((ang > 0.6 and b.get_contact_count() > 0) or ang > 1.5 or a.t > a.dur + 0.3):
					rec.land_t = a.t
					_strike(rec)
				if rec.land_t >= 0.0 and (a.t - rec.land_t >= SETTLE or a.t > a.dur + 0.65):
					_land(rec)
					_vanish(a)
			"vanish":
				# it shrinks into the logs about its middle and sinks a little
				var lay: Transform3D = rec.get("lay", _fell_xf(rec, FALL_TO, 0.0, 1.0))
				var c := lay * Vector3(0, float(rec.t.h) * 0.45, 0)
				var k := maxf(1.0 - u, 0.02)
				node.global_transform = Transform3D(Basis().scaled(Vector3.ONE * k), c - c * k - Vector3(0, u * 0.5, 0)) * lay
				if u >= 1.0:
					node.visible = false
					rec.state = "down"
					_anims.remove_at(i)
			"rise":
				# the fall run backwards: from where it lay to standing, quick at first and settling upright
				var e := 1.0 - (1.0 - u) * (1.0 - u) * (1.0 - u)
				if rec.get("lay") is Transform3D:
					var lay: Transform3D = rec.lay
					var foot := Vector3(rec.t.x, rec.t.y, rec.t.z)
					var q := Quaternion(lay.basis.orthonormalized()).slerp(Quaternion.IDENTITY, e)
					node.global_transform = Transform3D(Basis(q), lay.origin.lerp(foot, e))
				else:
					node.global_transform = _fell_xf(rec, FALL_TO * (1.0 - e), 0.25 * (1.0 - e), 1.0)
				if rec.bits & CHARRED:
					_recolour(node, u)
				if u >= 1.0:
					_finish_rise(rec)
					_anims.remove_at(i)
	# the world streams colliders back in: keep the felled trunks' colliders off near her
	_recheck -= dt
	if _recheck <= 0.0 and not wrecks.is_empty():
		_recheck = 2.0
		var P = G.sys("player")
		var bodies: Array = W._bodies.values() if W and "_bodies" in W else []
		for id in wrecks:
			var rec: Dictionary = wrecks[id]
			if rec.bits & FELLED and rec.state != "rise" and P and P.pos.distance_to(Vector3(rec.t.x, rec.t.y, rec.t.z)) < 150.0:
				# the chunk body we switched the trunk off in may have been dropped and rebuilt since
				var live := false
				for c in rec.cols:
					if bodies.has(c[0]):
						live = true
				if not live:
					rec.cols = []
					_collider(rec, true)


func _vanish(a: Dictionary) -> void:
	a.type = "vanish"
	a.t = 0.0
	a.dur = 0.5


## Wreck records for the save ({id, bits, dir}); apply() puts them back after a load (no logs, no animation).
func records() -> Array:
	var out := []
	for id in wrecks:
		var r: Dictionary = wrecks[id]
		out.append({"id": id, "bits": r.bits, "dir": [r.dir.x, r.dir.z]})
	return out
