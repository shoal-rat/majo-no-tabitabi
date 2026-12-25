extends RefCounted
## Gameplay coverage on the real terrain. No filesystem saves, even when run on a developer machine.
var t
var g
var B
var P
var sv
var inp
var story
var seen: Array = []


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	B = g.sys("windbells")
	P = g.sys("player")
	sv = g.sys("save")
	story = g.sys("story")
	inp = g.sys("input")
	t.ok(B != null and B.routes.size() == 5, "five separate ascents")
	if not B:
		return
	var before: Dictionary = sv.state.duplicate(true)
	var start: Vector3 = P.pos
	var old_mode: String = g.mode
	var was_started: bool = sv.started
	var disabled: bool = sv.disabled
	sv.disabled = true
	sv.started = true
	sv.state = sv.default_state()
	g.sys("onboarding")._start(null)
	sv.state.abilities.broom = true
	sv.state.abilities.wings = false
	sv.state.flags["majo_brooch"] = true
	sv.state.flags["unrelated_old_flag"] = true
	B._start(null)
	g.mode = "play"
	g.on("dialogue:start", _heard)
	t.eq(B.journal().size(), 0, "an older save does not invent letters")
	t.eq(B.markers().size(), 0, "uncharted wards hidden until approached")
	t.ok(not B.story_goal("lake").is_empty(), "opening gives only a bearing")
	t.ok(B.story_targets("lake").is_empty(), "no moving distance pin on a bearing")
	t.ok(B.story_targets("wilds").size() == 1, "the only required letter has a destination")
	_terrain()
	await _sights()
	_belfries()
	_stairs()
	await _flight()
	await _bank()
	for i in [3, 0, 4, 2, 1]:
		await _walk(i)
		if i == 3:
			await _first_bell()
	t.ok(B.complete() and B.journal().size() == 6, "five accounts and the letter home")
	t.eq(seen.count("wind_home"), 1, "the last bell closes the story once, in any order")
	t.ok(sv.flag("unrelated_old_flag") and sv.flag("majo_brooch"), "unrelated progress preserved")
	t.ok(B.guidance().is_empty(), "quest HUD returned after the last ascent")
	_reload()
	t.ok(B.complete(), "all five permissions survive a save round-trip")
	t.ok(B.scenery.mill_open and not B.scenery.veil.visible, "waking the coast and the mills survives reloading")
	sv.state = sv.default_state()
	B._start(null)
	t.ok(B.stage(0) == 0 and not B.complete() and B.journal().is_empty(), "a new game starts without postal stamps")
	g.off("dialogue:start", _heard)
	sv.state = before
	sv.started = was_started
	sv.disabled = disabled
	B._start(null)
	g.mode = old_mode
	P.teleport(start)
	inp.sim_release_all()


func _heard(ev) -> void:
	seen.append(str(ev.id))


func _reload() -> void:
	sv.state = sv.sanitize_merge(sv.default_state(), JSON.parse_string(JSON.stringify(sv.state)))
	B._start(null)


func _terrain() -> void:
	var W = g.sys("world")
	for i in B.routes.size():
		var r: Dictionary = B.routes[i]
		var ok := true
		var slope := 0.0
		for j in range(1, r.path.size()):
			var a: Vector3 = r.path[j - 1]
			var b: Vector3 = r.path[j]
			var d := Vector2(a.x - b.x, a.z - b.z).length()
			var steps := ceili(d)
			var last := a.y
			for n in range(1, steps + 1):
				var p := a.lerp(b, float(n) / steps)
				var y: float = W.height_at(p.x, p.z)
				slope = maxf(slope, absf(y - last) * steps / d)
				last = y
				ok = ok and B.locked_at(p) == i and not P.world_is_water(p.x, p.z)
		print("  [wind] %s: %s to %s, max grade %.2f" % [r.id, r.path[0], r.path[-1], slope])
		t.ok(ok and slope < tan(P.SLIDE_SLOPE) and r.path[-1].y - r.path[0].y > 20.0, r.id + " dry ascent below slide angle")
		t.eq(B.locked_at(r.points[2] + Vector3.UP * 300.0), i, "no high altitude bypass")
	for row in g.data("wilds").RINGS:
		var last: Vector3 = Vector3(row.rings[0][0], 0, row.rings[0][1])
		var clear := true
		for point in row.rings:
			var p := Vector3(point[0], 0, point[1])
			for j in 30:
				clear = clear and B.locked_at(last.lerp(p, j / 30.0)) < 0
			last = p
		t.ok(clear, row.id + " racing line is open")
	for key in ["lakeCrossing", "wilds", "gate"]:
		t.eq(B.locked_at(story.anchor(key)), -1, "required flight over " + key)


