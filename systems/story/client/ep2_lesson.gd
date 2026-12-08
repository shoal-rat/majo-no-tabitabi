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
const BENDS := ["c_e2_gateIn", "c_e2_bend1", "c_e2_bend2", "c_e2_bend3", "c_e2_bend4", "c_e2_gateIn"]
## lap 3 after the bends: up the canyon to the keep's top and back down (over the roofs: the children's race lane)
const CANYON := ["c_e2_canyon2", "c_e2_canyon3", "c_e2_canyon4", "c_e2_keepTop", "c_e2_canyon4", "c_e2_canyon3",
	"c_e2_canyon2", "c_e2_canyon1", "c_e2_gateIn"]
## lap 2 after the bends: up onto the high lane (the city's flyer ring at 82 m), west along it, down past the south-west
## roofs to the field
const LANE := ["c_e2_lane1", "c_e2_lane2", "c_e2_lane3"]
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


static func play(S, _step: Dictionary, ok: Callable) -> void:
	var stg = X.stage()
	await X.say("c_e2_lesson_a", {"npc": "saya"})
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
	var st := {"lap": 0, "next": 0, "bends": 0, "bumps": 0, "kids": false, "top": false, "lane": false, "mark": null,
		"end_t": -1.0, "t": 0.0}
	var pts: Array = _lap(S, 0, turn, field)
	var on_bump := func(e):
		if e is Dictionary and str(e.get("npc", "")) == "saya":
			_bumped(S, st, stg, e.get("at"))
	if comp and comp.has_method("follower"):
		comp.follower("saya", {"broom": true, "delay": LAPS[0].delay, "gap": 2.5, "bumps": aw, "bump_r": BUMP_R})
		X.on("kit:bump", on_bump)
	X.coach("count.lap", {"n": 1}, 4.0)
	st.mark = X.marker(pts[0], pts[1] - pts[0])
	while ok.call():
		var dt := G.get_process_delta_time()
		st.t = float(st.t) + dt
		var P = X.player()
		if P == null:
			await G.get_tree().process_frame
			continue
		var pp: Vector3 = P.pos
		var lap: int = st.lap
		var i: int = st.next
		if i < pts.size():
			var tp: Vector3 = pts[i]
			var last := lap == LAPS.size() - 1 and i == pts.size() - 1
			var near := X.flat(pp, tp) < PASS_R and absf(pp.y - tp.y) < (40.0 if last else PASS_DY)
			if near and (not last or not P.on_broom or pp.y - tp.y < 3.0):
				st.next = i + 1
				if i >= 1 and i <= 4:
					st.bends = int(st.bends) + 1
					X.coach("count.bends", {"lap": lap + 1, "n": st.bends}, 3.0)
				if st.mark:
					st.mark.queue_free()
					st.mark = null
				if int(st.next) >= pts.size() and lap < LAPS.size() - 1:
					# over the field: the next lap; Saya closes in (the kit's follower again, a shorter lag)
					X.bark(ok, str(LAPS[lap].then))
					st.lap = lap + 1
					st.next = 0
					st.kids = false
					st.bends = 0
					pts = _lap(S, int(st.lap), turn, field)
					if comp and comp.has_method("follower"):
						var L: Dictionary = LAPS[st.lap]
						comp.follower("saya", {"broom": true, "delay": L.delay, "gap": 2.5, "bumps": aw if L.bumps else [],
							"bump_r": BUMP_R})
					X.coach("count.lap", {"n": int(st.lap) + 1}, 4.0)
				if int(st.next) < pts.size() - 1:
					var a: Vector3 = pts[st.next]
					var b: Vector3 = pts[int(st.next) + 1]
					st.mark = X.marker(a, b - a)
		# the children on their ledge, as she comes up on the third bend (laps 1 and 2)
		var kl := str(LAPS[st.lap].kids)
		if kl != "" and not st.kids and int(st.next) >= 3 and pp.distance_to(S.anchor("c_e2_kidsLedge")) < 26.0:
			st.kids = true
			X.bark(ok, kl)
		# up on the high lane (lap 2), past its first point
		if int(st.lap) == 1 and not st.lane and int(st.next) >= BENDS.size() + 1:
			st.lane = true
			X.bark(ok, "c_e2_lesson_lane")
		# the keep's top (lap 3)
		if int(st.lap) == LAPS.size() - 1 and not st.top and pp.distance_to(S.anchor("c_e2_keepTop")) < 12.0:
			st.top = true
			X.bark(ok, "c_e2_lesson_top")
		if C and int(st.lap) < LAPS.size() - 1:
			_kids_ledge(S, C, float(st.t))
		# done: back on the field, off the broom or low; Saya lands beside her a few seconds later
		if int(st.lap) == LAPS.size() - 1 and int(st.next) >= pts.size():
			if float(st.end_t) < 0.0:
				st.end_t = float(st.t)
			var sp = C.pos_of("saya") if C else null
			if not (sp is Vector3) or X.flat(sp, pp) < 16.0 or float(st.t) - float(st.end_t) > float(LAPS[-1].delay) + 4.0:
				break
		await G.get_tree().process_frame
	if st.mark:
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
	if stg:
		stg.hold.erase("saya")
		for id in KIDS:
			stg.hold.erase(id)


## A lap's points: the bends (and on the last lap the canyon to the keep), then the turn over the field or the landing.
static func _lap(S, lap: int, turn: Vector3, field: Vector3) -> Array:
	var out: Array = []
	for id in BENDS:
		out.append(S.anchor(id))
	if lap == LAPS.size() - 1:
		out.pop_back()   # the canyon leaves from the fourth bend and comes back in at the gate
		for id in CANYON:
			out.append(S.anchor(id))
		out.append(field)
	elif lap == 1:
		out.pop_back()   # the high lane leaves from the fourth bend and comes down outside the walls
		for id in LANE:
			out.append(S.anchor(id))
		out.append(turn)
	else:
		out.append(turn)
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
