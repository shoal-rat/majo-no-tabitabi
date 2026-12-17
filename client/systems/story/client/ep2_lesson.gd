extends RefCounted
## ep2-10 · 跟着我飞 — the first lesson is flying well enough for someone behind you (docs/story/scripts/ep2-10.md).
##   c_e2_lesson  after the web teach: she leads Saya on the broom, three laps from the practice field. Lap 1: in under
##                the south gate, round four bends of the street canyons, out and back over the field; where her line
##                cut an awning too fine, Saya bumps it (comic; the awning gives); the roof children jeer from a ledge.
##                Lap 2: the same bends, Saya closer behind and clear of the awnings (she learned), then up out of the
##                canyon onto the city's high flyer lane, west along it and down over the south-west roofs to the field.
##                Lap 3: the bends, then up the canyon over the roofs to the top of the bell keep and back down, Saya
##                close behind.
##                Saya is the kit's K4 follower (her path a few seconds later, to the side); the gap shrinks each lap.
##                On the field the children wait at the fence; she answers them (ledger ep2_kids).

const X = preload("res://systems/story/client/ep2_lib.gd")

const KIDS := ["e2KidA", "e2KidB", "e2KidC"]
## Line up outside the arch. A direct diagonal from the grass to the inside hits the west pier.
const BENDS := ["c_e2_gateOut", "c_e2_bend1", "c_e2_bend2", "c_e2_bend3", "c_e2_bend4"]
## Pass the outer towers before turning west toward the meadow.
const EXIT := ["c_e2_gateIn", "c_e2_gateOut"]
## lap 3 after the bends: up the canyon to the keep's top and back down (over the roofs: the children's race lane)
## Rise before the eave and leave the spire behind before descending. Keep the children's chase unchanged.
const CANYON := ["c_e2_canyon2", "c_e2_canyon3", "c_e2_bellApproach", "c_e2_bellTurn", "c_e2_bellExit", "c_e2_bellApproach",
	"c_e2_canyon3", "c_e2_canyon2", "c_e2_southApproach"]
## lap 2 after the bends: up onto the high lane (the city's flyer ring at 82 m), west along it, down past the south-west
## roofs to the field
const LANE := ["c_e2_lane1", "c_e2_lane2", "c_e2_lane3"]
const ROUTES := [BENDS + EXIT, BENDS + LANE, BENDS + CANYON + EXIT]
## each lap: Saya's lag behind her (s), whether her line can still bump an awning, the line at its end ("" = land)
const LAPS := [
	{"delay": 2.5, "bumps": true, "kids": "c_e2_lesson_kids", "then": "c_e2_lesson_lap2"},
	{"delay": 1.7, "bumps": false, "kids": "c_e2_lesson_kids2", "then": "c_e2_lesson_lap3"},
	{"delay": 1.1, "bumps": false, "kids": "", "then": ""},
]
const TURN_H := 14.0             # m over the field: the turn between laps (she does not land)
const AWNINGS := ["c_e2_awning1", "c_e2_awning2"]
const PASS_R := 7.0              # a point counts within this (horizontal), |dy| < PASS_DY
const PASS_DY := 7.0
const BUMP_R := 1.6
const CHECKPOINT := "sayaFlight"     # next unflown ring, never a world position
const HINT_DELAY := 9.0


## A pre-lesson save still starts with the conversation. Never turn malformed progress into a finished lap.
static func checkpoint(v) -> Dictionary:
	var cp = v.get(CHECKPOINT) if v is Dictionary else null
	if not (cp is Dictionary):
		return {}
	var lap = cp.get("lap")
	var gate = cp.get("next")
	if not (lap is int or lap is float) or not (gate is int or gate is float):
		return {}
	if not is_finite(lap) or not is_finite(gate) or lap < 0 or lap >= LAPS.size() or lap != int(lap):
		return {}
	return cp if gate >= 0 and gate <= ROUTES[int(lap)].size() and gate == int(gate) else {}


