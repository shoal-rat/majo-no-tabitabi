extends SceneTree
## Where the people stand: the story's cast at every step of every episode, the byways' people at every one of their places, the
## errands' travellers. Headless, read-only.
##
##   tools/godot.sh --headless --fixed-fps 30 --path . -s res://tools/audit/people.gd -- --nosave --god [--out=<rows.jsonl>] [--only=<regex>]
##
## Rows: hangs (feet more than 0.12 m over what is under them) · sunk · inside (a body's width of solid where they stand, by whom)
##   · two (within 0.55 m of somebody else who is there at the same time)

const Stands := preload("res://tools/audit/stands.gd")

var g
var P
var W
var out := ""
var Places                       # systems/byways/places.gd: it knows G, so only once the game is up
var rows := []
var seen := {}
var only: RegEx
var _q := PhysicsShapeQueryParameters3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var opts := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = str(opts.get("out", ""))
	only = RegEx.create_from_string(str(opts.get("only", ".")))
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	g = root.get_node("G")
	if not g.booted_ok:
		await g.booted
	P = g.sys("player")
	W = g.sys("world")
	Places = load("res://systems/byways/places.gd")
	g.sys("save").disabled = true
	await g.sys("save").flow.start_journey("new")
	var body := CapsuleShape3D.new()
	body.radius = 0.2
	body.height = 1.2
	_q.shape = body
	_q.collision_mask = 1
	_q.exclude = [P.body.get_rid()]
	var cast = g.sys("cast")
	var Q = g.sys("quests")
	for id: String in Q.defs:
		for step: Dictionary in Q.defs[id].steps:
			if not Q.debug_skip_to(id, str(step.id)):
				continue
			for i in 3:
				await process_frame
			cast.stage(true)
			var there := []
			for n in cast.list:
				if n.anchor != null and not n.air:
					there.append(n)
			for n in there:
				var key := "%s %d %d" % [n.id, roundi(n.pos.x * 2.0), roundi(n.pos.z * 2.0)]
				if seen.has(key) or only.search(n.id) == null:
					continue
				seen[key] = true
				await _go(n.pos)
				_check("%s.%s" % [id, step.id], n.id, n.pos, n.pose, n.anchor)
				for m in there:
					if m != n and m.pos.distance_to(n.pos) < 0.55:
						_note("two", "%s.%s" % [id, step.id], n.id, n.pos, "with " + m.id, m.pos.distance_to(n.pos))
	var B = g.sys("byways")
	for id: String in B.people.defs:
		if only.search(id) == null:
			continue
		for spot: Dictionary in B.people.defs[id].get("spots", []):
			var p: Vector3 = Places.at(spot.get("at"))
			if not p.is_finite():
				continue
			await _go(p)
			p = Places.at(spot.at)
			_check("byways", id, p, spot.get("pose"), spot.at)
	var E = g.sys("errands")
	for n in E.travellers.list:
		E.travellers.home(n.id)
		if n.pos != Vector3.ZERO and only.search(n.id):
			await _go(n.pos)
			E.travellers.home(n.id)
			_check("errands", n.id, n.pos, n.pose, "")
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		for r in rows:
			f.store_line(JSON.stringify(r))
	print("[people] %d stands, %d rows" % [seen.size(), rows.size()])
	quit()


func _go(p: Vector3) -> void:
	P.put(p + Vector3(1.5, 0.2, 0.0), true)
	for i in 24:
		await process_frame


func _check(when: String, id: String, p: Vector3, pose, at) -> void:
	var ss: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.7, p + Vector3.DOWN * 5.0, 1, [P.body.get_rid()])
	var h := ss.intersect_ray(q)
	var gap: float = p.y - h.position.y if not h.is_empty() else p.y - W.height_at(p.x, p.z)
	var by := Stands.name_of(g, h) if not h.is_empty() else "nothing"
	if gap > 0.12:
		_note("hangs", when, id, p, "%s, %s over %s" % [at, pose, by], gap)
	elif gap < -0.12:
		_note("sunk", when, id, p, "%s, %s under %s" % [at, pose, by], gap)
	_q.transform = Transform3D(Basis(), p + Vector3.UP * 1.0)
	var in_: Array = ss.intersect_shape(_q, 3)
	if in_.size():
		_note("inside", when, id, p, "%s, %s in %s" % [at, pose, in_.map(func(x): return Stands.name_of(g, x))], 0.0)


func _note(kind: String, when: String, id: String, p: Vector3, what: String, k: float) -> void:
	rows.append({"kind": kind, "when": when, "id": id, "at": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)], "what": what, "k": snappedf(k, 0.01)})
	print("[people] %s %s %s (%.2f, %.2f, %.2f) %.2f %s" % [kind, when, id, p.x, p.y, p.z, k, what])
