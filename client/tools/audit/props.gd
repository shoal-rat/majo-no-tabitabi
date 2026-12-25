extends SceneTree
## Which of the story's own props hang in the air. Every step of the three chapters is stood up once, she is put near its place,
## and what the story has set there (not the baked world, no people) is put together from pieces that touch; a group with no land,
## no wall and no floor within a hand of any of its pieces is a row. Headless, read-only, about six minutes.
##
##   tools/godot.sh --headless --fixed-fps 30 --path . -s res://tools/audit/props.gd -- --nosave --god [--out=<rows.txt>]
##
## By design in the air: the practice's stars and hoops, lifted roof tiles, the glints of the search, what somebody holds; what
## hangs from a ceiling. The ledges of the gorge's lookout are listed because the rock they are in is one mesh with the whole gorge.

const Stands := preload("res://tools/audit/stands.gd")
const ROOTS := ["story", "ep1_", "ep2_", "ep3_", "beats"]
const NOT := ["cast", "people", "Understory", "terrain_", "bouquet"]

var g
var P
var W
var _rows := PackedStringArray()
var _seen := {}
var _query := PhysicsShapeQueryParameters3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	g = root.get_node("G")
	if not g.booted_ok:
		await g.booted
	P = g.sys("player")
	W = g.sys("world")
	g.sys("save").disabled = true
	await g.sys("save").flow.start_journey("new")
	_query.collision_mask = 1
	var Q = g.sys("quests")
	var S = g.sys("story")
	for quest: String in Q.defs:
		for step: Dictionary in Q.defs[quest].steps:
			if not Q.debug_skip_to(quest, str(step.id)):
				continue
			await _frames(4)
			var at: Vector3 = S.anchor(str(step.get("anchor", "")))
			if at == Vector3.ZERO:
				at = P.pos
			P.put(at + Vector3(9.0, 4.0, 9.0), false)
			W.settle(at)
			await _frames(70)
			await _look("%s.%s" % [quest, step.id], at)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			FileAccess.open(a.substr(6), FileAccess.WRITE).store_string("\n".join(_rows) + "\n")
	print("\n".join(_rows))
	print("[props] %d groups hang" % _rows.size())
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


static func _mine(p: String) -> bool:
	return ROOTS.any(func(r): return p.contains(r)) and not NOT.any(func(r): return p.contains(r))


func _look(step: String, at: Vector3) -> void:
	var parts := []            # [box in the world, path]
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not (n as Node3D).visible:
			continue
		stack.append_array(n.get_children())
		if not (n is MeshInstance3D or n is MultiMeshInstance3D) or not _mine(str(n.get_path())):
			continue
		var to: Transform3D = (n as Node3D).global_transform
		if n is MeshInstance3D and n.mesh:
			parts.append([to * (n as MeshInstance3D).get_aabb(), str(n.get_path())])
		elif n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh and n.multimesh.instance_count <= 300:
			for k in n.multimesh.instance_count:
				parts.append([to * n.multimesh.get_instance_transform(k) * n.multimesh.mesh.get_aabb(), str(n.get_path())])
	parts = parts.filter(func(q): return q[0].get_center().distance_to(at) < 220.0 and q[0].get_longest_axis_size() > 0.12 and q[0].get_longest_axis_size() < 60.0)
	var up := range(parts.size())
	var find := func(i: int) -> int:
		while up[i] != i:
			up[i] = up[up[i]]
			i = up[i]
		return i
	for i in parts.size():
		var a: AABB = (parts[i][0] as AABB).grow(0.08)
		for j in range(i + 1, parts.size()):
			if a.intersects(parts[j][0]):
				up[find.call(j)] = find.call(i)
	var groups := {}
	for i in parts.size():
		var k: int = find.call(i)
		groups[k] = groups.get(k, []) + [parts[i]]
	for group: Array in groups.values():
		var b: AABB = group[0][0]
		for q in group:
			b = b.merge(q[0])
		var key := "%.0f %.0f %.0f %.1f" % [b.position.x, b.position.y, b.position.z, b.size.length()]
		if _seen.has(key) or group.any(func(q): return _held(q[0])):
			continue
		_seen[key] = true
		var c := b.get_center()
		P.put(c + Vector3(2.5, 1.5, 2.5), true)      # the solids there may not have been in the world yet
		W.settle(c)
		await _frames(6)
		if group.any(func(q): return _held(q[0])):
			continue
		var below := PhysicsRayQueryParameters3D.create(c, c + Vector3.DOWN * 60.0, 1, [P.body.get_rid()])
		var hit := root.world_3d.direct_space_state.intersect_ray(below)
		var tail := str(group[0][1]).split("/")
		_rows.append("%s | %d parts, %s | at %s size %s | %.2f m over %s" % [step, group.size(), "/".join(tail.slice(maxi(0, tail.size() - 4))),
			c.snappedf(0.01), b.size.snappedf(0.01), b.position.y - float(hit.position.y) if hit else INF, Stands.name_of(g, hit) if hit else "nothing"])


## Land under one of its corners, or something that is not the story's within a hand.
func _held(b: AABB) -> bool:
	var c := b.get_center()
	for q in [c, b.position, b.position + Vector3(b.size.x, 0, 0), b.position + Vector3(0, 0, b.size.z), b.position + Vector3(b.size.x, 0, b.size.z)]:
		if b.position.y < W.height_at(q.x, q.z) + 0.12:
			return true
	var box := BoxShape3D.new()
	box.size = b.size + Vector3.ONE * 0.16
	_query.shape = box
	_query.transform = Transform3D(Basis(), c)
	for h in root.world_3d.direct_space_state.intersect_shape(_query, 24):
		if h.collider != P.body and not (h.collider is Node and _mine(str((h.collider as Node).get_path()))):
			return true
	return false
