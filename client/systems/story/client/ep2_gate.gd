extends RefCounted
## ep2-03 · 入城测试 — the entry test at the great gate (docs/story/scripts/ep2-03.md).
##   c_e2_applicant  a merchant on a borrowed broom flies the guard's test (up, round the flagpole, back to the flagstone,
##                   the broom's tip must not touch the ground). She may steady him with a gentle wind (the guard
##                   notices; he still fails: the rule is the rule) or a big one (he is thrown off). Then the guard asks
##                   her what she saw. Ledger ep2_entry (none | steady | push), ep2_rule (rule | kind).

const X = preload("res://systems/story/client/ep2_lib.gd")

const SPEED := 4.2          # his wobbling flight, m/s
const ID := "e2Applicant"


static func play(S, _step: Dictionary, ok: Callable) -> void:
	var stg = X.stage()
	if stg:
		stg.ensure("gate")
	await X.say("c_e2_applicant_a", {"npc": ID})
	if not ok.call():
		return
	var C = G.sys("cast")
	var spot: Vector3 = S.anchor("c_e2_applicantSpot")
	var flag: Vector3 = S.anchor("c_e2_flag")
	# the course: up off the stone, out to the pole, once round it, back
	var pts: Array = [spot + Vector3(0, 0.3, 0), spot + Vector3(0, 2.6, 0)]
	var to: Vector3 = (flag - spot)
	to.y = 0.0
	var away := to.normalized()
	var across := Vector3(-away.z, 0, away.x)
	for k in 9:
		var a := -PI / 2 + k * TAU / 8.0
		pts.append(flag + Vector3(0, 2.8, 0) + (across * cos(a) + away * sin(a)) * 2.6)
	pts.append(spot + Vector3(0, 2.2, 0))
	pts.append(spot + Vector3(0, -0.05, 0))
	var lens: Array = [0.0]
	for i in range(1, pts.size()):
		lens.append(float(lens[i - 1]) + (pts[i] as Vector3).distance_to(pts[i - 1]))
	var total: float = lens[lens.size() - 1]
	if stg:
		stg.hold[ID] = true
	var st := {"steady": 0.0, "steadied": false, "push": false}
	var cast := func(e):
		if st.push or not (e is Dictionary):
			return
		var at = C.pos_of(ID) if C else null
		if at is Vector3 and X.cast_hits(e, "wind", at + Vector3(0, 1.0, 0), 3.0, 26.0):
			if X.is_big(e):
				st.push = true
			else:
				st.steady = 3.5
				st.steadied = true
	var on_cast := X.on("spell:cast", cast)
	X.coach("coach.steady")
	var s := 0.0
	var t := 0.0
	var pos: Vector3 = spot
	while ok.call() and s < total and not st.push:
		var dt := G.get_process_delta_time()
		t += dt
		st.steady = maxf(0.0, float(st.steady) - dt)
		var wob := 0.15 if st.steady > 0.0 else 1.0
		s += SPEED * dt * (1.0 if st.steady > 0.0 else 0.75 + 0.35 * sin(t * 2.3))
		var i := 1
		while i < lens.size() - 1 and float(lens[i]) < s:
			i += 1
		var k := clampf((s - float(lens[i - 1])) / maxf(0.001, float(lens[i]) - float(lens[i - 1])), 0.0, 1.0)
		var base: Vector3 = (pts[i - 1] as Vector3).lerp(pts[i], k)
		pos = base + Vector3(sin(t * 3.1) * 0.35 * wob, sin(t * 4.7) * 0.4 * wob, cos(t * 2.6) * 0.3 * wob)
		var d: Vector3 = (pts[i] as Vector3) - (pts[i - 1] as Vector3)
		var yaw := atan2(d.x, d.z) + sin(t * 3.7) * 0.6 * wob
		if C:
			C.air_pose(ID, pos, yaw, s < total - 0.4)
		await G.frame
	X.off("spell:cast", on_cast)
	if not ok.call():
		return
	var entry := "none"
	if st.push:
		entry = "push"
		# three turns on the spot, then off the broom onto the flagstones
		var t0 := 0.0
		while t0 < 1.4 and ok.call():
			var dt2 := G.get_process_delta_time()
			t0 += dt2
			if C:
				C.air_pose(ID, pos + Vector3(0, 0.4 * sin(t0 * 6.0), 0), t0 * TAU * 3.0 / 1.4, true)
			await G.frame
		if C:
			C.air_pose(ID, Vector3(pos.x, S.ground(pos.x, pos.z, pos.y + 1.0), pos.z), 0.0, false)
			C.gesture(ID, "kneel")
		await X.say("c_e2_applicant_push", {"npc": ID})
	elif st.steadied:
		entry = "steady"
		if C:
			C.air_pose(ID, spot, S.layer.face("c_e2_applicantSpot"), false)
		await X.say("c_e2_applicant_steady", {"npc": "gateGuard"})
	elif C:
		C.air_pose(ID, spot, S.layer.face("c_e2_applicantSpot"), false)
	X.lset("entry", entry)
	if not ok.call():
		return
	# the only narrated line is the one he goes on: the picture follows him down the road
	var left := [false]
	var going := func() -> Dictionary:
		if not left[0]:
			left[0] = true
			_walk_off(S, ok)
		var out := (S.anchor("gate") + Vector3(1.5, 0, 9.0) - spot as Vector3).slide(Vector3.UP).normalized()
		var beside := out.cross(Vector3.UP)
		# She may hover over the road he takes: the lens is as high as she is, never under her.
		var up := 1.62
		var P = X.player()
		if P and P.on_broom:
			up = maxf(up, minf(P.pos.y + 1.0 - spot.y, 4.0))
		return {"eye": spot - out * (1.9 + up * 0.3) + beside * 0.9 + Vector3(0, up, 0),
			"aim": spot + out * 3.4 + Vector3(0, 0.86, 0), "fov": 40.0}
	var ctx = await X.say("c_e2_applicant_b", {"npc": "gateGuard", "narration": going})
	if not ok.call():
		return
	var kind := X.choice(ctx) == 1
	X.lset("rule", "kind" if kind else "rule")
	await X.say("c_e2_applicant_kind" if kind else "c_e2_applicant_rule", {"npc": "gateGuard"})


