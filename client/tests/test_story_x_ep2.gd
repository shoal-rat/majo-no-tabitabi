extends RefCounted
## Chapter two's client scenes (data/story/ep2/, systems/story/client/ep2_*.gd, docs/story/scripts/ep2-*.md): every
## script compiles, every step's text, place and speaker is there, and the chapter's route from the new lake to dinner
## on the first day in the City of Magic (M3) is played with real inputs (interact, dialogue, the star thread, her
## spells, 溯光, the broom), saved and continued from the title at each scene's boundary.
## route_step(R, id) is also what tests/story/route_ep2.gd calls for a c_e2_* step in the whole journey's route.
## Times printed here are route timings (an AI route: it reads every line at once), never human play time.
##
##   tools/test.sh --only=story_x_ep2                       (test mode: travel placed, CI time)
##   tools/godot.sh --headless --fixed-fps 60 --path . -s res://tests/runner.gd -- --only=story_x_ep2 --ep2_route
##                                                           (route mode: travel flown and walked; game seconds per step)

const Route = preload("res://tests/story/route.gd")
const RouteEp2 = preload("res://tests/story/route_ep2.gd")
const KitRoute = preload("res://tests/story/kit_route.gd")
const Lesson = preload("res://systems/story/client/ep2_lesson.gd")
const Bookmark = preload("res://ui/screens/menu/bookmark.gd")
const X = preload("res://systems/story/client/ep2_lib.gd")
const Layer = preload("res://systems/story/layer.gd")
const TEST_DIR := "user://test_story_x_ep2/"
const SCRIPTS := ["ep2_lib", "ep2_stage", "ep2_camp", "ep2_pass", "ep2_gate", "ep2_race", "ep2_tile", "ep2_snubs",
	"ep2_desk", "ep2_search", "ep2_dinner", "ep2_lesson", "ep2_dawn", "ep2_coach", "ep2_trays", "ep2_ask", "ep2_night",
	"ep2_stones", "ep2_mock"]
## M3: the scenes' last steps (a save point after each) and where the route stops (the web's room)
const BOUNDARIES := ["c_e2_campNote", "c_e2_ridge", "c_e2_applicant", "c_e2_raceEnd", "c_e2_streetTile", "c_e2_innHatch",
	"c_e2_deskBell", "c_e2_yard", "c_e2_notice"]
const M3_END := "room"
const M3_STEPS := ["c_e2_campDusk", "c_e2_campFire", "c_e2_campSupper", "c_e2_campNote", "c_e2_waymark", "c_e2_pool",
	"c_e2_ridge", "c_e2_applicant", "c_e2_race", "c_e2_raceRun", "c_e2_raceEnd", "c_e2_streetTile", "c_e2_priceBoard",
	"c_e2_scale", "c_e2_innHatch", "c_e2_deskBell", "c_e2_mossPatch", "c_e2_drain", "c_e2_yard", "c_e2_dinner",
	"c_e2_notice"]
## M4: the web's room → depart, with the same save points
const M4_BOUNDARIES := ["c_e2_lesson", "c_e2_breakfast", "c_e2_coach", "c_e2_tray3", "c_e2_think", "c_e2_lastSlot",
	"c_e2_conjure", "c_e2_stones", "c_e2_mock"]
const M4_END := "depart"
const M4_STEPS := ["c_e2_lesson", "c_e2_dawnRoof", "c_e2_breakfast", "c_e2_coach", "c_e2_bill", "c_e2_tray1",
	"c_e2_tray2", "c_e2_tray3", "c_e2_kidsChase", "c_e2_kidsTalk", "c_e2_sweeper", "c_e2_mender", "c_e2_guardRule",
	"c_e2_think", "c_e2_coin", "c_e2_lastSlot", "c_e2_opening", "c_e2_conjure", "c_e2_jeweller", "c_e2_stones",
	"c_e2_mockCall", "c_e2_mock"]
const SPEAKERS := ["e2Applicant", "e2KidA", "e2KidB", "e2KidC", "e2OldMage", "e2RivalA", "e2RivalB", "e2Parent",
	"e2Child", "saya", "gateGuard", "jeweller", "e2Scribe", "e2Laundry", "e2Guest", "e2Sweeper", "e2Mender", "innkeeper",
	"oldWitch"]

class Stopwatch extends Node:
	var R
	var by_step := {}
	var total := 0.0
	func _process(dt: float) -> void:
		if R == null:
			return
		total += dt
		var k: String = R.step()
		by_step[k] = float(by_step.get(k, 0.0)) + dt

var t
var g
var S
var Q
var P
var sv
var _old_dir := ""
var _was_flooded := false
var _home := Vector3.ZERO


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	P = g.sys("player")
	sv = g.sys("save")
	_compile()
	if S == null or Q == null or sv == null or P == null:
		t.fail("story systems missing")
		return
	_data()
	var W = g.sys("world")
	_old_dir = sv.dir
	_was_flooded = W != null and W.flooded
	_home = P.pos
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	await _m3()
	await _leave_quiet(W)


func _compile() -> void:
	for n in SCRIPTS:
		var p := "res://systems/story/client/%s.gd" % n
		var s = load(p)
		t.ok(s is GDScript and (s as GDScript).can_instantiate(), "compiles: " + n)


## Every client step of chapter two has its objective, its place and its prompt text; every speaker has a name and a
## portrait.
func _data() -> void:
	var st = Layer._data("steps")
	var rows: Array = []
	for ins in (st.get("inserts", []) if st is Dictionary else []):
		if ins is Dictionary and ins.get("steps") is Array:
			rows.append_array(ins.steps)
	var n := 0
	for row in rows:
		if not (row is Dictionary) or not str(row.get("id", "")).begins_with("c_e2_"):
			continue
		n += 1
		var id := str(row.id)
		t.ok(g.t("story.quests.mages.steps." + id) != "story.quests.mages.steps." + id, "objective text: " + id)
		if row.get("prompt") != null:
			t.ok(g.t("story.prompt." + str(row.prompt)) != "story.prompt." + str(row.prompt), "prompt text: " + id)
		if row.get("anchor") != null:
			t.ok(S.anchor(str(row.anchor)) != Vector3.ZERO, "place: " + str(row.anchor))
		if row.get("scene") != null:
			t.ok(ResourceLoader.exists("res://systems/story/client/%s.gd" % str(row.scene)), "scene script: " + str(row.scene))
	t.ok(n >= M3_STEPS.size() + M4_STEPS.size(), "chapter two's M3 and M4 steps are in the layer (%d)" % n)
	var ui = g.sys("ui")
	for id in SPEAKERS:
		t.ok(g.t("story.name." + id) != "story.name." + id, "speaker name: " + id)
		if ui and ui.has_method("portrait_of"):
			t.ok(str(ui.portrait_of(id)) != "", "speaker portrait: " + id)


# ---- the M3 route: the lake → dinner on the first day ----------------------------------------------------------------------