func _ticks(n: int) -> void:
	for j in n:
		await t.physics_frame


func _sights() -> void:
	var w = g.sys("world")
	var art = B.scenery
	var flooded: bool = w.flooded
	var frame: MeshInstance3D = art.lake_root.get_child(0)
	var rock: StaticBody3D = frame.get_child(0)
	w.set_flooded(false)
	art.restore(false, false)
	t.ok(not art.lake_root.visible and rock.collision_layer == 0, "no arch collision before the meteor lake")
	w.set_flooded(true)
	P.teleport(B.ARCH + Vector3(149, 20, 0), false)
	await _ticks(3)
	t.ok(art.lake_root.visible and rock.collision_layer != 0, "visible arch and matching solid after flood")
	t.ok(not sv.flag("wind_arch_seen") and B.markers().is_empty(), "a distant landmark stays unnamed")
	P.teleport(B.ARCH + Vector3(78, 20, 0), false)
	await _ticks(3)
	t.ok(sv.flag("wind_arch_seen") and B.markers().size() == 1 and B.story_goal("lake") == "", "first approach charts the arch")
	w.set_flooded(flooded)
	t.ok(art.veil.visible and w.height_at(B.ISLE.x, B.ISLE.z) > 10, "skerry has real land even in fog")
	var blade: Node3D = art.mill_blades[0]
	var angle := blade.rotation.z
	art.tick(1.0, art.shepherd, B.SOUTH)
	t.ok(art.pointing and art.flag.visible and art.lowered > 0.0, "shepherd takes in the flag")
	art.tick(1.1, art.shepherd, B.SOUTH)
	t.ok(not art.flag.visible and blade.rotation.z == angle, "stowed banner, sails still")
	art.awaken("south")
	art.awaken("sea")
	art.reveal(1.4, B.routes[B.SOUTH].points[2])
	t.ok(art.veil.visible and art.clearing > 0.0 and art.clearing < 1.0, "fog parts over time")
	art.reveal(2.4, B.routes[B.SOUTH].points[2])
	t.ok(blade.rotation.z != angle and not art.veil.visible, "sails turn and fog clears during the reveal")
	var pass_road: Dictionary = B.routes[B.PASS]
	var eye: Vector3 = pass_road.points[0] + Vector3.UP * 1.55
	var bell: Vector3 = B._art._bells[B.PASS].global_position
	var visible := true
	for j in range(1, 100):
		var q := eye.lerp(bell, j * 0.01)
		visible = visible and w.height_at(q.x, q.z) < q.y
	t.ok(visible and pass_road.inner[-1] == pass_road.path[-1], "the same bell is visible over the ridge from the fork")
	sv.set_flag("wind_snow_passed")
	_reload()
	t.ok(B.stage(B.SNOW) == 2 and B.discovered(B.SNOW), "an old snow stamp carries through, without a new letter")
	t.ok(art.veil.visible and not art.mill_open and not art.pointing, "reload before ringing resets both reveals")


func _belfries() -> void:
	var space: PhysicsDirectSpaceState3D = P.body.get_world_3d().direct_space_state
	for i in B.routes.size():
		var porch: Node3D = B._art._bells[i].get_parent()
		var shell = porch.get_node_or_null("Belfry")
		if not shell:
			t.fail("missing belfry support")
			continue
		var cross := PhysicsRayQueryParameters3D.create(porch.global_transform * Vector3(1.0, 1.65, 0), porch.global_transform * Vector3(2.6, 1.65, 0))
		t.ok(space.intersect_ray(cross).get("collider") == shell, "a solid post in " + B.routes[i].id)
		var walk := PhysicsRayQueryParameters3D.create(porch.global_transform * Vector3(0, 1.56, 1.8), porch.global_transform * Vector3(0, 1.56, -1.8))
		t.ok(space.intersect_ray(walk).is_empty(), "walk through the opening in " + B.routes[i].id)
		var roof := PhysicsRayQueryParameters3D.create(porch.global_transform * Vector3(0.75, 7.5, 0), porch.global_transform * Vector3(0.75, 4.77, 0))
		t.ok(space.intersect_ray(roof).get("collider") == shell, "a solid cap in " + B.routes[i].id)