## He shoulders his pack and walks out through the gate (not awaited: runs beside the guard's lines), in a bend round her
## when she stands in his way.
static func _walk_off(S, ok: Callable) -> void:
	var C = G.sys("cast")
	if C == null:
		return
	var from: Vector3 = S.anchor("c_e2_applicantSpot")
	var out: Vector3 = S.anchor("gate") + Vector3(1.5, 0, 9.0)
	var way := (out - from).slide(Vector3.UP)
	var d := way.length()
	way /= d
	var side := way.cross(Vector3.UP)
	var P = X.player()
	var her: Vector3 = (P.pos - from) if P else Vector3.INF
	var at := her.dot(way) if P else INF
	var off := her.dot(side) if P else INF
	var bend := (-1.0 if off > 0.0 else 1.0) * (1.15 - absf(off)) if at > -0.6 and at < d and absf(off) < 1.15 else 0.0
	var t := 0.0
	var n = C.get_npc(ID)
	if n:
		n.pose = "walk"
		C.set_pose(ID, "walk")
	var was := from
	while ok.call() and t * 1.3 < d:
		var dt := G.get_process_delta_time()
		t += dt
		var s := minf(t * 1.3, d)
		var p := from + way * s + side * bend * exp(-pow((s - at) / 1.5, 2.0)) * smoothstep(0.0, 0.9, s)
		p.y = S.ground(p.x, p.z, p.y + 1.5)
		var step := (p - was).slide(Vector3.UP)
		C.walk_pose(ID, p, atan2(step.x, step.z) if step.length_squared() > 1e-8 else atan2(way.x, way.z))
		was = p
		await G.frame
	if n and str(n.pose) == "walk":
		n.pose = null
		C.set_pose(ID, null)
