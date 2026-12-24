extends Node
## regions — the nine shaped lands (docs/systems/regions.md): what stands in them, what can be done there, the air they
## have. Their ground is made by tools/map/regions.mjs and listed in data/map/regions.json; each has one script,
## systems/regions/places/<id>.gd (extends place.gd), which builds its landmark (seen from afar, always there), its small
## places (built when she comes near, freed when she has left) and its activity.
## Smaller sites (the lake, the coves, the isles, the waysides) are rows of data/regions.json with a `site`: they live by
## the same rules, several may share a script, and one that is `named` greets her as a region does.
##
##   var R = G.sys("regions")
##   R.at(x, z) -> String        the region whose ground it is, "" outside
##   R.share(id) -> float        how much she stands in it, 0..1, eased over about 3 s
##   R.breath -> Vector4         the air where she is against the land's own: thickness, tint (sky.gd draws it)
##   R.place(id)                 the region's script
##   R.state(id) -> Dictionary   what is saved for it in state.regions[id]: {seen, done, …}
## Events: region:arrive {id, first}, region:done {id, pay}.

const MAP := "res://data/map/regions.json"
const TABLE := "res://data/regions.json"      # by hand: {id: {air, ways, trees}}; a site has {site: [x, z], r, script, …}
const PLACES := "res://systems/regions/places/"
const Place := preload("res://systems/regions/place.gd")
const NEAR := 300.0            # m beyond a region's radius: its small places are built
const FAR := 460.0             # … and freed again
const EASE := 0.45             # 1/s: share() follows her
const AGAIN := 600.0           # s before a region's name is shown again on coming back
const ARRIVE := 1.2            # s inside before it counts as arriving
## Stardust for a place's own task, once: a shaped land, a site with a name, a thing beside the path. A row of
## data/regions.json may name its own (`pay`). All together about 1,040 (the table in docs/systems/wilds.md).
const PAY := {"land": 40, "site": 20, "small": 6}
const BREATH := 0.25           # 1/s: the air follows her from land to land
const CUT := 60.0              # m in one frame: she was set down there, nothing eases

var rows: Array = []           # data/map/regions.json regions
var sites: Array = []          # the smaller ones: data/regions.json rows with a site
var air: Dictionary = {}       # id -> its air, as breath
var breath := Vector4.ONE
var places: Dictionary = {}    # id -> place.gd
var here := ""                 # the region she is in
var paths                      # paths.gd: finger posts and steps along the footpaths
var ready_ok := false
var root: Node3D
var W
var _share: Dictionary = {}
var _tick_t := 0.0
var _in_t := 0.0
var _shown: Dictionary = {}    # id -> time its name was last shown
var _time := 0.0
var _jobs: Array = []          # [task id (-1: it has run), place, near?]
var _alone := DisplayServer.get_name() == "headless"     # its stand-in for a renderer keeps the meshes in lists without a lock
var _queue: Array = []         # [place, near?]
var _her := Vector3.INF


func setup() -> void:
	W = G.sys("world")
	root = Node3D.new()
	root.name = "regions"
	(G.world_root if G.world_root else self).add_child(root)
	var d = JSON.parse_string(FileAccess.get_file_as_string(MAP)) if FileAccess.file_exists(MAP) else null
	var coves := {}
	if d is Dictionary:
		rows = d.get("regions", [])
		for c: Dictionary in d.get("coves", []):
			coves[str(c.id)] = c
	var t = JSON.parse_string(FileAccess.get_file_as_string(TABLE)) if FileAccess.file_exists(TABLE) else null
	if t is Dictionary:
		for id in t:
			if not (t[id] is Dictionary):
				continue
			if t[id].get("air") is Dictionary:
				var tint: Array = t[id].air.tint
				air[id] = Vector4(t[id].air.fog, tint[0], tint[1], tint[2])
			if t[id].get("site") is Array or coves.has(id):
				var one: Dictionary = t[id].duplicate()
				one["id"] = id
				if coves.has(id):                   # a cove's place, size and direction are the map's, unless given here
					one.merge(coves[id])
					one["site"] = [one.x, one.z]
				one["centre"] = one.site
				one["r"] = float(one.get("r", 20.0))
				sites.append(one)
	preload("res://systems/regions/forms.gd").warm()
	for r: Dictionary in rows + sites:
		var id := str(r.id)
		if not r.has("site") or bool(r.get("named", false)):
			_share[id] = 0.0
		var path := PLACES + str(r.get("script", id)) + ".gd"
		if not ResourceLoader.exists(path):
			continue
		var p = load(path).new()
		p.adopt(self, r)
		places[id] = p
		_queue.append([p, false])
	paths = preload("res://systems/regions/paths.gd").new()
	paths.adopt(self)
	_queue.append([paths, false])
	ready_ok = true


