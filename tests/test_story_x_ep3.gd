extends RefCounted
## story x ep3: chapter three grown into playable scenes (docs/story/EXPANSION.md §6, scripts docs/story/scripts/ep3-*.md,
## code systems/story/client/ep3_*.gd). A new journey jumps to the wood and the route plays the whole chapter: the trial's
## steps through tests/story/route_ep3.gd, the chapter's own `c_e3_*` steps through the drivers below, every one with the
## real inputs a player uses (casts aimed with the camera, picking low over a band, holding interact for the wreath), and a
## save continued from the title at every scene boundary. Route timings printed here are route timing, not human time.
##
## route_ep3.gd hands each `c_e3_*` step to route_step(R, id) (a static entry, so the shared route needs no chapter code).

const TEST_DIR := "user://test_story_x_ep3/"
const Route = preload("res://tests/story/route.gd")
const Ep3 = preload("res://tests/story/route_ep3.gd")
## the first step of each scene: a save continued from the title there (ep3-01 … ep3-12)
const BOUNDARY := {"c_e3_fork": "ep3-01", "c_e3_crown": "ep3-02", "c_e3_meet": "ep3-03", "c_e3_queue": "ep3-04",
	"c_e3_stall": "ep3-05", "c_e3_dusk": "ep3-06", "c_e3_volume": "ep3-07", "c_e3_sill": "ep3-08", "c_e3_prints": "ep3-09",
	"c_e3_crunch": "ep3-10", "c_e3_flyon": "ep3-11"}

static var seen := {}          # what the drivers saw (checked by run())
static var times := {}         # step id -> route timing in game seconds


static func route_step(R, id: String, _E = null) -> void:
	var t0: float = R.game_time()
	if BOUNDARY.has(id) and not seen.has("cp_" + id):
		seen["cp_" + id] = true
		await R.checkpoint(BOUNDARY[id])
	var D := Drive.new(R)
	if D.has_method(id):
		await D.call(id)
	else:
		await D.other(id)
	times[id] = R.game_time() - t0


