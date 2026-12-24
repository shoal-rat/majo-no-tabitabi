extends RefCounted
## Camps that are about something. data/camp_goals.json gives a camp one thing to do besides beating whoever is there.
## Doing it ends the fight (whoever is left runs) and pays; beating everybody still works and pays what it always did, the
## goal just stays to be done.
##   burn     烧掉纸巢   three nests of torn pages: fire takes them, wind carries it on; one left standing hatches a page
##   free     打开笼子   two cages: pick the lock (a blow interrupts) or freeze it and strike
##   steal    拿回货箱   the dealers' crate; carried off with nobody the wiser it pays half as much again
##   hold     守住符圈   22 s inside a ring of stones while they come in waves; full, it throws them all down
##   silence  打下铃铛   three bells on posts; as long as they ring they call moths
##   topple   推倒石柱   a cracked column falls the way she strikes it, 60 % of a golem's life
##   calm     点上火盆   frost-mad stags are deer again once three braziers burn
##   cub      放走小狼   the pack only wants its cub back
## Afterwards the place is quiet for REST seconds of play (three days): the camp's own fire burns and gives tea, animals
## graze, what she did stays to be seen. Then somebody moves in again, with another goal where the row has a `then`.
## encounters.gd calls resting() and muster() before it spawns a camp, open() after; combat.gd calls update(). State:
## encounters.state.goals {id: {t: play time, n: times done}}, absent in older saves. Out: camp:goal {id, goal, how, pay,
## x, z}, camp:step {id, have, need}. The HUD reads line(), her map gets _markers(), anybody else can read list().

const Props := preload("res://systems/combat/goal_props.gd")
const Stock := preload("res://systems/combat/stock.gd")
const RING := preload("res://systems/combat/rune_ring.gdshader")
const Fire := preload("res://systems/fx/hearth.gd")
const MODELS := "res://assets/web/models/"
const NEAR := 176.0            # a set is begun this far out, one thing a frame (its pieces are drawn up to 170 m) ..
const FAR := 200.0             # .. and everything goes past this
const RING_R := 4.0
const HOLD_SEC := 22.0
const PICK_SEC := 2.2
const LOAD_SEC := 1.1
const TEA_EVERY := 480.0       # play time between two cups
const FALL_SEC := 1.05
const LANE := 7.4              # how far a column reaches
const NEST := 1.5
const COL := {
	"burn": Color("#ff9a4a"), "free": Color("#ffe39a"), "steal": Color("#ffd98a"), "hold": Color("#8fe0ff"),
	"silence": Color("#e3c8ff"), "topple": Color("#e8d8b0"), "calm": Color("#ffb46a"), "cub": Color("#ffe0b0"),
}
const HELD := {"fox": ["refined/ani_fox.glb", 1.0], "sheep": ["refined/ani_sheep.glb", 0.72], "deer": ["refined/ani_deer.glb", 0.62],
	"cub": ["creatures/ani_wolf.glb", 0.46]}

var C
var E                              # the encounters
var rows: Dictionary = {}
var rest := 4320.0
var again := 1440.0
var live: Array[Dictionary] = []   # the sets that stand now
var coming: Array[Dictionary] = []    # those that are being put up, unseen until they are whole
var work: Dictionary = {}          # her hands are busy: {S, at, sec, t, hp, done}
var _acc := 0.0
var _line := {"text": "", "have": 0, "need": 0, "k": -1.0, "color": Color.WHITE}
var _on_map := false


func _init(c, encounters) -> void:
	C = c
	E = encounters
	var d = G.data("camp_goals")
	if d is Dictionary:
		rows = d.get("GOALS", {})
		rest = float(d.get("REST", rest))
		again = float(d.get("AGAIN", again))
		for row in d.get("CAMPS", []):
			E.camps.append(E.make_group(row))
	for g in E.camps:
		muster(g)


# ---- what others ask --------------------------------------------------------------------------------------------------

func goal_of(id: String) -> String:
	return str(row_of(id).get("goal", ""))


## What the camp is about this time. Settled and lived in again it has another trouble (`then`), after that the first anew.
func row_of(id: String) -> Dictionary:
	var row: Dictionary = rows.get(id, {})
	var g = E.state.get("goals", {}).get(id)
	if row.has("then") and g is Dictionary and posmod(int(g.get("n", 0)) - int(resting(id)), 2) == 1:
		return row.then
	return row


## Who lives there for it: with nests and bells one less than the camp has, who comes later.
func muster(g: Dictionary) -> void:
	if rows.has(g.id):
		if not g.has("own"):
			g["own"] = g.kinds
		g["kinds"] = row_of(g.id).get("kinds", g.own)


func set_of(id: String) -> Dictionary:
	for S in live:
		if S.id == id:
			return S
	return {}


## She has settled this place and it is still quiet.
func resting(id: String) -> bool:
	var g = E.state.get("goals", {}).get(id)
	if not (g is Dictionary):
		return false
	var t: float = E.now() - float(g.get("t", 0.0))
	return t >= 0.0 and t < rest


## How many come later, once one of them has fallen.
static func _late(row: Dictionary) -> int:
	return 1 if row.has("hatch") else int(row.get("calls", 0))


## Somebody is still to come, a page from its nest or a moth to the bell: the camp is not beaten yet.
func owes(id: String) -> bool:
	var S := set_of(id)
	if S.is_empty() or S.won:
		return false
	for q in S.props:
		if not q.done and (S.calls > 0 or float(q.get("idle", 0.0)) > 0.0):
			return true
	return false


## Every goal camp for a map: [{id, x, z, goal, quiet, left}] (left: seconds of play until somebody moves in again).
func list() -> Array:
	var out: Array = []
	for g in E.camps:
		if rows.has(g.id):
			var q := resting(g.id)
			out.append({"id": g.id, "x": float(g.x), "z": float(g.z), "goal": goal_of(g.id), "quiet": q,
				"left": rest - (E.now() - float(E.state.goals[g.id].t)) if q else 0.0})
	return out


## Her map (wilds.add_marker_source): every goal camp she has come near, and while it is quiet its fire.
func _markers(out: Array) -> void:
	for g in E.camps:
		if rows.has(g.id) and (E.state.seen.has("camp_" + str(g.id)) or E.state.goals.has(g.id)):
			var q := resting(g.id)
			out.append({"x": float(g.x), "z": float(g.z), "icon": "fire" if q else "flag", "kind": "place", "color": "#ffb070" if q else "#e58d6a",
				"label": G.t("combat.goal.map.quiet") if q else G.t("combat.goal.map", {"goal": G.t("combat.goal." + goal_of(g.id))})})


## What the HUD writes: the goal she stands in front of, {} when there is none. The same Dictionary every time.
func line() -> Dictionary:
	if not work.is_empty():
		var w: Dictionary = work.S
		_line.k = clampf(work.t / work.sec, 0.0, 1.0)
		return _say_line(w)
	var P = C.player
	if P == null or G.mode != "play":
		return {}
	var best := {}
	var bd := INF
	for S in live:
		if S.won:
			continue
		var d := Vector2(P.pos.x - S.x, P.pos.z - S.z).length()
		if d < S.r + 26.0 and d < bd:
			bd = d
			best = S
	if best.is_empty():
		return {}
	_line.k = float(best.charge) / HOLD_SEC if best.goal == "hold" else -1.0
	return _say_line(best)


func _say_line(S: Dictionary) -> Dictionary:
	_line.text = S.text
	_line.have = S.have
	_line.need = S.need
	_line.color = COL[S.goal]
	return _line


# ---- sets come and go ------------------------------------------------------------------------------------------------

## The camp `g` has just moved in: what it is about stands from now on. What prepare() has not put up yet is done at once.
func open(g: Dictionary) -> void:
	if not rows.has(g.id):
		return
	var old := set_of(g.id)
	if not old.is_empty():
		if not old.won:               # she stayed around: what she has done so far still counts
			old.open = true
			old.calls = _late(old.row)
			old.wave = 0
			return
		_close(old)
	prepare(g)
	for S in coming.duplicate():
		if S.id == g.id:
			while not _step(S):
				pass
			S.open = true