static func play(S, _step: Dictionary, ok: Callable) -> void:
	var stg = X.stage()
	var v = S.vars()
	var cp := checkpoint(v)
	if cp.is_empty():
		await X.say("c_e2_lesson_a", {"npc": "saya"})
		cp = {"lap": 0, "next": 0}
	if not ok.call():
		return
	var C = G.sys("cast")
	var kit = _kit(S)
	var comp = kit.get("companions") if kit else null
	if stg:
		stg.hold["saya"] = true
		for id in KIDS:
			stg.hold[id] = true
	var field: Vector3 = S.anchor("c_e2_lessonEnd")
	var turn := field + Vector3(0, TURN_H, 0)
	var aw: Array = []
	for id in AWNINGS:
		aw.append(S.anchor(id))
	var lap0 := int(cp.lap)
	var next0 := int(cp.next)
	var st := {"lap": lap0, "next": next0, "bumps": 0, "kids": next0 > 3,
		"mark": null, "best": INF, "end_t": -1.0, "t": 0.0, "hint": HINT_DELAY}
	var pts := _lap(S, lap0, turn, field)
	var on_bump := func(e):
		if e is Dictionary and str(e.get("npc", "")) == "saya":
			_bumped(S, st, stg, e.get("at"))
	if comp and comp.has_method("follower"):
		X.on("kit:bump", on_bump)
	_follow(comp, lap0, aw)
	X.coach("count.lap", {"n": lap0 + 1}, 4.0)
	_guide(S, stg, st, pts, v, turn)
	while ok.call():
		var dt := G.get_process_delta_time()
		var P = X.player()
		if P == null or G.mode != "play":
			await G.get_tree().process_frame
			continue
		st.t = float(st.t) + dt
		var pp: Vector3 = P.pos
		var lap: int = st.lap
		var i: int = st.next
		if i < pts.size():
			var tp: Vector3 = pts[i]
			var last := lap == LAPS.size() - 1 and i == pts.size() - 1
			if _reached(pp, tp, P.on_broom, last):
				if last and P.on_broom and P.broom:
					P.broom.request_landing()
				st.next = i + 1
				if i < BENDS.size() and P.broom:
					P.broom.offer_tight_turn()
				if lap == 1 and i == BENDS.size() - 1:
					# The delivery lane is behind the fourth bend, above the roofs. Signal the climb before it is visible.
					X.bark(func(): return ok.call() and int(st.next) == BENDS.size(), "c_e2_lesson_climb")
					X.coach("lesson.climbNow", {}, 4.0)
				elif i >= 1 and i < BENDS.size():
					X.coach("count.bends", {"lap": lap + 1, "n": i}, 3.0)
				if lap == 1 and i == BENDS.size():
					X.bark(ok, "c_e2_lesson_lane")
				if lap == LAPS.size() - 1 and i == ROUTES[lap].find("c_e2_bellTurn"):
					X.bark(ok, "c_e2_lesson_top")
				if int(st.next) >= pts.size() and lap < LAPS.size() - 1:
					X.bark(ok, str(LAPS[lap].then))
					st.lap = lap + 1
					st.next = 0
					st.kids = false
					pts = _lap(S, int(st.lap), turn, field)
					_follow(comp, int(st.lap), aw)
					X.coach("count.lap", {"n": int(st.lap) + 1}, 4.0)
				_guide(S, stg, st, pts, v, turn)
			else:
				var distance := pp.distance_to(tp)
				if distance < float(st.best) - 2.0:
					st.best = distance
					st.hint = HINT_DELAY
				# A full-speed right angle can leave the rider facing a balcony, with the next
				# ring straight through the building. Suggest a sidestep only on actual contact.
				var street: bool = i > 0 and (i < BENDS.size() or (i < pts.size() - 1 and ROUTES[lap][i] in EXIT))
				if street and P.on_broom and P.body and P.body.is_on_wall():
					st.wall = float(st.wall) + dt
					if st.wall >= 2.0:
						X.coach(_street_hint(pp, pts[i - 1], tp), {}, 4.0)
						st.wall = -10.0
				elif float(st.wall) > 0.0:
					st.wall = 0.0
				st.hint = float(st.hint) - dt
				if float(st.hint) <= 0.0:
					_recover(pp, tp, P.on_broom, last)
					st.hint = 2.0 * HINT_DELAY
		# the children on their ledge, as she comes up on the third bend (laps 1 and 2)
		var kl := str(LAPS[st.lap].kids)
		if kl != "" and not st.kids and int(st.next) >= 3 and pp.distance_to(S.anchor("c_e2_kidsLedge")) < 26.0:
			st.kids = true
			X.bark(func(): return ok.call() and int(st.lap) == lap and int(st.next) < BENDS.size(), kl)
		if C and int(st.lap) < LAPS.size() - 1:
			_kids_ledge(S, C, float(st.t))
		# done: back on the field, off the broom or low; Saya lands beside her a few seconds later
		if int(st.lap) == LAPS.size() - 1 and int(st.next) >= pts.size():
			if float(st.end_t) < 0.0:
				st.end_t = float(st.t)
			var sp = C.pos_of("saya") if C else null
			# Allow the normal swept landing to finish before dialogue freezes movement.
			# Pulling up again must not lock a completed lesson.
			var elapsed := float(st.t) - float(st.end_t)
			var caught := not (sp is Vector3) or X.flat(sp, pp) < 16.0 or elapsed > float(LAPS[-1].delay) + 4.0
			if caught and (not P.on_broom or elapsed >= 1.5):
				break
		await G.get_tree().process_frame
	if is_instance_valid(st.mark):
		st.mark.queue_free()
	if comp and comp.has_method("stop"):
		comp.stop("saya")
		X.off("kit:bump", on_bump)
	if not ok.call():
		return
	# down on the grass; the three at the fence
	var home: Vector3 = S.anchor("c_e2_lessonSaya")
	if C:
		C.walk_pose("saya", home, 3.1)
		for k in 3:
			C.walk_pose(KIDS[k], field + Vector3(-6.0 + k * 1.3, 0, -4.0), 0.6)
	var r := await X.say("c_e2_lesson_b", {"npc": "saya"})
	if not ok.call():
		return
	var ch := X.choice(r)
	X.lset("kids", ["promise", "invite", "ignore"][clampi(ch, 0, 2)] if ch >= 0 else "ignore")
	await X.say("c_e2_lesson_c", {"npc": "saya"})
	if not ok.call():
		return
	if v is Dictionary:
		v.erase(CHECKPOINT)
	if stg:
		stg.hold.erase("saya")
		for id in KIDS:
			stg.hold.erase(id)


