extends RefCounted
## Fellable trees (web src/world/flora/life.js: onTreeHit, chop, fell, landTree, restoreWreck). The trees are the
## world's baked MultiMesh instances; this reads the same instance files (assets/world/instances*.json), finds a tree
## by position, and when it falls:
##   - hides that instance in the world's MultiMeshes (again whenever the chunk streams back in),
##   - switches its trunk collider off in the world's chunk body,
##   - draws the falling tree as a one-instance copy of the same row (same colour, land multiplier, look),
##   - leaves a stump and lays 1–2 `log` parts (craft parts) where it lands,
##   - keeps a wreck record (FELLED / CHARRED) with the fall direction and its logs: the rewind runs it backwards.
## Chopping: her ordinary blows wear a trunk down (CHOP × power, falls at 1 + 2.5 × trunk radius × scale); strong
## blows fell at once. Story places are guarded by `guard_at(x, z)` callables (story registers them).

const FELLED := 2
const CHARRED := 1
const DIR := "res://assets/world/"
const CHAR0 := Color(0.12, 0.1, 0.09)
const CHAR1 := Color(0.35, 0.32, 0.3)
const STUMP_CAP := 192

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
		var m := {}
		for i in int(b.count):
			var o := i * int(b.stride)
			var dxf := Transform3D(Basis(Vector3(f[o], f[o + 4], f[o + 8]), Vector3(f[o + 1], f[o + 5], f[o + 9]), Vector3(f[o + 2], f[o + 6], f[o + 10])),
				Vector3(f[o + 3], f[o + 7], f[o + 11]))
			m["%d_%d" % [roundi(f[o + 3] * 10.0), roundi(f[o + 11] * 10.0)]] = [bi, i, int(b.count), dxf,
				Color(f[o + 12], f[o + 13], f[o + 14], f[o + 15]), Color(f[o + 16], f[o + 17], f[o + 18], f[o + 19]), pid]
		details[pid] = m
	for bi in blocks.size():
		var b: Dictionary = blocks[bi]
		var pid := str(b.proto)
		if not _protos.has(pid):
			continue
		var pr: Dictionary = _protos[pid]
		var f := bytes.slice(int(b.offset), int(b.offset) + int(b.count) * int(b.stride) * 4).to_float32_array()
		var stride := int(b.stride)
		for i in int(b.count):
			var o := i * stride
			var bas := Basis(Vector3(f[o], f[o + 4], f[o + 8]), Vector3(f[o + 1], f[o + 5], f[o + 9]), Vector3(f[o + 2], f[o + 6], f[o + 10]))
			var org := Vector3(f[o + 3], f[o + 7], f[o + 11])
			var s := bas.y.length()
			var det = null
			if pr.detail != "" and details.has(pr.detail):
				det = details[pr.detail].get("%d_%d" % [roundi(org.x * 10.0), roundi(org.z * 10.0)])
			out.append({"id": "%s:%s:%d" % [key, pid, i], "key": key, "proto": pid, "block": bi, "i": i, "count": int(b.count),
				"xf": Transform3D(bas, org), "x": org.x, "y": org.y, "z": org.z, "s": s, "h": pr.h * s,
				"trunk_r": pr.trunk_r * s, "detail": det,
				"col": Color(f[o + 12], f[o + 13], f[o + 14], f[o + 15]), "cus": Color(f[o + 16], f[o + 17], f[o + 18], f[o + 19])})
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
		"node": null, "stump": null, "cols": [], "state": "fell"}
	wrecks[t.id] = rec
	_hide(t, true)
	_collider(rec, true)
	rec.node = _tree_node(t, rec.bits & CHARRED)
	_anims.append({"type": "fell", "rec": rec, "t": 0.0, "dur": 1.1 + float(t.h) * 0.06})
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


# ---- the world's instances ------------------------------------------------------------------------------------------

func _holder(key: String) -> Node:
	# the world's own table: a chunk reloaded while its old holder is still being freed gets a renamed node
	if W and "_instances" in W:
		var h = W._instances.get(key)
		return h if h is Node and is_instance_valid(h) and not h.is_queued_for_deletion() else null
	return W.root.get_node_or_null("inst_" + key) if W and "root" in W and W.root else null


