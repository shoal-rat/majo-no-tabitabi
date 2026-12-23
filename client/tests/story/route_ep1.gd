extends RefCounted
## Chapter one (quest "apprentice", 11 steps: book … promise) played from any of its steps to its end, through the real
## interact, dialogue, spell and broom paths: the story's outfits, Fran's storm (her guard takes the marks), the three
## stars lit with wind, the spar (its lessons skipped with {interact}) and the meteor that makes the trial lake once,
## the small forms of the diploma and the brooch. Saves and continues at three points (R.checkpoint).
##   await load("res://tests/story/route_ep1.gd").new().play(R)

const Book := preload("res://systems/spells/book.gd")
const SAVE_AT := ["request", "storm", "invest"]

var R
var impacts := 0


func play(r) -> void:
	R = r
	var g = R.g
	var on_impact := func(_e = null): impacts += 1
	g.on("journey:trial-impact", on_impact)
	var count := 0
	while R.quest() == "apprentice" and count < 140:
		count += 1
		var step = R.S.current()
		var id: String = step.id
		if id in SAVE_AT and not R.checkpoints.any(func(c): return c.step == id):
			await R.checkpoint("chapter one, " + id)
		if id in ["book", "duel", "promise"]:
			await R.outfit(id)
		if id.begins_with("c_") and R.has_client_route("ep1"):
			await R.client_step("ep1", id)
		elif str(step.get("action", "")) != "":
			await R.talk(id)
			if id == "invest":
				_invest()
				await R.f(3)
				R.ok(absf(_brooch() - 1.0) < 0.01, "the brooch shows on her (%s)" % _brooch())
		elif id == "storm":
			await _storm()
		elif id == "practice":
			await _practice()
		elif id == "duel":
			await _bout()
		else:
			# a step this route does not know (a client layer step): stand at its target and press interact
			await R.talk(id)
		if R.stuck(id):
			break
	g.off("journey:trial-impact", on_impact)
	R.ok(R.Q.is_done("apprentice"), "chapter one is done")


func _invest() -> void:
	# Fran teaches small forms only: thunder and earth at level 1, nothing charged
	var sp: Dictionary = R.sv.state.spells
	var all_one := true
	for e in ["wind", "water", "fire", "ice", "thunder", "earth"]:
		all_one = all_one and int(sp.get(e, 0)) == 1
	R.ok(all_one, "invest grant: every element at its small form %s" % sp)
	R.ok(R.sv.flag("majo_named") and R.sv.flag("majo_brooch"), "named, with the brooch")


func _brooch() -> float:
	return R.g.sys("cast").accessory_scale(R.P.actor, "Journey_Brooch")


func _storm() -> void:
	await R.go(R.S.anchor("franTrial"), {"walk": true, "r": 1.5})
	R.inp.sim_down("guard")
	var ok: bool = await R.until(func(): return R.step() != "storm", 20.0)
	R.inp.sim_up("guard")
	R.ok(ok, "the storm: her guard takes Fran's marks (%s)" % R.S.debug().progress)


func _practice() -> void:
	var sp = R.g.sys("spells")
	if sp and str(sp.get("selected")) != "wind":      # winter left the ice in her hand
		R.inp.sim_tap("el%d" % (Book.ELEMENT_ORDER.find("wind") + 1))
		await R.f(3)
	for k in 9:
		if R.step() != "practice":
			break
		var star: Vector3 = R.S.target(R.S.current())
		var q := star + Vector3(0, 0, 6)
		await R.go(Vector3(q.x, R.S.ground(q.x, q.z) + 0.03, q.z), {"walk": true, "r": 0.6})
		await R.aim_at(star)
		R.inp.sim_tap("cast")
		await R.f(16)
		if sp:   # the real wind has a gesture and a .45 s cooldown: let it land before the next tap
			await R.until(func(): return sp.cooldown("wind", "small") <= 0.0, 2.0)
	if R.cam:
		R.cam.release()
	R.eq(R.step(), "duel", "the practice: three stars lit with wind")


func _bout() -> void:
	var S = R.S
	var g = R.g
	var inp = R.inp
	var P = R.P
	await R.go(S.anchor("franTrial") + Vector3(-2, 0, 3), {"walk": true, "r": 1.0})
	Engine.time_scale = 1.0 if R.fly else 3.0   # the test runs the bout at 3x; the route baseline at normal speed
	var skipped := false
	var saw_guard := false
	var opened := false
	var g0: float = R.game_time()
	var wall := Time.get_ticks_msec() + 900000
	while R.step() == "duel" and R.game_time() - g0 < 600.0 and Time.get_ticks_msec() < wall:
		var L = S.spar.lessons
		if not skipped and L.state != null and L.state.shown:
			skipped = true
			inp.sim_release_all()
			await R.f(2)
			inp.sim_tap("interact")
			await R.f(4)
			R.ok(not L.active and R.sv.flag("spar_lessons"), "the lessons skip with {interact} (%s)" % [L.state])
		var st = S.spar.stats
		if st == null:
			inp.sim_release_all()
			await R.f(1)
			continue
		var fran = S.spar.fran_center()
		if fran is Vector3:
			await R.aim_at(fran)
		var near := 99.0
		var Cb = g.sys("combat")   # with combat registered, Fran's bolts are combat's (start_spar), else the stand-ins
		for list in [S.stubs.shots, Cb.shots if Cb and Cb.get("shots") is Array else []]:
			for s in list:
				if s.team == "enemy" and s.get("alive") != false:
					near = minf(near, s.pos.distance_to(P.pos))
		if near < 4.0:
			inp.sim_down("guard")
		else:
			inp.sim_up("guard")
		if P.guarding:
			saw_guard = true
		if st.stage == "opening":
			opened = true
			inp.sim_tap("attack")
		await R.f(2)
	inp.sim_release_all()
	Engine.time_scale = 1.0
	if R.cam:
		R.cam.release()
	R.ok(saw_guard, "her guard went up against Fran's bolts")
	R.ok(opened, "Fran opened after her spells")
	R.ok(S.vars() == null or R.step() != "duel", "the spar ended (%s)" % [S.spar.last])
	R.ok(S.spar.last != null and str(S.spar.last.result) in ["break", "yield", "hold"], "the spar has an outcome (%s)" % [S.spar.last])
	if g.sys("spells") and S.spar.last != null:
		R.ok(float(S.spar.last.get("hits", 0)) > 0.0, "her real spells reach Fran in the spar (%s hits)" % [S.spar.last.get("hits")])
	R.eq(impacts, 1, "the meteor fell once")
	R.ok(R.sv.flag("majo_trial_lake") and g.sys("world").flooded, "and made the trial lake")
	R.eq(R.step(), "invest", "the diploma comes next")
