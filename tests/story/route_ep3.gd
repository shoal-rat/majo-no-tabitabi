extends RefCounted
## Episode three's route (quest "flowers", 15 steps; the web's tools/acceptance/journey-story.mjs episode-three part):
## plays from ANY current episode-three step to the quest done and the credits dismissed. Travel goes through R.go (test
## mode: placed; route mode: flown); every beat goes through the real interact, dialogue, broom and input paths: the soft
## ceiling by climbing, the snag by pushing on and backing off, the tour by flight. Three save points (R.checkpoint):
## the snag, the inn, the field. A step this file does not know (a client layer step) is played by interact at its target.
## Not a test file itself (the runner only loads tests/test_*.gd).
##   var E = preload("res://tests/story/route_ep3.gd").new(); await E.play(R)   # E.seen: facts the test file checks

var R
var g
var S
var Q
var P
var C
var inp
var seen := {"outfits": {}, "fade_first": -1.0, "fade_grey": -1.0, "grey_k": 0.0, "wake": 0.0, "dressed": false,
	"stilled": false, "sea_first": null, "sea_grey": null, "paper": 0, "credits": false, "bouquet": {}}


func play(r) -> void:
	R = r
	g = R.g
	S = R.S
	Q = R.Q
	P = R.P
	C = g.sys("cast")
	inp = R.inp
	var guard := 0
	while Q.is_active("flowers") and guard < 140:
		guard += 1
		var id: String = R.step()
		await R.outfit(id)
		seen.outfits[id] = P.outfit
		match id:
			"woods":
				await _woods()
			"canopy":
				await _canopy()
			"snag":
				await _snag()
			"meadow":
				await _meadow()
			"girl":
				await R.talk("girl")
				seen.bouquet["girl"] = S.flowers.bouquet()
				await _petals()
			"crown":
				await R.go(S.anchor("crownGate") + Vector3(0, 3, 0), {"air": true, "r": 8.0})
				await R.until(func(): return R.step() != "crown", 5.0)
			"stopped":
				await _talk_watch("stopped", func(): seen["leaving"] = seen.get("leaving", false) or _guard_walking())
				seen.bouquet["stopped"] = S.flowers.bouquet()
			"contraband":
				await R.talk("contraband")
				seen.bouquet["contraband"] = S.flowers.bouquet()
			"tour":
				await _tour()
			"inn":
				await R.checkpoint("inn")
				await R.talk("inn")
			"dawnGate":
				await R.talk("dawnGate")
			"grey":
				await _grey()
			"field":
				await _field()
			"rain":
				await _rain()
			"paper":
				await _paper()
			_:
				if id.begins_with("c_") and R.has_client_route("ep3"):
					await R.client_step("ep3", id)
				else:
					await _other(id)
		if Q.is_active("flowers") and R.stuck(id):
			return
	await _credits()


# ---- helpers ----------------------------------------------------------------------------------------------------------

func _h(p: Vector3) -> float:
	var W = g.sys("world")
	return W.height_at(p.x, p.z) if W else 0.0


func _ctx() -> Dictionary:
	return Q.ctx_of("flowers")


func _v() -> Dictionary:
	var v = S.vars()
	return v if v is Dictionary else {}


## Steer the broom along `dir` with the stick held (fwd 1 on, -1 back) until cond() or `sec` game seconds.
func _drive(dir: Vector3, fwd: float, cond: Callable, sec: float) -> void:
	var yaw := atan2(dir.x, dir.z)
	var tt := 0.0
	while tt < sec and not cond.call():
		P.yaw = yaw
		if P.on_broom and P.broom:
			P.broom.heading = yaw
			P.broom.course = yaw
		inp.sim_move(0.0, fwd)
		await R.t.process_frame
		tt += R.t.root.get_process_delta_time()
	inp.sim_move(0.0, 0.0)


## R.talk, with `watch` called on every read (things that happen mid-scene).
func _talk_watch(id: String, watch: Callable) -> void:
	var st = S.current()
	await R.dismount()
	await R.go(S.target(st) + Vector3(0.0, 0.0, 1.6), {"walk": true, "r": 1.2})
	var I = g.sys("interact")
	var offered: bool = await R.until(func(): return I.current != null, 4.0)
	R.ok(offered, "%s: interact offered" % id)
	inp.sim_tap("interact")
	await R.f(3)
	await R.read(func():
		watch.call()
		return R.step() != id)
	R.ok(R.step() != id, "%s: the beat played and the step moved on (now %s)" % [id, R.step()])


