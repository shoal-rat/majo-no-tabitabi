extends Node
## 对练课 — the combat lessons folded into Fran's first spar (web src/story/spar-lessons.js). One system at a time, told by
## Fran in a short line and a task on the coach card; every task has a soft check, a timeout, and is ticked off early when
## she already did it. Nothing stops the fight: the spar runs around the lessons.
##   phase 0  lock · dodge · guard · counter     phase 1  answer · weave · read · rally (the stardust wolf)
##   phase 2  air · free
## Fran holds the next movement until the lessons of the current one are done or timed out. {interact} skips them all
## (a hotspot that follows her). Once done or skipped: flags.spar_lessons. The recollection never teaches.
## Events "spar:lesson" {id, how: done | timeout | skip | all}.
## The bout log also remembers which card to resume. A practice wolf is
## always conjured afresh, never kept in a save or a returning lock.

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
	G.on("spar:evaded", func(_e): _saw("dodge"))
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
	L = {"d": d, "i": -1, "t": 0.0, "shown": false, "conjured": false, "phantom": null, "proxy": null, "skip": null, "vars": {}}
	# Old saves only have the fight counters. Avoid teaching a ground
	# movement against an opponent who is already circling overhead.
	var card := str(d.log.get("lesson", ""))
	for i in BEATS.size():
		if BEATS[i].id == card or (int(BEATS[i].phase) >= int(d.phase) and card.is_empty()):
			L.i = i - 1
			break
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
		if is_same(C.get("lock_target"), L.proxy):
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


## Preview the next spell through recovery. During the window prefer
## any valid counter the player has already selected, including earth
## for falling stars and thunder for water.
func teaching_answer() -> bool:
	var b = _beat()
	return b != null and b.id == "answer"


func _answer() -> bool:
	var d: Dictionary = L.d
	var pat: String = d.get("lesson_spell", "")
	if not pat in ["fan", "rain", "bubbles", "frost"]:
		return false
	var ui = G.sys("ui")
	var sp = G.sys("spells")
	var inp = G.sys("input")
	if ui == null or sp == null or inp == null:
		return false
	var candidates: Array = CombatSpar.ANSWERS[pat]
	var ready := candidates.has(sp.selected)
	var choice: String = sp.selected if ready else candidates[0]
	var live: bool = d.stage == "windup"
	var key := "story.spar.lesson.reply."
	var mode := ("now" if live else "wait") if ready else ("switch" if live else "prepare")
	var slot := preload("res://systems/spells/book.gd").ELEMENT_ORDER.find(choice) + 1
	var switch: String = inp.element_hint(slot)
	var cast: String = inp.key_label("cast")
	if L.get("card") == pat and L.mode == mode and L.choice == choice and L.switch == switch and L.cast == cast:
		return true
	L.card = pat
	L["mode"] = mode
	L["choice"] = choice
	L["switch"] = switch
	L["cast"] = cast
	var vars := {"element": G.t("core.element." + choice), "switch": switch, "cast": cast}
	ui.coach({"who": G.t("story.spar.lesson.who"), "line": G.t(key + pat),
		"task": S.fill(G.t(key + mode), vars), "n": L.i + 1, "of": BEATS.size()})
	return true


func _show(b: Dictionary) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.coach({"who": G.t("story.spar.lesson.who"), "line": G.t("story.spar.lesson.%s.line" % b.id),
			"task": S.fill(G.t("story.spar.lesson.%s.task" % b.id), L.vars), "n": L.i + 1, "of": BEATS.size(),
			"dur": b.max if b.get("last", false) else 0.0})


func _next() -> void:
	L.i += 1
	L["card"] = ""
	L.t = 0.0
	L.shown = false
	L["bridge"] = 0.0
	L["bridge_shown"] = false
	L["bridge_focus"] = false
	if _beat() == null:
		_finish("done")
	else:
		L.d.log["lesson"] = _beat().id


func complete(id, how := "done") -> void:
	var b = _beat()
	if b == null or b.id != id or not L.shown:
		return
	G.emit("spar:lesson", {"id": id, "how": how})
	if how == "done":
		var ui = G.sys("ui")
		if ui:
			ui.coach({"done": true})
		# The lock already has its clasp. Let the other answers follow
		# the impact. A second card in the same gesture joins the first.
		if id != "lock":
			L["reply"] = 0.145
	if b.get("phantom", false) and (id == "rally" or how != "done") and L.phantom != null:
		_dispel()
	_next()


# ---- the stardust wolf of the second movement (combat's) -------------------------------------------------------------------

## Place her partner in a clear lane beside the teacher. On Continue the
## camera may still be facing away from the sparring circle. Frame the
## newcomer once, yielding to any movement or look as in the first beat.
func _entrance(C, P, teacher: Vector3) -> Vector3:
	var floor_at: Vector3 = P.pos
	floor_at.y = C.ground_at(floor_at.x, floor_at.z, floor_at.y + 0.9)
	var centre: Vector3 = S.anchor("franTrial")
	var forward := teacher - floor_at
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.04 else Vector3(sin(P.yaw), 0.0, cos(P.yaw))
	var lens: Camera3D = G.camera
	var eye: Vector3 = lens.global_position if lens else P.pos + Vector3.UP
	var aim: Vector3 = -lens.global_basis.z if lens else forward
	var best := Vector3.INF
	var cost := INF
	var across := forward.cross(Vector3.UP)
	for angle in [0.45, -0.45, 0.83, -0.83, 1.34, -1.34, 1.98, -1.98, 2.64, -2.64]:
		var dir: Vector3 = forward * cos(angle) + across * sin(angle)
		var point := floor_at + dir * 6.35
		point.y = C.ground_at(point.x, point.z, floor_at.y + 1.5)
		if absf(point.y - floor_at.y) > 0.82 or C.is_water(point.x, point.z):
			continue
		var lane := point + Vector3.UP * 0.67
		if not C.clear_segment(floor_at + Vector3.UP * 0.67, lane):
			continue
		var score := 2.6 * (1.0 - aim.dot((lane - eye).normalized())) + 0.54 * absf(angle)
		score += 0.42 * maxf(0.0, point.distance_to(centre) - 9.0)
		if not C.clear_segment(eye, lane):
			score += 6.0
		if score >= cost:
			continue
		var edge := dir.cross(Vector3.UP) * 0.63
		if not C.clear_segment(lane - edge, lane + edge) or not C.clear_segment(lane + edge, lane - edge):
			continue
		cost = score
		best = point
	return best if best.is_finite() else centre + across * 4.5