func _stairs() -> void:
	var w = g.sys("world")
	var runs := 0
	var tops := 0
	for kit in B.scenery.root.get_children():
		var body := kit.get_node_or_null("StoneTreads") as StaticBody3D
		if not body:
			continue
		var mesh: ConcavePolygonShape3D = body.get_child(0).shape
		var faces := mesh.get_faces()
		var swept := true
		var exposed := true
		runs += 1
		for i in range(0, faces.size(), 3):
			var a := faces[i]
			var b := faces[i + 1]
			var c := faces[i + 2]
			var n := (c - a).cross(b - a).normalized()
			if absf(n.y) < 0.0001:
				continue # Upright riser or exposed side.
			swept = swept and n.y > cos(P.SLIDE_SLOPE)
			tops += 1
			var p := (a + b + c) / 3.0
			exposed = exposed and p.y - w.terrain_top_at(p.x, p.z) > 0.005
		t.ok(swept and exposed, "no cliff or ground through " + kit.name)
	t.ok(runs == 11 and tops > 500, "both stone roads have a continuous walking surface")


func _flight() -> void:
	var p: Vector3 = B.routes[0].points[0]
	P.teleport(Vector3(1230, 76, -130), false)
	t.ok(P.mount_broom(), "free flight outside the boundary")
	await _ticks(3)
	t.ok(B.approaching() == B.POST and not B.discovered(B.POST) and P.on_broom, "advance warning without revealing the stops")
	t.ok(not g.sys("onboarding")._flight_paused("land") and g.sys("onboarding")._flight_paused("boost"),
		"first flight leaves landing available and holds back the boost lesson")
	var hp: float = P.hp
	var notes = g.sys("onboarding")
	for beat in notes.beats:
		if beat.id == "dive":
			notes.s.cur = beat
			break
	t.eq(notes.state.cur, "dive", "dive card is open on approach")
	P.teleport(p + Vector3.UP * 41.0, false)
	await _ticks(3)
	t.ok(P.wind_landing and P.gliding and not P.on_broom and not P.broom.active, "the return wind catches a rider without wings")
	t.ok(not P.mount_broom() and not B._enabled(0, 0), "cannot remount or take a letter in midair")
	await t.frames(3)
	t.ok(B._wind.visible and not P._wings.visible and not P.ability("wings"), "the ward lifts her without opening personal wings")
	t.ok(notes.state.cur == null and not sv.flag("tip_dive"), "catching the rider postpones the dive card without completing it")
	t.ok(notes._flight_paused("broom_call") and not notes._flight_paused("map"), "only flight lessons are suspended")
	var ui = g.sys("ui")
	var vitals: Dictionary = ui.model.vitals()
	t.ok(vitals.wind_landing and vitals.broom_locked, "HUD distinguishes the return wind from a player glide")
	var snapshot := {}
	sv._collect_player(snapshot)
	t.ok(absf(snapshot.player.y - p.y) < 1.0, "saving during the descent puts her safely on the ground")
	for j in 420:
		if P.grounded:
			break
		await _ticks(1)
	t.ok(P.grounded and P.hp == hp and not P.wind_landing, "hands-off landing with no fall damage")
	await _ticks(22)
	t.ok(not B._wind.visible and not B._wind.is_processing(), "the wind fades and stops ticking on land")
	inp.sim_tap("broom")
	await _ticks(3)
	t.ok(not P.on_broom and not B.guidance().is_empty(), "broom key stays blocked with an on-foot destination")
	P.teleport(Vector3(1250, 50, -120))
	t.ok(B.guidance().is_empty() and P.mount_broom(), "leaving without ringing restores flight outside only")
	t.ok(not notes._flight_paused("dive"), "flight lessons resume outside")
	P.dismount_broom()


func _bank() -> void:
	P.teleport(Vector3(-224, 29, 658), false)
	t.ok(P.mount_broom(), "approach from open water")
	P.teleport(Vector3(-171, 29, 663), false)
	await _ticks(3)
	var w = g.sys("world")
	t.ok(P.wind_landing and P.wind_bank.is_finite(), "wind aims at a dry shore over the inlet")
	var snap := {}
	sv._collect_player(snap)
	t.ok(w.height_at(snap.player.x, snap.player.z) > 1.4, "continue on the bank, not the seabed")
	for k in 540:
		if P.grounded:
			break
		await _ticks(1)
	t.ok(P.grounded and P.pos.y > 1.0 and B.locked_at(P.pos) == B.SEA, "glides to dry land without controls")