func _guard_walking() -> bool:
	var n = C.get_npc("youngGuard") if C else null
	return S.flowers.guard_left or (n != null and n.walking)


## The first loaded chunk of the sea's heads: [fade_k the world applied, colour of its first head | null].
func _sea():
	var W = g.sys("world")
	if W == null or W.root == null:
		return null
	for h in W.root.get_children():
		for c in h.get_children():
			if c is MultiMeshInstance3D and String(c.name) == "im_flowerSea_heads_17" and c.multimesh.instance_count > 0:
				var buf: PackedFloat32Array = c.multimesh.buffer
				return [float(c.get_meta("fade_k", 0.0)), Color(buf[12], buf[13], buf[14]) if buf.size() >= 16 else null]
	return null


# ---- the wood ---------------------------------------------------------------------------------------------------------

func _woods() -> void:
	# high over the wood's west edge: her thought, then she sinks under the canopy at the lane's mouth
	await R.go(S.anchor("woodEdge") + Vector3(0, 25, 0), {"air": true, "r": 20.0})
	await R.until(func(): return R.step() != "woods", 5.0)
	await R.read(func(): return not S.busy and not S.dialogue.active)
	R.ok(P.pos.y - _h(P.pos) < S.flowers.CEIL, "woods: she is under the canopy at the lane's mouth (%.1f m up)" % (P.pos.y - _h(P.pos)))


func _canopy() -> void:
	var first := true
	for k in 8:
		var left = S.flowers.targets(_ctx())
		if left == null or R.step() != "canopy":
			break
		var n: int = S.flowers.count(_v().get("glints"))
		await R.go(left[0], {"air": true, "r": 2.0})
		await R.until(func(): return S.flowers.count(_v().get("glints")) > n, 3.0)
		R.ok(S.flowers.count(_v().get("glints")) > n, "canopy: the light shaft at %s is counted" % left[0])
		if first:
			first = false
			# the soft ceiling: climbing under the closed canopy, she is pressed back under the leaves
			var top := [0.0]
			inp.sim_down("jump")
			var climb := func():
				top[0] = maxf(top[0], P.pos.y - _h(P.pos))
				return false
			await _drive(Vector3(sin(P.yaw), 0.0, cos(P.yaw)), 0.0, climb, 2.5)
			inp.sim_up("jump")
			seen["ceiling"] = top[0]
			R.ok(top[0] > S.flowers.CEIL - 1.5 and top[0] <= S.flowers.CEIL + 1.0,
				"canopy: climbing, she reaches the closed canopy and stays under it (%.1f m up, ceiling %.0f m)" % [top[0], S.flowers.CEIL])
	await R.until(func(): return R.step() != "canopy", 5.0)
	await R.read(func(): return not S.dialogue.active and not S.busy)


func _snag() -> void:
	await R.checkpoint("snag")
	var L: Array = S.flowers.LANE
	var dir := Vector3(L[4].x - L[2].x, 0.0, L[4].y - L[2].y).normalized()
	await R.go(S.anchor("snag") - dir * 9.0 + Vector3(0, 2.5, 0), {"air": true, "r": 2.0})
	# on along the lane until the low branch hooks her hat
	await _drive(dir, 1.0, func(): return S.flowers.snag.on, 6.0)
	R.ok(S.flowers.snag.on, "snag: the branch hooks her hat")
	await R.read(func(): return not S.busy and not S.dialogue.active)
	var pin: Vector3 = S.flowers.snag.pin
	await _drive(dir, 1.0, func(): return false, 1.0)
	var along: float = (P.pos - pin).dot(dir)
	R.ok(along < 0.6, "snag: pushing on, the hat holds her (%.2f m past the branch)" % along)
	# she backs off with {back}
	await _drive(dir, -1.0, func(): return not S.flowers.snag.on, 6.0)
	R.ok(not S.flowers.snag.on, "snag: backing off frees the hat")
	await R.read(func(): return R.step() != "snag")


func _meadow() -> void:
	await R.go(S.anchor("meadow") + Vector3(0, 2.0, 0), {"air": true, "r": 4.0})
	await R.until(func(): return S.busy or R.step() != "meadow", 3.0)
	await R.read(func(): return R.step() != "meadow")
	seen.fade_first = S.flowers.fade
	seen.sea_first = _sea()


