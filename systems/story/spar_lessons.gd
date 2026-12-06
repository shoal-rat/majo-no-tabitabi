extends Node
## 对练课 — the combat lessons folded into Fran's first spar (web src/story/spar-lessons.js). One system at a time, told by
## Fran in a short line and a task on the coach card; every task has a soft check, a timeout, and is ticked off early when
## she already did it. Nothing stops the fight: the spar runs around the lessons.
##   phase 0  lock · dodge · guard · counter     phase 1  answer · weave · read · rally (the stardust wolf)
##   phase 2  air · free
## Fran holds the next movement until the lessons of the current one are done or timed out. {interact} skips them all
## (a hotspot that follows her). Once done or skipped: flags.spar_lessons. The recollection never teaches.
## Events "spar:lesson" {id, how: done | timeout | skip | all}.
## TODO(combat): "lock" needs combat.lock_extras / lock_target (until then the lock action itself ticks it), the wolf
## beats need combat.spawn("wolf") and its enemy:stagger / enemy:read / enemy:killed events (skipped until then).

const BEATS := [
	{"id": "lock", "phase": 0, "max": 10.0, "hold": true},
	{"id": "dodge", "phase": 0, "max": 18.0},
	{"id": "guard", "phase": 0, "max": 18.0},
	{"id": "counter", "phase": 0, "max": 18.0},
	{"id": "answer", "phase": 1, "max": 30.0},
	{"id": "weave", "phase": 1, "max": 40.0, "hold": true, "phantom": true},
	{"id": "read", "phase": 1, "max": 25.0, "hold": true, "phantom": true},
	{"id": "rally", "phase": 1, "max": 30.0, "hold": true, "phantom": true},
	{"id": "air", "phase": 2, "max": 40.0},
	{"id": "free", "phase": 2, "max": 6.0, "last": true},
]

var S
var L = null               # the running lesson set: {d, i, t, shown, phantom, proxy, skip}
var seen: Dictionary = {}


func _init(story) -> void:
	S = story
	name = "lessons"


func _ready() -> void:
	G.on("player:dodge", _on_dodge)
	G.on("spell:clash", _on_clash)
	G.on("spar:broken", func(_e): _saw("answer"))
	G.on("spar:tumble", func(_e): _saw("air"))
	G.on("enemy:stagger", func(e): _phantom_event(e, "weave"))
	G.on("enemy:read", func(e): _phantom_event(e, "read"))
	G.on("enemy:killed", _on_killed)


var active: bool:
	get: return L != null


## tests: {beat, shown, t, seen}
var state:
	get:
		if L == null:
			return null
		var b = _beat()
		return {"beat": b.id if b else null, "shown": bool(L.shown), "t": snappedf(L.t, 0.1), "seen": seen.keys()}


func wanted(story: bool) -> bool:
	var fl: Dictionary = S.flags()
	return story and not fl.get("spar_lessons", false) and str(G.params.get("lessons", "")) != "0"


func begin(d: Dictionary) -> void:
	seen.clear()
	L = {"d": d, "i": -1, "t": 0.0, "shown": false, "phantom": null, "proxy": null, "skip": null, "vars": {}}
	var C = G.sys("combat")
	if C and C.get("lock_extras") is Array:
		var n = G.sys("cast").get_npc("fran") if G.sys("cast") else null
		L.proxy = {"pos": n.pos if n else S.anchor("franTrial"), "height": 1.75, "radius": 0.7, "lock_range": 45.0, "dead": false, "fran": true}
		C.lock_extras.append(L.proxy)
	var I = G.sys("interact")
	if I:
		# the lowest priority: any real interactable in reach wins the key
		L.skip = I.add({"get_pos": _skip_pos, "radius": 3.0, "priority": -10, "broom": true,
			"enabled": func(): return L != null and L.i >= 0 and L.i < BEATS.size(),
			"prompt": func(): return G.t("story.spar.lesson.skip"), "on_interact": skip_all})
	_next()


