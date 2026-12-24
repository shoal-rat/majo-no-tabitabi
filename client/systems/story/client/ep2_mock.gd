extends RefCounted
## ep2-18 · 模拟考试 — the exam's free-for-all, played once (docs/story/scripts/ep2-18.md).
##   c_e2_mockCall  her parting gift to Saya: a mock exam; the roof children join (their line follows ep2_kids)
##   c_e2_mock      over the practice field: Saya and the three children ride; everyone blows everyone off brooms
##                  with wind. A rider hit by wind (hers: a wind cast whose line passes within 2.2 m; theirs: a gust
##                  that reaches its mark) is thrown off, calls the broom back before the ground and sits out at the
##                  fence. A gust that reaches her throws her off too: she calls hers back in the air (the let-go
##                  lesson) or lands, and may go up again once. The children are soft (any wind near them); the
##                  end comes even if she only dodges: from 3 min Saya clears the last child herself. Then the two of
##                  them: Saya's first gust is clean and lands (it rocks her, the hat nearly goes); after that, whoever
##                  is blown off first loses (ledger ep2_mock: won | lost). Until that gust has flown Saya slips every
##                  hit (a quick swerve): the last two up are always the two of them.

const X = preload("res://systems/story/client/ep2_lib.gd")

const RIDERS := ["saya", "e2KidA", "e2KidB", "e2KidC"]
const FIELD_R := 30.0
const ALT := [10.0, 24.0]          # m over the field
const SPEED := 8.5                 # m/s cruise
const GUST_SPEED := 20.0
const HIT_R := 2.2                 # her wind
const SOFT_R := 3.2                # her wind on a child
const GUST_R := 2.0                # their gust reaching a mark
const CAP := 180.0                 # s: Saya clears the last child herself
const SIT := 15.0                  # s on the grass before she counts as out


static func play(S, step: Dictionary, ok: Callable) -> void:
	match str(step.get("id", "")):
		"c_e2_mockCall":
			await X.say("c_e2_mock_a", {"npc": "saya"})
		"c_e2_mock":
			await _mock(S, ok)


static func _mock(S, ok: Callable) -> void:
	var stg = X.stage()
	var C = G.sys("cast")
	var fx = G.sys("fx")
	var c: Vector3 = S.anchor("c_e2_mockSky")
	if stg:
		for id in RIDERS:
			stg.hold[id] = true
	var rs: Array = []
	for i in RIDERS.size():
		var a := TAU * i / RIDERS.size()
		var p := c + Vector3(cos(a) * 14.0, 14.0 + i * 2.0, sin(a) * 14.0)
		rs.append({"id": RIDERS[i], "p": p, "v": Vector3.ZERO, "to": p, "state": "up", "cd": 2.5 + i * 0.9, "t": 0.0,
			"soft": i > 0, "out_at": c + Vector3(-12.0 + i * 3.0, 0.0, FIELD_R - 4.0)})
	var st := {"t": 0.0, "gusts": [], "falls": 0, "her_out": false, "final": false, "clean": false, "open": false,
		"end": "", "down_t": -1.0}
	var on_cast := X.on("spell:cast", func(e): _her_cast(st, rs, e))
	# everyone mounts up: so does she
	var P0 = X.player()
	if P0 and not P0.on_broom:
		P0.mount_broom()
	X.coach("mock.go", {}, 4.0)
	X.coach("mock.hint", {}, 8.0)
	while ok.call() and st.end == "":
		var dt := G.get_process_delta_time()
		st.t = float(st.t) + dt
		var P = X.player()
		var up := 0
		for r in rs:
			_ride(st, rs, r, c, P, dt, fx, C)
			if r.state == "up":
				up += 1
		_gusts(st, rs, P, dt, fx)
		_her_fall(st, P, c)
		# the cap: Saya clears the children that are still up
		if float(st.t) > CAP:
			for r in rs:
				if r.soft and r.state == "up":
					_knock(st, r, fx)
		# the two of them
		var kids_up := 0
		for r in rs:
			if r.soft and r.state == "up":
				kids_up += 1
		if kids_up == 0 and not st.final:
			st.final = true
			X.coach("mock.final", {}, 3.0)
			X.bark(ok, "c_e2_mock_final")
			(rs[0] as Dictionary).cd = 1.6
		if rs[0].state != "up" and st.end == "":
			st.end = "won"
		await G.frame
	X.off("spell:cast", on_cast)
	if not ok.call():
		return
	X.lset("mock", st.end)
	# everyone down on the grass, she before them: the screen is dark for that, she may be twenty metres up or half way down
	if not await X.wait(ok, 1.2):
		return
	var before: Vector3 = rs[0].out_at + Vector3(2.5, 0.0, -3.4)
	before.y = S.ground(before.x, before.z, before.y + 2.0)
	var P = X.player()
	if P:
		P.set_control(false)     # else she is off on her broom again before the light is back
	await X.cut(before, atan2(-2.5, 3.4), 0.4, func():
		if C:
			for r in rs:
				C.walk_pose(r.id, r.out_at, PI))
	if P:
		P.set_control(true)
	if not ok.call():
		return
	await X.say("c_e2_mock_win" if st.end == "won" else "c_e2_mock_lose", {"npc": "saya"})
	if not ok.call():
		return
	await X.say("c_e2_mock_end", {"npc": "saya"})
	if stg:
		for id in RIDERS:
			stg.hold.erase(id)