func _m3() -> void:
	await sv.flow.start_journey("new")
	await t.frames(10)
	# what episode one leaves (as tests/test_story_ep2.gd starts it)
	Q.debug_skip_to("mages", "lake")
	sv.set_flag("majo_trial_lake", true)
	var W = g.sys("world")
	if W and not W.flooded:
		W.set_flooded(true)
	await t.frames(5)
	t.eq("%s/%s" % [Q.tracked_id(), S.current_id()], "mages/lake", "chapter two starts at the lake")
	var R = Route.new(t)
	R.fly = "--ep2_route" in OS.get_cmdline_user_args()
	# a debugging start part-way (--ep2_from=<step id>): the route's end checks are skipped
	var from := ""
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--ep2_from="):
			from = str(a).substr(11)
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--ep2_field="):
			# the baked field around an anchor: metres to the nearest path (grass is short within ~4 m of one)
			var c: Vector3 = S.anchor(str(a).substr(12))
			var W2 = g.sys("world")
			var img: Image = W2._data_tex.get_image()
			var n := img.get_width()
			var rows: Array = []
			for j in range(-12, 13):
				var line := "%7.1f " % (c.z + j * 2.0)
				for i in range(-12, 13):
					var x := c.x + i * 2.0
					var z := c.z + j * 2.0
					var u := (x + 2560.0) / 5120.0
					var v := (z + 2560.0) / 5120.0
					var px := img.get_pixelv(Vector2i(clampi(int(u * n), 0, n - 1), clampi(int(v * n), 0, n - 1)))
					line += " %4.0f" % px.g
				rows.append(line)
			print("field path m around %s, x from %.1f step 2:\n%s" % [c, c.x - 24.0, "\n".join(rows)])
			return
		if str(a).begins_with("--ep2_slice="):
			# a top-down map of the city: per 2 m cell the highest solid below y + 40, as a char by height
			var v: PackedStringArray = str(a).substr(12).split(",")
			var x0 := float(v[0])
			var z0 := float(v[1])
			var x1 := float(v[2])
			var z1 := float(v[3])
			var fy := float(v[4])
			await R.place(Vector3((x0 + x1) * 0.5, fy + 40.0, (z0 + z1) * 0.5))
			await t.frames(30)
			var ss: PhysicsDirectSpaceState3D = R.P.get_viewport().get_world_3d().direct_space_state
			var rows: Array = []
			var zz := z0
			while zz <= z1:
				var line := "%7.1f " % zz
				var xx := x0
				while xx <= x1:
					var rq := PhysicsRayQueryParameters3D.create(Vector3(xx, fy + 40.0, zz), Vector3(xx, fy - 40.0, zz))
					var hit := ss.intersect_ray(rq)
					var h: float = float((hit.position as Vector3).y) if hit.has("position") else -999.0
					var d := h - fy
					line += "." if d < -8.0 else ("-" if d < -4.0 else ("o" if d < 0.0 else ("O" if d < 6.0 else "#")))
					xx += 2.0
				rows.append(line)
				zz += 2.0
			if v.size() > 5:
				# numbers instead: the top's height above y, per v[5] m
				var st := float(v[5])
				var nrows: Array = []
				var z2 := z0
				var head := "        "
				var x3 := x0
				while x3 <= x1:
					head += "%4d" % int(x3 + 2160.0)
					x3 += st
				nrows.append(head)
				while z2 <= z1:
					var ln := "%7.1f " % z2
					var x2 := x0
					while x2 <= x1:
						var rq2 := PhysicsRayQueryParameters3D.create(Vector3(x2, fy + 80.0, z2), Vector3(x2, fy - 40.0, z2))
						var hit2 := ss.intersect_ray(rq2)
						ln += "%4d" % (int(roundf(float((hit2.position as Vector3).y) - fy)) if hit2.has("position") else -99)
						x2 += st
					nrows.append(ln)
					z2 += st
				print("tops above y %.0f (columns: x + 2160):" % fy)
				print("\n".join(nrows))
				return
			print("slice x from %.0f step 2, y %.0f ('.' < y-8, '-' < y-4, 'o' < y, 'O' < y+6, '#' above):" % [x0, fy])
			print("\n".join(rows))
			return
		if str(a) == "--ep2_places":
			await _places_check(R)
			return
		if str(a).begins_with("--ep2_meshes="):
			# the drawn shapes round a place (bounds of every mesh within 30 m): what the colliders do not show
			for id in str(a).substr(13).split(","):
				var c: Vector3 = S.anchor(id)
				await R.place(c + Vector3(0, 0, 0.5))
				await t.frames(30)
				print("  meshes == ", id, " ", c)
				_meshes(R.P.get_tree().root, c, 30.0)
			return
		if str(a).begins_with("--ep2_probe="):
			for id in str(a).substr(12).split(","):
				var c: Vector3 = S.anchor(id)
				await R.place(c + Vector3(0, 0, 0.5))
				await t.frames(30)
				R.log_lines.append("== " + id)
				_probe(R, c, 9.0)
			for line in R.log_lines:
				print("  route: ", line)
			return
	if from != "":
		Q.debug_skip_to("mages", from)
		await t.frames(5)
		await R.place(S.target(S.current()) + Vector3(0.0, 0.0, 3.0))
		await t.frames(5)
	var watch := Stopwatch.new()
	watch.R = R
	t.root.add_child(watch)
	var rt = _web(R)
	var seen: Array = []
	var n := 0
	var m3_t := -1.0
	while R.quest() == "mages" and R.step() != M4_END and n < 160:
		n += 1
		var id: String = R.step()
		if seen.is_empty() or seen.back() != id:
			seen.append(id)
		var st = S.current()
		if st is Dictionary and str(st.get("hour", "")) != "":
			await rt._eclipse_over()
		if id.begins_with("c_e2_"):
			await route_step(R, id)
		else:
			await _web_step(R, rt, id, st)
		await rt._settle()
		if R.step() == id and R.stuck(id):
			break
		if (id in BOUNDARIES or id in M4_BOUNDARIES) and R.step() != id:
			await R.checkpoint(id)
		if m3_t < 0.0 and R.step() == M3_END:
			m3_t = watch.total
	watch.R = null
	if from != "":
		print("  [ep2_from %s] seen %s, now %s" % [from, seen, R.step()])
		for line in R.log_lines:
			print("  route: ", line)
		watch.queue_free()
		return
	for id in M3_STEPS:
		t.ok(seen.has(id), "M3 route played " + id)
	t.ok(seen.has(M3_END), "the route reaches the web's room after dinner (seen %s)" % [seen])
	for id in M4_STEPS:
		t.ok(seen.has(id), "M4 route played " + id)
	t.eq(R.step(), M4_END, "the route reaches the web's depart after the mock exam (seen %s)" % [seen])
	t.ok(R.checkpoints.size() >= BOUNDARIES.size() + M4_BOUNDARIES.size(), "a save point at each scene's boundary (%d)" % R.checkpoints.size())
	var L: Dictionary = S.story_state().get("ledger", {})
	t.ok(L.has("ep2_note") and L.has("ep2_toast") and L.has("ep2_dinner"), "the ledger holds the chapter's choices %s" % [L])
	for k in ["ep2_race", "ep2_handkerchief", "ep2_kids", "ep2_said", "ep2_coach", "ep2_bill", "ep2_cut", "ep2_coin", "ep2_open", "ep2_stones", "ep2_mock"]:
		t.ok(L.has(k), "M4 ledger: " + k)
	t.ok(sv.flag("c_e2_note_" + str(L.get("ep2_note", "a"))) and sv.flag("c_e2_clue_snubs") and sv.flag("c_e2_clue_roof"),
		"the journal's notes: the first page and two clues")
	var kit = S.layer.kit
	if kit and kit.get("board"):
		for b in ["e2_night", "e2_brooch"]:
			t.ok(kit.board.solved(b), "the thinking board %s is solved (%s)" % [b, kit.board.placed(b)])
	if kit and kit.get("time"):
		t.ok(int(kit.time.shown) >= 3, "the day cards (3, 4, 5) were shown (%d)" % int(kit.time.shown))
	await _places_check(R)
	var mode := "route mode" if R.fly else "test mode"
	for ms in [["M3 lake → dinner", M3_STEPS, m3_t], ["M4 room → depart", M4_STEPS, watch.total - m3_t]]:
		var rows: Array = []
		var scene_t := 0.0
		for id in ms[1]:
			var s := float(watch.by_step.get(id, 0.0))
			scene_t += s
			rows.append("%s %.0f" % [id, s])
		print("  [route timing, %s] %s %.0f game s (client steps %.0f): %s" % [mode, ms[0], ms[2], scene_t,
			", ".join(rows)])
	print("  [route timing, %s] lake → depart %.0f game s, teleports %d" % [mode, watch.total, R.teleports])
	for line in R.log_lines:
		print("  route: ", line)
	watch.queue_free()


## Every place of the chapter stands where she can reach it: under open sky on its floor (not inside a house at street
## level), or indoors on a floor with room to stand; the roof children's spot is in the air.
const INDOOR := ["c_e2_bell", "c_e2_table", "c_e2_myTable", "c_e2_tableOld", "c_e2_tableRivals", "c_e2_tableParent",
	"c_e2_noticeBoard", "c_e2_innLadder", "c_e2_kitchenKeeper", "c_e2_desk", "c_e2_window", "c_e2_guardSpot"]
## in the air: the lesson's course and awnings, the children's ledge, Saya's laps, the balconies she hovers at, the circle,
## the children's hover over the belfry ridge at the race's end
const AIRBORNE := ["c_e2_kids", "c_e2_belfry", "c_e2_gateIn", "c_e2_bend1", "c_e2_bend2", "c_e2_bend3", "c_e2_bend4", "c_e2_awning1",
	"c_e2_canyon1", "c_e2_canyon2", "c_e2_canyon3", "c_e2_canyon4", "c_e2_keepTop", "c_e2_roofW", "c_e2_roofSW",
	"c_e2_roofS", "c_e2_keepClimb", "c_e2_bellApproach", "c_e2_bellTurn", "c_e2_bellExit",
	"c_e2_gateOut", "c_e2_southApproach", "c_e2_lane1", "c_e2_lane2", "c_e2_lane3",
	"c_e2_awning2", "c_e2_kidsLedge", "c_e2_laps", "c_e2_backBalcony", "c_e2_scribe", "c_e2_laundry", "c_e2_terrace",
	"c_e2_circle"]
