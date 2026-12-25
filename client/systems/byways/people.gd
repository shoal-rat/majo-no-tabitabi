extends RefCounted
## people — the byways' own folk (data/byways/people.json), drawn from the five journey bodies (ErrandTravellers), each
## with a cut of colour, a hat or a tool of their own and a place that follows their story.
##   id → {asset, tint: [[material regex, "#colour"]], scale, wear: [{file | fn, bone, pos, rot, k}], when: cond,
##         spots: [{when?, at, face?, pose?}] (the first that fits is where they are), chat: [{when?, dlg}]}
##   id → {board: place}: no person at all but the notice board that gives the day's work (jobs.gd, marks/board.gd).
##   id → {guest: true, chat}: somebody of the errands who has a byway as well. They stay the errands' (body, place, name);
##         errands.talk() asks speaks_for() first.
## Nobody comes, goes or changes place in view: that waits until she is far off or looks elsewhere (at most PATIENCE
## seconds; near at hand they walk over). An objective may lead someone by the hand: take(id) stops the spots, give(id)
## returns them. Where they stand the grass is trodden down (TROD m round them).

const Places := preload("res://systems/byways/places.gd")
const Cond := preload("res://systems/byways/cond.gd")
const Props := preload("res://systems/byways/props.gd")
const NEAR := {"low": 95.0, "med": 120.0, "high": 140.0}
const PATIENCE := 24.0         # s of being watched after which a change is made all the same
const STROLL := 16.0           # m: a new place this near is walked to
const TROD := 1.0

var B
var npcs: ErrandTravellers
var defs: Dictionary = {}
var guests: Dictionary = {}
var boards: Dictionary = {}
var spot: Dictionary = {}       # id → index of the spot they hold (-1 moved by an effect or led by an objective, -2 to be
                                # put there at once: a journey begins, the screen is dark, -3 nowhere: unseen, or on foot)
var out: Dictionary = {}        # id → is this person about at all?
var at_work := ""              # who has both hands full just now and is not to be spoken to
var _held: Dictionary = {}      # id → s a change has waited for her to look away
var _trod: Dictionary = {}      # id → where the grass lies down for them
var _guess: Dictionary = {}     # id → where their height was asked before there was a floor: put again once there is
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
		if d.get("guest", false):
			guests[str(id)] = d
			continue
		if d.has("board"):
			boards[str(id)] = d
			continue
		var tint: Array = []
		for r in d.get("tint", []):
			tint.append([r[0], int(Color(str(r[1])).to_rgba32() >> 8), true])
		d["tint"] = tint
		d.erase("at")
		defs[str(id)] = d
	npcs = ErrandTravellers.new(root, defs, Callable(), func(id): return out.get(id, false), func(_id): return null)
	npcs.near_r = float(NEAR.get(str(G.quality.get("name", "high")), 120.0))
	npcs.far_r = npcs.near_r + 25.0
	for n in npcs.list:
		n.props.append({"on_spawn": _dress.bind(n.id)})
		spot[n.id] = -2


## Nobody is anywhere (a journey begins or is loaded): settle() puts everybody where their story has them, once it is on.
func reset() -> void:
	for n in npcs.list:
		n.walk = null
		npcs._erase(n)
		n.on = false
		n.homed = false
		spot[n.id] = -2
	out.clear()
	_held.clear()
	_t = 0.0
	_tread()