## Low over the bright sea at speed: petals stirred up behind the broom.
func _petals() -> void:
	var sea: Vector3 = S.flowers.SEA
	var from := Vector3(sea.x - 34.0, 0.0, sea.z - 14.0)
	from.y = _h(from) + 1.6
	await R.go(from, {"air": true, "r": 2.0})
	var watch := func():
		seen.wake = maxf(seen.wake, S.flowers.wake)
		return false
	await _drive(Vector3(1, 0, 0), 1.0, watch, 1.6)


func _tour() -> void:
	for k in 6:
		var left = S.flowers.targets(_ctx())
		if left == null or R.step() != "tour":
			break
		var n: int = S.flowers.count(_v().get("spots"))
		var p: Vector3 = left[0]
		var on_roof: bool = p.y > float(S.flowers.CROWN.y) + 5.0
		await R.go(p, {"air": on_roof, "walk": not on_roof, "r": 2.0})
		await R.until(func(): return S.busy, 3.0)
		await R.read(func(): return S.flowers.count(_v().get("spots")) > n and not S.busy)
		R.ok(S.flowers.count(_v().get("spots")) > n, "tour: the stop at %s is seen" % p)
	await R.until(func(): return R.step() != "tour", 5.0)


# ---- the return ---------------------------------------------------------------------------------------------------------

func _grey() -> void:
	var a: Vector3 = S.anchor("flowerGirl")
	await R.go(a + Vector3(45.0, 10.0, 0.0), {"air": true, "r": 4.0})
	await R.until(func(): return S.busy or R.step() != "grey", 3.0)
	await R.read(func(): return R.step() != "grey")
	seen.fade_grey = S.flowers.fade
	await R.until(func(): return S.flowers.grey > 0.5, 8.0)
	seen.grey_k = S.flowers.grey
	await R.until(func(): return _sea() != null, 4.0)
	seen.sea_grey = _sea()


func _field() -> void:
	await R.checkpoint("field")
	await R.go(S.anchor("flowerGirl") + Vector3(0.0, 0.0, 3.0), {"walk": true})
	await R.until(func(): return C.actor("flowerGirl") != null, 6.0)
	var n = C.get_npc("flowerGirl")
	seen.dressed = n != null and n.actor != null and n.still
	await R.wait(1.6)
	n = C.get_npc("flowerGirl")
	seen.stilled = n != null and n.actor != null and n.actor.tree != null \
		and n.actor.tree.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	await R.talk("field")
	R.ok(P.on_broom, "field: she takes to the broom after the look")


func _rain() -> void:
	var n = C.get_npc("walker")
	var p: Vector3 = n.pos if n != null and n.anchor != null else S.anchor("walker")
	await R.go(p + Vector3(-18.0, 6.0, 0.0), {"air": true, "r": 6.0})
	await R.until(func(): return S.busy or R.step() != "rain", 4.0)
	await R.read(func(): return R.step() != "rain")


func _paper() -> void:
	# half a year on: the cut to the bookstall plays first
	await R.until(func(): return bool(_v().get("moved", false)) and not S.busy, 10.0)
	R.ok(bool(_v().get("moved", false)), "paper: half a year on, she is at the bookstall")
	var ui = g.sys("ui")
	# the screen outlives a journey (an earlier test may have shown it): count this beat's showings only
	var before = ui.scr("newspaper") if ui else null
	var shown_before: int = before.shown if before else 0
	await R.talk("paper")
	var np = ui.scr("newspaper") if ui else null
	seen.paper = (np.shown - shown_before) if np else 0


## A step this route does not know (a client layer step): interact at its target, or go there.
func _other(id: String) -> void:
	var st = S.current()
	if str(st.get("action", "")) != "":
		await R.talk(id)
		return
	await R.go(S.target(st), {"air": true, "r": 3.0})
	await R.until(func(): return R.step() != id or S.busy, 5.0)
	await R.read(func(): return R.step() != id)


func _credits() -> void:
	# the epilogue and the credits roll once, then free travel
	var end_seen := false
	for k in 3000:
		if end_seen and g.mode == "play":
			break
		if g.mode == "ending":
			end_seen = true
			R.ui.input.press("Enter")
		await R.f(2)
	seen.credits = end_seen and g.mode == "play"
	R.ok(seen.credits, "the credits roll and hand back to play (%s, %s)" % [end_seen, g.mode])
	await R.until(func(): return R.sv.flag("story_free"), 5.0)