## where the guests sit (not places she stands)
const SEATS := ["c_e2_sayaSeat", "c_e2_scribeSeat", "c_e2_laundrySeat", "c_e2_guestSeat"]
const POLE := ["c_e2_flag"]


func _places_check(R) -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/ep2/places.json"))
	var ss: PhysicsDirectSpaceState3D = P.get_viewport().get_world_3d().direct_space_state
	for id in d:
		if not (d[id] is Dictionary) or id in AIRBORNE or id in POLE or id in SEATS or str(id).begins_with("c_e2_seat"):
			continue   # (the seats are where the guests sit, not places she goes)
		var p: Vector3 = S.anchor(id)
		await R.place(p + Vector3(0.0, 0.3, 1.2), false)
		await t.frames(36)   # the stage builds what stands near her
		var down := func(from: Vector3) -> float:
			var h := ss.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -80, 0)))
			return float((h.position as Vector3).y) if h.has("position") else -1.0e9
		var top := p + Vector3(0, 1.6 if id in INDOOR else 60.0, 0)
		# a slow runner streams the chunk's colliders in after she arrives: wait for them and a hit under the place
		# (bounded), then check strictly
		await _colliders_in(R, p, func(): return down.call(top) > -1.0e8)
		if id in INDOOR:
			var fl: float = down.call(top)
			t.ok(fl > p.y - 0.7 and fl < p.y + 1.0, "%s: a floor under it indoors (%.2f, the place at %.2f)" % [id, fl, p.y])
		else:
			var sky: float = down.call(top)
			t.ok(sky > p.y - 0.7 and sky < p.y + 2.5, "%s: open sky over it, on its floor (first hit %.2f, the place at %.2f)" % [id, sky, p.y])


## The world's collider chunks at `at` (and 16 m round it: a roof may belong to the next chunk's house) are in and
## `hit` holds (a slow runner streams colliders in seconds after she arrives), at most `sec` game s; false when it
## timed out (the caller's own check then reports what the ray found). Chunks without collider data never load a body.
static func _colliders_in(R, at: Vector3, hit: Callable, sec := 10.0) -> bool:
	var W = R.g.sys("world")
	var keys: Array[String] = []
	var cols = W.get("_cols") if W and W.has_method("chunk_key") else null
	if cols is Dictionary:
		for o: Vector2 in [Vector2.ZERO, Vector2(16, 16), Vector2(-16, 16), Vector2(16, -16), Vector2(-16, -16)]:
			var k: String = W.chunk_key(at.x + o.x, at.z + o.y)
			if not keys.has(k) and (cols as Dictionary).has(k):
				keys.append(k)
	var ready := func() -> bool:
		for k in keys:
			if not W.is_loaded("colliders", k):
				return false
		return hit.call()
	var ok: bool = await R.until(ready, sec)
	await R.f(2)
	return ok


## The web route's own handlers (tests/story/route_ep2.gd) for the web's steps between the lake and the room.
static func _web(R):
	var rt = RouteEp2.new()
	rt.R = R
	rt.g = R.g
	rt.S = R.S
	rt.Q = R.Q
	rt.P = R.P
	rt.inp = R.inp
	rt.I = R.g.sys("interact")
	return rt


func _web_step(R, rt, id: String, st) -> void:
	match id:
		"lake":
			await rt._lake()
		"wilds":
			await rt._post_road()
			var a: Vector3 = S.anchor("wilds")
			await R.go(Vector3(a.x + 40.0, S.ground(a.x + 40.0, a.z) + 27.0, a.z), {"air": true})
			await R.until(func(): return R.step() != id, 4.0)
		"gate":
			var a: Vector3 = S.anchor("gate")
			await R.go(Vector3(a.x, a.y + 3.8, a.z + 22.0), {"air": true})
			await R.go(Vector3(a.x, a.y + 3.3, a.z + 2.0), {"air": true, "r": 1.5})
			await R.until(func(): return R.step() != id, 4.0)
		"roofs":
			await rt._roofs()
		"collision":
			await rt._collision()
		"roofWindow":
			await rt._beat(id)
		"lodge":
			await rt._inn_in()
			await R.outfit(id)
			await R.talk(id)
		"search":
			await rt._search()
		"room", "return", "hat", "lastNight":
			await rt._inn_in()
			await R.talk(id)
			if id == "hat":
				await rt._hat()
		"course":
			await rt._course()
		"stopStart":
			await rt._stop_start()
		"letGo":
			await rt._let_go()
		"bottle":
			await rt._bottle()
		"residents":
			await rt._inn_out()
			await rt._residents()
		"clue":
			await rt._inn_out()
			await R.talk(id)
		_:
			if st is Dictionary and str(st.get("action", "")) != "":
				if id in ["teach", "depart", "jeweller", "grandInn", "inquire", "searchEnd"]:
					await rt._inn_out()
				await R.talk(id)


func _leave_quiet(W) -> void:
	Engine.time_scale = 1.0
	var inp = g.sys("input")
	if inp:
		inp.sim_release_all()
	var cam = g.sys("camera")
	if cam:
		cam.release()
	var ui = g.sys("ui")
	if ui:
		ui.fade(0.0, 0.0)
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = _old_dir
	sv.disabled = true
	sv.started = false
	g.mode = "play"
	if W and W.flooded != _was_flooded:
		W.set_flooded(_was_flooded)
	if P.on_broom:
		P.dismount_broom("ground")
	P.set_control(true)
	P.teleport(_home, true)
	if cam:
		cam.snap()
	await t.frames(3)


# ---- one c_e2_* step, real inputs (also called by tests/story/route_ep2.gd) --------------------------------------------------

static func route_step(R, id: String) -> void:
	var n0: int = R.log_lines.size()
	await _route_step(R, id)
	if R.step() == id and not await R.until(func(): return R.step() != id, 3.0):
		# left stuck: say why now (the story test does not print the route's log)
		_dump(R, id)
		for k in range(n0, R.log_lines.size()):
			print("  route: ", R.log_lines[k])


static func _route_step(R, id: String) -> void:
	var S = R.S
	var cur = S.current()
	if cur is Dictionary:
		await KitRoute._card(R, cur)   # a day's calendar card (K7): put it away (ep2 has no K1 kinds of its own)
	match id:
		"c_e2_campDusk":
			var c: Vector3 = S.anchor("c_e2_camp")
			await R.go(c + Vector3(0, 0, 3.0), {"walk": true, "r": 3.0})
			await R.until(func(): return R.step() != id, 6.0)
		"c_e2_campFire":
			await _camp_fire(R, id)
		"c_e2_campSupper":
			await _camp_supper(R, id)
		"c_e2_pool":
			var p: Vector3 = S.anchor("c_e2_pool")
			# through the gorge low, under the wind
			await R.go(Vector3(p.x + 8.0, S.ground(p.x + 8.0, p.z) + 5.0, p.z + 3.0), {"air": true, "r": 3.0})
			await _begin(R, id)
			await _drive(R, id)
		"c_e2_race":
			await _hatch(R, id)
			await _begin(R, id)
			await _drive(R, id)
		"c_e2_raceRun":
			await KitRoute.step(R, id)   # the kit's race (K4 leaders); the route keeps behind the leader, so it loses
		"c_e2_streetTile":
			await _tile(R, id)
		"c_e2_innHatch":
			await _begin(R, id)
			await R.f(60)      # three trays go by, then the glass wants a breath of wind
			await KitRoute._cast(R, "wind", S.anchor(id.replace("innHatch", "grandHatch")) + Vector3(0, 0.3, 0))
			await _drive(R, id)
		"c_e2_deskBell":
			await _web(R)._inn_in()
			await _begin(R, id)
			await _drive(R, id)
		"c_e2_mossPatch":
			await _moss(R, id)
		"c_e2_yard":
			await _yard(R, id)
		"c_e2_dinner":
			await _web(R)._inn_in()
			await _dinner(R, id)
		"c_e2_notice":
			await _web(R)._inn_in()
			await _begin(R, id)
			await _drive(R, id)
		"c_e2_lesson":
			await _lesson(R, id)
		"c_e2_dawnRoof":
			await _dawn(R, id)
		"c_e2_bill":
			await _day(R, "innDesk")
			await _begin(R, id)
			await _drive(R, id)
		"c_e2_tray1", "c_e2_tray2", "c_e2_tray3":
			await _tray(R, id)
		"c_e2_conjure":
			await _conjure(R, id)
		"c_e2_stones":
			await _stones(R, id)
		"c_e2_mock":
			await _mock(R, id)
		"c_e2_think", "c_e2_lastSlot", "c_e2_kidsChase":
			# the stage's opening (her room at night; the old witch's brooch; the children's dare), then the kit's own
			# step (a board, the chase behind K4 leaders) through the kit's driver
			# (the scene before may still be talking: wait for this step's own opening, not just any lines)
			var stg = X.stage()
			await _lines_until(R, func(): return (stg == null or stg.opened == id) and not S.dialogue.active and not S.busy, 40.0)
			await R.f(6)
			await KitRoute.step(R, id)
		_:
			await _begin(R, id)
			await _drive(R, id)