## One rider: cruise to a point over the field, now and then gust at someone; thrown off → fall, call the broom, land.
static func _ride(st: Dictionary, rs: Array, r: Dictionary, c: Vector3, P, dt: float, fx, C) -> void:
	r.t = float(r.t) + dt
	match str(r.state):
		"up":
			if (r.p as Vector3).distance_to(r.to) < 2.0 or float(r.t) > 4.0:
				r.t = 0.0
				var a := randf() * TAU
				var d := sqrt(randf()) * FIELD_R * 0.8
				r.to = c + Vector3(cos(a) * d, randf_range(ALT[0], ALT[1]), sin(a) * d)
			var want := ((r.to as Vector3) - (r.p as Vector3)).normalized() * SPEED
			r.v = (r.v as Vector3).lerp(want, minf(1.0, dt * 1.6))
			r.p = (r.p as Vector3) + (r.v as Vector3) * dt
			r.cd = float(r.cd) - dt
			if float(r.cd) <= 0.0:
				r.cd = randf_range(2.6, 4.2) if r.soft else (2.4 if st.final else randf_range(2.2, 3.4))
				_gust_from(st, rs, r, P, fx)
			if C:
				var v: Vector3 = r.v
				C.air_pose(r.id, r.p, atan2(v.x, v.z), true)
		"fall":
			r.v = (r.v as Vector3) + Vector3(0, -9.8, 0) * dt
			r.p = (r.p as Vector3) + (r.v as Vector3) * dt
			if float(r.t) > 1.0:
				r.state = "glide"
				r.t = 0.0
			if C:
				C.air_pose(r.id, r.p, float(r.t) * 9.0, false)
		"glide":
			# the broom called back: down to the fence in a slow glide
			var k := minf(1.0, float(r.t) / 3.0)
			r.p = (r.p as Vector3).lerp((r.out_at as Vector3) + Vector3(0, 0.3, 0), minf(1.0, dt * 1.4))
			if C:
				C.air_pose(r.id, r.p, 0.0, true)
			if k >= 1.0:
				r.state = "out"
				if C:
					C.walk_pose(r.id, r.out_at, PI)


## A gust from rider r at its mark (another rider still up, or her): it flies, and lands if the mark is still there.
static func _gust_from(st: Dictionary, rs: Array, r: Dictionary, P, fx) -> void:
	var marks: Array = []
	for o in rs:
		if o != r and o.state == "up":
			marks.append(o)
	var her_up: bool = P != null and P.on_broom and not st.her_out and (P.pos as Vector3).distance_to(r.p) < 45.0
	# the children go for each other and for her alike; Saya, in the end, only for her
	var mark = null
	if st.final and r.id == "saya":
		mark = "her" if her_up else null
	elif her_up and (marks.is_empty() or randf() < 0.3):
		mark = "her"
	elif not marks.is_empty():
		mark = marks[randi() % marks.size()]
	if mark == null:
		return
	var to: Vector3 = (P.pos + Vector3(0, 1.0, 0)) if mark is String else (mark.p as Vector3)
	var from: Vector3 = r.p
	var clean: bool = st.final and r.id == "saya" and not st.clean
	st.gusts.append({"from": from, "to": to, "mark": mark, "t": 0.0, "dur": from.distance_to(to) / GUST_SPEED,
		"by": r, "clean": clean})
	if clean:
		st.clean = true
	if fx:
		fx.burst("hit_wind", from, {"scale": 0.4})