func start(_loaded := false) -> void:
	here = ""
	_in_t = 0.0
	for id in places:
		places[id].begin()


func place(id: String):
	return places.get(id)


func share(id: String) -> float:
	return float(_share.get(id, 0.0))


## state.regions[id] with its keys (old saves have none).
func state(id: String) -> Dictionary:
	var sv = G.sys("save")
	var st: Dictionary = sv.state if sv and sv.state is Dictionary else {}
	if not (st.get("regions") is Dictionary):
		st["regions"] = {}
	if not (st.regions.get(id) is Dictionary):
		st.regions[id] = {"seen": false, "done": false}
	return st.regions[id]


func pay(row: Dictionary) -> int:
	var n := int(row.get("pay", PAY["land" if not row.has("site") else ("site" if row.get("named", false) else "small")]))
	var w = G.sys("wilds")
	var p = G.sys("player")
	if n <= 0 or w == null or p == null:
		return 0
	w.grant({"dust": n}, p.pos)
	return n


## The region whose ground (x, z) is, "" outside. A named site inside a region goes before it.
func at(x: float, z: float) -> String:
	for s: Dictionary in sites:
		if bool(s.get("named", false)) and Vector2(x - float(s.centre[0]), z - float(s.centre[1])).length_squared() < float(s.r) * float(s.r):
			return str(s.id)
	var best := ""
	var most := 1.0
	for r: Dictionary in rows:
		var c: Array = r.centre
		var k := Vector2(x - float(c[0]), z - float(c[1])).length() / float(r.get("reach", float(r.r) * 1.12))
		if k < most:
			most = k
			best = str(r.id)
	return best


## Water of a place's own stands here, on ground that is dry to the map: the paddies of a terraced hill.
func wet(x: float, z: float) -> bool:
	for id in places:
		if places[id].awake and places[id].has_method("wet") and places[id].wet(x, z):
			return true
	return false


func _process(dt: float) -> void:
	if not ready_ok:
		return
	_time += dt
	_pump()
	var p = G.sys("player")
	var pos = p.pos if p and p.get("pos") is Vector3 else null
	if pos == null:
		return
	var cut: bool = _her.distance_squared_to(pos) > CUT * CUT
	_her = pos
	paths.tick(dt, _her)
	for id in places:
		var q = places[id]
		q.drift(dt)
		if q.awake:
			q.settle_shape()
			q.call_guests(dt, _her)
			q.tick(dt, _her)
	breath = breath.lerp(air.get(here, Vector4.ONE), 1.0 - exp(-BREATH * dt))
	_tick_t -= dt
	if _tick_t > 0.0 and not cut:
		return
	_tick_t = 0.2
	_look_round(0.2)
	if cut:
		breath = air.get(here, Vector4.ONE)