## ep2-04's hatch launch: up over the square past the roof window; it bangs open and the neighbour passes her (a bump
## on a held course, a dodge when she swerves: either way the beat plays once, then the children's dare).
static func _hatch(R, id: String) -> void:
	var S = R.S
	var stg = X.stage()
	var h: Vector3 = S.anchor("c_e2_hatch")
	# open air over the square, south-west of the window and 21 m from it (the gate's wall stands south of z -467)
	await R.go(Vector3(h.x - 6.5, 48.0, h.z + 7.5), {"air": true, "r": 2.0})
	var t0 := Time.get_ticks_msec()
	R.ok(await R.until(func(): return stg != null and stg.hatch_result != "", 6.0),
		"%s: the roof window bangs open and the neighbour passes her (%s)" % [id, stg.hatch_result if stg else "?"])
	R.log_lines.append("hatch: %s after %d ms (route timing), she at %s" % [stg.hatch_result if stg else "?",
		Time.get_ticks_msec() - t0, R.P.pos])
	# the window stands on the flat roof (its colliders are in by now), not down in the street below it
	var lid = stg._hatch_lid if stg else null
	if lid is Node3D and is_instance_valid(lid):
		var base: Vector3 = (lid as Node3D).get_parent().global_position
		await _colliders_in(R, base, func(): return S.ground(base.x, base.z, base.y + 4.0) > base.y - 4.0)
		var roof: float = S.ground(base.x, base.z, base.y + 4.0)
		var W = R.g.sys("world")
		var street: float = W.height_at(base.x, base.z) if W else 0.0
		R.ok(absf(base.y - roof) < 0.5 and base.y - street > 4.0,
			"%s: the roof window sits on the roof (base y %.2f, roof %.2f, street %.2f)" % [id, base.y, roof, street])
	else:
		R.ok(false, "%s: the roof window is built" % id)


## Go to the step's place and press interact (the beat starts; nothing read yet).
static func _begin(R, id: String) -> void:
	var S = R.S
	var I = R.g.sys("interact")
	await R.dismount()
	var p: Vector3 = S.target(S.current())
	var W = R.g.sys("world")
	var terrain: float = W.height_at(p.x, p.z) if W else p.y
	if R.fly and p.y - terrain > 3.0:
		await R.go(p + Vector3(0.0, 1.2, 1.6), {"air": true, "r": 1.5, "done": R._story_offered})
		await R.dismount()
		await R.f(20)
	elif p.y - _floor(R, p) > 2.5:
		# someone in the air (the roof children): she comes up on her broom (test mode: placed beside them)
		await R.mount()
		R.P.teleport(p + Vector3(0.0, 0.0, 1.6), false)
		if R.cam:
			R.cam.snap()
		await R.f(3)
	else:
		var off := Vector3(0.0, 0.0, 1.6)
		for o: Vector3 in [Vector3(0, 0, 1.6), Vector3(0, 0, -1.6), Vector3(1.6, 0, 0), Vector3(-1.6, 0, 0)]:
			var c: Vector3 = p + o
			c.y = R.S.ground(c.x, c.z, p.y + 2.0)
			if _open(R, c):
				off = o
				break
		await R.go(p + off, {"walk": true, "r": 1.2, "done": R._story_offered})
	var asked := func() -> bool: return I.current is Dictionary and int(I.current.get("priority", 0)) >= 0   # a tip of the journal's is no answer
	var offered: bool = await R.until(asked, 4.0)
	if not offered:
		await R.place(p + Vector3(0.6, 0.0, 0.6))
		offered = await R.until(asked, 2.0)
	R.ok(offered, "%s: interact offered at %s (she is at %s)" % [id, p, R.P.pos])
	R.inp.sim_tap("interact")
	await R.f(3)


## The floor under p (roofs too): a ray down from just above it.
static func _floor(R, p: Vector3) -> float:
	var vp = R.P.get_viewport() if R.P is Node else null
	var w3 = vp.get_world_3d() if vp else null
	if w3 == null:
		return p.y
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.5, 0), p + Vector3(0, -60, 0))
	var hit: Dictionary = w3.direct_space_state.intersect_ray(q)
	return float((hit.position as Vector3).y) if hit.has("position") else p.y - 60.0


## The scene's own fallback (a press spot on each piece after the thread kept missing): walk to each piece still left
## and press its spot `prompt`, as a player who gave up on the thread would.
static func _by_hand(R, id: String, prompt: String, left: Callable, max_s := 75.0) -> void:
	var I = R.g.sys("interact")
	var want: String = R.g.t("story.prompt." + prompt)
	var tt := 0.0
	while R.step() == id and tt < max_s and not R.S.dialogue.active:
		var rest: Array = left.call()
		if rest.is_empty():
			break
		var p: Vector3 = (rest[0] as Node3D).global_position
		var stand := p + Vector3(0.0, 0.0, 1.0)
		for o: Vector3 in [Vector3(0, 0, 1.0), Vector3(0, 0, -1.0), Vector3(1.0, 0, 0), Vector3(-1.0, 0, 0)]:
			var c: Vector3 = p + o
			c.y = R.S.ground(c.x, c.z, p.y + 1.5)
			if _open(R, c):
				stand = c
				break
		await _walk(R, stand, 0.5)
		await R.f(4)
		var c = I.current
		var pr = c.get("prompt") if c is Dictionary else null
		if str(pr.call() if pr is Callable else pr) == want:
			R.inp.sim_tap("interact")
		await R.wait(1.0)
		tt += 1.5


## Room to stand at p: nothing solid at the knees or the head, and the floor under her within a step.
static func _open(R, p: Vector3) -> bool:
	# a ball, not a point: a house is one closed mesh to the physics, and a point in its room counts as inside the wall
	var ss: PhysicsDirectSpaceState3D = R.P.get_viewport().get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	for h in [0.5, 1.5]:
		q.transform = Transform3D(Basis(), p + Vector3(0, h, 0))
		if ss.intersect_shape(q, 1).size() > 0:
			return false
	return absf(_floor(R, p + Vector3(0, 1.0, 0)) - p.y) < 1.2


## A map of what is solid around c (a debugging aid): # at knee height, + above the head only, . open.
static func _meshes(n: Node, c: Vector3, r: float) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).visible and (n as MeshInstance3D).mesh != null:
		var m := n as MeshInstance3D
		var bb: AABB = m.global_transform * m.get_aabb()
		if bb.grow(r).has_point(c) and bb.size.y > 3.0:
			print("    %s %s pos %s size %s" % [m.name, m.get_parent().name, bb.position, bb.size])
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
		var mm := n as MultiMeshInstance3D
		var src: Mesh = mm.multimesh.mesh
		if src:
			for i in mm.multimesh.instance_count:
				var bb: AABB = mm.global_transform * mm.multimesh.get_instance_transform(i) * src.get_aabb()
				if bb.grow(r).has_point(c) and bb.size.y > 3.0:
					print("    MM %s #%d pos %s size %s" % [mm.name, i, bb.position, bb.size])
	for ch in n.get_children():
		_meshes(ch, c, r)


static func _probe(R, c: Vector3, half: float) -> void:
	var w3 = R.P.get_viewport().get_world_3d()
	var ss: PhysicsDirectSpaceState3D = w3.direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	var rows: Array = []
	var z := -half
	while z <= half:
		var line := "%6.1f " % (c.z + z)
		var x := -half
		while x <= half:
			q.position = c + Vector3(x, 0.6, z)
			var lo := ss.intersect_point(q, 1).size() > 0
			q.position = c + Vector3(x, 2.4, z)
			var hi := ss.intersect_point(q, 1).size() > 0
			line += "#" if lo else ("+" if hi else ".")
			x += 0.5
		rows.append(line)
		z += 0.5
	R.log_lines.append("probe x from %.1f step 0.5:\n%s" % [c.x - half, "\n".join(rows)])
	# the tops: first hit down from high above, every metre
	var tops: Array = []
	z = -half
	while z <= half:
		var line := "%6.1f " % (c.z + z)
		var x := -half
		while x <= half:
			var rq := PhysicsRayQueryParameters3D.create(c + Vector3(x, 60, z), c + Vector3(x, -5, z))
			var hit := ss.intersect_ray(rq)
			line += " %5.1f" % (float((hit.position as Vector3).y) if hit.has("position") else -1.0)
			x += 1.0
		tops.append(line)
		z += 1.0
	R.log_lines.append("tops x from %.1f step 1:\n%s" % [c.x - half, "\n".join(tops)])