func _skip_pos(_o):
	var P = G.sys("player")
	return P.pos + Vector3(0, 1, 0) if P else null


func _end() -> void:
	if L == null:
		return
	var C = G.sys("combat")
	if C and L.proxy != null and C.get("lock_extras") is Array:
		L.proxy.dead = true
		C.lock_extras.erase(L.proxy)
		if C.get("lock_target") == L.proxy:
			C.lock_target = null
	if L.skip:
		L.skip.remove()
	_dispel()
	var ui = G.sys("ui")
	if ui:
		ui.coach({})
	L = null


func _finish(how: String) -> void:
	var sv = G.sys("save")
	if sv:
		sv.set_flag("spar_lessons", true)
	S.save()
	G.emit("spar:lesson", {"id": "all", "how": how})
	_end()


func skip_all() -> void:
	if L == null:
		return
	var A = G.sys("audio")
	if A:
		A.sfx("ui_cancel_soft", {"vol": 0.5})
	_finish("skip")


## the bout is over: done = it ended with a result (the lessons count as learned), else it was abandoned
func close(done: bool) -> void:
	if L:
		if done:
			_finish("end")
		else:
			_end()


func _beat():
	return BEATS[L.i] if L != null and L.i >= 0 and L.i < BEATS.size() else null


func _show(b: Dictionary) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.coach({"who": G.t("story.spar.lesson.who"), "line": G.t("story.spar.lesson.%s.line" % b.id),
			"task": S.fill(G.t("story.spar.lesson.%s.task" % b.id), L.vars), "n": L.i + 1, "of": BEATS.size(),
			"dur": b.max if b.get("last", false) else 0.0})


func _next() -> void:
	L.i += 1
	L.t = 0.0
	L.shown = false
	if _beat() == null:
		_finish("done")


func complete(id, how := "done") -> void:
	var b = _beat()
	if b == null or b.id != id or not L.shown:
		return
	G.emit("spar:lesson", {"id": id, "how": how})
	if how == "done":
		var ui = G.sys("ui")
		if ui:
			ui.coach({"done": true})
		var A = G.sys("audio")
		if A:
			A.sfx("ui_confirm", {"vol": 0.55})
	if b.get("phantom", false) and (id == "rally" or how != "done") and L.phantom != null:
		_dispel()
	_next()


# ---- the stardust wolf of the second movement (combat's) -------------------------------------------------------------------

func _conjure() -> void:
	var C = G.sys("combat")
	var P = G.sys("player")
	var n = G.sys("cast").get_npc("fran") if G.sys("cast") else null
	if C == null or not C.has_method("spawn") or P == null or n == null or L.phantom != null:
		return
	var v := Vector3(P.pos.x - n.pos.x, 0, P.pos.z - n.pos.z).normalized()
	var pos := Vector3(P.pos.x + v.z * 6.0 - v.x * 2.0, P.pos.y, P.pos.z - v.x * 6.0 - v.z * 2.0)
	var camp := {"id": "spar_lesson", "x": pos.x, "z": pos.z, "r": 30.0}
	var e = C.spawn("wolf", pos, {"camp": camp, "aggro": true, "persistent": true, "hp_mul": 0.75, "dmg_mul": 0.35})
	if e == null:
		return
	if "phantom" in e:
		e.phantom = true
	if "poise_max" in e:
		e.poise_max = 55.0   # a lesson: its stance breaks after a few woven hits, well before it falls
		e.poise = 55.0
	L.phantom = e
	var Cast = G.sys("cast")
	if Cast:
		Cast.gesture("fran", "cast_raise")


func _dispel() -> void:
	if L == null or L.phantom == null:
		return
	var e = L.phantom
	L.phantom = null
	var C = G.sys("combat")
	if C and is_instance_valid(e) and not e.get("dead") and C.has_method("despawn"):
		C.despawn(e)