var t
var g
var S
var Q
var P
var sv
var _old_dir := ""
var _home := Vector3.ZERO
var _outfit0 := ""


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	P = g.sys("player")
	sv = g.sys("save")
	var M = S.layer.module("ep3") if S and S.get("layer") else null
	t.ok(M != null, "the chapter-three stage is running (the layer's module ep3)")
	if M == null:
		return
	_old_dir = sv.dir
	_home = P.pos
	_outfit0 = P.outfit
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	seen.clear()
	times.clear()
	await sv.flow.start_journey("new")
	await t.frames(10)
	t.ok(Q.debug_skip_to("flowers", "woods"), "skip to episode three")
	await t.frames(5)
	_grant()
	var R = Route.new(t)
	var E = Ep3.new()
	await E.play(R)
	var X = S.layer.module("ep3")
	t.ok(S.flowers.ext == X, "flowers_beats asks the layer's module (one instance)")
	# ep3-01
	t.ok(seen.get("moss_parted", false), "ep3-01: the wind parts the moss curtain")
	t.ok(seen.get("gust", false), "ep3-01: the gust at the wood's edge")
	# ep3-02
	t.eq(seen.get("picks", 0), 3, "ep3-02: a flower from each of the three bands, picked low and slow")
	t.ok(seen.get("ice_frost", false), "ep3-02: ice on the bloom frosts the heads (the sea counted it, the thaw ran)")
	t.ok(X.led("sea_ice", false), "ep3-02: her line once the frost has gone in from the rim")
	t.ok(seen.get("ice_turn", false) and X.led("sea_ice2", false), "ep3-02: the second ice: the heads that drank it turn to her, her guess")
	# ep3-03
	t.eq(str(X.led("fav", "")), "second", "ep3-03: her favourite found on the second hint")
	t.ok(seen.get("wreath_miss", 0) >= 1 and sv.flag("e3_wreath"), "ep3-03: the wreath tied (after a slip)")
	t.ok(str(X.led("told", "")) != "", "ep3-03: a story told (%s)" % X.led("told", ""))
	# ep3-04
	t.eq(str(X.led("queue", "")), "hid", "ep3-04: the bouquet hidden behind her cloak stops the farmer")
	t.ok(seen.get("hidden", false), "ep3-04: hidden while she holds it there")
	t.eq(seen.get("wand_holder"), "youngGuard", "ep3-04: the young guard holds the bouquet while her wand is up")
	t.eq(str(X.led("wand", "")), "cast", "ep3-04: her gust at the guard")
	t.eq(str(X.led("lie", "")), "picked", "ep3-04: her answer at the gate")
	t.eq(E.seen.bouquet.get("contraband"), null, "ep3-04: handed over")
	t.eq(X.led("kept", false), false, "ep3-04: not kept")
	# ep3-05
	t.ok(X.led("paper", false), "ep3-05: a paper flower bought")
	t.ok(X.led("ice", false), "ep3-05: the ice flower made on the child's sill")
	t.ok(X.has_clue("e3_cloth"), "ep3-05: the notice's cloth is a clue card")
	t.ok(seen.get("herb_hint", false) and seen.get("herbs", false), "ep3-05: water on the dry herbs; the child pinches the bud off")
	t.ok(seen.get("well_hush", 0) >= 1, "ep3-05: staring at the old folk from close by hushes them (%s)" % seen.get("well_hush", 0))
	t.ok(seen.get("well_cranks", 0) >= 1 and sv.flag("e3_well"), "ep3-05: the talk overheard to its end beside the windlass (%s buckets)" % seen.get("well_cranks", 0))
	t.ok(seen.get("belfry_top", false) and seen.get("haze", false) and sv.flag("e3_belfry") and seen.get("belfry_t", 99.0) < 25.0, "ep3-05: beside the belfry's spire her view finds the red haze over the trees (%.1f s)" % seen.get("belfry_t", -1.0))
	t.ok(sv.flag("e3_well") and sv.flag("e3_belfry"), "ep3-05: the trial's well and belfry stops are the chapter's two steps")
	# ep3-06
	t.eq(seen.get("dusk_state"), "light", "ep3-06: she offers to light the brazier")
	t.eq(str(X.led("lit", "")), "her", "ep3-06: her fire in the bowl")
	t.eq(str(X.led("smoke", "")), "watched", "ep3-06: she watches the smoke (the bouquet was handed over)")
	t.ok(seen.get("lamp_out", false), "ep3-06: water puts a lamp out")
	t.eq(seen.get("lamps", 0), 9, "ep3-06: nine lamps round the wall walk")
	t.eq(int(X.led("scorched", 0)), 0, "ep3-06: lit gently, none scorched")
	t.ok(seen.get("brother_walking", false), "ep3-06: the last lamp shows him on the road")
	t.eq(X.led("called", false), true, "ep3-06: she calls after him")
	# ep3-07
	t.ok(seen.get("volume", false), "ep3-07: the book in her bag")
	t.ok(seen.get("board", false) and seen.get("board_wrong", 0) >= 2, "ep3-07: the board, a wrong card or two on the way (%s)" % seen.get("board_wrong", 0))
	t.ok(seen.get("board_doubt", false), "ep3-07: a wrong card goes back with her doubt")
	for c in ["e3_wood", "e3_heads", "e3_farmer", "e3_girl"]:
		t.ok(X.has_clue(c), "ep3-07: clue card %s" % c)
	# ep3-08
	t.ok(seen.get("lump", false), "ep3-08: an ice cast at the wet sill leaves a lump")
	t.ok(seen.get("sill", false) and seen.get("ash", false), "ep3-08: the sill and the cold ash")
	t.ok(sv.flag("e3_dawnWell") and seen.get("dawn_heard", 0) >= 9, "ep3-08: the well at dawn overheard to its end (%s lines)" % seen.get("dawn_heard", 0))
	t.ok(seen.get("strap", false), "ep3-08: the helmet's strap tucked")
	t.ok(str(X.led("dawn", "")) in ["fib", "truth"], "ep3-08: she answered the senior (%s)" % X.led("dawn", ""))
	# ep3-09
	t.ok(seen.get("prints", false), "ep3-09: the boot prints followed to the lane")
	t.ok(seen.get("vine_burnt", false) and seen.get("vine_regrew", false), "ep3-09: fire opens the vines; they creep shut behind her")
	t.ok(seen.get("vine_under", false) and seen.get("vines", false), "ep3-09: under the second wall, out to the field")
	# ep3-10
	t.ok(seen.get("k5_shader", false), "K5: the grey sea's heads are drawn with the chapter's vertex shader (world.set_source_material)")
	t.ok(seen.get("crunch", false) and seen.get("crunches", 0) >= 3, "ep3-10: she walks into the grey sea, every step crunching (%s)" % seen.get("crunches", 0))
	t.ok(seen.get("rewind_petals", false), "ep3-10: the back-light at the girl lifts the fallen petals")
	t.ok(seen.get("laid", false), "ep3-10: the kept bouquet laid down")
	t.ok(seen.get("try", false), "ep3-10: she leaves on the broom (her mother's promise)")
	# ep3-11
	t.ok(seen.get("focus", false), "ep3-11: the focus pull on the walker's bouquet")
	t.ok(seen.get("walker_land", false), "ep3-11: landing beside the walker, then back on the broom")
	t.ok(seen.get("flyon", false), "ep3-11: she flies on")
	# the end
	t.ok(Q.is_done("flowers"), "chapter three is done")
	t.ok(R.checkpoints.size() >= 11, "a save continued at every scene boundary (%d)" % R.checkpoints.size())
	var keys := times.keys()
	keys.sort()
	for k in keys:
		print("  [route timing] %s %.1f s" % [k, times[k]])
	for l in R.log_lines:
		print("  [route] " + l)
	await _quiet()


func _grant() -> void:
	var st: Dictionary = sv.state
	if not (st.get("spells") is Dictionary):
		st["spells"] = {}
	for el in ["wind", "water", "fire", "ice"]:
		st.spells[el] = maxi(int(st.spells.get(el, 0)), 2)
	if not (st.get("abilities") is Dictionary):
		st["abilities"] = {}
	st.abilities["thread"] = true
	st.abilities["rewind"] = true