## Read lines (Space) until cond() holds (or max_s game s).
static func _lines_until(R, cond: Callable, max_s := 60.0) -> bool:
	var tt := 0.0
	var idle := 0.0
	while not cond.call() and tt < max_s and idle < R.patience:
		idle += 3.0 * R.ticker.dt
		if R.S.dialogue.active:
			R.ui.input.press("Space")
			idle = 0.0
		await R.f(3)
		tt += 3.0 * maxf(R.ticker.dt, 1.0 / 120.0)
	return cond.call()


## Read and press through a scene: lines are read, the scene's own E spots (priority 9+) are pressed, until the step
## moves on.
static func _drive(R, id: String, max_s := 90.0) -> void:
	var I = R.g.sys("interact")
	var tt := 0.0
	var idle := 0.0
	while R.step() == id and tt < max_s and idle < R.patience:
		idle += 3.0 * R.ticker.dt
		if R.S.dialogue.active:
			R.ui.input.press("Space")
			idle = 0.0
		elif I.current is Dictionary and int(I.current.get("priority", 0)) >= 9:
			R.inp.sim_tap("interact")
			idle = 0.0
		await R.f(3)
		tt += 3.0 * maxf(R.ticker.dt, 1.0 / 120.0)
	R.ok(R.step() != id, "%s: the scene played and the step moved on (now %s)" % [id, R.step()])



## On foot to p within a scene (the scene holds the story busy, so the route's autopilot would hand over at once):
## test mode places her, route mode walks with the stick toward it.
static func _walk(R, p: Vector3, r := 0.8, max_s := 25.0) -> void:
	var P = R.P
	if not R.fly:
		if P.on_broom:
			await R.dismount()
		P.teleport(p, true)
		if R.cam:
			R.cam.snap()
		await R.f(3)
		return
	await R.dismount()
	var tt := 0.0
	while tt < max_s:
		var d := Vector2(p.x - P.pos.x, p.z - P.pos.z)
		if d.length() < r:
			break
		if R.cam:
			R.cam.yaw = atan2(d.x, d.y) + PI
		R.inp.sim_move(0.0, 1.0)
		await R.t.process_frame
		tt += R.ticker.dt
	R.inp.sim_move(0.0, 0.0)
	await R.f(2)
	if Vector2(p.x - P.pos.x, p.z - P.pos.z).length() > r * 2.5:
		await R.place(p)


## On the broom along points (route mode: flown with the stick, climb and descend; test mode: placed at the last).
static func _fly(R, pts: Array, r := 3.0, max_s := 90.0) -> void:
	var P = R.P
	var inp = R.inp
	await R.mount()
	if not R.fly:
		P.teleport(pts.back(), false)
		if R.cam:
			R.cam.snap()
		await R.f(3)
		return
	var tt := 0.0
	for k in pts.size():
		var p: Vector3 = pts[k]
		var last: bool = k == pts.size() - 1
		while tt < max_s:
			var d := Vector2(p.x - P.pos.x, p.z - P.pos.z)
			if d.length() < (r if last else 6.0) and absf(P.pos.y - p.y) < 3.0:
				break
			var yaw := atan2(d.x, d.y)
			if R.cam:
				R.cam.yaw = yaw + PI
				R.cam.pitch = -0.2
			if P.broom:
				P.broom.heading = yaw
				P.broom.course = yaw
			inp.sim_up("jump")
			inp.sim_up("descend")
			if P.pos.y < p.y - 1.5:
				inp.sim_down("jump")
			elif P.pos.y > p.y + 1.5:
				inp.sim_down("descend")
			var sp: float = absf(float(P.broom.speed)) if P.broom else 0.0
			var fwd := 1.0
			if last and d.length() < r + sp * sp / 11.0 + 1.0:
				fwd = 0.0 if sp > 2.5 else 1.0
			inp.sim_move(0.0, fwd)
			await R.t.process_frame
			tt += R.ticker.dt
	inp.sim_move(0.0, 0.0)
	inp.sim_up("jump")
	inp.sim_up("descend")
	await R.f(2)


## Her element: Digit1 … (Book.ELEMENT_ORDER: fire, water, ice, wind …).
static func _element(R, el: String) -> void:
	var sp = R.g.sys("spells")
	var keys := {"fire": "el1", "water": "el2", "ice": "el3", "wind": "el4"}
	if sp and str(sp.get("selected")) != el:
		R.inp.sim_tap(keys[el])
		await R.f(3)


## The thread and 溯光 put away (so attack / cast are hers again).
static func _hands_free(R) -> void:
	var craft = R.g.sys("craft")
	if craft and craft.mode != "off":
		R.inp.sim_tap("thread")
		await R.f(3)
	if craft and craft.rewind and craft.rewind.mode != "off":
		R.inp.sim_tap("rewind")
		await R.f(3)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Catch `part` with the star thread from where she stands, carry it over `to` and let it go there.
static func _thread_to(R, part, to: Vector3) -> void:
	var craft = R.g.sys("craft")
	if part == null or not is_instance_valid(part) or craft == null:
		return
	# stand where the part and the drop point are the same distance off (the thread keeps its length)
	var a: Vector3 = part.global_position
	var mid := (a + to) * 0.5
	var ab := Vector3(to.x - a.x, 0, to.z - a.z)
	var side := Vector3(-ab.z, 0, ab.x).normalized()
	var stand := mid + side * 3.0
	for k in [3.0, -3.0, 4.5, -4.5, 2.2, -2.2]:
		var c: Vector3 = mid + side * float(k)
		c.y = R.S.ground(c.x, c.z, c.y + 3.0)
		if _open(R, c):
			stand = c
			break
	await _walk(R, stand, 0.8)
	if not is_instance_valid(part):
		R.log_lines.append("thread: the part went while she walked over (was at %s)" % a)
		return
	var trace: Array = [craft.mode]
	if craft.mode == "off":
		R.inp.sim_tap("thread")
		await R.f(3)
	trace.append(craft.mode)
	if not is_instance_valid(part):
		return
	await R.aim_at(part.global_position)
	await R.f(4)
	trace.append(craft.mode)
	trace.append(craft.aimed != null)
	for k in 3:   # a press can land on a frame the thread does not read; press again, as a player would
		if craft.mode == "hold":
			break
		if not is_instance_valid(part):
			R.log_lines.append("thread: the part went before the grab")
			return
		if craft.mode == "off":
			R.inp.sim_tap("thread")
			await R.f(3)
			if not is_instance_valid(part):
				return
			await R.aim_at(part.global_position)
			await R.f(3)
		if craft.mode != "aim":
			continue   # attack with the thread put away is a bolt, and a bolt breaks a branch
		R.inp.sim_tap("attack")
		await R.f(6)
	trace.append(craft.mode)
	if craft.mode != "hold":
		R.log_lines.append("thread: no grab (mode %s, rewind %s, aimed %s, knows %s, control %s, state %s, broom %s, G %s) at %s, part %s" % [
			craft.mode, craft.rewind.mode if craft.rewind else "-", craft.get("aimed"), craft.knows("thread"), R.P.control,
			R.P.state, R.P.on_broom, R.g.mode, R.P.pos, part.global_position if is_instance_valid(part) else "gone"])
		return
	await R.aim_at(to + Vector3(0, 0.6, 0))
	await R.wait(1.2)
	for k in 3:
		R.inp.sim_tap("attack")
		await R.f(6)
		if craft.mode != "hold":
			break
	trace.append(craft.mode)
	if trace.has(false) or trace.back() == "hold":
		R.log_lines.append("thread trace %s" % [trace])
	await R.wait(1.4)
	if R.cam:
		R.cam.release()


## 溯光 at `at` from where she stands (on foot).
static func _rewind_at(R, at: Vector3) -> void:
	var craft = R.g.sys("craft")
	await R.dismount()
	if craft and craft.mode != "off":
		R.inp.sim_tap("thread")
		await R.wait(0.05)
	if craft and craft.rewind and craft.rewind.mode == "off":
		R.inp.sim_tap("rewind")
		await R.wait(0.05)
	await R.aim_at(at)
	await R.wait(0.3)
	R.inp.sim_tap("attack")
	await R.wait(2.4)
	if craft and craft.rewind and craft.rewind.mode != "off":
		R.inp.sim_tap("rewind")
		await R.wait(0.05)
	if R.cam:
		R.cam.release()