## Flying gusts: puffs along the line; at the end, a hit if the mark is within GUST_R of where it was aimed.
static func _gusts(st: Dictionary, rs: Array, P, dt: float, fx) -> void:
	var i := 0
	while i < st.gusts.size():
		var g: Dictionary = st.gusts[i]
		if g.clean and P:
			# Saya's clean one finds her wherever she went
			g.to = P.pos + Vector3(0, 1.0, 0)
		var t0: float = g.t
		g.t = t0 + dt
		var k := minf(1.0, float(g.t) / maxf(0.05, float(g.dur)))
		if fx and int(t0 * 12.0) != int(float(g.t) * 12.0):
			fx.burst("hit_wind", (g.from as Vector3).lerp(g.to, k), {"scale": 0.3})
		if k >= 1.0:
			st.gusts.remove_at(i)
			if g.clean:
				st.open = true
			if g.mark is String:
				if P and P.on_broom and not st.her_out and (P.pos + Vector3(0, 1.0, 0)).distance_to(g.to) < GUST_R:
					if g.clean:
						# Saya's clean gust: it rocks her, the hat nearly goes; she stays up
						var cam = G.sys("camera")
						if cam and cam.has_method("shake"):
							cam.shake(0.35)
						P.vel += ((g.to as Vector3) - (g.from as Vector3)).normalized() * 6.0
					else:
						_throw_her(st, P, g)
			elif g.mark.state == "up" and (g.mark.p as Vector3).distance_to(g.to) < GUST_R * 1.6:
				_knock(st, g.mark, fx)
			continue
		i += 1


## Her wind: a rider whose spot the cast's line passes near is thrown off (the children from further away).
static func _her_cast(st: Dictionary, rs: Array, e) -> void:
	if not (e is Dictionary) or str(e.get("spell", "")) != "wind":
		return
	for r in rs:
		if r.state != "up":
			continue
		if X.cast_hits(e, "wind", r.p, SOFT_R if r.soft else HIT_R, 40.0):
			_knock(st, r, G.sys("fx"))


static func _knock(st: Dictionary, r: Dictionary, fx) -> void:
	if r.state != "up":
		return
	if not r.soft and not st.open:
		# Saya slips it: a swerve, a squeak; her turn comes at the end
		r.v = (r.v as Vector3) + Vector3(randf_range(-1, 1), 0.6, randf_range(-1, 1)).normalized() * 7.0
		if fx:
			fx.burst("hit_wind", r.p, {"scale": 0.4})
		return
	r.state = "fall"
	r.t = 0.0
	r.v = Vector3(randf_range(-2, 2), 2.0, randf_range(-2, 2))
	if fx:
		fx.burst("hit_wind", r.p, {"scale": 0.8})
	if r.soft:
		X.lset("mockout", r.id)
		X.bark(func(): return true, "c_e2_mock_kidout")
	X.coach("mock.out", {"who": G.t("story.name." + str(r.id))}, 2.5)


static func _throw_her(st: Dictionary, P, g: Dictionary) -> void:
	if not P.on_broom:
		return
	P.dismount_broom("gust")
	P.vel += ((g.to as Vector3) - (g.from as Vector3)).normalized() * 7.0 + Vector3(0, 2.0, 0)
	if st.final:
		# the two of them: blown off first is the loss
		st.her_out = true
		st.end = "lost"
		return
	X.coach("mock.fell", {}, 4.0)


## Her own fall: back on the broom in the air is fine; on the ground once she may go up again (within SIT s),
## twice, or sitting it out, she is out.
static func _her_fall(st: Dictionary, P, _c: Vector3) -> void:
	if P == null or st.her_out:
		return
	var grounded: bool = not P.on_broom and str(P.state) == "ground"
	if grounded and float(st.down_t) < 0.0:
		st.down_t = float(st.t)
		st.falls = int(st.falls) + 1
		if int(st.falls) >= 2:
			st.her_out = true
			st.end = "lost"
	elif grounded and float(st.t) - float(st.down_t) > SIT:
		st.her_out = true
		st.end = "lost"
	elif P.on_broom:
		st.down_t = -1.0