func _interact(id: String) -> void:
	var D = story.dialogue
	inp.sim_tap("interact")
	await _ticks(3)
	t.ok(seen.has(id), "interaction plays " + id)
	if id == "wind_sea_bell":
		var eye: Camera3D = g.camera
		var point: Vector3 = B.ISLE + Vector3.UP * 16.0
		var axis := -eye.global_basis.z
		t.ok(eye.fov <= 35.0 and eye.fov >= 17.0, "use the long lens for a small skerry")
		t.ok(not eye.is_position_behind(point) and axis.angle_to(point - eye.global_position) < deg_to_rad(9.0),
			"the lantern is in the open part of the frame on the first line")
	for n in 6:
		if not D.active:
			break
		D.skip()
		g.sys("ui").cancel_dialogue()
		await t.frames(2)
	t.ok(not D.active, "dialogue released the player")


func _walk(i: int) -> void:
	var r: Dictionary = B.routes[i]
	var old_stamp: bool = sv.flag(r.tags[1])
	t.eq(B.stage(i), 0 if i == 0 else 2, r.id + " independent and still asleep")
	P.teleport(r.points[0])
	await _ticks(12)
	t.ok(not P.mount_broom() and B.discovered(i), r.id + " found and locked")
	if i == 0:
		t.ok(B._enabled(i, 0), "postal box is reachable on foot")
		await _interact("wind_post_foot")
		t.eq(B.stage(i), 1, "east letter collected")
		t.ok(sv.flag("wind_law"), "a traveller who missed the camp knows the law")
		_reload()
		t.ok(B.stage(i) == 1 and not B._enabled(i, 0), "reloading preserves a unique letter")
	else:
		t.ok(not B._enabled(i, 0) and not sv.flag(r.tags[0]), "no repeat postal stop")
	if "--walk_bells" in OS.get_cmdline_user_args():
		if r.has("inner"):
			await _follow({"id": "inside", "path": r.inner})
			t.ok(B._enabled(i, 2), "inner path reaches the pull cord")
			P.teleport(r.points[0])
			await _ticks(8)
		await _follow(r)
	else:
		if i == 0:
			P.teleport(r.points[2])
			await _ticks(4)
			t.ok(not B._enabled(i, 2), "can't skip the hillside")
			P.teleport(r.points[1])
			await _ticks(12)
		P.teleport(r.points[2])
		await _ticks(12)
	t.eq(sv.flag(r.tags[1]), i == 0 or old_stamp, "only the post stamps a letter, earlier flags stay intact")
	t.ok(B._enabled(i, 2), r.id + " ready to ring")
	await _interact("wind_" + r.id + "_bell")
	t.ok(B.stage(i) == 3 and not B._enabled(i, 2), "the bell grants passage once")
	t.ok(not g.sys("ui").model.vitals().broom_locked, "mount hint returns in the open region")
	if i == B.SEA:
		var camera = g.sys("camera")
		var aim: Vector3 = B.ISLE - P.pos
		t.ok(not camera.cinematic_active, "skipping frees the lookout immediately")
		t.ok(absf(angle_difference(camera.yaw, atan2(-aim.x, -aim.z))) < 0.05, "forward heads out to the light")
		var next_yaw: float = camera.yaw + 0.38
		camera.yaw = next_yaw
		await _ticks(4)
		t.ok(absf(angle_difference(camera.yaw, next_yaw)) < 0.001, "steering belongs to the player")
	t.ok(P.mount_broom(), r.id + " can fly immediately")
	P.dismount_broom()
	if "--walk_bells" in OS.get_cmdline_user_args() and (i == B.SEA or i == B.PASS):
		await _downhill(r)