# ---- ep2-01 -------------------------------------------------------------------------------------------------------------------

static func _camp_fire(R, id: String) -> void:
	var S = R.S
	var craft = R.g.sys("craft")
	var ring: Vector3 = S.anchor("c_e2_fireRing")
	await _begin(R, id)
	var broke := func(e):
		if e is Dictionary:
			R.log_lines.append("campFire: a %s broke at %s by %s (she at %s)" % [e.get("type"), e.get("pos"), e.get("by"), R.P.pos])
	R.g.on("prop:broken", broke)
	var branches := func() -> Array:
		var out: Array = []
		if craft:
			for p in craft.parts_near(ring, 14.0):
				if p is Object and str(p.get("type")) == "log_short":
					out.append(p)
		return out
	# a branch that breaks lies where it was again within two seconds: always wait for all three
	var three := func(): return S.dialogue.active or branches.call().size() >= 3
	await _lines_until(R, func(): return not S.dialogue.active and branches.call().size() >= 3)
	for k in 4:
		await R.until(three, 4.0)
		for p in branches.call():
			if is_instance_valid(p) and _flat(p.global_position, ring) > 1.45:
				await _thread_to(R, p, ring)
		await R.f(10)
		if S.dialogue.active:
			break
	await _hands_free(R)
	await R.until(three, 4.0)
	var out_ring := func() -> Array:
		var o: Array = []
		for p in branches.call():
			if _flat(p.global_position, ring) > 1.45:
				o.append(p)
		return o
	if not S.dialogue.active and not out_ring.call().is_empty():
		R.log_lines.append("campFire: %d branches still out after the thread; by hand" % out_ring.call().size())
		await _by_hand(R, id, "c_e2_branch", out_ring)
	# the small fire on the stack
	await _lines_until(R, func(): return not S.dialogue.active and R.step() == id, 20.0)
	await _element(R, "fire")
	var from := ring + Vector3(0, 0, 5.0)
	from.y = S.ground(from.x, from.z, from.y + 3.0)
	for k in 6:
		if R.step() != id or S.dialogue.active:
			break
		await _walk(R, from, 0.8)
		await R.aim_at(ring + Vector3(0, 0.2, 0))
		R.inp.sim_tap("cast")
		await R.wait(1.6)
	if R.cam:
		R.cam.release()
	R.g.off("prop:broken", broke)
	await _drive(R, id)


static func _camp_supper(R, id: String) -> void:
	var S = R.S
	var I = R.g.sys("interact")
	var ring: Vector3 = S.anchor("c_e2_fireRing")
	await _begin(R, id)
	var toasting := func() -> bool:
		var c = I.current
		if not (c is Dictionary):
			return false
		var pr = c.get("prompt")
		return str(pr.call() if pr is Callable else pr) == R.g.t("story.prompt.c_e2_toastDone")
	await _lines_until(R, func(): return not S.dialogue.active and toasting.call(), 30.0)
	# bread at the edge of the heat: she stands 2.85 m off, facing the fire (its tip ~1.45 m from the middle)
	var stand := ring + Vector3(0, 0, 2.85)
	stand.y = S.ground(stand.x, stand.z, stand.y + 3.0)
	await _walk(R, stand, 0.4)
	R.P.yaw = atan2(ring.x - R.P.pos.x, ring.z - R.P.pos.z)
	await R.wait(4.6)
	R.inp.sim_tap("interact")
	await R.f(3)
	await _drive(R, id)


# ---- ep2-05 -------------------------------------------------------------------------------------------------------------------

static func _site_armed(R, site: String) -> bool:
	var craft = R.g.sys("craft")
	if craft == null or craft.rewind == null:
		return true
	for s in craft.rewind.sites:
		if s is Dictionary and str(s.get("site", "")) == site:
			return true
	return false


static func _tile(R, id: String) -> void:
	var S = R.S
	await _begin(R, id)
	await _lines_until(R, func(): return not S.dialogue.active and _site_armed(R, "c_e2_tile"), 40.0)
	var at: Vector3 = S.anchor("c_e2_tileShards")
	at.y = S.ground(at.x, at.z, at.y + 2.0)
	# down into the street beside the shards, then 溯光 on them
	var stand := at + Vector3(0, 0, 5.0)
	stand.y = S.ground(stand.x, stand.z, at.y + 2.0)
	if R.fly:
		await _fly(R, [Vector3(stand.x, stand.y + 2.0, stand.z)], 1.5)
		await R.dismount()
	await _walk(R, stand, 0.8)
	var seen := func(e): R.log_lines.append("tile: rewind at %s (site %s), she at %s, armed %s" % [e.get("pos"), at, R.P.pos, _site_armed(R, "c_e2_tile")])
	var back := func(e): R.log_lines.append("tile: restored %s" % [e.get("rec")])
	R.g.on("craft:rewind", seen)
	R.g.on("craft:restored", back)
	R.log_lines.append("tile: armed %s, dlg %s, she at %s" % [_site_armed(R, "c_e2_tile"), S.dialogue.active, R.P.pos])
	for k in 7:
		if not _site_armed(R, "c_e2_tile") or R.step() != id or S.dialogue.active:
			break
		await _rewind_at(R, at)
	R.g.off("craft:rewind", seen)
	R.g.off("craft:restored", back)
	await _drive(R, id)


# ---- ep2-08 -------------------------------------------------------------------------------------------------------------------

static func _moss(R, id: String) -> void:
	var S = R.S
	await _begin(R, id)
	await _lines_until(R, func(): return not S.dialogue.active and _site_armed(R, "c_e2_moss"), 40.0)
	var at: Vector3 = S.anchor("c_e2_crashSite")
	var seen := func(e): R.log_lines.append("moss: rewind at %s (site %s), she at %s" % [e.get("pos"), at, R.P.pos])
	var back := func(e): R.log_lines.append("moss: restored %s" % [e.get("rec")])
	R.g.on("craft:rewind", seen)
	R.g.on("craft:restored", back)
	for k in 7:
		if not _site_armed(R, "c_e2_moss") or R.step() != id or S.dialogue.active:
			break
		await _rewind_at(R, at)
	R.g.off("craft:rewind", seen)
	R.g.off("craft:restored", back)
	await _drive(R, id)


static func _yard(R, id: String) -> void:
	var S = R.S
	var craft = R.g.sys("craft")
	var I = R.g.sys("interact")
	var c0: Vector3 = S.anchor("c_e2_crates")
	if "--ep2_probe" in OS.get_cmdline_user_args():
		_probe(R, c0, 7.0)
	await _begin(R, id)
	var crates := func() -> Array:
		var out: Array = []
		if craft:
			for p in craft.parts_near(c0, 4.0):
				if p is Object and str(p.get("type")) == "crate_apples":
					out.append(p)
		return out
	await _lines_until(R, func(): return not S.dialogue.active and crates.call().size() >= 4, 30.0)
	# each crate out of the corner with the thread (the top one first)
	var order: Array = crates.call()
	R.log_lines.append("yard: %d crates, dlg %s, she at %s" % [order.size(), S.dialogue.active, R.P.pos])
	order.sort_custom(func(a, b): return a.global_position.y > b.global_position.y)
	var k := 0
	for p in order:
		if not is_instance_valid(p):
			continue
		var to := c0 + Vector3(-3.0, 0.0, -1.0 - k * 1.3)
		to.y = S.ground(to.x, to.z, to.y + 2.0)
		await _thread_to(R, p, to)
		k += 1
		if S.dialogue.active:
			break
	await _hands_free(R)
	var home := func() -> Array:
		var o: Array = []
		for p in crates.call():
			if _flat(p.global_position, c0) < 1.6:
				o.append(p)
		return o
	if not S.dialogue.active and not home.call().is_empty():
		R.log_lines.append("yard: %d crates still in the corner after the thread; by hand" % home.call().size())
		await _by_hand(R, id, "c_e2_shove", home)
	var where: Array = []
	for p in order:
		where.append(str(p.global_position.snapped(Vector3.ONE * 0.1)) if is_instance_valid(p) else "gone")
	R.log_lines.append("yard: crates now %s (corner %s), dlg %s" % [where, c0, S.dialogue.active])
	# the cat: lines, then up to the eave where it sits (the broom), press at the cat
	var at_cat := func() -> bool:
		var c = I.current
		if not (c is Dictionary):
			return false
		var pr = c.get("prompt")
		return str(pr.call() if pr is Callable else pr) == R.g.t("story.prompt.c_e2_cat")
	await _lines_until(R, func(): return not S.dialogue.active and R.step() == id, 30.0)
	await R.wait(3.0)
	var top := Vector3(-2177.6, 38.12, -486.4)
	await _fly(R, [top + Vector3(-5.0, 1.5, 0.0), top + Vector3(-1.4, 0.9, 0.0)], 1.2)
	await R.until(func(): return at_cat.call(), 4.0)
	R.log_lines.append("yard: up at %s, at cat %s, current %s" % [R.P.pos, at_cat.call(), I.current.get("prompt").call() if I.current is Dictionary and I.current.get("prompt") is Callable else I.current])
	await _drive(R, id)