static func _follow(comp, lap: int, aw: Array) -> void:
	if comp and comp.has_method("follower"):
		var row: Dictionary = LAPS[lap]
		comp.follower("saya", {"broom": true, "delay": row.delay, "gap": 2.5,
			"bumps": aw if row.bumps else [], "bump_r": BUMP_R})


static func _reached(p: Vector3, to: Vector3, mounted: bool, landing: bool) -> bool:
	if X.flat(p, to) >= PASS_R:
		return false
	if landing:
		return absf(p.y - to.y) < (2.5 if mounted else PASS_DY)
	return mounted and absf(p.y - to.y) < PASS_DY


## The hoop, compass, objective and save always refer to the same unflown point. The past code
## needed a successor to orient a hoop, leaving every turn over the field and the landing invisible.
static func _guide(S, stage, st: Dictionary, pts: Array, v, turn: Vector3) -> void:
	var i := int(st.next)
	if i >= pts.size():
		if is_instance_valid(st.mark):
			st.mark.visible = false
		if stage:
			stage.lesson_target(null, X.text("lesson.finish"))
		return
	var lap := int(st.lap)
	var at: Vector3 = pts[i]
	var from: Vector3 = pts[i - 1] if i > 0 else turn
	var end := i == pts.size() - 1
	var landing := end and lap == LAPS.size() - 1
	if is_instance_valid(st.mark):
		X.aim_marker(st.mark, at, at - from)
	else:
		st.mark = X.marker(at, at - from)
		_add_core(st.mark)
	st.best = INF
	st.wall = 0.0
	if landing:
		st.mark.basis = Basis.IDENTITY
		st.mark.position.y += 0.28
	st.hint = HINT_DELAY
	var key := "lesson.follow"
	if end:
		key = "lesson.land" if landing else "lesson.turn"
	elif ROUTES[lap][i] in EXIT:
		key = "lesson.gate"
	elif lap == 1 and i >= BENDS.size():
		if i == BENDS.size():
			key = "lesson.climb"
		else:
			key = "lesson.tower" if i == ROUTES[lap].size() - 1 else "lesson.lane"
	elif lap == 2 and i >= BENDS.size():
		key = "lesson.keep" if i <= ROUTES[lap].find("c_e2_bellTurn") else "lesson.back"
	if stage:
		stage.lesson_target(at, X.text(key, {"lap": lap + 1, "n": i + 1, "of": pts.size()}))
	if v is Dictionary:
		v[CHECKPOINT] = {"lap": lap, "next": i}
		if i == 0 or end or (lap == 1 and i == BENDS.size()):
			S.save()