func update(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 0.5
		settle()
		_tread()
	npcs.update(dt)


func _tread() -> void:
	var W = G.sys("world")
	if W == null or not W.has_method("set_grass_zone"):
		return
	for id in spot.keys() + guests.keys():
		var n := traveller(id)
		if n == null:
			continue
		var here: bool = n.actor != null and n.walk == null
		if here and _trod.get(n.id, Vector3.INF).distance_squared_to(n.pos) > 0.25:
			_trod[n.id] = n.pos
			W.set_grass_zone("byways_who_" + n.id, {"kind": "paved", "x": n.pos.x, "z": n.pos.z, "r": TROD, "band": [-0.6, 1.2], "inside": 0.25})
		elif n.actor == null and _trod.erase(n.id):
			W.set_grass_zone("byways_who_" + n.id, null)


func settle() -> void:
	for id in defs:
		var d: Dictionary = defs[id]
		var here: bool = out.get(id, false)
		var about: bool = B.has_journey() and Cond.test(d.get("when", {}))
		if spot[id] == -1:
			out[id] = about
			continue
		var n := npcs.get_npc(id)
		if not about:
			if not here or spot[id] == -2 or _unseen(id, n.pos):
				out[id] = false
				spot[id] = -3
			continue
		if n.walk != null:
			continue
		var spots: Array = d.get("spots", [])
		for i in spots.size():
			if not Cond.test(spots[i].get("when", {})):
				continue
			if spot[id] == i and here:
				if _guess.has(id) and Places.sure(_guess[id]):
					_guess.erase(id)
					_put(n, Places.at(spots[i].at), n.face, n.pose)
				break
			Places.unsure = null
			var at := Places.at(spots[i].at)
			if at == Vector3.INF:
				break
			var yaw := Places.yaw(spots[i].at, float(spots[i].get("face", 0.0)))
			var pose := str(spots[i].get("pose", "idle"))
			if here and spot[id] != -2 and _near_by(n, at, pose):
				spot[id] = i
				n.face = yaw
				npcs.walk_to(id, [at], 1.3, func(): _put(n, at, yaw, pose))
			elif spot[id] == -2 or _unseen(id, at) and (not here or _unseen(id, n.pos)):
				out[id] = true
				spot[id] = i
				_held.erase(id)
				_put(n, at, yaw, pose)
				_guess.erase(id)
				if Places.unsure != null:
					_guess[id] = Places.unsure
			break


## May something appear or go at p now? It counts how long the answer has been no.
func _unseen(id: String, p: Vector3) -> bool:
	if not _watched(p):
		return true
	_held[id] = float(_held.get(id, 0.0)) + 0.5
	return _held[id] > PATIENCE


## A few steps over level ground: they go there on their own feet.
func _near_by(n, at: Vector3, pose: String) -> bool:
	var gap := Places.flat(n.pos, at)
	return n.actor != null and pose == "idle" and gap > 0.4 and gap < STROLL and absf(at.y - n.pos.y) < 1.2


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
		spot[id] = -3
		_t = 0.0


## Behind a dark screen everybody may change place at once.
func reset_spots() -> void:
	for id in spot:
		if spot[id] != -1:
			spot[id] = -2
	_t = 0.0


func known(id: String) -> bool:
	return defs.has(id) or boards.has(id)


## Whose travellers they are among: ours or the errands'.
func _house(id: String) -> ErrandTravellers:
	var E = G.sys("errands") if guests.has(id) else null
	return E.travellers if E and E.travellers else npcs


func traveller(id: String) -> ErrandTravellers.Traveller:
	return _house(id).get_npc(id)


func is_present(id: String) -> bool:
	return _house(id).is_present(id)


func chat_of(id: String) -> Array:
	return defs.get(id, guests.get(id, {})).get("chat", [])


func pos_of(id: String):
	if boards.has(id):
		return Places.at(boards[id].board)
	if guests.has(id):
		return _house(id).pos_of(id)
	var n := npcs.get_npc(id)
	return n.pos if n and out.get(id, false) and n.homed else null


## Where their story has them first, whether they are about yet or not.
func home_of(id: String) -> Vector3:
	var at = pos_of(id)
	if at is Vector3:
		return at
	if guests.has(id):
		return traveller(id).home if _house(id).home(id) else Vector3.INF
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
	var W = G.sys("world")
	for id in _trod if W else {}:
		W.set_grass_zone("byways_who_" + id, null)
	_trod.clear()
	npcs = null                 # its questions hold these people