## Every MultiMeshInstance of the chunk that draws tree t (its proto parts and the close-up detail parts):
## [[mmi, index, original transform, colour, custom], ...]. Matched by the world's own proto meshes and the block's
## instance count (one block per proto and chunk), so it works whatever the renderer keeps.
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
		if mm.instance_count == int(t.count) and main.has(mm.mesh):
			out.append([c, int(t.i), t.xf, t.col, t.cus])
		elif det != null and mm.instance_count == int(det[2]) and dm.has(mm.mesh):
			out.append([c, int(det[1]), det[3], det[4], det[5]])
	return out


func _meshes(pid: String) -> Array:
	var out := []
	if W and W.has_method("_proto"):
		for part in W._proto(pid):
			out.append(part[0])
	return out


func _hide(t: Dictionary, on: bool) -> void:
	for it in _mmis(t):
		var mm: MultiMesh = it[0].multimesh
		var xf: Transform3D = it[2]
		mm.set_instance_transform(it[1], Transform3D(Basis().scaled(Vector3.ONE * 1e-4), xf.origin) if on else xf)


## Colours toward charred: k 0 = charred, 1 = the instance's own.
func _tint_k(t: Dictionary, k: float) -> void:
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
			if ty != PhysicsServer3D.SHAPE_CYLINDER and ty != PhysicsServer3D.SHAPE_CAPSULE and ty != PhysicsServer3D.SHAPE_BOX:
				continue
			var sxf: Transform3D = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM) * PhysicsServer3D.body_get_shape_transform(rid, si)
			if Vector2(sxf.origin.x - t.x, sxf.origin.z - t.z).length() > maxf(0.6, float(t.trunk_r) * 2.0):
				continue
			PhysicsServer3D.body_set_shape_disabled(rid, si, true)
			rec.cols.append([rid, si])


## The falling / rising tree: one-instance MultiMeshes with the instance's own row, under a pivot at its foot.
func _tree_node(t: Dictionary, charred: bool) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "fallen_" + str(t.id).replace(":", "_")
	C.root.add_child(pivot)
	var foot := Vector3(t.x, t.y, t.z)
	pivot.global_position = foot
	for it in _mmis(t):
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
	_recolour(pivot, 0.0 if charred else 1.0)
	return pivot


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
	var tip := Vector3(t.x + d.x * H * 0.6, 0, t.z + d.z * H * 0.6)
	tip.y = (W.height_at(tip.x, tip.z) if W else t.y) + 0.8
	C._fx("dust", tip, {"scale": 1.6})
	C._sfx("rock_fall", tip, 0.7, 0.7)
	var cam = G.sys("camera")
	var P = G.sys("player")
	if cam and "shake" in cam and P:
		var k := clampf(1.0 - P.pos.distance_to(tip) / 40.0, 0.0, 1.0) * 0.25
		cam.shake = Vector3(randf_range(-k, k), randf_range(-k, k), 0)
	var n := 2 if H > 7.0 else 1
	for k in n:
		var f := 0.35 if n == 1 else 0.22 + k * 0.32
		var px := float(t.x) + d.x * H * f
		var pz := float(t.z) + d.z * H * f
		var p: CraftPart = C.spawn("log", Vector3(px, (W.height_at(px, pz) if W else t.y) + 0.7, pz), {"yaw": atan2(d.x, d.z), "burning": rec.bits & CHARRED != 0})
		rec.logs.append(p)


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
				node.global_transform = _fell_xf(rec, u * u * (1.6 - 0.6 * u) * 1.42, 0.0, 1.0)
				if u >= 1.0:
					_land(rec)
					a.type = "vanish"
					a.t = 0.0
					a.dur = 0.5
			"vanish":
				node.global_transform = _fell_xf(rec, 1.42, u * 0.5, 1.0 - u)
				if u >= 1.0:
					node.visible = false
					rec.state = "down"
					_anims.remove_at(i)
			"rise":
				# the fall run backwards: from lying to standing, quick at first and settling upright
				var e := 1.0 - (1.0 - u) * (1.0 - u) * (1.0 - u)
				node.global_transform = _fell_xf(rec, 1.42 * (1.0 - e), 0.25 * (1.0 - e), 1.0)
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


## Wreck records for the save ({id, bits, dir}); apply() puts them back after a load (no logs, no animation).
func records() -> Array:
	var out := []
	for id in wrecks:
		var r: Dictionary = wrecks[id]
		out.append({"id": id, "bits": r.bits, "dir": [r.dir.x, r.dir.z]})
	return out
