extends RefCounted
## story prompts: nothing is read, taken or said through a wall or a floor, and every step keeps places it can be done from
## (story.gd _in_sight): around each talk / object step of the three chapters the standing places in reach are sorted by three rays of
## the test's own, then she is put on some of both sorts and the step's hotspot has to agree. And a game that was closed during the
## epilogue or the credits gets its free travel when it is loaded again (story.gd start).

const FILE_TIMEOUT := 900.0
const STEP_R := 3.5
const MAX_DY := 3.2
const EYES := 1.36

var t
var g
var S
var Q
var P
var W
var sv


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	P = g.sys("player")
	W = g.sys("world")
	sv = g.sys("save")
	t.ok(S != null and Q != null and P != null and W != null and sv != null, "story systems registered")
	if S == null or Q == null or P == null or W == null or sv == null:
		return
	var kept: Dictionary = sv.state.duplicate(true)
	var was := {"pos": P.pos, "started": sv.started, "disabled": sv.disabled}
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	await _sight()
	await _credits()
	sv.state = kept
	sv.started = was.started
	sv.disabled = was.disabled
	P.teleport(was.pos)
	await t.frames(3)


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	q.exclude = [P.body.get_rid()]
	return P.body.get_world_3d().direct_space_state.intersect_ray(q)


## Would three rays from her eyes, standing at `feet`, reach the step at `at`?
func _open(feet: Vector3, at: Vector3) -> bool:
	for h: float in [0.35, 0.95, 1.5]:
		var to := at + Vector3(0, h, 0)
		var hit := _ray(feet + Vector3(0, EYES, 0), to)
		if hit.is_empty() or (hit.position as Vector3).distance_to(to) < 0.8:
			return true
	return false


## Every floor within the prompt's reach under (x, z) that has room for her.
func _floors(x: float, z: float, at: Vector3) -> Array:
	var out: Array = []
	var y := at.y + MAX_DY + 0.3
	for k in 4:
		var hit := _ray(Vector3(x, y, z), Vector3(x, at.y - MAX_DY, z))
		if hit.is_empty():
			break
		var feet := Vector3(x, hit.position.y + 0.02, z)
		if hit.normal.y > 0.72 and absf(at.y - feet.y) <= MAX_DY and _fits(feet):
			out.append(feet)
		y = hit.position.y - 0.12
	return out


func _fits(feet: Vector3) -> bool:
	var body := CapsuleShape3D.new()
	body.radius = 0.32
	body.height = 1.45
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.transform = Transform3D(Basis.IDENTITY, feet + Vector3(0, 0.84, 0))
	q.collision_mask = 1
	q.exclude = [P.body.get_rid()]
	return P.body.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _sight() -> void:
	var steps := 0
	var asked := 0
	var walls := 0
	for qid in S.layer.chapter_list():
		for s in Q.defs[qid].steps:
			if str(s.get("action", "")) == "":
				continue
			Q.debug_skip_to(qid, str(s.id))
			await t.frames(6)
			var tg: Array = Q.targets(qid)
			if tg.is_empty() or str(S.current_id()) != str(s.id):
				continue
			P.teleport(tg[0] + Vector3(1.2, 0.4, 0.9), true)
			W.settle(tg[0])
			await t.frames(30)
			if str(S.current_id()) != str(s.id):
				continue
			var at: Vector3 = S.target(S.current())
			var free: Array = []
			var blind: Array = []
			for a in 12:
				for d: float in [1.3, 2.2, 3.1]:
					for feet in _floors(at.x + cos(a * TAU / 12.0) * d, at.z + sin(a * TAU / 12.0) * d, at):
						(free if _open(feet, at) else blind).append(feet)
			var what := "%s.%s" % [qid, s.id]
			t.ok(free.size() > 0, "%s: it can be done from somewhere (%d places in sight, %d not)" % [what, free.size(), blind.size()])
			steps += 1
			var here: Vector3 = P.body.global_position
			var right := 0
			var all := 0
			for list: Array in [free, blind]:
				for i in mini(4, list.size()):
					var feet: Vector3 = list[(i * 7) % list.size()]
					P.body.global_position = feet
					P.pos = feet
					all += 1
					if S._in_sight(at) == is_same(list, free):
						right += 1
			P.body.global_position = here
			P.pos = here
			t.eq(right, all, "%s: offered where she sees it, and only there" % what)
			asked += all
			walls += mini(4, blind.size())
	t.ok(steps > 80, "most steps with a prompt were asked (%d)" % steps)
	t.ok(walls > 40, "walls and floors in between among them (%d of %d places)" % [walls, asked])


## Closed in the middle of the credits: the last chapter is done, the flag is not there yet.
func _credits() -> void:
	var ui = g.sys("ui")
	for qid in S.layer.chapter_list():
		Q._quests()[qid] = {"state": "done", "step": Q.defs[qid].steps.size(), "vars": {}}
	sv.flags()["majo_finished"] = true
	sv.flags().erase("story_free")
	S.start(true)
	for i in 600:
		if sv.flag("story_free"):
			break
		if i > 60 and g.mode == "ending":
			ui.input.press("Escape")
		await t.frames(4)
	t.ok(sv.flag("story_free"), "loaded again after a game closed during the credits: free travel comes")
	await t.frames(20)
	S.start(true)
	await t.frames(90)
	t.eq(g.mode, "play", "and with it there, a load shows no credits again")