## A single opaque blue band remains readable when the additive glow washes out against clouds.
static func _add_core(hoop: MeshInstance3D) -> void:
	var core := MeshInstance3D.new()
	var inner := TorusMesh.new()
	inner.inner_radius = 2.30
	inner.outer_radius = 2.48
	inner.rings = 36
	inner.ring_segments = 6
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("269eff")
	core.mesh = inner
	core.material_override = ink
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hoop.add_child(core)


static func _street_hint(p: Vector3, from: Vector3, to: Vector3) -> String:
	var forward := to - from
	var right := Vector3(-forward.z, 0, forward.x).normalized()
	var side := right.dot(p - from)
	if absf(side) < 1.5:
		return "lesson.backOff"
	return "lesson.slideLeft" if side > 0.0 else "lesson.slideRight"


static func _recover(p: Vector3, to: Vector3, mounted: bool, landing: bool) -> void:
	var hint := "lesson.return"
	if not mounted and not landing:
		hint = "lesson.remount"
	elif p.y > to.y + (2.5 if landing else 5.0):
		hint = "lesson.lower"
	elif p.y < to.y - 5.0:
		hint = "lesson.higher"
	X.coach(hint, {}, 4.0)


## A lap's points: the bends (and on the last lap the canyon to the keep), then the turn over the field or the landing.
static func _lap(S, lap: int, turn: Vector3, field: Vector3) -> Array:
	var out: Array = []
	for id in ROUTES[lap]:
		out.append(S.anchor(id))
	out.append(field if lap == LAPS.size() - 1 else turn)
	return out


static func _kit(S):
	var L = S.get("layer") if S else null
	return L.get("kit") if L else null


## The three on a ledge by the third bend, legs dangling (they are flyers: hovering on their brooms).
static func _kids_ledge(S, C, t: float) -> void:
	var a: Vector3 = S.anchor("c_e2_kidsLedge")
	for k in 3:
		C.air_pose(KIDS[k], a + Vector3(-2.4 + k * 2.4, 0.25 * sin(t * 1.7 + k), 0.0), 0.4, true)


## A bump: the awning gives, she wobbles, a line (once per bump), the hint after three.
static func _bumped(S, st: Dictionary, stg, at) -> void:
	st.bumps = int(st.bumps) + 1
	if stg and at is Vector3:
		stg.awning_give(at)
	if int(st.bumps) == 1 or int(st.bumps) == 4:
		X.bark(func(): return true, "c_e2_lesson_bump")
	if int(st.bumps) == 3:
		X.coach("lesson.hint", {}, 5.0)
