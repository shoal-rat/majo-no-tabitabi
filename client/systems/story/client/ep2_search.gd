extends RefCounted
## ep2-08 · 月下屋顶 — the night search, Saya above and Elaina below (docs/story/scripts/ep2-08.md).
##   c_e2_mossPatch  on the crash roof she turns the afternoon back with 溯光: faint lines show where the tiles slid, all
##                   over the eave; beside the spot where they fell, a fingernail of moss pressed clean (journal note
##                   c_e2_clue_roof, a clue card for ep2-14)
##   c_e2_drain      Saya takes the eave's gutter above, she the drainpipe's mouth in the yard below: wet leaves, a lost
##                   button, an old slipper up top; it did not go down with the water either
##   c_e2_yard       in the yard below, apple crates moved aside with the star thread; a black cat bolts with something
##                   shiny, up the drainpipe; it drops it on the tiles: a bottle cap. Then the web's search.

const X = preload("res://systems/story/client/ep2_lib.gd")

const SITE := "c_e2_moss"
## the crash roof's drainpipe (west wall; the stage builds it with its puddle) and where the cat sits at its top
const PIPE := Vector3(-2178.45, 30.0, -486.4)       # on the north house's west wall, up to its eave
const CAT_TOP := Vector3(-2177.6, 38.12, -486.4)    # on that roof, just above the eave
const GLINT := Vector3(1.9, 0.25, 0.05)              # from the crates: in the alley behind them


static func play(S, step: Dictionary, ok: Callable) -> void:
	match str(step.get("id", "")):
		"c_e2_mossPatch":
			await _moss(S, ok)
		"c_e2_drain":
			await _drain(ok)
		"c_e2_yard":
			await _yard(S, ok)


# ---- the crash spot -----------------------------------------------------------------------------------------------------------

static func _moss(S, ok: Callable) -> void:
	var at: Vector3 = S.anchor("c_e2_crashSite")
	await X.say("c_e2_mossPatch_a")
	if not ok.call():
		return
	X.coach("coach.moss")
	if not await X.rewind_site(ok, SITE, "plank", at, "coach.moss", "c_e2_crash"):
		return
	# the afternoon's slide, drawn in faint light over the eave, and the clean patch beside the fall
	var root := X.root()
	var lines := Node3D.new()
	root.add_child(lines)
	for k in 4:
		var from := at + Vector3(-0.8 + k * 0.5, 0.15, -0.6)
		var to := Vector3(from.x + 0.3 * (k - 1.5), 30.4, -478.4)
		var mid := (from + to) * 0.5
		var seg := X.box(Vector3(0.05, 0.05, from.distance_to(to)), "glow", mid, lines)
		seg.look_at_from_position(mid, to, Vector3.UP)
	var patch := X.box(Vector3(0.09, 0.012, 0.07), "moss_clean", at + Vector3(0.9, 0.06, 0.3), root)
	X.sfx("bell_small", at, 0.5, 1.3)
	await X.say("c_e2_mossPatch_seen")
	lines.queue_free()
	if not ok.call():
		patch.queue_free()
		return
	X.flag("c_e2_clue_roof")
	X.coach("clue", {"title": G.t("story.notes.c_e2_clue_roof.title")}, 4.5)
	await X.wait(ok, 1.0)
	patch.queue_free()


# ---- the drain's mouth -------------------------------------------------------------------------------------------------------

static func _drain(ok: Callable) -> void:
	# a button in the mud at the pipe's mouth, turned up while she looks
	var btn := X.cyl(0.016, 0.016, 0.006, 8, "brass", PIPE + Vector3(-0.55, 0.025, -0.05), X.root())
	await X.say("c_e2_drain_a", {"npc": "saya"})
	btn.queue_free()
	if ok.call():
		await X.wait(ok, 0.4)


# ---- the yard, the crates, the cat ---------------------------------------------------------------------------------------------