## The first bell to wake, whichever it is, hands her the wings of light in a short scene. The ward over the bells that
## still sleep treats them like the broom.
func _first_bell() -> void:
	var A = g.sys("spells").sources
	t.ok(A.due.size() == 1 and A.due[0].id == "wings" and A.due[0].at == "south", "the first bell owes her its wind")
	t.ok(not P.ability("wings"), "… and waits for a quiet moment")
	for n in 180:
		if story.dialogue.active:
			break
		await _ticks(1)
	t.ok(story.dialogue.active and A.busy, "she stands still and the wind comes")
	var ceremony = g.sys("ui").screens.ceremony
	for n in 60:
		if ceremony.L != null:
			break
		story.dialogue.skip()
		g.sys("ui").cancel_dialogue()
		await t.frames(3)
	t.ok(ceremony.L != null and P.ability("wings"), "the wings are hers when the card opens, however fast she reads")
	ceremony._finish_reveal(ceremony.L)
	await t.frames(6)
	t.ok(not A.busy and A.due.is_empty() and g.mode == "play", "and she is free again")
	await _ticks(70)          # she says her thanks, then has her hands back
	# over open country
	P.teleport(Vector3(1250, 95, -120), false)
	await _ticks(3)
	P.air_jumps = 0
	inp.sim_down("jump")
	await _ticks(3)
	await t.frames(3)
	t.ok(P.gliding and not P.wind_landing and P._wings.visible, "her own wings open over open country")
	# … and across the edge of a pass whose bell is still asleep
	P.body.global_position = B.routes[0].points[0] + Vector3.UP * 41.0
	await _ticks(3)
	t.ok(P.wind_landing and P.gliding, "the ward takes a glide down like a flight")
	inp.sim_up("jump")
	await _ticks(30)
	t.ok(not P._wings.visible, "on the bells' wind, not on her own")
	for n in 420:
		if P.grounded:
			break
		await _ticks(1)
	t.ok(P.grounded and not P.wind_landing, "set down on the road")
	P.teleport(B.routes[0].points[0] + Vector3.UP * 41.0, false)
	await _ticks(2)
	P.air_jumps = 0
	inp.sim_down("jump")
	await _ticks(20)
	t.ok(not P.gliding and P.state == "air", "inside, the wind lends her nothing")
	inp.sim_up("jump")
	P.teleport(B.routes[0].points[0])
	await _ticks(20)


func _downhill(r: Dictionary) -> void:
	var steps: PackedVector3Array = r.path.duplicate()
	steps.reverse()
	P.teleport(steps[0])
	await _ticks(14)
	await _follow({"id": r.id + " descent", "path": steps, "stairs": true})
	t.ok(P.grounded and P.pos.distance_to(steps[-1]) < 3.6, "descend and stop by " + r.id)
	# Step off on the open side of the stones, then rejoin from the hillside.
	await _across(r, 1, 0.5)
	if r.id == "pass":
		await _across(r, 2, 0.19)
		await _across(r, 2, 0.817)
		await _across(r, 4, 0.91)
	if "--sweep_bells" in OS.get_cmdline_user_args():
		for i in r.path.size() - 1:
			for u: float in [0.19, 0.38, 0.56, 0.817, 0.91]:
				await _across(r, i, u)


func _across(r: Dictionary, i: int, u: float) -> void:
	var steps: PackedVector3Array = r.path
	var mid := steps[i].lerp(steps[i + 1], u)
	var side := (steps[i + 1] - steps[i]).cross(Vector3.UP).normalized()
	var position := mid - side * 0.14
	position.y = g.sys("world").height_at(position.x, position.z) + 0.75
	P.teleport(position)
	await _ticks(14)
	var across := PackedVector3Array([position, mid - side * 3.8, mid + side * 0.48])
	await _follow({"id": "%s across %d at %.3f" % [r.id, i, u], "path": across, "stairs": true, "cross": true})
	t.ok(P.grounded and Vector2(P.pos.x - mid.x, P.pos.z - mid.z).length() < 1.9, "return to " + r.id)


## Optional slow pass (--walk_bells). Steer with the same camera and input axes
## as a player. Once the letter is taken there are no position or state writes.
func _follow(r: Dictionary) -> void:
	var cam = g.sys("camera")
	inp.sim_down("forward")
	if not r.get("cross", false):
		inp.sim_down("sprint")
	var steps: bool = r.get("stairs", false) or r.id in ["sea", "pass"]
	var radius := 0.54 if r.get("cross", false) else 1.8
	for j in range(1, r.path.size()):
		var target: Vector3 = r.path[j]
		var best := INF
		var stalled := 0
		for k in 1200:
			var d: Vector3 = target - P.pos
			var distance := Vector2(d.x, d.z).length()
			if distance < radius:
				break
			if distance < best - 0.1:
				best = distance
				stalled = 0
			stalled += 1
			if stalled == 40 and not steps:
				inp.sim_tap("jump")
			if stalled > 150 or k == 1199:
				t.fail("stalled on %s at %s heading for %s (%s)" % [r.id, P.pos, target, P.state])
				inp.sim_release_all()
				return
			cam.set_behind(atan2(d.x, d.z))
			await t.physics_frame
	inp.sim_release_all()
	await _ticks(20)
	print("  [wind] walked from %s to %s on %s" % [r.path[0], P.pos, r.id])
