extends RefCounted
## Both ways through the doorway. The main-story board is a different object.
var g
var t
var guild
var err
var p
var sv
var ui
var inp
var story


func _move(to: Vector3) -> void:
	p.teleport(to)
	g.sys("camera").snap()
	await t.frames(22)


func _open(id: String) -> void:
	inp.sim_tap("interact")
	await t.frames(8)
	var d = story.dialogue
	t.ok(d.active and d.cur.id == id, "read %s with the normal interact action" % id)
	t.eq(g.camera.cull_mask & p.RIDER_LAYER, 0, "a hat cannot block the close-up of the object")


func _read(pick := 1) -> void:
	for k in 96:
		if not story.dialogue.active:
			break
		var panel = ui.scr("dialogue")
		ui.input.press("Digit%d" % pick if panel and panel.choosing else "Space")
		await t.frames(4)
	await t.frames(8)
	t.ok(not story.dialogue.active and g.mode == "play" and not guild._telling, "return controls after reading")


func _load_slot(data: String) -> void:
	sv.state = sv.sanitize_merge(sv.default_state(), JSON.parse_string(data))
	err.start()
	await t.frames(4)


static func _contains(items: Array, field: String, value: String) -> bool:
	for item in items:
		if item.get(field) == value:
			return true
	return false


func _perch() -> void:
	var birds = guild.birds
	var first = birds.pair[0]
	var vertices: PackedVector3Array = first.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var feet: Array[Vector3] = []
	for v in vertices:
		if v.y < 0.007:
			feet.append(v)
	var worst := 0.0
	var gap := 0.0
	for i in 44:
		birds.tick(1.0 / 24.0)
		for bird in birds.pair:
			var nearest := INF
			for tip in feet:
				var at: Vector3 = bird.transform * tip
				if at.z < 0.568 or at.z > 0.590:
					continue
				nearest = minf(nearest, at.y - 2.0235)
			worst = minf(worst, nearest)
			gap = maxf(gap, nearest)
	t.ok(worst > -0.0002 and gap < 0.0015, "both sets of toes stay on the rim while the heads turn")


