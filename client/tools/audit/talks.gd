extends "res://tools/audit/things.gd"
## The lens while a conversation is framed. Everybody one can talk to, where they stand (the cast at every step of every episode,
## the byways' people at every one of their places, the errands' travellers); she stands before them, to their left and to their
## right. The shots are the game's own (systems/camera/conversation.gd); what is drawn there is looked at with rays, so that what
## has no solid (a sign, an awning, a bough) counts as well. Headless, read-only.
##
##   tools/godot.sh --headless --fixed-fps 30 --path . -s res://tools/audit/talks.gd -- --nosave --god [--out=<rows.jsonl>] [--only=<regex on ids>]
##
## Rows: lens (in or right at a drawn surface, under the land or the water) · covered (a face behind something) · none (no shot was
##   found: the follow camera stays)

const Lens := preload("res://systems/camera/conversation.gd")

var _seen := {}
var _re: RegEx
var _shots := 0
var _Places


func _run() -> void:
	var opts := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = str(opts.get("out", ""))
	_re = RegEx.create_from_string(str(opts.get("only", ".")))
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	g = root.get_node("G")
	if not g.booted_ok:
		await g.booted
	P = g.sys("player")
	W = g.sys("world")
	_Places = load("res://systems/byways/places.gd")
	_holder = Node3D.new()
	root.add_child(_holder)
	g.sys("save").disabled = true
	await g.sys("save").flow.start_journey("new")
	var cast = g.sys("cast")
	var Q = g.sys("quests")
	for id: String in Q.defs:
		for step: Dictionary in Q.defs[id].steps:
			if not Q.debug_skip_to(id, str(step.id)):
				continue
			for i in 3:
				await process_frame
			cast.stage(true)
			for n in cast.list.duplicate():
				if n.anchor != null and not n.air:
					await _talk("%s.%s" % [id, step.id], n.id, n.pos, n.yaw, str(n.pose))
			_write()
	var B = g.sys("byways")
	for id: String in B.people.defs:
		for spot: Dictionary in B.people.defs[id].get("spots", []):
			var p: Vector3 = _Places.at(spot.get("at"))
			if p.is_finite():
				await _talk("byways", id, p, _Places.yaw(spot.at, float(spot.get("face", 0.0))), str(spot.get("pose")))
	_write()
	var E = g.sys("errands")
	for n in E.travellers.list:
		E.travellers.home(n.id)
		if n.pos != Vector3.ZERO:
			await _talk("errands", n.id, n.pos, n.yaw, str(n.pose))
	_write()
	print("[talks] %d people's places, %d shots, %d rows" % [_seen.size(), _shots, rows.size()])
	quit()


func _talk(when: String, id: String, at: Vector3, yaw: float, pose: String) -> void:
	var key := "%s %d %d" % [id, roundi(at.x * 2.0), roundi(at.z * 2.0)]
	if _seen.has(key) or _re.search(id) == null:
		return
	_seen[key] = true
	label = "%s %s" % [when, id]
	P.put(at + Vector3(1.5, 0.2, 0.0), true)
	for i in 24:
		await process_frame
	at.y = W.height_at(at.x, at.z) if absf(at.y - W.height_at(at.x, at.z)) < 0.05 else at.y
	_look(Vector2(at.x, at.z), 8.0)
	for i in 2:
		await physics_frame
	_ss = root.world_3d.direct_space_state
	var cam = g.sys("camera")
	var low := pose.begins_with("sit")
	var b := at + Vector3.UP * (1.12 if low else 1.47)
	var front := Vector3(sin(yaw), 0, cos(yaw))
	var stood := 0
	for turn: float in [0.0, 0.9, -0.9]:
		var q := at + front.rotated(Vector3.UP, turn) * 1.6
		var foot := _cast(q + Vector3.UP * 1.6, q + Vector3.DOWN * 1.6, 1, false)
		if foot.is_empty() or foot.normal.y < 0.7 or not W.fit(foot.position + Vector3.UP * 0.03):
			continue
		stood += 1
		P.teleport(foot.position + Vector3.UP * 0.02)
		var a: Vector3 = foot.position + Vector3.UP * 1.45
		cam.yaw = atan2(q.x - at.x, q.z - at.z) + 0.5
		cam.snap()
		for i in 2:
			await process_frame
		var others: Array[Vector3] = []
		var side := 1.0
		for shot_of: Array in [[false, true], [true, false], [false, false]]:
			var hero: bool = shot_of[0]
			var shot := {}
			if low and not hero:
				shot = Lens.seated(cam, b, front, a, side, others)
			if shot.is_empty():
				shot = Lens.compose(cam, a, b, (at - q).normalized(), hero, shot_of[1], side, others, pose == "sit_ground", true)
			_shots += 1
			if shot.is_empty():
				_note("none", b, "her line" if hero else "their line", 0.0)
				continue
			side = shot.side
			_judge(shot, a, b, hero)
	if stood == 0:
		_note("none", b, "no room to stand before them", 0.0)


func _judge(shot: Dictionary, a: Vector3, b: Vector3, hero: bool) -> void:
	var eye: Vector3 = shot.eye
	var close := INF
	var by := ""
	var inside := 0
	for d: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var h := _cast(eye, eye + d * 30.0, SEEN)
		if h.is_empty():
			continue
		inside += int(h.normal.dot(d) > 0.0)
		if eye.distance_to(h.position) < close:
			close = eye.distance_to(h.position)
			by = _seen_name(h)
	if inside >= 5 or close < 0.1:
		_note("lens", eye, ("in " if inside >= 5 else "at ") + by, snappedf(close, 0.01))
	elif eye.y < W.height_at(eye.x, eye.z) + 0.05:
		_note("lens", eye, "under the land", 0.0)
	elif g.sys("water") and eye.y < g.sys("water").surface_at(eye.x, eye.z) + 0.05 and W.height_at(eye.x, eye.z) < eye.y - 0.3:
		_note("lens", eye, "at the water", 0.0)
	for face: Vector3 in ([a, b] if shot.wide else ([a] if hero else [b])):
		var across := (face - eye).cross(Vector3.UP).normalized() * 0.1
		var hid := 0
		var what := ""
		for o: Vector3 in [Vector3.ZERO, across, -across]:
			var h := _cast(eye, face + o, SEEN)
			if not h.is_empty() and h.position.distance_to(face) > 0.35:
				hid += 1
				what = _seen_name(h)
		if hid >= 2:
			_note("covered", eye, what, snappedf(eye.distance_to(face), 0.1))