# ---- ep2-09 -------------------------------------------------------------------------------------------------------------------

static func _dinner(R, id: String) -> void:
	var S = R.S
	await _begin(R, id)
	# she sits for her order and gets up behind a blink of the picture: only then can she go round the tables
	var sat := [false]
	await _lines_until(R, func():
		var up: bool = R.P.talk_mark() == R.P.pos
		sat[0] = sat[0] or not up
		return sat[0] and up and R.P.control and not S.dialogue.active, 30.0)
	R.ok(sat[0] and R.P.talk_mark() == R.P.pos, "she sat for her order and has got up again")
	var lens = R.g.sys("camera")
	R.ok(not lens.dialogue_blocked(X.TABLE_VIEW.aim, X.TABLE_VIEW.eye), "the narrator's view of her table is free (%s)" %
		lens.dialogue_eye(X.TABLE_VIEW.aim, X.TABLE_VIEW.eye))
	for a in ["c_e2_tableOld", "c_e2_tableRivals", "c_e2_tableParent"]:
		var p: Vector3 = S.anchor(a)
		var stand := p + Vector3(0.0, 0.0, 1.5)
		if a == "c_e2_tableParent":
			stand = p + Vector3(-1.4, 0, 0)
		await _walk(R, stand, 0.5)
		await R.f(4)
		R.inp.sim_tap("interact")
		await R.f(3)
		await _lines_until(R, func(): return not S.dialogue.active, 30.0)
	await _drive(R, id)


# ---- M4 drivers ---------------------------------------------------------------------------------------------------------

## A step that opens a new day somewhere else (ep2_stage CUTS): wait for the cut to put her there.
static func _day(R, at: String) -> void:
	var a: Vector3 = R.S.anchor(at)
	await _lines_until(R, func(): return _flat(R.P.pos, a) < 6.0, 30.0)
	R.ok(_flat(R.P.pos, a) < 6.0, "%s: the new day starts at %s (she is at %s)" % [R.step(), at, R.P.pos])
	await R.f(10)


## The talk opens, then read it out (the scene's play part follows).
static func _talk_out(R, max_s := 40.0) -> void:
	await R.until(func(): return R.S.dialogue.active, 3.0)
	await _lines_until(R, func(): return not R.S.dialogue.active, max_s)
	await R.f(4)


## The points alone used to be clear while the line connecting them cut the battlements.
## On the loaded flight corridor, sweep the centre line and both sides of the hoop.
static func _clear_path(R, a: Vector3, b: Vector3) -> void:
	var side := Vector3(a.z - b.z, 0, b.x - a.x).normalized()
	for offset in [-4.0, 0.0, 4.0]:
		var margin := INF
		for k in 51:
			var p := a.lerp(b, k / 50.0) + side * float(offset)
			margin = minf(margin, p.y - R.P.ground_y_at(p.x, p.z, 190.0))
		R.ok(margin >= 8.0, "lesson clearance %s to %s, margin %.1f" % [a, b, margin])


## ep2-10: lead Saya round the course three times (the scene's own lap points), the last lap up to the keep's top;
## back down on the field.
static func _lesson(R, id: String) -> void:
	var S = R.S
	await _begin(R, id)
	await _talk_out(R)
	var gate: Vector3 = S.anchor("c_e2_gateIn")
	var field: Vector3 = S.anchor("c_e2_lessonEnd")
	var turn: Vector3 = field + Vector3(0, Lesson.TURN_H, 0)
	# A clear endpoint alone does not prove the low approach misses the gate pier.
	var previous := turn
	for name in Lesson.BENDS:
		var target: Vector3 = S.anchor(name)
		var side := Vector3(previous.z - target.z, 0, target.x - previous.x).normalized()
		for offset in [-1.5, 0.0, 1.5]:
			var delta := side * float(offset) + Vector3.UP * 0.75
			R.ok(R.P.ray(previous + delta, target + delta, true).is_empty(), "lesson street into %s clear at %.1f" % [name, offset])
		previous = target
	var bend2: Vector3 = S.anchor("c_e2_bend2")
	var bend3: Vector3 = S.anchor("c_e2_bend3")
	R.eq(Lesson._street_hint(bend2 + Vector3.RIGHT * 6, bend2, bend3), "lesson.slideLeft", "outside wall back to street")
	R.eq(Lesson._street_hint(bend2 + Vector3.LEFT * 6, bend2, bend3), "lesson.slideRight", "inside wall back to street")
	for bad in [null, {}, {"lap": 1, "next": -1}, {"lap": 1, "next": 90}, {"lap": 1.5, "next": 0}, {"lap": 3, "next": 0}]:
		R.ok(Lesson.checkpoint({"sayaFlight": bad}).is_empty(), "reject invalid flight progress")
	var pts: Array = [Vector3(gate.x, gate.y, gate.z + 26.0)]
	for lap in Lesson.LAPS.size():
		pts.append_array(Lesson._lap(S, lap, turn, field))
	pts[-1] = field + Vector3(0, 0.4, 0)
	var C = R.g.sys("cast")
	for p in pts:
		if R.step() != id or S.dialogue.active:
			break
		if p == S.anchor("c_e2_lane1"):
			# The climb must be legible as soon as bend four is behind the rider.
			R.eq(R.Q.targets("mages"), [p], "the next high hoop owns the compass before the climb")
			R.eq(S.layer.module_objective(id), X.text("lesson.climb"), "cue the climb before the high hoop is reached")
			R.eq(Lesson.checkpoint(S.vars()), {"lap": 1, "next": Lesson.BENDS.size()}, "save the unflown high hoop")
			R.ok(Bookmark.page().main.contains(X.text("lesson.climb")), "the bookmark tells the rider to climb")
		if p == S.anchor("c_e2_lane3"):
			_clear_path(R, S.anchor("c_e2_lane2"), p)
		if p == S.anchor("c_e2_bellTurn"):
			var approach: Vector3 = S.anchor("c_e2_bellApproach")
			var exit: Vector3 = S.anchor("c_e2_bellExit")
			_clear_path(R, approach, p)
			_clear_path(R, p, exit)
			_clear_path(R, exit, approach)
		if p == turn:
			var cp := Lesson.checkpoint(S.vars())
			R.ok(not cp.is_empty(), "the practice field has an unflown checkpoint")
			if not R.fly and int(cp.get("lap", -1)) == 1:
				# Pass too high on the second return. Neither the start nor a reload counts as lap three.
				await _fly(R, [turn + Vector3.UP * 18.0])
				R.eq(Lesson.checkpoint(S.vars()), cp, "a missed turn stays pending")
				await R.checkpoint("saya_turn")
				await R.f(6)
				R.ok(S.busy and not S.dialogue.active, "resume in flight without repeating the opening conversation")
			R.eq(R.Q.targets("mages"), [turn], "the compass points to the field hoop instead of Saya")
			var page := Bookmark.page()
			R.ok(page.main.contains(S.layer.module_objective(id)) and page.main_at == turn, "the bookmark and locator agree on the missed ring")
			var hud = R.ui.screens.hud
			hud.rest.tr = 20.0
			await R.f(36)
			R.ok(hud.tr_obj.visible and hud.tr_obj.modulate.a > 0.9, "a missed turn keeps its direction after the idle delay")
			var visible := false
			for node in X.root().get_children():
				if node is MeshInstance3D and node.mesh is TorusMesh and node.is_visible_in_tree() and node.global_position.is_equal_approx(turn):
					visible = true
			R.ok(visible, "each returning lap has a visible hoop")
		await _fly(R, [p], 3.0)
		await R.f(6)
	# Saya catches up (her line a few seconds behind)
	await _lines_until(R, func(): return S.dialogue.active or R.step() != id, 20.0)
	R.log_lines.append("lesson: end dlg %s busy %s she %s Saya %s" % [S.dialogue.active, S.busy, R.P.pos, C.pos_of("saya") if C else null])
	await R.dismount()
	await _drive(R, id)