## Begin to put up what the camp `g` is about (after: as she left it), a step a frame. True once it stands.
func prepare(g: Dictionary, after := false) -> bool:
	if not rows.has(g.id):
		return true
	var S := set_of(g.id)
	if not S.is_empty() and (not S.won or after):
		return true
	for q in coming:
		if q.id == g.id:
			if q.won == after:
				return false
			_close(q)               # somebody has moved in, or has been driven out, meanwhile
			break
	_begin(g, after)
	return false


func _begin(g: Dictionary, after: bool) -> Dictionary:
	var row := row_of(g.id)
	var goal := str(row.goal)
	var S := {"id": g.id, "camp": g, "row": row, "goal": goal, "x": float(g.x), "z": float(g.z), "r": float(g.r), "root": Node3D.new(),
		"props": [], "have": 0, "need": 1, "won": after, "after": after, "t": 0.0, "charge": 0.0, "wave": 0, "calls": 0, "ring_t": 5.0,
		"hearth": {}, "keep": [], "open": after, "text": G.t("combat.goal." + goal), "turn": fmod(absf(float(g.x) * 0.37 + float(g.z) * 0.71), TAU), "hint": false}
	S.root.name = "camp_goal_" + str(g.id)
	S.root.visible = false
	C.world.add_child(S.root)
	S["loose"] = []
	S["steps"] = [_look_round.bind(S)]
	match goal:
		"burn": _nests(S)
		"free", "cub": _cages(S)
		"steal": S.steps.append(_crate.bind(S))
		"hold": _stones(S)
		"silence": _posts(S)
		"topple": _columns(S)
		"calm": _braziers(S)
	S.steps.append_array([_hearth.bind(S), _tread.bind(S)])
	if after:
		S.steps.append(_settle.bind(S))
	coming.append(S)
	# the walls and crops round it are read from files, its pieces are built from nothing: both on a thread
	var W = G.sys("world")
	var ids := Props.missing(goal)
	S["found"] = {}
	S["task"] = WorkerThreadPool.add_task(func():
		S.found["loose"] = W.loose(S.x, S.z, S.r + 5.0) if W and W.has_method("loose") else []
		S.found["made"] = Props.ahead(ids))
	return S


## The next step of a set; a step that answers true wants to go on next time. True when the set stands.
func _step(S: Dictionary) -> bool:
	var fn: Callable = S.steps[0]
	if fn.call() != true:
		S.steps.pop_front()
	if not S.steps.is_empty():
		return false
	coming.erase(S)
	live.append(S)
	S.root.visible = true
	return true


func _look_round(S: Dictionary) -> void:
	_fetch(S)
	var trees = G.sys("craft")
	S["trees"] = trees.trees_near(_land(S.x, S.z), S.r + 5.0) if trees and trees.has_method("trees_near") else []


func _fetch(S: Dictionary) -> void:
	if S.task >= 0:
		WorkerThreadPool.wait_for_task_completion(S.task)
		S.task = -1
		S.loose = S.found.loose
		Props.keep(S.found.made)


## One thing a frame, the first one first.
func _pump() -> void:
	if not coming.is_empty() and (coming[0].task < 0 or WorkerThreadPool.is_task_completed(coming[0].task)):
		_step(coming[0])


## People and beasts have walked here for weeks: the grass is down inside the camp, so the things in it can be seen.
func _tread(S: Dictionary) -> void:
	var W = G.sys("world")
	if W == null or not W.has_method("set_grass_zone"):
		return
	var key: String = "camp_goal_" + S.id
	W.set_grass_zone(key, {"x": S.x, "z": S.z, "r": S.r, "band": [-0.45 * float(S.r), 1.5], "inside": 0.30})
	S.keep.append(func(): W.set_grass_zone(key, null))


func _close(S: Dictionary) -> void:
	_fetch(S)
	live.erase(S)
	coming.erase(S)
	if is_same(work.get("S"), S):
		_leave_work()
	if S.has("black"):
		_regrow(S, 0.0)
	var es = G.sys("elements")
	for q in S.props:
		if es:
			es.unregister(q.get("reactor"))
	for h in S.keep:
		if h is Callable and h.is_valid():
			h.call()
	S.keep.clear()
	if is_instance_valid(S.root):
		S.root.queue_free()


func clear() -> void:
	while not live.is_empty():
		_close(live.back())
	while not coming.is_empty():
		_close(coming.back())


func update(dt: float) -> void:
	var P = C.player
	if P == null:
		return
	_pump()
	_acc -= dt
	if _acc <= 0.0:
		_acc = 0.5
		_stream(P.pos)
	for i in range(live.size() - 1, -1, -1):
		var S := live[i]
		S.t += dt
		if S.won:
			_after_step(S, dt)
			continue
		match S.goal:
			"burn": _burn_step(S, dt)
			"free", "cub": _free_step(S, dt)
			"hold": _hold_step(S, dt)
			"silence": _silence_step(S, dt)
			"topple": _topple_step(S, dt)
	if not work.is_empty():
		_work_step(dt)


func _stream(pp: Vector3) -> void:
	if not _on_map:
		var w = G.sys("wilds")
		if w and w.has_method("add_marker_source"):
			w.add_marker_source(_markers)
			_on_map = true
	for i in range(live.size() - 1, -1, -1):
		var S := live[i]
		var d := Vector2(pp.x - S.x, pp.z - S.z).length()
		if d > FAR or S.after and d > 70.0 and not resting(S.id) or not S.open and (C.calm or not C.camps_enabled):
			_close(S)
		elif not S.won and not S.hint and d < 32.0 and G.mode == "play" and not C.calm:
			S.hint = true
			var seen: Dictionary = E.state.seen
			seen["camp_" + S.id] = true
			if not seen.get("goal_" + S.goal, false):
				seen["goal_" + S.goal] = true
				C.toast(G.t("combat.goal.tip." + S.goal), {"dur": 7.0, "icon": "bang"})
	for i in range(coming.size() - 1, -1, -1):
		if Vector2(pp.x - coming[i].x, pp.z - coming[i].z).length() > FAR:
			_close(coming[i])
	if not C.camps_enabled:
		return
	for g in E.camps:
		if rows.has(g.id) and not g.spawned and Vector2(pp.x - float(g.x), pp.z - float(g.z)).length() < NEAR \
				and resting(g.id) and set_of(g.id).is_empty() and E._solid_in(float(g.x), float(g.z)):
			prepare(g, true)


# ---- small tools -------------------------------------------------------------------------------------------------------

## The ground she sees: between its corners the drawn face can stand a hand higher than the land.
func _land(x: float, z: float) -> Vector3:
	var w = G.sys("world")
	return Vector3(x, w.terrain_top_at(x, z) if w and w.has_method("terrain_top_at") else C.land_at(x, z), z)


## How far it is from p to the nearest trunk.
static func _air(S: Dictionary, p: Vector3) -> float:
	var d := INF
	for q in S.trees:
		d = minf(d, Vector2(q.pos.x - p.x, q.pos.z - p.z).length())
	return d


## How far it is to the nearest field wall, fence, hedge, bush, bale or crop.
static func _off(S: Dictionary, p: Vector3) -> float:
	var W = G.sys("world")
	return INF if S.loose.is_empty() else W.off(S.loose, p.x, p.z)


## Open, level ground for something of radius r, about `d` m from the middle of the camp in direction `a`. The same camp
## always gets the same places. Clear of walls, fences and crops, and out from under the trees if there is such a place
## (what is tall needs more air), else closer to them, else anywhere it fits.
func _spot(S: Dictionary, a: float, d: float, r: float, tall: float) -> Vector3:
	var W = G.sys("world")
	var air := 1.6 + 0.42 * tall
	for k in 63:
		var n := k % 21
		var b := a + 0.21 * ((n + 1) / 2) * (1.0 if n % 2 else -1.0)
		var e := d * (1.0 - 0.09 * (n % 4))
		var p := _land(S.x + sin(b) * e, S.z + cos(b) * e)
		var ok: bool = not C.is_water(p.x, p.z) and _air(S, p) > air * [1.0, 0.6, 0.0][k / 21] and _off(S, p) > r + 0.25
		for q in S.props:
			ok = ok and Vector2(q.at.x - p.x, q.at.z - p.z).length() > r + q.r + 1.1
		if S.has("mid"):                  # out of the ring and of the way into it
			ok = ok and Vector2(S.mid.x - p.x, S.mid.z - p.z).length() > RING_R + r + 1.4
		for j in 4:
			ok = ok and absf(C.land_at(p.x + [r, -r, 0.0, 0.0][j], p.z + [0.0, 0.0, r, -r][j]) - p.y) < 0.16 + 0.42 * r
		if ok and (W == null or not W.has_method("fit") or W.fit(p, r + 0.2, tall)):
			return p
	return _land(S.x + sin(a) * d, S.z + cos(a) * d)


