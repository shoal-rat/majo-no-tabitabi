extends RefCounted
## run — one accepted byway: which node it is at, its variables, the objectives of that node and everything they build
## (a Node3D of its own). enter() sets a node up, tick() asks its objectives, go() moves on; finish() pays and leaves the
## lasting change. The saved record (state.byways.list[id]) is written at every node; the objectives write their own
## progress straight into it, so a journey loaded anywhere stands where it stood.

const Cond := preload("res://systems/byways/cond.gd")
const Effects := preload("res://systems/byways/effects.gd")
const Loader := preload("res://systems/byways/loader.gd")
const Places := preload("res://systems/byways/places.gd")
const Timber := preload("res://systems/byways/timber.gd")

var B
var id := ""
var q: Dictionary
var rec: Dictionary
var vars: Dictionary
var node := ""
var def: Dictionary = {}
var objs: Array = []
var waiting := ""          # the condition the node still waits for
var closed := false
var things: Array = []     # craft parts that outlive a node (the timber of a bridge)
var led: Array = []        # people an objective has led somewhere and left there until the run is over
var far := 0.0             # metres to the nearest of its places, looked up a few times a second
var far_t := 0.0
var _root: Node3D
var _wait_t := 0.0


func _init(byways, row: Dictionary, record: Dictionary) -> void:
	B = byways
	q = row
	id = str(row.id)
	rec = record
	for k in ["o", "vars"]:
		if not (rec.get(k) is Dictionary):
			rec[k] = {}
	vars = rec.vars


func holder() -> Node3D:
	if _root == null:
		_root = Node3D.new()
		_root.name = "run_" + id
		B.root.add_child(_root)
	return _root


## hold: game hours before there is anything to do here (a failure that costs time).
func enter(to: String, restore := false, hold := 0.0) -> void:
	_drop("left")
	node = to
	far_t = 0.0
	def = q.nodes.get(to, {})
	rec["n"] = to
	if not restore:
		rec["o"] = {}
		rec["nt"] = 0.0
		rec["nc"] = B.clock()
		rec.erase("hold")
		if hold > 0.0:
			rec["hold"] = hold
		var log: Array = rec.get("log", [])
		if not log.has(to):
			log.append(to)
		rec["log"] = log
		Effects.do(def.get("enter"), self)
	elif things.is_empty():
		# what she had built before the journey was loaded (the quest's `keeps`: [{nodes, timber}])
		for row in q.get("keeps", []):
			if (row.nodes as Array).has(to):
				Timber.again(self, row.timber)
	# what had been begun before the journey was saved goes on, unless its condition `holds` it
	waiting = "" if restore and not (rec.o as Dictionary).is_empty() and not def.get("holds", false) else Cond.first_unmet(_when(), self)
	if waiting == "":
		_begin(restore)
	B.dirty()
	if not restore:
		G.emit("byway:node", {"id": id, "node": to})


## What the node waits for: its own `when`, and the hours a failure before it has cost (fail.after_h).
func _when() -> Dictionary:
	var w: Dictionary = def.get("when", {})
	if not rec.has("hold"):
		return w
	w = w.duplicate()
	w["since"] = maxf(float(w.get("since", 0.0)), float(rec.hold))
	return w


func _begin(restore: bool) -> void:
	var rows := Loader.objectives(def)
	for i in rows.size():
		if not (rec.o.get(str(i)) is Dictionary):
			rec.o[str(i)] = {}
			if rows[i].has("if") and not Cond.compare(str(rows[i]["if"]), vars) or not Cond.test(rows[i].get("only", {}), self):
				rec.o[str(i)] = {"done": true}   # nothing to do here this time
		objs.append(_make(rows[i]["else"] if rec.o[str(i)].get("else", false) else rows[i], i, restore))


func _make(row: Dictionary, i: int, restore: bool):
	var o = Loader.script(str(row.k)).new()
	o.setup(self, row, rec.o[str(i)], i)
	if o.st.get("done", false):
		o.over = true
	else:
		Places.unsure = null
		o.enter(restore)
		o.guess = Places.unsure
	return o


## It went wrong, and there is another way to the same thing (the row's `else`).
func _instead(o) -> void:
	o.free_all("failed")
	vars["fails"] = float(vars.get("fails", 0.0)) + 1.0
	rec.o[str(o.index)] = {"else": true}
	Effects.do(o.d.get("else_do"), self)
	objs[objs.find(o)] = _make(o.d["else"], o.index, false)
	B.dirty()
	B.save_quiet()


## near: within reach of its places (ticked every frame), else now and then.
func tick(dt: float, near: bool) -> void:
	if closed:
		return
	if waiting != "" or def.get("holds", false):
		_wait_t -= dt
		if _wait_t <= 0.0:
			_wait_t = 0.5
			var w := Cond.first_unmet(_when(), self)
			if w != waiting and not (waiting == "" and live()):
				waiting = w
				if w == "":
					_begin(false)
				else:
					_drop("left")          # its hour is over: it waits for the next one
				B.dirty()
		if waiting != "":
			return
	rec["nt"] = float(rec.get("nt", 0.0)) + dt
	var here := node
	for i in objs.size():
		var o = objs[i]
		if o.over:
			continue
		if o.guess != null and Places.sure(o.guess):      # a journey loaded on a roof, before the roof was there
			o.free_all("again")
			o = _make(o.d, i, true)
			objs[i] = o
		var r: int = o.tick(dt, near)
		if closed or node != here:
			return
		if r > 0:
			settle(o)
			if closed or node != here:
				return
		elif r < 0 and o.d.has("else"):
			_instead(o)
		elif r < 0:
			fail()
			return
	var out = def.get("timeout")
	if out is Dictionary and float(rec.nt) >= float(out.s):
		Effects.do(out.get("do"), self)
		go(str(out.to))