static func _yard(S, ok: Callable) -> void:
	var c0: Vector3 = S.anchor("c_e2_crates")
	await X.say("c_e2_yard_a", {"npc": "saya"})
	if not ok.call():
		return
	var root := X.root()
	var craft = G.sys("craft")
	# four apple crates stacked in the corner, something glinting behind them
	# in the corner where the two houses meet, the last one across the mouth of the alley between them
	var spots := [Vector3(0, 0.35, 0), Vector3(-0.95, 0.35, -0.05), Vector3(-0.45, 1.05, -0.05), Vector3(0.75, 0.35, -0.1)]
	var crates: Array = []
	var home: Array = []
	for o: Vector3 in spots:
		var p: Vector3 = c0 + o
		var part = craft.spawn("crate_apples", p, {"yaw": 0.1, "persistent": true}) if craft else null
		crates.append(part)
		home.append(p)
	var glint := X.sphere(0.05, "glow", c0 + GLINT, root)
	var st := {"miss": 0, "check": -1.0, "moved": 0, "t": 0.0, "wide": false, "idle": 0.0, "last": 0}
	var moved := func() -> int:
		var n := 0
		for i in crates.size():
			var cp = crates[i]
			if cp == null or not is_instance_valid(cp) or X.flat(cp.global_position, home[i]) > 1.4 or X.flat(cp.global_position, c0) > 1.6:
				n += 1      # well away from its place, or out of the corner
		return n
	var released := func(_e):
		st.check = st.t + 1.2
		st.moved = moved.call()
	var on_rel := X.on("craft:release", released)
	X.coach("coach.crates")
	var hots: Array = []
	var shove := func():
		if st.wide:
			return
		st.wide = true
		for i in crates.size():
			hots.append(_shove_hot(crates, i, c0))
	if craft == null or not craft.knows("thread"):
		shove.call()
	while ok.call():
		var n: int = moved.call()
		if n >= crates.size():
			break
		# a thread that never catches (no release to count) still widens: a while with no crate out
		st.idle = 0.0 if n > int(st.last) else float(st.idle) + G.get_process_delta_time()
		st.last = n
		if float(st.idle) > 40.0:
			shove.call()
		if st.check > 0.0 and st.t >= st.check:
			st.check = -1.0
			if n <= int(st.moved):
				st.miss += 1
				if st.miss == 3:
					X.coach("coach.crates")
				if st.miss == 5:
					shove.call()
		await G.frame
		st.t += G.get_process_delta_time()
	X.off("craft:release", on_rel)
	for h in hots:
		X.unhot(h)
	if not ok.call():
		glint.queue_free()
		return
	# the cat: out of the gap, across the yard, up the pipe, onto the eave
	var cat := _cat(root)
	var tall := CAT_TOP.y - PIPE.y - 0.2
	var path: Array = [c0 + Vector3(GLINT.x, 0.0, GLINT.z), c0 + Vector3(-1.4, 0.0, -0.7), PIPE + Vector3(-0.25, 0.0, 0.0),
		PIPE + Vector3(-0.25, tall, 0.0), CAT_TOP]
	glint.queue_free()
	await X.say("c_e2_yard_cat", {"npc": "saya"})
	if not ok.call():
		cat.queue_free()
		return
	X.coach("coach.cat")
	for i in range(1, path.size()):
		var a: Vector3 = path[i - 1]
		var b: Vector3 = path[i]
		var d := a.distance_to(b)
		var t := 0.0
		while t * 7.0 < d and ok.call():
			t += G.get_process_delta_time()
			cat.position = a.lerp(b, clampf(t * 7.0 / d, 0.0, 1.0))
			var fl := Vector3(b.x - a.x, 0, b.z - a.z)
			if fl.length() > 0.2:
				cat.rotation.y = atan2(fl.x, fl.z)
			await G.frame
	X.bark(ok, "c_e2_yard_chase")
	var cap_at := CAT_TOP + Vector3(0.0, 0.02, 0.35)   # along the eave (the roof climbs eastward)
	var cap := X.cyl(0.03, 0.03, 0.012, 10, "brass", cap_at, root)
	# she follows (climb the pipe or take the broom); the hint once she has been a while below
	var hinted := {"v": false}
	var tick := {"t": 0.0}
	var near := func() -> bool:
		tick.t += G.get_process_delta_time()
		if not hinted.v and tick.t > 9.0:
			hinted.v = true
			X.coach("coach.catHint")
		return false
	var at_cat := func(_o): return CAT_TOP
	var met := {"v": false}
	var meet := func(): met.v = true
	var h2 = X.hot(at_cat, "c_e2_cat", meet, {"radius": 3.0, "broom": true, "priority": 12})
	await X.until(ok, func(): return met.v or near.call())
	X.unhot(h2)
	if ok.call():
		await X.say("c_e2_yard_cap", {"npc": "saya"})
	cat.queue_free()
	cap.queue_free()
	if craft:
		for cp in crates:
			if cp != null and is_instance_valid(cp):
				craft.remove_part(cp)


static func _shove_hot(crates: Array, i: int, c0: Vector3):
	var at := func(_o):
		var cp = crates[i]
		return cp.global_position if cp != null and is_instance_valid(cp) else null
	var push := func():
		var cp = crates[i]
		if cp != null and is_instance_valid(cp):
			cp.global_position = c0 + Vector3(-2.6, 0.35, -1.2 - i * 1.2)
			cp.linear_velocity = Vector3.ZERO
	return X.hot(at, "c_e2_shove", push, {"radius": 2.2})


## A small black cat (body, head, ears, tail) in the cel look.
static func _cat(root: Node3D) -> Node3D:
	var n := Node3D.new()
	root.add_child(n)
	var body := X.sphere(0.12, "cat", Vector3(0, 0.16, 0), n)
	body.scale = Vector3(0.85, 0.8, 1.6)
	X.sphere(0.085, "cat", Vector3(0, 0.27, 0.2), n)
	for sx in [-0.045, 0.045]:
		var ear := X.cyl(0.0, 0.03, 0.06, 4, "cat", Vector3(sx, 0.36, 0.2), n)
		ear.rotation.z = -sx * 4.0
	var tail := X.cyl(0.015, 0.02, 0.28, 5, "cat", Vector3(0, 0.26, -0.22), n)
	tail.rotation.x = -0.6
	X.box(Vector3(0.05, 0.025, 0.03), "brass", Vector3(0, 0.22, 0.29), n)
	return n