# ---- soft checks (anything she does counts, even before it is asked) -----------------------------------------------------------

func _saw(id: String) -> void:
	if L == null:
		return
	seen[id] = true
	complete(id)


func _on_dodge(_e) -> void:
	if L == null:
		return
	var P = G.sys("player")
	for s in S.stubs.shots:
		if s.alive and s.team == "enemy" and s.get("data", {}).has("fran_spar") and P and s.pos.distance_to(P.pos) < 7.0:
			_saw("dodge")
			return
	var C = G.sys("combat")
	if C and C.get("shots") is Array:
		for s in C.shots:
			if s.get("alive", false) and P and (s.pos as Vector3).distance_to(P.pos) < 7.0:
				_saw("dodge")
				return


func _on_clash(e) -> void:
	if L == null or not (e is Dictionary):
		return
	if str(e.get("result", "")) in ["block", "reflect"] and (e.get("defender") == null or e.get("defender") == G.sys("player")):
		_saw("guard")


func _phantom_event(e, id: String) -> void:
	if L != null and e is Dictionary and L.phantom != null and e.get("enemy") == L.phantom:
		_saw(id)


func _on_killed(e) -> void:
	if L == null or not (e is Dictionary) or L.phantom == null or e.get("enemy") != L.phantom:
		return
	L.phantom = null
	for k in ["rally", "weave", "read"]:
		seen[k] = true
	var b = _beat()
	if b:
		complete(b.id)


# ---- what the spar asks ------------------------------------------------------------------------------------------------

## a hit of hers on Fran; open = during an opening
func on_hit(open: bool) -> void:
	if open and L != null:
		_saw("counter")


## may the next movement begin? (not while lessons of an earlier one are open)
func allows(phase: int) -> bool:
	var b = _beat()
	return L == null or b == null or int(b.phase) >= phase


## the lowest hp a hit may leave Fran at (the lessons of this movement come first); 0 = no floor
func min_hp(d: Dictionary) -> float:
	var b = _beat()
	if L == null or b == null or b.get("last", false) or int(b.phase) > int(d.phase):
		return 0.0
	var M: Dictionary = d.M
	if int(d.phase) < int(M.last):
		return float(M.phaseAt[d.phase + 1])
	return maxf(1.0, roundf(float(M.phaseAt[M.last]) * 0.5))


## should Fran stay in her rest (a lesson that wants the stage)?
var holds: bool:
	get:
		var b = _beat()
		return L != null and b != null and b.get("hold", false) and L.shown and int(b.phase) <= int(L.d.phase)


func tick(dt: float) -> void:
	if L == null:
		return
	var d: Dictionary = L.d
	var b = _beat()
	if b == null or int(b.phase) > int(d.phase):
		return   # its movement has not come yet
	var C = G.sys("combat")
	if not L.shown:
		# already done earlier in the bout: tick it off quietly
		if seen.has(b.id) and not b.get("phantom", false):
			L.shown = true
			complete(b.id)
			return
		if b.get("phantom", false) and L.phantom == null and b.id == "weave":
			_conjure()
		if b.get("phantom", false) and L.phantom == null:
			_next()   # no wolf (combat absent, or it is gone already)
			return
		L.shown = true
		_show(b)
	L.t += dt
	if b.id == "lock":
		var locked: bool = C != null and L.proxy != null and C.get("lock_target") == L.proxy
		var inp = G.sys("input")
		if not locked and (C == null or not (C.get("lock_extras") is Array)) and inp and inp.pressed("lock"):
			locked = true   # TODO(combat): the stand-in has no lock-on; pressing the lock key counts
		if locked:
			complete("lock")
			return
	if L.t >= float(b.max):
		if b.get("last", false):
			var ui = G.sys("ui")
			if ui:
				ui.coach({})
			_next()
			return
		complete(b.id, "timeout")