## ep2-11: up on the roof at dawn, watch Saya fly her laps until she goes in.
static func _dawn(R, id: String) -> void:
	var S = R.S
	var C = R.g.sys("cast")
	await _day(R, "innRoom")
	await _begin(R, id)
	await _talk_out(R)
	# on the broom after the figure: keep 15–25 m off its line, a little above, and watch it
	var tt := 0.0
	var looked := 0
	var close := 0
	while R.step() == id and not S.dialogue.active and tt < 70.0:
		var sp = C.pos_of("saya") if C else null
		if sp is Vector3:
			var d: float = R.P.pos.distance_to(sp)
			if d < 12.0:
				close += 1
			if d > 25.0 or d < 12.0:
				await _fly(R, [Vector3(sp.x + 11.0, sp.y + 7.0, sp.z + 11.0)], 4.0, 8.0)
			await R.aim_at(sp + Vector3(0, 0.6, 0))
			looked += 1
		await R.f(4)
		tt += 6.0 * maxf(R.ticker.dt, 1.0 / 120.0)
	R.log_lines.append("dawn: watched %d frames, %d too close" % [looked, close])
	if R.cam:
		R.cam.release()
	R.ok(looked > 0, "dawnRoof: Saya flies her laps where she can watch")
	await _drive(R, id)


## ep2-13: a tray from the kitchen hatch to its balcony on the broom (and the last one back to the hatch).
const TRAY_TO := {"c_e2_tray1": "c_e2_scribe", "c_e2_tray2": "c_e2_laundry", "c_e2_tray3": "c_e2_terrace"}

static func _tray(R, id: String) -> void:
	var S = R.S
	var I = R.g.sys("interact")
	await _begin(R, id)
	await R.f(10)
	var to: Vector3 = S.anchor(TRAY_TO[id])
	var kh: Vector3 = S.anchor("c_e2_kitchen")
	# up out of the street first, then over to the balcony
	await _fly(R, [Vector3(kh.x - 6.0, to.y + 4.0, kh.z), Vector3(to.x, to.y + 3.0, to.z + 4.0), to + Vector3(0, 0.4, 0)], 2.0)
	var offered: bool = await R.until(func(): return I.current is Dictionary and int(I.current.get("priority", 0)) >= 9, 5.0)
	R.ok(offered, "%s: the delivery is offered at the balcony (she is at %s)" % [id, R.P.pos])
	R.inp.sim_tap("interact")
	await R.f(3)
	await _talk_out(R)
	if id == "c_e2_tray3" and R.step() == id:
		await _fly(R, [Vector3(to.x, to.y + 3.0, to.z), Vector3(kh.x - 6.0, kh.y + 8.0, kh.z), kh + Vector3(-1.2, 0.4, 0)], 2.0)
		offered = await R.until(func(): return I.current is Dictionary and int(I.current.get("priority", 0)) >= 9, 5.0)
		R.ok(offered, "tray3: the empty tray goes back at the hatch")
		R.inp.sim_tap("interact")
		await R.f(3)
	await R.dismount()
	await _drive(R, id)


## ep2-16: her spell into the circle Saya drew.
static func _conjure(R, id: String) -> void:
	var S = R.S
	await _begin(R, id)
	await _talk_out(R)
	await _hands_free(R)
	await _element(R, "wind")
	var at: Vector3 = S.anchor("c_e2_circle")
	var sp = R.g.sys("spells")
	for k in 6:
		if R.step() != id or S.dialogue.active:
			break
		await R.aim_at(at)
		R.inp.sim_tap("cast")
		await R.wait(1.2)
		if sp:
			await R.until(func(): return sp.cooldown("wind", "small") <= 0.0, 2.0)
	if R.cam:
		R.cam.release()
	await _drive(R, id)


## ep2-17: fire on the middle stone, then water on it while hot: the glass one cracks.
static func _stones(R, id: String) -> void:
	var S = R.S
	await _begin(R, id)
	await R.f(6)
	await _hands_free(R)
	var at: Vector3 = S.anchor("c_e2_stoneTray") + Vector3(0, 1.07, 0)
	var stand := at + Vector3(0, -1.07, 1.8)
	stand.y = S.ground(stand.x, stand.z, at.y + 1.0)
	await _walk(R, stand, 0.6)
	# heat one with fire, then dip it in the bowl (the step's second way to cold water; its spot shows while a stone is
	# hot and outranks the counter)
	await _element(R, "fire")
	await R.aim_at(at)
	R.inp.sim_tap("cast")
	await R.wait(1.2)
	var I = R.g.sys("interact")
	var bowl := ""
	if await R.until(func(): return I.current != null, 3.0):
		var pr = I.current.get("prompt", "")
		bowl = str(pr.call() if pr is Callable else pr)
		R.inp.sim_tap("interact")
		await R.wait(2.5)
	R.ok(bowl == G.t("story.prompt.c_e2_bowl"), "%s: a heated stone offers the bowl (%s)" % [id, bowl])
	R.log_lines.append("stones: after the bowl, step %s, dialogue %s" % [R.step(), S.dialogue.active])
	for k in 8:
		if R.step() != id or S.dialogue.active:
			break
		var el: String = "fire" if k % 2 == 0 else "water"
		await _element(R, el)
		await R.aim_at(at)
		R.inp.sim_tap("cast")
		await R.wait(1.0)
		var sp = R.g.sys("spells")
		if sp:
			await R.until(func(): return sp.cooldown(el, "small") <= 0.0, 2.0)
	if R.cam:
		R.cam.release()
	await _drive(R, id)


## ep2-18: up over the field, blow the riders off with wind, keep moving between casts.
static func _mock(R, id: String) -> void:
	var S = R.S
	var C = R.g.sys("cast")
	var sp = R.g.sys("spells")
	var P = R.P
	await _begin(R, id)
	await R.f(6)
	await _hands_free(R)
	await _element(R, "wind")
	var c: Vector3 = S.anchor("c_e2_mockSky")
	var tt := 0.0
	var casts := 0
	var k := 0
	while R.step() == id and not S.dialogue.active and tt < 260.0:
		if not P.on_broom:
			await R.mount()
		# a new spot each cast (their gusts fly where she was)
		k += 1
		var a := k * 2.4
		var spot := c + Vector3(cos(a) * 9.0, 16.0 + 3.0 * sin(k * 1.3), sin(a) * 9.0)
		if R.fly:
			await _fly(R, [spot], 3.0, 4.0)
		else:
			P.teleport(spot, false)
			await R.f(2)
		# the nearest rider still up
		var best = null
		var bd := 1.0e9
		for rid in ["e2KidA", "e2KidB", "e2KidC", "saya"]:
			var rp = C.pos_of(rid) if C else null
			if rp is Vector3 and (rp as Vector3).y > c.y + 7.0:
				var d: float = P.pos.distance_to(rp)
				if d < bd:
					bd = d
					best = rp
		if best is Vector3 and bd < 38.0:
			await R.aim_at(best)
			R.inp.sim_tap("cast")
			casts += 1
		await R.wait(0.7)
		tt += 0.7
		if sp:
			await R.until(func(): return sp.cooldown("wind", "small") <= 0.0, 1.5)
	if R.cam:
		R.cam.release()
	var L: Dictionary = S.story_state().get("ledger", {})
	R.log_lines.append("mock: %d casts, %.0f s, ledger ep2_mock %s" % [casts, tt, L.get("ep2_mock", "?")])
	await _drive(R, id)
	R.ok(str(S.story_state().get("ledger", {}).get("ep2_mock", "")) in ["won", "lost"], "mock: it ends won or lost")


## What a stuck step looks like (a debugging aid printed with the route's log).
static func _dump(R, id: String) -> void:
	var I = R.g.sys("interact")
	var craft = R.g.sys("craft")
	var cur = I.current if I else null
	var pr = cur.get("prompt") if cur is Dictionary else null
	var dl = R.S.dialogue
	var sites: Array = []
	if craft and craft.rewind:
		for s in craft.rewind.sites:
			if s is Dictionary:
				sites.append(str(s.get("site", "")))
	R.log_lines.append("STUCK %s: dlg %s (%s) busy %s mode %s she %s broom %s interact %s sites %s" % [id, dl.active,
		dl.cur.get("id") if dl.active and dl.cur is Dictionary else "", R.S.busy, R.g.mode, R.P.pos, R.P.on_broom,
		str(pr.call() if pr is Callable else pr), sites])