func _visit() -> void:
	t.ok(not sv.state.abilities.get("broom", false), "no broom required")
	var original: String = story.current_id()
	var layers: int = g.camera.cull_mask
	var counts: Dictionary = err.journal()
	var purse = sv.state.inventory.stardust
	var at_ledge: Vector3 = guild.EAVE + guild.FRONT * 1.79
	var at_notice: Vector3 = guild.BOARD + Vector3(-0.36, 0, 1.51)
	await _move(at_ledge)
	var first := JSON.stringify(sv.state)
	t.ok(not guild.brace.visible and not guild.birds.pair[0].visible, "empty brackets and no stale visitors")
	await _open("guild.trace")
	await _read()
	t.ok(guild.status.is_empty(), "the alley can be found in either order")
	await _move(guild.BOARD - Vector3.BACK * 1.73)
	t.ok(not guild._can_read(), "no reading through a plaster wall")
	await _move(at_notice)
	t.ok(guild.parcel.visible and not guild.thank_you.visible, "one parcel hanging outside")
	t.ok(g.sys("interact")._shown.ends_with(g.t("guild.board")), "the outside board can be read on foot")
	await _open("guild.offer")
	story.dialogue.reset()
	await t.frames(7)
	t.ok(guild.status.is_empty() and not guild._telling, "an aborted read does not accept")
	await _open("guild.offer")
	story.dialogue.skip()
	ui.cancel_dialogue()
	await t.frames(9)
	t.ok(guild.status.is_empty() and not guild._telling, "a skipped offer stays on the board")
	await _open("guild.offer")
	await _read(1)
	t.ok(guild.status.is_empty() and guild.parcel.visible, "decline without losing the invitation")
	await _open("guild.offer")
	await _read(2)
	t.eq(guild.status, "out", "take it with the explicit second choice")
	t.ok(not guild.parcel.visible and not guild.brace.visible, "the timber leaves the board")
	t.ok(_contains(err.markers(), "label", g.t("guild.map")), "mark only the way into the lane")
	t.ok(_contains(err.journal().keeps, "text", g.t("guild.route")), "route in the book")
	t.ok(guild.comment("porter") == g.t("guild.porter.out"), "street directions match the promise")
	var promise := JSON.stringify(sv.state)
	await _open("guild.follow")
	await _read()
	await _load_slot(first)
	t.ok(guild.status.is_empty() and guild.parcel.visible and not guild.thank_you.visible, "older journey clears the choice")
	await _load_slot(promise)
	t.ok(guild.status == "out" and not guild.brace.visible and not guild.parcel.visible, "still carrying the timber after a reload")
	# Reproduce the oblique stop after walking in from the avenue.
	await _move(Vector3(-2109.85, 30.0, -553.91))
	t.ok(g.sys("interact")._shown.ends_with(g.t("guild.fit")), "reach the lip after the natural turn")
	await _move(at_ledge)
	t.ok(guild._heard and g.sys("interact")._shown.ends_with(g.t("guild.fit")), "call and a place to hang it")
	await _open("guild.return")
	t.ok(guild.brace.visible and guild._lift < 0.7 and guild.status == "home", "the first lift sets the result once")
	await t.frames(156)
	await _read()
	t.ok(guild._lift == 1.0 and guild.brace.position.is_zero_approx(), "shelf reaches the two pins")
	t.ok(guild.thank_you.visible and not guild.notice.visible, "a new picture instead of the request")
	t.ok(guild.birds.pair.size() == 2 and guild.birds.pair[1].visible, "two residents on the ledge")
	t.ok(not _contains(err.markers(), "label", g.t("guild.map")), "no lingering task marker")
	t.ok(_contains(err.journal().keeps, "text", g.t("guild.end")), "a note remains in the book")
	var home := JSON.stringify(sv.state)
	await _open("guild.nest")
	var frame: Vector2 = g.camera.get_viewport().get_visible_rect().size
	for m in guild.birds.pair:
		var projected: Vector2 = g.camera.unproject_position(m.global_position) / frame
		t.ok(projected.y > 0.2 and projected.y < 0.69, "both returning birds above the text")
	await _read()
	await _load_slot(first)
	t.ok(not guild.thank_you.visible and not guild.brace.visible and not guild.birds.pair[1].visible,
		"load a slot without the visit")
	await _load_slot(home)
	t.ok(guild.thank_you.visible and guild.brace.visible and guild.birds.pair[0].visible and guild._lift == 1.0,
		"both physical changes return without replaying the scene")
	_perch()
	t.ok(guild._stage == guild.Stage.DONE and not guild._kit and not guild._woodwork, "release lane builders after furnishing")
	await _move(at_notice)
	await _open("guild.thanks")
	await _read()
	t.eq(sv.state.inventory.stardust, purse, "no payment")
	t.ok(not sv.state.abilities.get("broom", false), "no ability grants")
	t.eq(story.current_id(), original, "main story unchanged")
	t.eq(g.camera.cull_mask, layers, "actor returns to the follow view")
	for key in ["of", "done", "active"]:
		t.eq(err.journal()[key], counts[key], "no change to the travelling errands: " + key)


func run(runner) -> void:
	t = runner
	await t.boot()
	g = t.root.get_node("G")
	err = g.sys("errands")
	guild = err.guild
	p = g.sys("player")
	sv = g.sys("save")
	ui = g.sys("ui")
	inp = g.sys("input")
	story = g.sys("story")
	var old: Dictionary = sv.state.duplicate(true)
	var started: bool = sv.started
	var disabled: bool = sv.disabled
	var from: Vector3 = p.pos
	var mode: String = g.mode
	var cam = g.sys("camera")
	var orbit := Vector2(cam.yaw, cam.pitch)
	sv.disabled = true
	sv.started = true
	sv.state = sv.default_state()
	g.mode = "play"
	err.start()
	g.sys("world").settle(guild.TURN + Vector3.UP * 2.0)
	inp.sim_release_all()
	await _visit()
	inp.sim_release_all()
	sv.state = old
	sv.started = started
	sv.disabled = disabled
	err.start()
	g.mode = mode
	p.teleport(from)
	cam.yaw = orbit.x
	cam.pitch = orbit.y
	cam.snap()
	await t.settle_crowds()