func _conjure() -> void:
	var C = G.sys("combat")
	var P = G.sys("player")
	var n = G.sys("cast").get_npc("fran") if G.sys("cast") else null
	if C == null or not C.has_method("spawn") or P == null or n == null or L.phantom != null:
		return
	var pos := _entrance(C, P, n.pos)
	var camp := {"id": "spar_lesson", "x": pos.x, "z": pos.z, "r": 30.0}
	var e = C.spawn("wolf", pos, {"camp": camp, "aggro": true, "persistent": true,
		"yaw": atan2(P.pos.x - pos.x, P.pos.z - pos.z), "hp_mul": 0.75, "dmg_mul": 0.35})
	if e == null:
		return
	# The clearing silences wild animals during a story scene. The
	# conjured wolf alone must be able to tell, lunge and be parried.
	e.phantom = true
	e.ignore_calm = true
	e.no_drop = true
	if "poise_max" in e:
		e.poise_max = 55.0   # a lesson: its stance breaks after a few woven hits, well before it falls
		e.poise = 55.0
	L.phantom = e
	L.conjured = true
	var lens = G.sys("camera")
	if lens and C.get("lock_target") == null:
		lens.face_opponent(pos)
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
	if L == null or S.stubs.shots.is_empty():
		return
	var P = G.sys("player")
	for s in S.stubs.shots:
		if s.alive and s.team == "enemy" and s.get("data", {}).has("fran_spar") and P \
				and CombatShots._seg_capsule(s.pos, s.vel * 0.7, P.pos, 0.45, 1.6, s.radius) <= 1.0 \
				and (s.vel as Vector3).dot(P.pos + Vector3.UP - s.pos) > 0.0:
			_saw("dodge")
			return


func _on_clash(e) -> void:
	if L == null or not (e is Dictionary):
		return
	if str(e.get("result", "")) in ["block", "reflect"] and (e.get("defender") == null or e.get("defender") == G.sys("player")):
		_saw("guard")


func _phantom_event(e, id: String) -> void:
	if L != null and e is Dictionary and L.phantom != null and is_same(e.get("enemy"), L.phantom):
		_saw(id)


func _on_killed(e) -> void:
	if L == null or not (e is Dictionary) or L.phantom == null or not is_same(e.get("enemy"), L.phantom):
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


## A new drill starts at a rest, after enough exchanges. The
## completed card otherwise disappears while the teacher keeps attacking.
func _bridge(dt: float, phase: int) -> void:
	L.bridge += dt
	if L.bridge < 1.35:
		return
	var ui = G.sys("ui")
	if not ui:
		return
	var key := "story.spar.lesson." + ("again" if phase == 0 else "return")
	var C = G.sys("combat")
	var focused: bool = C != null and L.proxy != null and is_same(C.get("lock_target"), L.proxy)
	if L.bridge_shown and (phase == 0 or L.bridge_focus == focused):
		return
	L.bridge_focus = focused
	var task := "story.spar.lesson.focus" if phase > 0 and focused else key + ".task"
	ui.coach({"who": G.t("story.spar.lesson.who"), "line": G.t(key + ".line"),
		"task": S.fill(G.t(task)), "compact": true})
	L.bridge_shown = true


func tick(dt: float) -> void:
	if L == null:
		return
	# Keep this in the current bout. Leaving, skipping or loading
	# discards the reply along with L. It never advances a card.
	if L.has("reply"):
		L.reply -= dt
		if L.reply <= 0.0:
			L.erase("reply")
			var A = G.sys("audio")
			if A and G.mode == "play":
				A.sfx("lesson_reply")
	var d: Dictionary = L.d
	var b = _beat()
	if b == null:
		return
	if int(b.phase) > int(d.phase):
		_bridge(dt, int(d.phase))
		return
	# Damage/cast counters may have reached the next threshold before
	# the player learned this movement. Resume with the right teacher.
	L.d.log["lesson_phase"] = int(d.phase)
	var C = G.sys("combat")
	if not L.shown:
		# already done earlier in the bout: tick it off quietly
		if seen.has(b.id) and (not b.get("phantom", false) or L.phantom != null):
			L.shown = true
			complete(b.id)
			return
		if b.get("phantom", false) and L.phantom == null and not L.conjured:
			_conjure()
		if b.get("phantom", false) and L.phantom == null:
			_next()   # no wolf (combat absent, or it is gone already)
			return
		L.shown = true
		if b.id != "answer" or not _answer():
			_show(b)
	elif b.id == "answer":
		_answer()
	L.t += dt
	if b.id == "lock":
		var locked: bool = C != null and L.proxy != null and is_same(C.get("lock_target"), L.proxy)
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