func _quiet() -> void:
	var inp = g.sys("input")
	if inp:
		inp.sim_release_all()
	var cam = g.sys("camera")
	if cam:
		cam.release()
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = _old_dir
	sv.disabled = true
	sv.started = false
	g.mode = "play"
	var W = g.sys("world")
	if W and W.has_method("set_fade"):
		W.set_fade("flowerSea:heads", 0.0)
		W.set_fade("flowerSea:stems", 0.0)
	var sky = g.sys("sky")
	if sky and sky.has_method("set_custom_grade"):
		sky.set_custom_grade({}, 0.0)
	if _outfit0 != "" and P.outfit != _outfit0:
		await P.set_outfit(_outfit0, true)
	P.teleport(_home, true)
	if cam:
		cam.snap()


# ---- the drivers ------------------------------------------------------------------------------------------------------

class Drive:
	var R
	var g
	var S
	var P
	var X
	var inp

	func _init(r) -> void:
		R = r
		g = R.g
		S = R.S
		P = R.P
		X = S.layer.module("ep3")
		inp = R.inp

	func other(id: String) -> void:
		var st = S.current()
		if str(st.get("kind", "")) in ["talk", "object"] or str(st.get("action", "")) != "":
			await R.talk(id)
			return
		await R.go(S.target(st), {"air": true, "r": 3.0})
		await R.until(func(): return R.step() != id or S.busy, 5.0)
		await R.read(func(): return R.step() != id and not S.busy)

	func spell(id: String) -> void:
		g.sys("spells").state()["selectedSpell"] = id

	## A simulated press is seen for one physics tick; when the game runs two ticks in one frame, code that reads keys in
	## _process misses it (systems/input/input.gd). Tap again until it took (cond), as a player presses again.
	func tap_until(action: String, cond: Callable, tries := 10) -> bool:
		for i in tries:
			if cond.call():
				return true
			inp.sim_tap(action)
			await R.f(4)
		var ok: bool = cond.call()
		if not ok:
			var C = g.sys("craft")
			R.log_lines.append("tap %s never took: step %s mode %s busy %s control %s broom %s state %s craft %s rewind %s can %s cur %s" % [action, R.step(), g.mode, S.busy, P.control, P.on_broom, P.state, C.mode if C else "-", C.rewind.mode if C else "-", C._can_use() if C else "-", g.sys("interact").current != null])
		return ok

	func cast_at(el: String, target: Vector3) -> void:
		spell(el)
		await R.aim_at(target)
		var got := []
		var fn := func(e): got.append(e)
		g.on("spell:cast", fn)
		await tap_until("cast", func(): return got.size() > 0, 6)
		await R.wait(0.6)
		g.off("spell:cast", fn)
		print("  [x_ep3] cast %s at %s from %s: %s control %s known %s mana %s" % [el, target, P.pos, got.map(func(e): return [e.spell, e.caster, e.pos, e.dir]), P.control, g.sys("spells").knows(el), P.get("mana")])
		var cam = g.sys("camera")
		if cam and not S.busy:
			cam.release()

	func stand(p: Vector3) -> void:
		await R.dismount()
		await R.place(Vector3(p.x, S.ground(p.x, p.z, p.y + 2.0), p.z))
		await settle()

	## Let any line the place starts play out (Space), until she has control again.
	func settle() -> void:
		await R.wait(0.6)
		await R.read(func(): return not S.busy and P.control and not g.sys("story").dialogue.active)
		await R.f(2)

	## Walk (real stick input) toward a point until cond or sec.
	## The stick is read against the camera, so the camera turns to face the walk (as R.go does).
	func walk_to(p: Vector3, cond: Callable, sec: float) -> void:
		var cam = g.sys("camera")
		var tt := 0.0
		while tt < sec and not cond.call():
			var d := Vector3(p.x - P.pos.x, 0, p.z - P.pos.z)
			if d.length() < 0.6:
				break
			P.yaw = atan2(d.x, d.z)
			if cam:
				cam.yaw = P.yaw + PI
			inp.sim_move(0.0, 1.0)
			await R.f(1)
			tt += R.ticker.dt
		inp.sim_move(0.0, 0.0)
		await R.f(2)

	func read_until(cond: Callable) -> void:
		await R.read(cond)

	# -- ep3-01 the wood

	func c_e3_moss() -> void:
		var W = X.wood
		var before: Vector3 = W.p_moss - W.d_moss * 6.0
		await stand(before)
		await cast_at("wind", W.p_moss + Vector3(0, 1.8, 0))
		await R.until(func(): return W.parted > 0.0 or S.busy, 3.0)
		await R.read(func(): return not S.busy)
		seen_flag("moss_parted", W.parted > 0.0)
		await walk_to(W.p_moss + W.d_moss * 4.0, func(): return R.step() != "c_e3_moss", 12.0)
		await R.until(func(): return R.step() != "c_e3_moss", 3.0)

	func c_e3_gust() -> void:
		var W = X.wood
		await stand(W.p_edge - W.d_edge * 5.0)
		await cast_at("wind", W.p_edge + Vector3(0, 2.0, 0))
		await R.until(func(): return S.busy or R.step() != "c_e3_gust", 3.0)
		await R.read(func(): return R.step() != "c_e3_gust" and not S.busy)
		seen_flag("gust", g.sys("save").flag("e3_gust"))

	# -- ep3-02 the crown

	func c_e3_crown() -> void:
		await R.read(func(): return not S.busy)
		var n := 0
		for b in [0, 1, 2]:
			var at: Vector3 = X.sea.spot(b, P.pos, 120.0)
			if at == Vector3.INF:
				continue
			var had := _picks()
			await stand(at)
			await R.until(func(): return _picks() > had, 3.0)
			if _picks() > had:
				n += 1
			await R.read(func(): return not S.busy)
			if b == 0:
				await _sea_ice(0)
		seen_flag("picks", n)
		await R.read(func(): return R.step() != "c_e3_crown" and not S.busy)

	## Ice twice on the bloom, a few metres off: frost, the thaw, her line; then again (they turn to her). She stays on
	## the band she has just picked (no longer wanted, so standing there is neither a pick nor a miss).
	func _sea_ice(band: int) -> void:
		for i in [1, 2]:
			var to: Vector3 = X.sea.spot(band, P.pos, 30.0, P.pos, 5.0)
			if to == Vector3.INF:
				return
			to.y = S.ground(to.x, to.z, to.y + 2.0) + 0.3
			var had := int(X.sea.responses.get("ice", 0))
			await cast_at("ice", to)
			await R.until(func(): return int(X.sea.responses.get("ice", 0)) > had, 4.0)
			if i == 1:
				seen_flag("ice_frost", int(X.sea.responses.get("ice", 0)) > had and X.sea.ice_age < 9.0)
			else:
				var d = X.sea._mat.get_shader_parameter("e3_ice_d") if X.sea._mat else null
				seen_flag("ice_turn", d is Vector4 and d.z > 0.0)
			var led := "sea_ice" if i == 1 else "sea_ice2"
			await R.until(func(): return X.led(led, false), 8.0)
			await R.read(func(): return not S.busy)

	func _picks() -> int:
		var v = X.vars().get("e3_picks")
		return v.size() if v is Dictionary else 0

	# -- ep3-03 the girl

	func _bring(band: int) -> void:
		var gp0: Vector3 = X.npc_pos("flowerGirl")
		var at: Vector3 = X.sea.spot(band, gp0, 120.0, gp0, 9.0)
		await stand(at)
		await R.until(func(): return int(X.vars().get("e3_holding", -1)) == band, 3.0)
		var gp: Vector3 = X.npc_pos("flowerGirl")
		var face: float = X.S.flowers._face("flowerGirl")
		await stand(gp + Vector3(sin(face), 0, cos(face)) * 5.0)
		await walk_to(gp, func(): return S.busy, 6.0)
		await R.until(func(): return S.busy, 2.0)
		await R.read(func(): return not S.busy)

	func c_e3_fav() -> void:
		await _bring(2)     # yellow: the second hint
		if R.step() == "c_e3_fav":
			await _bring(0) # red
		await R.until(func(): return R.step() != "c_e3_fav", 3.0)

	func c_e3_wreath() -> void:
		var F = X.field
		await R.read(func(): return F.w_state == "wait")
		var gp: Vector3 = X.npc_pos("flowerGirl")
		var face: float = X.S.flowers._face("flowerGirl")
		await stand(gp + Vector3(sin(face), 0, cos(face)) * 1.8)
		# a slip: let go too soon
		inp.sim_down("interact")
		await R.until(func(): return F.w_state == "hold", 2.0)
		await R.wait(0.4)
		inp.sim_up("interact")
		await R.f(3)
		seen_flag("wreath_miss", int(X.vars().get("e3_miss_c_e3_wreath", 0)))
		await R.read(func(): return not S.busy)
		# then hold until she says, and let go
		inp.sim_down("interact")
		for k in 12:
			await R.wait(0.5)
			if F.w_state == "now":
				break
		await R.wait(0.3)
		inp.sim_up("interact")
		await R.f(3)
		await R.read(func(): return R.step() != "c_e3_wreath" and not S.busy)

	# -- ep3-04 the gate

	func c_e3_queue() -> void:
		var T = X.town
		await R.read(func(): return not S.busy)
		await stand(X.anchor("c_e3_queueEnd"))
		await R.until(func(): return T.q_state == "drift", 8.0)
		await R.read(func(): return not S.busy)
		# hide the bouquet behind her cloak: the farmer stops (a press while a line still closes is not heard: again)
		var I = g.sys("interact")
		for i in 8:
			await R.until(func(): return g.mode == "play" and not S.busy and I.current != null, 3.0)
			inp.sim_down("interact")
			await R.until(func(): return T._hiding or T._huh, 1.0)
			if T._hiding or T._huh:
				break
			inp.sim_up("interact")
			await R.f(4)
		await R.until(func(): return T._huh, 3.0)
		if not T._huh:
			R.log_lines.append("hide: q %s hiding %s hide_t %.2f q_t %.2f held %s mode %s busy %s cur %s" % [T.q_state, T._hiding, T.hide_t, T.q_t, inp.held("interact"), g.mode, S.busy, g.sys("interact").current != null])
		seen_flag("hidden", X.FB.bouquet() == null)
		await R.read(func(): return not S.busy)
		inp.sim_up("interact")
		await R.until(func(): return S.busy or R.step() != "c_e3_queue", 12.0)
		await R.read(func(): return R.step() != "c_e3_queue" and not S.busy)

	func c_e3_wand() -> void:
		await settle()
		seen_flag("wand_holder", X.FB.bouquet())
		await cast_at("wind", X.npc_pos("youngGuard") + Vector3(0, 1.2, 0))
		await R.until(func(): return S.busy or R.step() != "c_e3_wand", 3.0)
		# the senior sends the young guard off through the gate and hands the bouquet back (test_story_ep3 checks both)
		var C = g.sys("cast")
		var w := [false, null]
		await R.read(func():
			var n = C.get_npc("youngGuard") if C else null
			w[0] = w[0] or X.FB.guard_left or (n != null and n.walking)
			if R.step() == "c_e3_wand":
				w[1] = X.FB.bouquet()
			return R.step() != "c_e3_wand" and not S.busy)
		seen_flag("guard_left", w[0])
		seen_flag("wand_back", w[1])

	# -- ep3-05 the town

	func c_e3_stall() -> void:
		var st: Vector3 = X.anchor("c_e3_stall")
		var f: float = X.face("c_e3_stall")
		var front := Vector3(sin(f), 0, cos(f))
		await stand(st + front * 7.0)
		await walk_to(st + front * 1.6, func(): return S.busy, 8.0)
		await R.read(func(): return not S.busy)
		await walk_to(st + front * 1.6, func(): return S.busy, 6.0)
		await R.until(func(): return S.busy, 2.0)
		await R.read(func(): return not S.busy)
		# the ice flower on the sill
		var sill: Vector3 = X.anchor("c_e3_sill")
		var sf: float = X.face("c_e3_sill")
		await stand(sill + Vector3(sin(sf), 0, cos(sf)) * 4.0)
		sill.y = X.height(sill.x, sill.z) + 1.2
		await cast_at("ice", sill)
		await R.until(func(): return S.busy or R.step() != "c_e3_stall", 4.0)
		await R.read(func(): return R.step() != "c_e3_stall" and not S.busy)

	## The herb box under the child's window (no step: water it on the way), then the old folk at the well: staring at
	## them from close by hushes them; turning the windlass is her cover while the talk runs to its end.
	func c_e3_well() -> void:
		var Pz = X.plaza
		var sill: Vector3 = X.anchor("c_e3_sill")
		var sf: float = X.face("c_e3_sill")
		await stand(sill + Vector3(sin(sf), 0, cos(sf)) * 2.6)
		await R.f(10)
		seen_flag("herb_hint", Pz._herb_told)
		await stand(sill + Vector3(sin(sf), 0, cos(sf)) * 4.0)
		await cast_at("water", Pz._box())
		await R.until(func(): return S.busy, 4.0)
		await R.read(func(): return not S.busy)
		seen_flag("herbs", bool(X.vars().get("e3_herbs", false)) and not Pz._bud.visible)
		# close to them, her view on them: they change the subject
		var mid: Vector3 = Pz._mid()
		var w: Vector3 = X.anchor("c_e3_well")
		var side := Vector3(mid.x - w.x, 0, mid.z - w.z).normalized()
		await stand(mid + side.rotated(Vector3.UP, 0.6) * 2.4)
		await R.f(30)
		await R.aim_at(mid + Vector3(0, 1.0, 0))
		await R.until(func(): return int(X.vars().get("e3_hush", 0)) >= 1, 4.0)
		seen_flag("well_hush", int(X.vars().get("e3_hush", 0)))
		var cam = g.sys("camera")
		if cam:
			cam.release()
		# the windlass: draw water beside them until the talk is done
		await stand(w - side * 1.5)
		var cranks := 0
		var tt := 0.0
		while R.step() == "c_e3_well" and tt < 150.0:
			if not Pz._cranking and not S.busy:
				if await tap_until("interact", func(): return Pz._cranking, 6):
					cranks += 1
			await R.wait(0.5)
			tt += 0.5
		seen_flag("well_cranks", cranks)
		seen_flag("well_heard", int(X.vars().get("e3_heard", 0)))
		await R.read(func(): return R.step() != "c_e3_well" and not S.busy)

	## Up the belfry on the broom, beside its spire; her view finds the sea's red speck over the trees.
	func c_e3_belfry() -> void:
		var Pz = X.plaza
		var top: Vector3 = X.anchor("c_e3_belfry")
		var sp: Vector3 = Pz._speck()
		var hover := Vector3(top.x, top.y - 2.5, top.z) + Vector3(sp.x - top.x, 0, sp.z - top.z).normalized() * 3.0
		await R.go(hover, {"air": true, "r": 2.0})
		await R.f(20)
		seen_flag("belfry_top", P.pos.y > 60.0)
		seen_flag("haze", Pz._haze != null and Pz._haze.visible)
		await R.aim_at(Pz._speck())
		await R.until(func(): return S.busy or R.step() != "c_e3_belfry", 4.0)
		seen_flag("belfry_t", Pz._top_t)
		await R.read(func(): return R.step() != "c_e3_belfry" and not S.busy)

	## The well at dawn: a few metres off, she lets them talk.
	func c_e3_dawnWell() -> void:
		var Pz = X.plaza
		var mid: Vector3 = Pz._mid()
		var w: Vector3 = X.anchor("c_e3_well")
		await stand(mid + Vector3(mid.x - w.x, 0, mid.z - w.z).normalized() * 5.0)
		await R.until(func(): return R.step() != "c_e3_dawnWell", 120.0)
		seen_flag("dawn_heard", int(X.vars().get("e3_heard2", 0)))
		await R.read(func(): return R.step() != "c_e3_dawnWell" and not S.busy)

	# -- ep3-06 dusk: the brazier, the wall lamps, the last lamp

	func c_e3_dusk() -> void:
		var T = X.town
		var b: Vector3 = X.anchor("c_e3_brazier")
		await stand(b + Vector3(3.5, 0, -3.0))
		await R.until(func(): return S.busy or T.d_state == "light", 3.0)
		await R.read(func(): return not S.busy)          # the first choice: she lights it
		seen_flag("dusk_state", T.d_state)
		b.y = X.height(b.x, b.z) + 1.0
		await cast_at("fire", b)
		await R.until(func(): return S.busy or R.step() != "c_e3_dusk", 3.0)
		await R.read(func(): return R.step() != "c_e3_dusk" and not S.busy)

	## Stand on the wall walk a few metres from lamp i and cast fire at its glass.
	func light_lamp(i: int) -> void:
		var T = X.town
		var lp: Vector3 = T.lamps[i].pos
		var c := Vector3(float(X.FB.CROWN.x), 0.0, float(X.FB.CROWN.z))
		var a := atan2(lp.x - c.x, lp.z - c.z)
		var spot := lp
		for da in [-0.09, 0.09, -0.15, 0.15, -0.05, 0.05]:
			spot = Vector3(c.x + sin(a + da) * T.LAMP_R, 0.0, c.z + cos(a + da) * T.LAMP_R)
			spot.y = S.ground(spot.x, spot.z, 80.0)
			if absf(spot.y - (lp.y - 1.58)) < 1.0:
				break
		await stand(spot)
		await cast_at("fire", lp)
		await R.until(func(): return T._lamp_state(i) > 0 or S.busy, 1.5)

	func c_e3_lamps() -> void:
		var T = X.town
		await settle()
		for i in range(1, 10):
			await light_lamp(i)
			await R.read(func(): return not S.busy)
			if i == 2 and T._lamp_state(2) > 0:
				# water puts a lamp out; she lights it again
				await cast_at("water", T.lamps[2].pos)
				await R.until(func(): return T._lamp_state(2) == 0, 1.5)
				seen_flag("lamp_out", T._lamp_state(2) == 0)
				await light_lamp(2)
			if R.step() != "c_e3_lamps":
				break
		seen_flag("lamps", T._lit_count())
		await R.until(func(): return R.step() != "c_e3_lamps", 3.0)
		await R.read(func(): return R.step() != "c_e3_lamps" and not S.busy)

	func c_e3_south() -> void:
		var T = X.town
		await settle()
		await light_lamp(0)
		await R.until(func(): return S.busy, 4.0)
		seen_flag("brother_walking", T._walkers.has("brother"))
		await R.read(func(): return R.step() != "c_e3_south" and not S.busy)   # the first choice: she calls

	# -- ep3-07 the inn

	func use_at(p: Vector3, id: String) -> void:
		await stand(p)
		var I = g.sys("interact")
		var offered: bool = await R.until(func(): return I.current != null, 3.0)
		R.ok(offered, "%s: interact offered (she is at %s)" % [id, P.pos])
		await tap_until("interact", func(): return S.busy or R.step() != id)
		await R.read(func(): return R.step() != id and not S.busy)

	func c_e3_volume() -> void:
		await use_at(X.anchor("c_e3_bag") + Vector3(0, 0, -1.2), "c_e3_volume")
		seen_flag("volume", R.step() != "c_e3_volume")

	## The kit's board page (K3 deduce) with real keys: her line as the step begins, the desk's hotspot opens the page; a
	## wrong card under each of the first two questions (her doubt), then the right ones; Enter closes it, the done line.
	func c_e3_board() -> void:
		await R.read(func(): return not S.busy)
		await stand(X.anchor("c_e3_desk") + Vector3(0, 0, 1.1))
		var I = g.sys("interact")
		R.ok(await R.until(func(): return I.current != null, 3.0), "c_e3_board: the desk's hotspot is offered (she is at %s)" % P.pos)
		var ui = g.sys("ui")
		var page_of := func(): return ui.screens.get("board") if ui and ui.get("screens") is Dictionary else null
		var is_open := func(): return page_of.call() != null and page_of.call().is_open
		await tap_until("interact", is_open)
		var page = page_of.call()
		if page == null or not page.is_open:
			return
		await R.f(20)
		var wrong := 0
		var doubt := false
		for n in 8:
			if X._kit_board().solved("e3_lure") or page._slots.size() <= page.cur_slot:
				break
			var want := str(page._slots[page.cur_slot].get("card", ""))
			if n < 2:
				var other: String = str(page._cards.filter(func(c): return str(c) != want)[n % 2])
				await _pick_card(page, other)
				ui.input.press("Enter")
				await R.f(4)
				wrong += 1
				doubt = doubt or str(page.line).contains("说明不了")
			await _pick_card(page, want)
			ui.input.press("Enter")
			await R.f(4)
		seen_flag("board_wrong", wrong)
		seen_flag("board_doubt", doubt)
		ui.input.press("Enter")
		await R.until(func(): return not is_open.call(), 2.0)
		await R.read(func(): return R.step() != "c_e3_board" and not S.busy)
		seen_flag("board", R.step() != "c_e3_board")

	## Move the page's card pick to `card` with the arrow keys (as test_story_kit does).
	func _pick_card(page, card: String) -> void:
		for k in 12:
			if str(page._cards[page.cur_card]) == card:
				return
			g.sys("ui").input.press("ArrowRight")
			await R.f(3)

	# ep3-08 the dawn: an ice cast at the wet sill first (a lump), then the sill, the ash, the helmet (strap tucked)
	func c_e3_sill() -> void:
		var sill: Vector3 = X.anchor("c_e3_sill")
		await stand(sill + Vector3(0, 0, 5.0))
		await cast_at("ice", Vector3(sill.x, S.ground(sill.x, sill.z, 80.0) + 1.22, sill.z))
		seen_flag("lump", bool(S.vars().get("e3_sillLump", false)))
		await use_at(sill + Vector3(0, 0, 1.6), "c_e3_sill")
		seen_flag("sill", R.step() != "c_e3_sill")

	func c_e3_ash() -> void:
		await use_at(X.anchor("c_e3_brazier") + Vector3(0, 0, 1.3), "c_e3_ash")
		seen_flag("ash", R.step() != "c_e3_ash")

	func c_e3_helmet() -> void:
		await use_at(X.anchor("c_e3_peg") + Vector3(0, 0, 1.2), "c_e3_helmet")
		seen_flag("strap", bool(S.vars().get("e3_strap", false)))

	# ep3-09 the grey lane: the prints flown low under the trees; wall 1 burned open (it creeps shut behind her), wall 2
	# walked under
	func c_e3_prints() -> void:
		for i in 7:
			if R.step() != "c_e3_prints":
				break
			await go_on(X.anchor("c_e3_print%d" % i) + Vector3(0, 2.5, 0), {"air": true, "r": 4.0})
			await R.read(func(): return not S.busy)
		await R.until(func(): return S.busy or R.step() != "c_e3_prints", 6.0)
		await R.read(func(): return R.step() != "c_e3_prints" and not S.busy)
		seen_flag("prints", R.step() != "c_e3_prints")

	func c_e3_vines() -> void:
		var W = X.wood
		var w1: Dictionary = W.walls[0]
		var w2: Dictionary = W.walls[1]
		var d1: Vector3 = W.at_s(float(w1.s))[1]
		var d2: Vector3 = W.at_s(float(w2.s))[1]
		await stand(w1.pos - d1 * 8.0)
		await cast_at("fire", w1.pos + Vector3(0, 1.4, 0))
		await R.wait(0.6)
		seen_flag("vine_burnt", bool(w1.burnt))
		await go_on(w1.pos + d1 * 4.0, {"walk": true, "r": 1.5})
		await go_on(w2.pos - d2 * 4.0, {"walk": true, "r": 1.5})
		await R.wait(0.8)
		seen_flag("vine_regrew", not bool(w1.burnt))
		await go_on(w2.pos + d2 * 3.0, {"walk": true, "r": 1.5})
		seen_flag("vine_under", W.lane_of(P.pos).x > float(w2.s) + 1.0)
		await go_on(X.anchor("c_e3_mouth"), {"walk": true, "r": 2.0})
		await R.until(func(): return R.step() != "c_e3_vines", 6.0)
		seen_flag("vines", R.step() != "c_e3_vines")

	# ep3-10 the grey sea: walk in; then a talk with him, a wind, the back-light at the girl, the bouquet laid if she kept
	# it, and away on the broom
	func c_e3_crunch() -> void:
		var gp: Vector3 = X.anchor("flowerGirl")
		await R.read(func(): return not S.busy)
		# in from the lane side: down a little way off, then on foot through the grey heads to them
		var m: Vector3 = X.anchor("c_e3_mouth")
		var back: Vector3 = Vector3(m.x - gp.x, 0, m.z - gp.z).normalized()
		await go_on(gp + back * 22.0, {"walk": true, "r": 2.0})
		await walk_on(gp + back * 6.0, 30.0)
		await R.until(func(): return R.step() != "c_e3_crunch", 8.0)
		seen_flag("crunch", R.step() != "c_e3_crunch")
		var W = g.sys("world")
		seen_flag("k5_shader", X.sea.hooked and W.source_material("flowerSea:heads") == X.sea._mat)
		seen_flag("crunches", int(X.sea.responses.get("step", 0)))

	func c_e3_try() -> void:
		var F = X.field
		var gp: Vector3 = X.anchor("flowerGirl")
		await R.read(func(): return not S.busy)
		# him
		var b = g.sys("cast").get_npc("brother")
		var bp: Vector3 = b.pos if b else gp
		await stand(bp + (gp - bp).normalized() * -1.8 + Vector3(0, 0, 0.6))
		var I = g.sys("interact")
		await R.until(func(): return I.current != null, 3.0)
		await tap_until("interact", func(): return S.busy)
		await R.read(func(): return not S.busy)
		# a wind over the grey heads
		await stand(gp + Vector3(6.0, 0, 6.0))
		await cast_at("wind", gp + Vector3(2.0, 0.5, 2.0))
		await R.read(func(): return not S.busy)
		# the back-light at the girl
		var C = g.sys("craft")
		var heard := [0]
		var fn := func(_e): heard[0] += 1
		g.on("craft:restored", fn)
		if C and C.knows("rewind"):
			# a key pressed while a line is still closing is not heard: press again when it did not take
			await R.until(func(): return g.mode == "play" and P.control and not S.busy, 3.0)
			await tap_until("rewind", func(): return C.rewind.mode != "off")
			# at the ground by her (she sits low in the heads; a ray at her body lands behind her), where the ring shows
			var feet: Vector3 = gp + Vector3(P.pos.x - gp.x, 0, P.pos.z - gp.z).normalized() * 0.5
			feet.y = X.height(feet.x, feet.z)
			# a toggle tap seen late can switch it back off: on again, aim again, as a player looks and presses again
			for k in 3:
				if C.rewind.mode == "off":
					await tap_until("rewind", func(): return C.rewind.mode != "off")
				await R.aim_at(feet)
				await R.wait(0.4)
				if await tap_until("attack", func(): return heard[0] > 0 or not C.rewind.run.is_empty()):
					break
			await R.until(func(): return heard[0] > 0, 4.0)
			await R.read(func(): return not S.busy)
			await tap_until("rewind", func(): return C.rewind.mode == "off")
		g.off("craft:restored", fn)
		if heard[0] == 0 and C:
			R.log_lines.append("back-light: mode %s has %s T %s aim %s girl %s run %s cd %.2f mana %s offers %d" % [C.rewind.mode, C.rewind._has_t, C.rewind.T.kind, C.aim.point, gp, C.rewind.run.is_empty(), C.rewind.cd, P.get("mana"), C.rewind.offers.size()])
		seen_flag("rewind_petals", heard[0] > 0 and F._petals != null)
		# the bouquet, if she kept it
		if X.led("kept", false) and not X.led("laid", false):
			await stand(F._lay_spot() + Vector3(0, 0, 1.0))
			await R.until(func(): return I.current != null, 3.0)
			await tap_until("interact", func(): return S.busy or X.led("laid", false))
			await R.read(func(): return not S.busy)
		seen_flag("laid", X.led("laid", false) or not X.led("kept", false))
		# away
		await go_on(gp + Vector3(45.0, 12.0, -10.0), {"air": true, "r": 4.0})
		await R.until(func(): return S.busy or R.step() != "c_e3_try", 4.0)
		await R.read(func(): return R.step() != "c_e3_try" and not S.busy)
		seen_flag("try", R.step() != "c_e3_try")

	# ep3-11 the walker: the focus pull on the bouquet, a landing beside (no look up, back on the broom), then on
	func c_e3_flyon() -> void:
		await R.read(func(): return not S.busy)
		await R.f(3)
		seen_flag("focus", bool(X.road._attr_on))
		var n = g.sys("cast").get_npc("walker")
		var wp: Vector3 = n.pos if n else X.anchor("walker")
		await stand(wp + Vector3(5.0, 0, 3.0))
		await R.until(func(): return bool(X.road._landed), 3.0)
		await R.read(func(): return not S.busy)
		await R.f(8)
		seen_flag("walker_land", bool(X.road._landed) and P.on_broom)
		var yaw: float = X.face("walker")
		var on := Vector3(sin(yaw), 0, cos(yaw))
		await go_on(wp + on * 110.0 + Vector3(0, 12.0, 0), {"air": true, "r": 6.0})
		await R.until(func(): return S.busy or R.step() != "c_e3_flyon", 4.0)
		await R.read(func(): return R.step() != "c_e3_flyon" and not S.busy)
		seen_flag("flyon", R.step() != "c_e3_flyon")

	## Walk there on her feet even in the fast route (it teleports; footsteps need feet): camera behind, forward held;
	## a line that takes her is read and she walks on.
	func walk_on(p: Vector3, secs: float) -> void:
		await R.dismount()
		var cam = g.sys("camera")
		if cam:
			cam.release()
		var tt := 0.0
		while tt < secs:
			if S.busy:
				inp.sim_move(0.0, 0.0)
				await R.read(func(): return not S.busy)
			var d := Vector2(p.x - P.pos.x, p.z - P.pos.z)
			if d.length() < 1.5:
				break
			if cam:
				cam.yaw = atan2(d.x, d.y) + PI
			inp.sim_move(0.0, 1.0)
			await R.wait(0.1)
			tt += 0.1
		inp.sim_move(0.0, 0.0)

	## Go there; lines the place starts on the way are read, and she goes on (a beat that takes her stops R.go).
	func go_on(p: Vector3, opts: Dictionary) -> void:
		for i in 4:
			await R.go(p, opts)
			await R.read(func(): return not S.busy)
			if Vector2(p.x - P.pos.x, p.z - P.pos.z).length() < float(opts.get("r", 3.0)) + 0.5:
				return

	func seen_flag(k: String, v) -> void:
		var Me = load("res://tests/test_story_x_ep3.gd")
		Me.seen[k] = v