func _mesh(parent: Node3D, id: String, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = id
	mi.mesh = Props.piece(id)
	mi.material_override = mat if mat != null else G.sys("world").details.material()
	mi.visibility_range_end = 170.0
	parent.add_child(mi)
	return mi


## A thing that stands: its node, its shape for bodies ([shape, height of its middle]), its record in S.props.
func _stand(S: Dictionary, at: Vector3, yaw: float, r: float, shape: Shape3D = null, mid := 0.0) -> Dictionary:
	var n: Node3D
	if shape != null:
		var b := StaticBody3D.new()
		b.collision_layer = 1
		b.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position.y = mid
		b.add_child(cs)
		n = b
	else:
		n = Node3D.new()
	S.root.add_child(n)
	n.global_position = at
	n.rotation.y = yaw
	var q := {"at": at, "r": r, "node": n, "done": false, "n": S.props.size()}
	S.props.append(q)
	return q


static func _cyl(r: float, h: float) -> CylinderShape3D:
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	return s


static func _box(size: Vector3) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = size
	return s


func _react(q: Dictionary, o: Dictionary) -> void:
	var es = G.sys("elements")
	if es:
		o.merge({"owner": self, "kind": "prop", "center": false, "pos": q.at, "height": 1.0, "radius": q.r}, false)
		q["reactor"] = es.register(o)


## How hard a spell struck a thing: what it does to foes, or 8 a point of power.
static func _force(power: float, info) -> float:
	var n = info.get("damage") if info is Dictionary else null
	return maxf(4.0, float(n)) if n != null else 8.0 * power


func _hot(id: String, S: Dictionary, q: Dictionary, reach: float, fn: Callable) -> void:
	var I = G.sys("interact")
	if I == null:
		return
	var h = I.add({"pos": q.at + Vector3.UP, "radius": reach, "prompt": G.t("combat.goal.do." + id), "priority": 2,
		"enabled": func(): return not q.done and not S.won and work.is_empty(), "on_interact": fn})
	S.keep.append(h.remove)


func _sys_fx(name: String, at: Vector3, o := {}) -> void:
	C.fx.burst(name, at, o)


## Her hands are busy for `sec` at `at`; a blow, a step away or a raised guard breaks it off.
func _begin_work(S: Dictionary, at: Vector3, sec: float, done: Callable) -> void:
	var P = C.player
	if P == null or P.on_broom or not work.is_empty():
		return
	work = {"S": S, "at": at, "from": P.pos, "sec": sec, "t": 0.0, "hp": P.hp, "done": done, "tick": 0.0}
	P.play_action("cast_channel", {"layer": "upper", "face": at, "face_aim": false})
	C.sfx("switch", {"pos": at, "vol": 0.6})


func _work_step(dt: float) -> void:
	var P = C.player
	if P.dead or G.mode != "play" or P.guarding or P.on_broom or P.hp < work.hp - 0.5 or P.pos.distance_to(work.from) > 1.1:
		if not P.dead and G.mode == "play":
			C.ctext.text(work.at + Vector3.UP * 1.5, G.t("combat.goal.slip"), {"kind": "word", "color": Color("#ffd0a0"), "size": 0.9, "dur": 1.1})
		_leave_work()
		return
	work.t += dt
	work.tick -= dt
	if work.tick <= 0.0:
		work.tick = 0.34
		C.sfx("switch", {"pos": work.at, "vol": 0.45, "pitch": 1.2 + 0.4 * work.t / work.sec})
		C.fx.burst("spark", work.at + Vector3.UP * 0.7, {"scale": 0.4, "color": COL[work.S.goal]})
	if work.t >= work.sec:
		var fn: Callable = work.done
		_leave_work()
		fn.call()


func _leave_work() -> void:
	work = {}
	C.player.play_action("stop")


# ---- one step further, and the end ---------------------------------------------------------------------------------------

func _gain(S: Dictionary, at: Vector3, how := "") -> void:
	S.have += 1
	G.emit("camp:step", {"id": S.id, "have": S.have, "need": S.need})
	if S.have >= S.need:
		_win(S, how, at)
		return
	C.ctext.text(at + Vector3.UP * 1.9, "%d / %d" % [S.have, S.need], {"kind": "call", "color": COL[S.goal], "size": 1.0, "dur": 1.2})
	C.sfx("chime", {"pos": at, "pitch": 0.9 + 0.14 * S.have})


func _win(S: Dictionary, how := "", at := Vector3.INF) -> void:
	if S.won:
		return
	S.won = true
	S.t = 0.0
	if not at.is_finite():
		at = _land(S.x, S.z) + Vector3.UP
	var was = E.state.goals.get(S.id, {})
	var tnow: float = E.now()
	var pay := float(S.row.get("pay", 30)) * (1.5 if how == "unseen" else 1.0)
	if was.has("t") and tnow - float(was.t) < again + rest:
		pay *= 0.5                # the same place again within a day of its return
	E.state.goals[S.id] = {"t": tnow, "n": int(was.get("n", 0)) + 1}
	E.state.cleared[S.id] = tnow
	S.camp.engaged = true
	var n := int(roundf(pay))
	var inv = G.sys("collect")
	if inv == null or not inv.has_method("grant_reward") or not inv.grant_reward("stardust", at, n):
		C.spawn_pickup("stardust", at, n)
	var P = C.player
	C.ctext.text(P.pos + Vector3.UP * 2.5, G.t("combat.goal.won." + (how if how != "" else str(S.goal))), {"kind": "call", "color": COL[S.goal], "size": 1.35, "dur": 1.9})
	C.sfx("stinger_quest", {"vol": 0.8})
	C.fx.ring(at, 5.0, 0.7, COL[S.goal])
	_dismiss(S, how)
	var es = G.sys("elements")
	if es and S.goal == "burn":
		S["black"] = true
		S.ring_t = 0.0
		es.wet_ground(_land(S.x, S.z), S.r + 14.0, 40.0)       # what burns burns down, the meadow and the trees do not follow
		es.quench_trees(_land(S.x, S.z), S.r + 14.0)
	G.emit("camp:goal", {"id": S.id, "goal": S.goal, "how": how, "pay": n, "x": S.x, "z": S.z})
	if how == "unseen":              # nobody runs and nobody falls: settled all the same
		S.camp["told"] = true
		G.emit("combat:campCleared", {"id": S.id})


## Nobody fights for a lost cause: the rest of the band runs. Unnoticed thieves are not chased, so nobody runs then.
func _dismiss(S: Dictionary, how: String) -> void:
	if how == "unseen":
		return
	if S.goal == "calm":
		_thaw_out(S)
		return
	var i := 0
	for e: Foe in S.camp.alive:
		if e.dead:
			continue
		e.stop_attack()
		e.data["quits"] = 2.4 + 0.25 * (i % 4)
		i += 1


## Warm again they are deer: the frost comes off in a cloud, and a small herd stands where the stags stood.
func _thaw_out(S: Dictionary) -> void:
	var mid := Vector3.ZERO
	var n := 0
	for e: Foe in S.camp.alive.duplicate():
		if e.dead:
			continue
		mid += e.pos
		n += 1
		C.fx.burst("steam", e.center(), {"scale": 2.2})
		C.fx.burst("shatter_ice", e.center(), {"scale": 1.2})
		C.sfx("steam", {"pos": e.pos, "vol": 0.8})
		C.despawn(e)
	if n > 0:
		mid /= n
		_herd(S, "deer", mid.x, mid.z)


func _herd(S: Dictionary, kind: String, x: float, z: float) -> void:
	var life = G.sys("life")
	var H = life.modules.get("herds") if life and life.get("modules") is Dictionary else null
	if kind == "" or S.has("herd") or H == null or not H.has_method("spawn_at") or E._small():
		return
	var gr = H.spawn_at(kind, x, z)
	if gr != null:
		S["herd"] = gr
		S.keep.append(func(): gr.leaving = true)


## types.gd front() and the guild hand a quitting foe over: away from her, and gone.
func quit(e: Foe, dt: float) -> void:
	e.data.quits -= dt
	e.aggro = false
	CombatTypes.flee_from(e, C.player.pos.x, C.player.pos.z, CombatTypes.speed_of(e, 3.4) * 1.35, dt)
	CombatTypes.anim(e, true, true)


func _sweep_quitters() -> void:
	for i in range(C.enemies.size() - 1, -1, -1):
		var e: Foe = C.enemies[i]
		if e.data.has("quits") and (e.data.quits <= 0.0 or e.pos.distance_squared_to(C.player.pos) > 1600.0):
			C.fx.burst("smoke" if not e.fly else "dust", e.center(), {"scale": 0.9})
			C.despawn(e)


# ---- the camp's own fire --------------------------------------------------------------------------------------------------

func _hearth(S: Dictionary) -> void:
	var off: float = 0.0 if S.goal in ["burn", "silence", "calm"] else S.r * 0.72
	var at := _spot(S, S.turn + 2.4, off if off > 0.0 else 0.4, 1.0, 1.4)
	var n := Node3D.new()
	S.root.add_child(n)
	n.global_position = at
	n.rotation.y = S.turn
	_mesh(n, "hearth")
	S.hearth = {"at": at, "node": n, "fire": null}


## A fire (fx/hearth.gd: tongues, smoke, embers, its light) of `size` m on `n`, its foot at height y.
func _fire(n: Node3D, y: float, size: float, spread: float, ground: float) -> Node3D:
	var f := Fire.new({"size": size, "spread": spread, "ground": ground, "range": 9.0, "light": 0.0 if E._small() else 0.5})
	f.position.y = y
	n.add_child(f)
	return f


func _light(S: Dictionary) -> void:
	var h: Dictionary = S.hearth
	if h.fire != null:
		return
	h.fire = _fire(h.node, 0.12, 0.66, 0.15, 0.12)
	C.fx.burst("ignite", h.at + Vector3.UP * 0.3, {"scale": 0.8})
	C.sfx("ignite", {"pos": h.at, "vol": 0.8})
	var I = G.sys("interact")
	if I:
		var hot = I.add({"pos": h.at + Vector3.UP * 0.8, "radius": 2.4, "prompt": G.t("combat.goal.do.tea"),
			"enabled": func(): return S.after and not C.in_combat, "on_interact": func(): _tea(S)})
		S.keep.append(hot.remove)


## A cup from the kettle: a third of her health and mana, once in eight hours of the day.
func _tea(S: Dictionary) -> void:
	var P = C.player
	var g: Dictionary = E.state.goals.get(S.id, {})
	var left: float = TEA_EVERY - (E.now() - float(g.get("tea", -1e9)))
	if left > 0.0:
		C.toast(G.t("combat.goal.tea.empty"), {"dur": 3.0})
		return
	g["tea"] = E.now()
	P.hp = minf(P.max_hp, P.hp + P.max_hp * 0.35)
	if P.get("mana") != null and P.get("max_mana") != null:
		P.mana = minf(P.max_mana, P.mana + P.max_mana * 0.35)
	C.fx.burst("heal", P.pos + Vector3.UP, {"scale": 1.0})
	C.fx.burst("steam", S.hearth.at + Vector3.UP * 0.7, {"scale": 0.7})
	C.sfx("heal", {"pos": P.pos, "vol": 0.7})
	C.toast(G.t("combat.goal.tea.%d" % (int(g.get("n", 1)) % 3)), {"dur": 4.5})


# ---- afterwards --------------------------------------------------------------------------------------------------------------

func _after_step(S: Dictionary, dt: float) -> void:
	if S.t < 8.0:
		_sweep_quitters()
	if S.goal == "hold" and S.has("mat"):
		S.mat.set_shader_parameter("glow", maxf(0.35, 1.0 - S.t * 0.3))
	match S.goal:
		"free", "cub": _free_step(S, dt)
		"topple": _topple_step(S, dt)
		"burn": _green(S, dt)
		"silence":
			for q in S.props:            # the last one still has to come down
				_swing(q, dt)
	if not S.after and S.t > 3.2:
		S.after = true
		_quiet(S)


## The quiet begins: the fire is lit, animals come.
func _quiet(S: Dictionary) -> void:
	_light(S)
	var a: float = S.turn + 0.9
	_herd(S, str(S.row.get("herd", "")), S.x + sin(a) * (S.r + 16.0), S.z + cos(a) * (S.r + 16.0))


## Fire ran through the grass between the nests and up a tree or two: within half a minute of the last one it is green again.
func _green(S: Dictionary, dt: float) -> void:
	S.ring_t -= dt
	if S.has("black") and S.t > 5.0 and S.ring_t < 0.0:
		_regrow(S, maxf(0.0, 1.0 - (S.t - 5.0) / 25.0))


func _regrow(S: Dictionary, left: float) -> void:
	S.ring_t = 0.5
	if left <= 0.0:
		S.erase("black")
	var es = G.sys("elements")
	if es and es.get("destruction") != null and es.destruction.has_method("unburn"):
		es.destruction.unburn(S.x, S.z, S.r + 14.0, left)
	var cr = G.sys("craft")
	if cr and cr.has_method("unchar_trees"):
		cr.unchar_trees(_land(S.x, S.z), S.r + 14.0, 6.0)


## An old camp she comes back to: everything as she left it.
func _settle(S: Dictionary) -> void:
	S.have = S.need
	for q in S.props:
		q.done = true
		match S.goal:
			"burn": _ash(q)
			"free", "cub":
				q.door.rotation.y = -1.95
				q.lock.visible = false
				if q.pet != null:
					q.pet.queue_free()
					q.pet = null
			"steal": _empty(q)
			"silence": _drop_bell(q)
			"topple": if q.n == 0: _lie(q, S.turn + 1.0)
			"calm": _burn_on(q)
	if S.goal == "hold":
		S.charge = HOLD_SEC
		_ring_level(S)
	_quiet(S)


# ---- 烧掉纸巢 ---------------------------------------------------------------------------------------------------------------

func _nests(S: Dictionary) -> void:
	S.need = 3
	S.calls = _late(S.row)
	for i in 3:
		S.steps.append(_nest.bind(S, i))


func _nest(S: Dictionary, i: int) -> void:
	var at := _spot(S, S.turn + TAU * i / 3.0, S.r * 0.62, 1.0, 1.2)
	var q := _stand(S, at, i * 2.1, 1.3)
	q["mi"] = _mesh(q.node, "nest")
	q.mi.scale = Vector3.ONE * NEST
	q["burn_t"] = -1.0
	q["idle"] = 0.0
	q["fire"] = null
	_react(q, {"material": "paper", "burn_time": 30.0, "radius": 0.95, "height": 0.6, "on": {"ignite": func(_i): _nest_lit(S, q)}})      # so low that no second fire burns above ours


func _nest_lit(S: Dictionary, q: Dictionary) -> void:
	if q.done or q.burn_t >= 0.0:
		return
	q.burn_t = 0.0
	q.fire = _fire(q.node, 0.45, 1.5, 0.55, 0.45)
	C.fx.burst("embers", q.at + Vector3.UP * 0.8, {"scale": 1.4})
	C.sfx("paper", {"pos": q.at, "vol": 0.9, "pitch": 0.7})
	for e: Foe in C.within(q.at, 3.2):
		if e.camp == S.camp and e.type == "paper":
			C.add_status(e, "burning", 3.0)


func _burn_step(S: Dictionary, dt: float) -> void:
	S.ring_t -= dt
	if S.ring_t <= 0.0:                # a page works itself loose now and then: they can be seen from afar
		S.ring_t = 1.6 + 1.4 * randf()
		var from: Dictionary = S.props[randi() % S.props.size()]
		if not from.done:
			C.fx.burst("pages", from.at + Vector3.UP * 1.3, {"scale": 1.1, "count": 0.2})
	for q in S.props:
		if q.done:
			continue
		if q.burn_t >= 0.0:
			q.burn_t += dt
			q.mi.scale.y = NEST * (1.0 - 0.45 * clampf(q.burn_t / 2.6, 0.0, 1.0))      # it sinks as it burns
			q.fire.heat = 1.0 if q.burn_t < 1.8 else 1.0 - 0.7 * (q.burn_t - 1.8) / 0.8
			if q.burn_t > 2.6:
				_ash(q)
				C.fx.burst("smoke", q.at + Vector3.UP * 0.5, {"scale": 1.6})
				C.fx.burst("embers", q.at + Vector3.UP * 0.4, {"scale": 1.2})
				C.sfx("steam_sizzle", {"pos": q.at, "vol": 0.7})
				_gain(S, q.at)
				if S.won:
					return
		elif q.idle > 0.0:
			q.idle -= dt
			q.mi.rotation.z = 0.05 * sin(S.t * 30.0)
			if q.idle <= 0.0:
				q.mi.rotation.z = 0.0
				C.fx.burst("pages", q.at + Vector3.UP * 0.8, {"scale": 1.4})
				_recruit(S, str(S.row.hatch), q.at)
		elif S.calls > 0 and _fallen(S) and not C.calm:
			# one of them has fallen: a nest that still stands sends the last page after her
			S.calls -= 1
			q.idle = 1.1
			C.fx.ring(q.at, 1.6, 0.9, COL.burn)
			C.sfx("paper", {"pos": q.at, "vol": 0.9, "pitch": 1.3})


func _fallen(S: Dictionary) -> bool:
	var n := 0
	for k in S.camp.kinds:
		n += int(k[1])
	return S.camp.spawned and S.camp.alive.size() < n


## A new member of the camp, already angry.
func _recruit(S: Dictionary, type: String, at: Vector3) -> Foe:
	if C.enemies.size() >= CombatSpawner.MAX_ACTIVE:
		return null
	var e: Foe = C.spawn(type, at, {"camp": S.camp, "aggro": true, "roadside": true})
	if e != null:
		e.encounter = S.camp
		S.camp.alive.append(e)
		S.camp.spawned = true
	return e


func _ash(q: Dictionary) -> void:
	q.done = true
	var es = G.sys("elements")
	if es and q.get("reactor") != null:
		es.unregister(q.reactor)
		q.reactor = null
	if q.fire != null:
		q.fire.queue_free()
		q.fire = null
	q.mi.scale = Vector3.ONE * NEST
	q.mi.mesh = Props.piece("nest_ash")


# ---- 打开笼子 · 放走小狼 -------------------------------------------------------------------------------------------------------

func _cages(S: Dictionary) -> void:
	var held: Array = S.row.get("held", ["fox"])
	S.need = held.size()
	for i in held.size():
		FoeBody.ask(MODELS + str(HELD.get(str(held[i]), HELD.fox)[0]))
	for i in held.size():
		S.steps.append(_cage.bind(S, held, i))


func _cage(S: Dictionary, held: Array, i: int) -> void:
	var at := _spot(S, S.turn + TAU * i / held.size(), S.r * (0.12 if held.size() == 1 else 0.40), 1.0, 1.7)
	var yaw: float = atan2(at.x - S.x, at.z - S.z) if held.size() > 1 else S.turn
	var q := _stand(S, at, yaw, 1.0, _box(Vector3(1.70, 1.5, 1.34)), 0.75)
	_mesh(q.node, "cage")
	q["door"] = Node3D.new()
	q.door.position = Vector3(-Props.CW + 0.05, 0, Props.CD)
	q.node.add_child(q.door)
	_mesh(q.door, "cage_door")
	q["lock"] = _mesh(q.node, "lock")
	q.lock.position = Vector3(Props.CW - 0.13, 0.62, Props.CD + 0.075)
	q["kind"] = str(held[i])
	q["pet"] = _pet(q)
	q["swing"] = 0.0
	q["cry"] = 1.5 + i
	q["iced"] = 0.0
	q["hp"] = 60.0
	q["run"] = Vector3.ZERO
	if S.after:
		return
	_react(q, {"material": "metal", "radius": 1.0, "height": 1.5, "on": {"hit": func(_r, el, power, info): _lock_hit(S, q, el, power, info)}})
	_hot("cub" if S.goal == "cub" else "free", S, q, 2.5, func(): _begin_work(S, q.at, PICK_SEC, func(): _unlock(S, q)))


func _pet(q: Dictionary) -> Node3D:
	var row: Array = HELD.get(q.kind, HELD.fox)
	var ps: PackedScene = FoeBody._scene(MODELS + str(row[0]))
	if ps == null:
		return null
	var n: Node3D = ps.instantiate()
	Look.apply(n, str(row[0]).get_file().get_basename(), {"creature": true})
	q.node.add_child(n)
	n.scale = Vector3.ONE * float(row[1])
	n.position = Vector3(0.0, 0.16, 0.0)
	n.rotation.y = 1.2
	_clip(n, "Idle")
	return n


static func _clip(n: Node3D, name: String, speed := 1.0) -> void:
	var ap: AnimationPlayer = n.find_child("AnimationPlayer", true, false)
	if ap == null:
		return
	for a in ap.get_animation_list():
		if str(a).get_slice("|", str(a).get_slice_count("|") - 1) == name:
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
			ap.play(a, 0.2, speed)
			return


func _lock_hit(S: Dictionary, q: Dictionary, el: String, power: float, info) -> void:
	if q.done or S.won:
		return
	var at: Vector3 = q.lock.global_position
	if el == "ice":
		q.iced = 7.0
		C.fx.burst("snow", at, {"scale": 0.8})
		C.sfx("freeze", {"pos": at, "vol": 0.8})
		return
	var n := _force(power, info)
	var heavy: bool = el == "earth" or el == "thunder" or info is Dictionary and info.get("heavy", false)
	if q.iced > 0.0 and n >= 6.0:
		C.fx.burst("shatter_ice", at, {"scale": 0.8})
		C.sfx("ice_shatter", {"pos": at})
		CombatTricks.solved("lock", at + Vector3.UP * 1.4, "lock")
		_unlock(S, q)
		return
	q.hp -= n * (1.0 if heavy else 0.35)
	C.fx.burst("spark", at, {"scale": 0.7, "color": Color("#ffe0a0")})
	C.sfx("hit_metal", {"pos": at, "vol": 0.8})
	if q.hp <= 0.0:
		_unlock(S, q)


func _unlock(S: Dictionary, q: Dictionary) -> void:
	if q.done:
		return
	q.done = true
	q.lock.visible = false
	var at: Vector3 = q.at
	C.fx.burst("spark", at + Vector3.UP * 0.7, {"scale": 1.2, "color": COL.free})
	C.sfx("lock_open", {"pos": at})
	C.sfx("door_creak", {"pos": at, "vol": 0.8})
	q["swing"] = 0.001
	_gain(S, at)


func _free_step(S: Dictionary, dt: float) -> void:
	for q in S.props:
		q.iced = maxf(0.0, q.iced - dt)
		if not q.done:
			q.cry -= dt
			if q.cry <= 0.0:
				q.cry = 5.0 + 3.0 * randf()
				C.sfx("growl" if q.kind == "cub" else "squeak", {"pos": q.at, "pitch": 1.9 if q.kind == "cub" else 0.9, "vol": 0.6})
			continue
		if q.swing <= 0.0:
			continue
		q.swing += dt
		q.door.rotation.y = -1.95 * smoothstep(0.0, 0.5, q.swing)
		if q.pet == null or q.swing < 0.35:
			continue
		var pet: Node3D = q.pet
		if q.run == Vector3.ZERO:
			# out through the door, then away from the fight
			var p := pet.global_transform
			q.node.remove_child(pet)
			S.root.add_child(pet)
			pet.global_transform = p
			q.run = q.node.global_basis.z
			_clip(pet, "Gallop" if q.kind != "sheep" else "Run", 1.0)
			C.fx.burst("dust", q.at, {"scale": 0.6})
		var u: float = q.swing - 0.35
		if u > 0.6:
			q.run = (q.run as Vector3).slerp(CombatAttacks.flat_dir(Vector3(S.x, 0, S.z), pet.global_position), minf(1.0, dt * 1.5)).normalized()
		var next: Vector3 = pet.global_position + q.run * (6.4 if q.kind != "sheep" else 3.8) * dt
		next.y = lerpf(pet.global_position.y, C.ground_at(next.x, next.z, pet.global_position.y + 1.2), minf(1.0, dt * 10.0))
		pet.global_position = next
		pet.rotation.y = lerp_angle(pet.rotation.y, atan2(q.run.x, q.run.z), minf(1.0, dt * 9.0))
		if u > 5.0:
			var k := maxf(0.0, 1.0 - (u - 5.0) * 1.5)
			pet.scale = Vector3.ONE * float(HELD.get(q.kind, HELD.fox)[1]) * maxf(0.01, k)
			if k <= 0.0:
				pet.queue_free()
				q.pet = null


# ---- 拿回货箱 -------------------------------------------------------------------------------------------------------------------

func _crate(S: Dictionary) -> void:
	var at := _spot(S, S.turn, 0.6, 0.8, 1.2)
	var q := _stand(S, at, S.turn, 0.8, _box(Vector3(1.05, 0.62, 0.78)), 0.31)
	q["mi"] = _mesh(q.node, "crate")
	if not S.after:
		_hot("steal", S, q, 2.4, func(): _begin_work(S, q.at, LOAD_SEC, func(): _take(S, q)))


func _take(S: Dictionary, q: Dictionary) -> void:
	if q.done:
		return
	var seen := false
	for e: Foe in S.camp.alive:
		seen = seen or not e.dead and (e.aggro or e.data.get("revealed", false))
	_empty(q)
	C.fx.burst("dust", q.at, {"scale": 0.8})
	C.fx.burst("sparkle_hang", q.at + Vector3.UP * 0.7, {"scale": 1.1, "color": COL.steal})
	C.sfx("chest", {"pos": q.at})
	_gain(S, q.at, "" if seen or S.camp.alive.is_empty() else "unseen")


func _empty(q: Dictionary) -> void:
	q.done = true
	q.mi.mesh = Props.piece("crate_gone")
	if q.node is CollisionObject3D:
		(q.node as CollisionObject3D).collision_layer = 0


# ---- 守住符圈 -----------------------------------------------------------------------------------------------------------------------

## The ring wants level ground, open all round: the middle of the camp, or the place nearest to it that has that; in a wood
## the place with the most air.
## Looks at three places a call: true while it wants to go on; S.ring.at is the best so far.
func _ring_place(S: Dictionary) -> bool:
	if not S.has("ring"):
		S["ring"] = {"at": _land(S.x, S.z), "air": -1.0, "k": 0}
	var best: Dictionary = S.ring
	for n in 3:                       # the middle, then eight places each at 2.2, 4.4 and 6.6 m
		var k: int = best.k
		var d := 2.2 * ((k + 7) / 8)
		var a: float = S.turn + k * TAU / 8.0 + d
		var c := _land(S.x + sin(a) * d, S.z + cos(a) * d)
		var air := minf(minf(_air(S, c), _off(S, c) + 1.2), RING_R + 1.7)
		if air > best.air and _level_round(c):
			best.at = c
			best.air = air
		best.k = k + 1
		if k == 24 or best.air >= RING_R + 1.7:
			return false
	return true


func _level_round(c: Vector3) -> bool:
	var W = G.sys("world")
	for i in 9:
		var d := 0.0 if i == 0 else RING_R * (0.55 if i < 5 else 1.17)
		var a := i * TAU / 4.0 + (0.0 if i < 5 else PI / 4.0)
		var p := _land(c.x + sin(a) * d, c.z + cos(a) * d)
		if C.is_water(p.x, p.z) or absf(p.y - c.y) > 0.2 + 0.36 * d or W != null and W.has_method("fit") and not W.fit(p, 0.4, 1.7):
			return false
	return true


## Where the first stone stands: turned on until none of the five is in a tree.
func _ring_turn(S: Dictionary, c: Vector3) -> float:
	var best: float = S.turn
	var most := -1.0
	for k in 12:
		var a: float = S.turn + TAU * k / 60.0
		var air := 1.4
		for i in 5:
			var b := a + TAU * i / 5.0
			var p := c + Vector3(sin(b), 0, cos(b)) * (RING_R + 0.7)
			air = minf(air, minf(_air(S, p), _off(S, p) + 0.8))
		if air > most:
			best = a
			most = air
	return best


func _stones(S: Dictionary) -> void:
	S.steps.append_array([_ring_place.bind(S), _ring_stones.bind(S), _ring_floor.bind(S)])


func _ring_stones(S: Dictionary) -> void:
	var c: Vector3 = S.ring.at
	var turn := _ring_turn(S, c)
	S.ring["turn"] = turn
	for i in 5:
		var a := turn + TAU * i / 5.0
		var at := _land(c.x + sin(a) * (RING_R + 0.7), c.z + cos(a) * (RING_R + 0.7))
		var q := _stand(S, at, a + PI, 0.45, _cyl(0.36, 1.5), 0.7)
		_mesh(q.node, "stone%d" % i)
		q["rune"] = _mesh(q.node, "rune%d" % i, Stock.rune_mat())
		q.rune.visible = false


func _ring_floor(S: Dictionary) -> void:
	var c: Vector3 = S.ring.at
	var mi := MeshInstance3D.new()
	mi.mesh = _drape(c, RING_R)
	var m := ShaderMaterial.new()
	m.shader = RING
	m.set_shader_parameter("turn", S.ring.turn)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	S.root.add_child(mi)
	mi.global_position = c
	S["mat"] = m
	S["mid"] = c
	_ring_level(S)


## A disc of radius r that lies on the land round `c`; UV = place in the disc, -1..1.
func _drape(c: Vector3, r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 9:
		for i in 49:
			var a := TAU * i / 48.0
			var d := Vector2(sin(a), cos(a)) * (j / 8.0)
			var y := _land(c.x + d.x * r, c.z + d.y * r).y + 0.07
			st.set_uv(d)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(d.x * r, y - c.y, d.y * r))
	for j in 8:
		for i in 48:
			var k := j * 49 + i
			for q in [k, k + 49, k + 1, k + 1, k + 49, k + 50]:
				st.add_index(q)
	return st.commit()


## The light runs round the ring from stone to stone; a stone it has reached stays lit.
func _ring_level(S: Dictionary) -> void:
	S.mat.set_shader_parameter("fill", clampf(S.charge / HOLD_SEC, 0.0, 1.0))
	for q in S.props:
		q.rune.visible = S.charge >= HOLD_SEC * (q.n + 1) / 5.0 - 0.001


func _hold_step(S: Dictionary, dt: float) -> void:
	var P = C.player
	var c: Vector3 = S.mid
	var inside: bool = C.player_alive() and not C.calm and Vector2(P.pos.x - c.x, P.pos.z - c.z).length() < RING_R and absf(P.pos.y - C.land_at(P.pos.x, P.pos.z)) < 3.0
	var was: int = int(S.charge / HOLD_SEC * 5.0)
	if inside:
		S.charge = minf(HOLD_SEC, S.charge + dt)
	else:
		S.charge = maxf(floorf(S.charge / HOLD_SEC * 5.0) * HOLD_SEC / 5.0, S.charge - dt * 0.6)     # it does not lose a stone that is lit
	S.mat.set_shader_parameter("glow", 0.9 if inside else 0.45)
	_ring_level(S)
	var lit := int(S.charge / HOLD_SEC * 5.0)
	if lit > was:
		var at: Vector3 = S.props[lit - 1].at + Vector3.UP
		C.fx.burst("charge_done", at, {"color": Color("#ffdc8c"), "scale": 1.1})
		C.sfx("shrine_bell", {"pos": at, "pitch": 0.9 + 0.08 * lit, "vol": 0.7})
		G.emit("camp:step", {"id": S.id, "have": lit, "need": 5})
	var waves: Array = S.row.get("waves", [])
	if S.wave < waves.size() and S.charge / HOLD_SEC >= float(waves[S.wave][0]):
		_wave(S, waves[S.wave])
		S.wave += 1
	if S.charge >= HOLD_SEC:
		_release(S)


func _wave(S: Dictionary, w: Array) -> void:
	C.sfx("taiko", {"vol": 0.6})
	C.ctext.text(C.player.pos + Vector3.UP * 2.4, G.t("combat.goal.wave"), {"kind": "call", "color": Color("#ffb0a0"), "size": 1.05, "dur": 1.2})
	for i in int(w[2]):
		var a: float = S.turn + 2.0 + i * 2.4 + S.wave * 1.3
		var at: Vector3 = E.place(str(w[1]), S.x + sin(a) * 13.0, S.z + cos(a) * 13.0)
		if _recruit(S, str(w[1]), at) != null:
			C.fx.burst("summon", at + Vector3.UP, {"scale": 0.9, "color": Color("#c8a0ff")})


func _release(S: Dictionary) -> void:
	var c: Vector3 = S.mid
	C.fx.ring(c, 13.0, 0.8, COL.hold, 0.10)
	C.fx.flash(c + Vector3.UP * 2.0, COL.hold, 9.0, 0.5, 22.0)
	C.fx.burst("sparkle_hang", c + Vector3.UP, {"scale": 2.0, "color": COL.hold})
	C.fx.shake(0.35, 0.4)
	C.sfx("magic_circle", {"pos": c})
	C.sfx("explosion", {"pos": c, "vol": 0.7})
	for e: Foe in C.within(c, 14.0):
		C.damage(e, 60.0, {"element": "sun", "source": C.player, "kind": "field", "heavy": true, "dir": CombatAttacks.flat_dir(c, e.pos)})
		if not e.dead:
			e.stun(1.6)
	_win(S, "", c + Vector3.UP)


# ---- 打下铃铛 ---------------------------------------------------------------------------------------------------------------------------

func _posts(S: Dictionary) -> void:
	S.need = 3
	S.calls = _late(S.row)
	for i in 3:
		S.steps.append(_post.bind(S, i))


func _post(S: Dictionary, i: int) -> void:
	var at := _spot(S, S.turn + 0.5 + TAU * i / 3.0, S.r * 0.78, 0.7, 6.0)
	var q := _stand(S, at, i * 2.3 + S.turn, 0.7, _cyl(0.17, 6.0), 3.0)
	_mesh(q.node, "post")
	q["bell"] = Node3D.new()
	q.node.add_child(q.bell)
	q.bell.position = Props.ARM
	_mesh(q.bell, "bell")
	q["hang"] = q.node.to_global(Props.ARM)
	q["hp"] = 40.0
	q["swing"] = 0.0
	q["speed"] = 0.0
	q["fall"] = 0.0
	if S.after:
		return
	_react(q, {"material": "metal", "radius": 0.62, "height": 0.95, "pos": q.hang - Vector3(0, 0.95, 0),
		"on": {"hit": func(_r, el, power, info): _bell_hit(S, q, el, power, info)}})


func _bell_hit(S: Dictionary, q: Dictionary, el: String, power: float, info) -> void:
	if q.done or S.won:
		return
	var n := _force(power, info) * (2.0 if el == "earth" or el == "thunder" or info is Dictionary and info.get("heavy", false) else 1.0)
	q.hp -= n
	q.speed += 3.2 + minf(3.0, n * 0.06)
	C.fx.burst("spark", q.hang - Vector3(0, 0.4, 0), {"scale": 0.9, "color": Color("#ffe0a0")})
	C.sfx("ring_bell", {"pos": q.hang, "pitch": 1.0 + 0.2 * randf(), "vol": 0.8})
	if q.hp <= 0.0:
		q.done = true
		q.fall = 0.001
		C.fx.burst("spark", q.hang, {"scale": 1.5, "color": Color("#ffe0a0")})
		C.sfx("tear", {"pos": q.hang, "vol": 0.8})
		_gain(S, q.at + Vector3.UP)


func _silence_step(S: Dictionary, dt: float) -> void:
	for q in S.props:
		_swing(q, dt)
	if C.calm or C.player.pos.distance_squared_to(_land(S.x, S.z)) > 1600.0:
		return
	S.ring_t -= dt
	if S.calls > 0 and S.ring_t > 1.4 and _fallen(S):
		S.ring_t = 1.4               # one of theirs has fallen: the next stroke comes at once
	if S.ring_t > 0.0:
		return
	S.ring_t = 8.0
	var up: Array = S.props.filter(func(q): return not q.done)
	if up.is_empty():
		return
	var q: Dictionary = up[randi() % up.size()]
	q.speed += 4.4
	C.sfx("ring_bell", {"pos": q.hang, "vol": 1.0, "pitch": 0.85})
	C.fx.ring(q.hang - Vector3(0, 0.4, 0), 3.0, 0.8, COL.silence, 0.05)
	if S.calls > 0 and _fallen(S):
		S.calls -= 1
		var e := _recruit(S, "moth", q.hang + Vector3(0, 0.4, 0))
		if e != null:
			C.fx.burst("moon_motes", e.center(), {"scale": 1.2, "color": COL.silence})
	else:
		for e: Foe in S.camp.alive:
			if not e.dead and e.aggro:
				e.data["quick"] = C.time + 5.0


func _swing(q: Dictionary, dt: float) -> void:
	if q.fall > 0.0:
		if q.fall > 9.0:
			return
		q.fall += dt
		var y: float = Props.ARM.y - 0.5 * 14.0 * q.fall * q.fall
		var floor: float = _land(q.hang.x, q.hang.z).y - q.at.y + 0.30
		q.bell.position.y = maxf(floor, y)
		q.bell.rotation.z = lerpf(q.bell.rotation.z, 1.35, minf(1.0, dt * 6.0))
		if y <= floor:
			q.fall = 10.0
			q.bell.rotation.z = 1.35
			var at: Vector3 = q.bell.global_position
			C.fx.burst("dust_ring", at, {"scale": 0.8})
			C.sfx("bell", {"pos": at, "pitch": 0.7, "vol": 1.0})
			C.sfx("hit_metal", {"pos": at, "pitch": 0.7})
		return
	q.speed += (-9.0 * q.swing - 0.9 * q.speed) * dt
	q.swing = clampf(q.swing + q.speed * dt, -1.0, 1.0)
	q.bell.rotation.x = q.swing


func _drop_bell(q: Dictionary) -> void:
	q.fall = 10.0
	q.bell.position.y = _land(q.hang.x, q.hang.z).y - q.at.y + 0.30
	q.bell.rotation.z = 1.35


# ---- 推倒石柱 ---------------------------------------------------------------------------------------------------------------------------------

func _columns(S: Dictionary) -> void:
	S.need = 1
	for i in 3:
		S.steps.append(_column.bind(S, i))


func _column(S: Dictionary, i: int) -> void:
	var at := _spot(S, S.turn + 1.0 + TAU * i / 3.0, S.r * 0.74, 1.1, 6.0)
	var q := _stand(S, at, 0.0, 1.1, _cyl(0.86, 6.4), 3.2)
	q["mi"] = _mesh(q.node, "column")
	q["hp"] = 70.0
	q["shake"] = 0.0
	q["fall"] = 0.0
	q["dir"] = Vector3.ZERO
	if S.after:
		return
	_react(q, {"material": "stone", "radius": 0.95, "height": 6.2, "on": {"hit": func(_r, el, power, info): _column_hit(S, q, el, power, info)}})


func _column_hit(S: Dictionary, q: Dictionary, el: String, power: float, info) -> void:
	if q.done or S.won:
		return
	var from: Vector3 = C.player.pos
	var dir := CombatAttacks.flat_dir(from, q.at)
	if info is Dictionary and info.get("dir") is Vector3 and Vector2(info.dir.x, info.dir.z).length() > 0.2:
		dir = Vector3(info.dir.x, 0, info.dir.z).normalized()
	var heavy: bool = info is Dictionary and info.get("heavy", false) or power >= 2.0
	q.hp -= _force(power, info) * (1.7 if heavy or el in ["earth", "wind", "thunder"] else 0.8)
	q.shake = 1.0
	C.fx.burst("dust", q.at + Vector3.UP * (1.0 + randf() * 4.0), {"scale": 0.9, "color": Color("#d8c8a8")})
	C.fx.burst("debris", q.at + Vector3.UP * 0.6, {"scale": 0.5})
	C.sfx("rock_crumble", {"pos": q.at, "vol": 0.8})
	if q.hp > 0.0:
		return
	# it goes the way she pushed; a golem that stands roughly there gets it on the head
	for e: Foe in S.camp.alive:
		var to: Vector3 = e.pos - q.at
		to.y = 0.0
		if not e.dead and to.length() < LANE + e.radius and to.normalized().dot(dir) > 0.55:
			dir = to.normalized()
			break
	q.done = true
	q.fall = 0.001
	q.dir = dir
	(q.node as CollisionObject3D).collision_layer = 0
	for i in 3:
		C.fx.warn(q.at + dir * (2.2 + 2.2 * i), 1.5, FALL_SEC, Color("#ffb04a"), C.land_at(q.at.x + dir.x * (2.2 + 2.2 * i), q.at.z + dir.z * (2.2 + 2.2 * i)))
	C.sfx("wood_break", {"pos": q.at, "pitch": 0.6})
	C.sfx("rumble", {"pos": q.at, "vol": 1.0})


func _topple_step(S: Dictionary, dt: float) -> void:
	for q in S.props:
		if q.shake > 0.0:
			q.shake = maxf(0.0, q.shake - dt * 2.5)
			q.mi.rotation = Vector3(sin(S.t * 41.0), 0, cos(S.t * 37.0)) * 0.014 * q.shake
		if q.fall > 0.0 and q.fall < 9.0:
			q.fall += dt
			var u := clampf(q.fall / FALL_SEC, 0.0, 1.0)
			var axis := Vector3.UP.cross(q.dir).normalized()
			q.node.basis = Basis(axis, PI * 0.5 * u * u * u)
			if u >= 1.0:
				_crash(S, q)
	if S.won:
		return
	for e: Foe in S.camp.alive:
		if not e.dead and e.type == "golem":
			S["golem"] = e
			return
	if S.has("golem") and S.golem.hp <= 0.0:       # it has fallen; one she only left behind still has its life
		_win(S, "" if S.get("struck", false) else "beaten")


func _lie(q: Dictionary, yaw: float) -> void:
	q.fall = 10.0
	q.node.basis = Basis(Vector3.UP, yaw)
	q.mi.mesh = Props.piece("column_down")
	q.mi.rotation = Vector3.ZERO
	var b := q.node as CollisionObject3D
	b.collision_layer = 1
	var cs: CollisionShape3D = b.get_child(0)
	cs.shape = _box(Vector3(1.25, 1.25, 7.6))
	cs.position = Vector3(0, 0.55, 3.8)


func _crash(S: Dictionary, q: Dictionary) -> void:
	_lie(q, atan2(q.dir.x, q.dir.z))
	var es = G.sys("elements")
	if es and q.get("reactor") != null:
		es.unregister(q.reactor)
		q.reactor = null
	var a: Vector3 = q.at
	for i in 4:
		var p: Vector3 = a + q.dir * (1.4 + 1.8 * i)
		p.y = C.ground_at(p.x, p.z, a.y + 2.0)
		C.fx.burst("dust_ring" if i % 2 else "debris", p + Vector3.UP * 0.4, {"scale": 1.5})
		C.fx.burst("smoke", p + Vector3.UP * 0.5, {"scale": 1.3, "color": Color("#d8c8a8")})
	C.sfx("pillar_break", {"pos": a + q.dir * 4.0})
	C.sfx("quake", {"pos": a + q.dir * 4.0, "vol": 0.9})
	C.fx.shake(0.7, 0.5)
	C.hitstop(0.07)
	for e: Foe in C.enemies.duplicate():
		if e.dead or not _under(q, e.pos, e.radius + 0.75):
			continue
		var held := CombatTricks.part_of(e)
		if held.get("kind") == "brace":
			CombatTricks._shatter_slabs(held)
		C.damage(e, maxf(80.0, e.max_hp * 0.6) if e.type == "golem" else 80.0,
			{"element": "earth", "source": C.player, "kind": "field", "heavy": true, "shatter": true, "force": true, "dir": q.dir})
		if e.type == "golem":
			S["struck"] = true
			C.ctext.text(e.head_pos(1.4), G.t("combat.goal.crushed"), {"kind": "call", "color": COL.topple, "size": 1.3, "dur": 1.5})
		if not e.dead:
			e.stun(2.6)
			CombatRogues.opening(e, 3.2)
	var P = C.player
	if C.player_alive() and _under(q, P.pos, 0.9) and P.pos.y < a.y + 2.2:
		var by: Foe = S.camp.alive[0] if not S.camp.alive.is_empty() else null
		if by != null:
			CombatAttacks.hurt_player(C, by, 20.0, {"knock": 6.0, "element": "earth", "from": a})


static func _under(q: Dictionary, p: Vector3, w: float) -> bool:
	var to: Vector3 = p - q.at
	var along: float = to.dot(q.dir)
	return along > 0.2 and along < LANE + 0.6 and absf(to.x * q.dir.z - to.z * q.dir.x) < w


# ---- 点上火盆 -----------------------------------------------------------------------------------------------------------------------------------

func _braziers(S: Dictionary) -> void:
	S.need = 3
	for i in 3:
		S.steps.append(_brazier.bind(S, i))


func _brazier(S: Dictionary, i: int) -> void:
	var at := _spot(S, S.turn + 0.8 + TAU * i / 3.0, S.r * 0.66, 0.6, 1.4)
	var q := _stand(S, at, i * 1.4, 0.6, _cyl(0.30, 1.0), 0.5)
	_mesh(q.node, "brazier")
	q["coals"] = _mesh(q.node, "coals")
	q.coals.visible = false
	q["frost"] = []
	q["fire"] = null
	for k in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = Stock.spike(k)
		mi.material_override = Stock.spike_mat()
		mi.scale = Vector3.ONE * (0.20 + 0.05 * k)
		mi.position = Vector3(sin(k * 2.1 + i), -0.02, cos(k * 2.1 + i)) * 0.36
		q.node.add_child(mi)
		q.frost.append(mi)
	if S.after:
		return
	_react(q, {"kind": "lantern", "material": "metal", "radius": 0.85, "height": 1.2, "on": {"ignite": func(_i): return _brazier_lit(S, q),
		"extinguish": func(_i): return _brazier_out(S, q)}})


func _burn_on(q: Dictionary) -> void:
	q.coals.visible = true
	for mi in q.frost:
		mi.visible = false
	if q.fire == null:
		q.fire = _fire(q.node, 0.84, 0.58, 0.16, 0.84)


func _brazier_lit(S: Dictionary, q: Dictionary) -> bool:
	if q.done or S.won:
		return false
	q.done = true
	_burn_on(q)
	C.fx.burst("steam", q.at + Vector3.UP * 0.5, {"scale": 1.0})
	C.fx.burst("ignite", q.at + Vector3.UP * 0.9, {"scale": 1.0})
	C.sfx("greatlantern", {"pos": q.at, "vol": 0.7})
	_gain(S, q.at + Vector3.UP * 0.4)
	return true


## Wind and water put it out again, hers as well as theirs.
func _brazier_out(S: Dictionary, q: Dictionary) -> bool:
	if not q.done or S.won:
		return false
	q.done = false
	S.have = maxi(0, S.have - 1)
	q.coals.visible = false
	if q.fire != null:
		q.fire.queue_free()
		q.fire = null
	C.fx.burst("smoke", q.at + Vector3.UP * 0.9, {"scale": 0.9})
	C.sfx("lantern_out", {"pos": q.at})
	G.emit("camp:step", {"id": S.id, "have": S.have, "need": S.need})
	return true