## Every 0.2 s: which region she is in, which small places are needed.
func _look_round(dt: float) -> void:
	var now := at(_her.x, _her.z)
	for id: String in _share:
		_share[id] = move_toward(float(_share[id]), 1.0 if id == now else 0.0, EASE * dt)
	if now != here:
		here = now
		_in_t = 0.0
	elif here != "" and _in_t >= 0.0:
		_in_t += dt
		if _in_t >= ARRIVE and G.mode == "play":
			_in_t = -1.0
			_arrive(here)
	var cam := get_viewport().get_camera_3d()
	var eye: Vector3 = cam.global_position if cam else _her
	for id in places:
		var q = places[id]
		var c: Array = q.row.centre
		var d := Vector2(_her.x - float(c[0]), _her.z - float(c[1])).length() - float(q.row.r)
		if d < q.near_at and q.near_state == 0:
			q.near_state = 1
			_queue.append([q, true])
		elif d > q.near_at + FAR - NEAR and q.near_state == 2:
			q.leave()
		elif q.near_state == 2:
			q.open_cells(eye)


func _arrive(id: String) -> void:
	var st := state(id)
	var first := not bool(st.get("seen", false))
	st["seen"] = true
	if first or _time - float(_shown.get(id, -1e9)) > AGAIN:
		_shown[id] = _time
		var ui = G.sys("ui")
		if ui and ui.has_method("banner") and G.has_text("regions.name." + id):
			ui.banner(G.t("regions.name." + id), G.t("regions.sub." + id), {"kind": "region"})
	G.emit("region:arrive", {"id": id, "first": first})


## Builds run on the worker threads one after another; what they made is attached here, one place a frame.
func _pump() -> void:
	for k in range(_jobs.size() - 1, -1, -1):
		var j: Array = _jobs[k]
		if j[0] >= 0 and not WorkerThreadPool.is_task_completed(j[0]):
			continue
		_jobs.remove_at(k)
		_finish(j)
		return
	if _jobs.is_empty() and not _queue.is_empty():
		_jobs.append(_start(_queue.pop_front()))


func _start(q: Array) -> Array:
	var task := WorkerThreadPool.add_task(q[0].build.bind(q[1]), false, "region " + str(q[0].id))
	if _alone:           # two threads that make a mesh at the same moment there may be given the same one
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
	return [task, q[0], q[1]]


func _finish(j: Array) -> void:
	if j[0] >= 0:
		WorkerThreadPool.wait_for_task_completion(j[0])
	j[1].attach(j[2])


## Tests and captures: everything asked for is built when this returns. at: also what a visitor there would need.
func settle(at_pos = null) -> void:
	if at_pos is Vector3:
		_her = at_pos
		_look_round(0.0)
		breath = air.get(here, Vector4.ONE)
	while not _queue.is_empty() or not _jobs.is_empty():
		for j in _jobs:
			_finish(j)
		_jobs.clear()
		var later := []
		var busy := {}      # a place builds one of its parts at a time
		while not _queue.is_empty():
			var q: Array = _queue.pop_front()
			if busy.has(q[0]):
				later.append(q)
				continue
			busy[q[0]] = true
			_jobs.append(_start(q))
		_queue = later
	for id in places:
		while places[id].settle_shape():
			pass


## She is set down at `pos` (player.gd put): if that is a region's ground, what stands there is built when this returns, so
## that a journey saved on a terrace does not start in the hill under it.
func reach(pos: Vector3) -> void:
	for id in places:
		var q = places[id]
		var c: Array = q.row.centre
		if q.near_state != 2 and Vector2(pos.x - float(c[0]), pos.z - float(c[1])).length() < float(q.row.r):
			settle(pos)
			return


func stats() -> Dictionary:
	var out := {"here": here, "awake": 0, "draws": 0, "tris": 0}
	for id in places:
		var q = places[id]
		out.awake += 1 if q.near_state == 2 else 0
		out.draws += q.draws
		out.tris += q.tris
	return out


func _exit_tree() -> void:
	for j in _jobs:
		if j[0] >= 0:
			WorkerThreadPool.wait_for_task_completion(j[0])
	_jobs.clear()