## An objective is done: the node with it, when it was the last one (or any one is enough).
func settle(o) -> void:
	if o.over or closed:
		return
	o.over = true
	o.st["done"] = true
	o.free_all("done")
	if o.d.get("got") is String:           # (a list belongs to the kind: a line for each)
		B.note(str(o.d.got), self)
	Effects.do(o.d.get("do"), self)
	if def.has("any"):
		vars["way"] = str(o.d.get("as", o.index))
	elif objs.any(func(x): return not x.over):
		B.dirty()
		B.save_quiet()
		return
	Effects.do(def.get("done"), self)
	for n in def.get("next", []):
		var ok := true
		for e in ([] if not n.has("if") else (n["if"] if n["if"] is Array else [n["if"]])):
			ok = ok and Cond.compare(str(e), vars)
		if ok:
			go(str(n.to))
			return


func fail() -> void:
	var f: Dictionary = def.get("fail", def.get("timeout", {}))
	vars["fails"] = float(vars.get("fails", 0.0)) + 1.0
	Effects.do(f.get("do"), self)
	go(str(f.get("to", node)), float(f.get("after_h", 0.0)))


func go(to: String, hold := 0.0) -> void:
	if to.begins_with("end:"):
		finish(to.substr(4))
	else:
		enter(to, false, hold)
		B.save_quiet()


func finish(end: String) -> void:
	_drop("done")
	_release()
	closed = true
	B.close(self, end)


func on_event(name: String, e: Dictionary) -> void:
	for o in objs:
		if not o.over and not closed:
			o.on_event(name, e)


## Game hours until what this node waits for (an hour of the day, some hours to pass) has come.
func hours_to_go() -> float:
	var w := _when()
	if not w.has("since") and not w.has("hour"):
		for row in Loader.objectives(def):
			if row.get("when") is Dictionary and row.when.has("hour"):
				w = row.when
	if w.has("since"):
		return maxf(0.0, Cond.hours_left(float(w.since), self)) + 0.02
	return fposmod(float(w.hour[0]) + 0.1 - B.hour(), 24.0) if w.has("hour") and not Cond.test({"hour": w.hour}) else 0.0


func hint(_why := "") -> void:
	var key := "byways.%s.hint.%s" % [id, node]
	if G.has_text(key):
		B.toast_text(B.fill(G.t(key), vars), {"icon": "journal", "dur": 6.0})


## The talk objective this person is waited for, if any.
func talk_for(who: String):
	if waiting != "":
		return null
	for o in objs:
		if not o.over and str(o.d.get("k")) == "talk" and str(o.d.get("npc", "")) == who:
			return o
	return null


## The objective the tracker speaks of: of those still open the nearest one, the first when none has a place.
func current():
	var P = G.sys("player")
	var best = null
	var least := INF
	for o in objs:
		if o.over:
			continue
		var d: float = 1.0e8 + o.index
		if P:
			for t in o.targets():
				d = minf(d, P.pos.distance_squared_to(t))
			var a: Dictionary = o.area()
			if a:
				d = minf(d, P.pos.distance_squared_to(a.p))
		if d < least:
			least = d
			best = o
	return best


func objective_text() -> String:
	if waiting != "":
		for key in ["byways.%s.wait.%s" % [id, node], "byways.wait." + waiting]:
			if G.has_text(key):
				return B.fill(G.t(key), {"left": ceili(hours_to_go())})
	var o = current()
	if o and o.d.has("as"):
		var key := "byways.%s.o.%s.%s" % [id, node, str(o.d["as"])]
		if G.has_text(key):
			return B.fill(G.t(key), vars)
	return B.fill(G.t("byways.%s.n.%s" % [id, node]), vars)


func progress() -> String:
	var o = current()
	return o.progress() if o else ""


func targets() -> Array:
	var out: Array = []
	for o in objs:
		if not o.over:
			out.append_array(o.targets())
	return out


func areas() -> Array:
	var out: Array = []
	for o in objs:
		if not o.over:
			var a: Dictionary = o.area()
			if not a.is_empty():
				out.append(a)
	return out


func live() -> bool:
	var o = current()
	return o != null and o.live()


## Distance to the nearest of its places, or to what goes along with her (INF when it has none).
func distance(p: Vector3) -> float:
	var best := INF
	var all := targets()
	for o in objs:
		if not o.over:
			all.append_array(o.along())
	for t in all:
		best = minf(best, Vector2(t.x - p.x, t.z - p.z).length())
	for a in areas():
		best = minf(best, maxf(0.0, Vector2(a.p.x - p.x, a.p.z - p.z).length() - float(a.r)))
	return best


func clear_things() -> void:
	var C = G.sys("craft")
	for p in things:
		if C and is_instance_valid(p):
			C.remove_part(p)
	things.clear()


func _release() -> void:
	for who in led:
		B.people.give(who)
	led.clear()


func _drop(how: String) -> void:
	for o in objs:
		o.free_all(how)
	objs.clear()


## Put aside, left or unloaded: everything it built goes.
func dispose(how := "left") -> void:
	closed = true
	_drop(how)
	_release()
	clear_things()
	if _root and is_instance_valid(_root):
		_root.queue_free()
	_root = null
