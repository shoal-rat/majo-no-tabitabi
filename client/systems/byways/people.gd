extends RefCounted
## people — the byways' own folk (data/byways/people.json), drawn from the five journey bodies (ErrandTravellers), each
## with a cut of colour, a hat or a tool of their own and a place that follows their story.
##   id → {asset, tint: [[material regex, "#colour"]], scale, wear: [{file | fn, bone, pos, rot, k}], when: cond,
##         spots: [{when?, at, face?, pose?}] (the first that fits is where they are), chat: [{when?, dlg}]}
## Nobody changes place in view: a new spot is taken once she is far off or looks elsewhere. An objective may lead
## someone by the hand: take(id) stops the spots, give(id) returns them.

const Places := preload("res://systems/byways/places.gd")
const Cond := preload("res://systems/byways/cond.gd")
const Props := preload("res://systems/byways/props.gd")
const NEAR := {"low": 95.0, "med": 120.0, "high": 140.0}

var B
var npcs: ErrandTravellers
var defs: Dictionary = {}
var spot: Dictionary = {}       # id → index of the spot they hold (-1 = moved by an effect or led by an objective)
var out: Dictionary = {}        # id → is this person about at all?
var _objs: Dictionary = {}
var _t := 0.0


class Voice:
	extends RefCounted
	## what the story's cast and dialogue ask of a person (systems/cast)
	var id := ""
	var P

	var actor:
		get: return P.npcs.actor(id)
	var pos:
		get: return P.npcs.get_npc(id).pos
	var present: bool:
		get: return P.npcs.is_present(id)

	func pos_of():
		return P.npcs.pos_of(id)


func _init(byways, root: Node3D) -> void:
	B = byways
	for id in G.data("byways/people", {}):
		var d: Dictionary = G.data("byways/people")[id].duplicate(true)
		var tint: Array = []
		for r in d.get("tint", []):
			tint.append([r[0], int(Color(str(r[1])).to_rgba32() >> 8)])
		d["tint"] = tint
		d.erase("at")
		defs[str(id)] = d
	npcs = ErrandTravellers.new(root, defs, Callable(), func(id): return out.get(id, false), func(_id): return null)
	npcs.near_r = float(NEAR.get(str(G.quality.get("name", "high")), 120.0))
	npcs.far_r = npcs.near_r + 25.0
	for n in npcs.list:
		n.props.append({"on_spawn": _dress.bind(n.id)})
		spot[n.id] = -2


## Everybody back to where their story has them (a journey begins or is loaded).
func reset() -> void:
	for n in npcs.list:
		n.walk = null
		npcs._erase(n)
		n.on = false
		n.homed = false
		spot[n.id] = -2
	_t = 0.0
	_settle()


func update(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 0.5
		_settle()
	npcs.update(dt)


func _settle() -> void:
	for id in defs:
		var d: Dictionary = defs[id]
		out[id] = B.has_journey() and Cond.test(d.get("when", {}))
		if not out[id] or spot[id] == -1:
			continue
		var n := npcs.get_npc(id)
		var spots: Array = d.get("spots", [])
		for i in spots.size():
			if not Cond.test(spots[i].get("when", {})):
				continue
			if spot[id] != i and (spot[id] == -2 or not _watched(n.pos)):
				var at := Places.at(spots[i].at)
				if at != Vector3.INF:
					spot[id] = i
					_put(n, at, Places.yaw(spots[i].at, float(spots[i].get("face", 0.0))), str(spots[i].get("pose", "idle")))
			break


func _put(n, at: Vector3, yaw: float, pose: String) -> void:
	npcs.place(n.id, at, yaw)
	n.face = yaw
	if n.actor == null:
		n.cur_yaw = yaw
	if n.pose != pose:
		n.pose = pose
		if n.actor:
			n.actor.fidgets = pose == "idle"
			n.actor.play("sit" if pose == "sit" and n.actor.has("sit") else "idle")


## Would she see it happen? Near, or before the camera.
func _watched(p: Vector3) -> bool:
	var P = G.sys("player")
	if P == null:
		return false
	var d := Vector2(p.x - P.pos.x, p.z - P.pos.z).length()
	if d < 12.0:
		return true
	return d < 90.0 and G.camera != null and G.camera.is_inside_tree() and G.camera.is_position_in_frustum(p + Vector3.UP)


## An effect moves somebody (Vector3.INF gives them back to their spots).
func move(id: String, at: Vector3, yaw := 0.0) -> void:
	var n := npcs.get_npc(id)
	if n == null:
		return
	if at == Vector3.INF:
		give(id)
		return
	spot[id] = -1
	_put(n, at, yaw, "idle")


## An objective leads somebody; give() hands them back to their story.
func take(id: String) -> ErrandTravellers.Traveller:
	spot[id] = -1
	return npcs.get_npc(id)


func give(id: String) -> void:
	var n := npcs.get_npc(id)
	if n:
		n.walk = null
		spot[id] = -2 if n.actor == null else -3
		_t = 0.0


## Behind a dark screen everybody may change place at once.
func reset_spots() -> void:
	for id in spot:
		if spot[id] != -1:
			spot[id] = -2
	_t = 0.0


func known(id: String) -> bool:
	return defs.has(id)


func pos_of(id: String):
	var n := npcs.get_npc(id)
	return n.pos if n and out.get(id, false) and n.homed else null


## Where their story has them first, whether they are about yet or not.
func home_of(id: String) -> Vector3:
	var at = pos_of(id)
	if at is Vector3:
		return at
	var l: Array = defs.get(id, {}).get("spots", [])
	return Places.at(l.back().at) if l.size() else Vector3.INF


func voice(id: String):
	if not defs.has(id):
		return null
	if not _objs.has(id):
		var v := Voice.new()
		v.id = id
		v.P = self
		_objs[id] = v
	return _objs[id]


func _dress(rig: Actor, id: String) -> void:
	var d: Dictionary = defs[id]
	var k := float(d.get("scale", 1.0))
	npcs.get_npc(id).holder.scale = Vector3.ONE * k
	for w in d.get("wear", []):
		var n: Node3D = Props.make(str(w.fn)) if w.has("fn") else TrialSculpt.make(str(w.file), {"k": 0.7})
		if n == null:
			continue
		var p: Array = w.get("pos", [0, 0, 0])
		var r: Array = w.get("rot", [0, 0, 0])
		rig.attach(n, str(w.get("bone", "head")), Vector3(p[0], p[1], p[2]), Vector3(r[0], r[1], r[2]))
		n.scale = Vector3.ONE * float(w.get("k", 1.0))


func dispose() -> void:
	npcs.dispose()
