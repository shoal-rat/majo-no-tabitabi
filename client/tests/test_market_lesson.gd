extends RefCounted
## The apothecary and clock-house are one leg of the first morning.
## Use the real chapter lesson scripts, not a second quest implementation.
const Route := preload("res://tests/story/route.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Shop := preload("res://systems/story/client/apothecary.gd")
const CHAPTER := "apprentice"


## Stopper cords and florets should go before the vessel silhouettes.
## Re-inspecting a built shelf for a second viewport must not duplicate
## the rail and canvas in the distance buffers.
func _stock(r) -> void:
	var shelf := Shop.new()
	for i in 4:
		shelf._bottle(Vector3(0, 0, i * 0.4), i, Shop.SAGE)
	shelf._bundle(Vector3.UP, 2)
	shelf.slat(Vector3(0, -0.02, 0), Vector3(1.7, 0.04, 0.5), Shop.LIGHT, Shop.ALONG)
	var mesh := shelf.build()
	var near_count := mesh.surface_get_array_index_len(0)
	var middle := shelf._middle.size()
	var street := shelf._street.size()
	r.ok(mesh.get_surface_count() == 1 and near_count > middle and middle > street and street > 0,
		"one batch drops the cord and flowers before the shelf and bottles")
	var valid := true
	for level: PackedInt32Array in [shelf._street, shelf._middle]:
		valid = valid and level.size() % 3 == 0 and level.slice(-36) == shelf._tri.slice(-36)
		for index in level:
			if index < 0 or index >= shelf._p.size():
				valid = false
	r.ok(valid, "each tier indexes the same vertices and keeps the final shelf")
	shelf.build()
	r.ok(shelf._middle.size() == middle and shelf._street.size() == street, "rebuilding the same shelf is stable")


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	_stock(r)
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to(CHAPTER, "c_e1_herbs")
	await r.f(12)
	var b = Stage.of(r.S)
	var scene = b.props
	var stall: Node3D = scene.stall
	var p: Vector3 = stall.global_position
	await r.place(p + Vector3(3.82, 0, -4.34))
	var shot: Dictionary = scene.close_up("mint")
	r.ok(not r.cam.dialogue_blocked(shot.aim, shot.eye), "mint is in front of the shelf, clear of the awning")
	r.ok(scene.jar.position.distance_to(Shop.CADDY) < 0.001, "on the top shelf only")
	var counter := p + Vector3(1.46, 0.62, -0.75)
	var cupboard := p + Vector3(-0.15, 1.21, 0.12)
	var path := p + Vector3(0, 1.31, 1.38)
	r.ok(r.cam.dialogue_blocked(counter + Vector3.RIGHT, counter), "the counter is solid")
	r.ok(r.cam.dialogue_blocked(cupboard + Vector3.RIGHT, cupboard), "solid cupboard below the mint")
	r.ok(not r.cam.dialogue_blocked(path + Vector3.RIGHT, path), "the old door is clear")
	var flight := true
	for i in 145:
		var u := i / 144.0
		var point := Shop.delivery(u)
		var lower := point.y - 0.116 * absf(sin(sin(3.0 * u * PI) * 0.178))
		if point.x < 0.483 and lower < Shop.CADDY.y - 0.001 or lower < Shop.DISH.y - 0.001:
			flight = false
	r.ok(flight, "no shelf or serving dish intersection at 60 Hz")
	r.ok(Shop.delivery(1.0).distance_to(Shop.DISH) < 0.001, "no jump on the last frame")
	# Right beside the caddy, an idle hand on the far side of the
	# body previously predicted success even though the jar would break.
	await r.place(p + Vector3(1.92, 0, 0.76))
	r.ok(b._jar_reach(scene.at("jar")) < 3.0, "the preview warns from the player's stance")
	var clearance := INF
	for k in 64:
		var az := k * TAU / 64.0
		for radius in [1.32, 1.94, 2.24]:
			var foot := Vector3(Shop.CADDY.x, 0, Shop.CADDY.z) + Vector3(sin(az), 0, cos(az)) * float(radius)
			for side in [-1, 0, 1]:
				var landing := Shop.scatter(foot, side)
				for i in range(25, 41):
					var here := Shop.missed(i / 40.0, landing)
					here.y = 0.0
					clearance = minf(clearance, here.distance_to(foot))
	r.ok(clearance > 1.0, "both fall and scatter clear the caster")
	await r.place(p + Vector3(3.82, 0, -4.34))
	var bearing: float = r.cam.yaw
	r.cam.glance(shot, shot.aim, 2.4)
	await r.f(3)
	r.ok(r.cam.cinematic_active, "can see the caddy while it is moving")
	r.inp.sim_look(25, 0)
	await r.f(3)
	r.ok(not r.cam.cinematic_active and absf(r.cam.yaw - bearing) > 0.025, "the first look input takes over")
	await Lesson._herbs(r, b)
	await r.f(8)
	r.eq(r.step(), "c_e1_vane", "after the delivery, the same clock-house invitation")
	r.ok(scene.jar.visible and not scene._shards.visible and not scene._mint.visible, "no lingering debris or swirl")
	r.ok(scene.jar.position.distance_to(Shop.DISH) < 0.001, "the caddy stays on the counter")
	b.reset(r.step(), true)
	r.ok(scene.jar.position.distance_to(Shop.DISH) < 0.001, "same placement on stage restore")
	await _clock(r, b)
	await _spring(r, b)
	await _bystander(r, b)
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(8)
	r.ok(scene.jar.position.distance_to(Shop.CADDY) < 0.001, "shelf restocked on another journey")
	r.sv.started = false


static func _clock(r, b) -> void:
	var scene = b.props
	var bar: Vector3 = scene.at("vane")
	var cut: Dictionary = scene.close_up("rooster")
	r.ok(not r.cam.dialogue_blocked(cut.aim, cut.eye), "see the bird when she points it out")
	var ground_y: float = b.S.ground(bar.x, bar.z + 0.18, bar.y - 0.11)
	r.ok(ground_y >= 28.9 and ground_y < bar.y, "attached to the sloping roof")
	r.ok(r.cam.dialogue_blocked(bar - Vector3(1.0, 0.37, 0), bar + Vector3(1.0, -0.37, 0)),
		"camera and flight stop at the copper pole")
	var exam = b._vane
	await r.place(Vector3(bar.x - 1.05, 19.0, bar.z - 1.38))
	exam.begin(b)
	var guide: Vector3 = exam.target(b)
	r.ok(guide.is_equal_approx(scene.meridian.global_position) and guide.z < bar.z - 7.0,
		"the way out of the doorway leads to the street, away from the awning")
	r.ok(guide.y >= 19.0 and guide.y < 19.08, "the star is set into the street")
	r.ok(exam.last_tip == "vaneBack", "a person under the canopy gets walking directions")
	await r.place(Vector3(bar.x + 1.1, 19.0, bar.z - 8.0))
	r.ok(exam.target(b).is_equal_approx(bar), "an off-centre sightline works without standing on the emblem")
	# Inspect the actual line of sight to the arrow. A swept camera
	# cannot occupy its endpoint because the solid mast stands there.
	var sight: Dictionary = r.P.ray(guide + Vector3.UP * 1.45, bar)
	r.ok(sight.get("collider") == scene.vane.get_node("GablePost") and sight.shape == 0,
		"the lane looks straight up to the arrow, unobstructed until the mast: %s" % str(sight.get("position")))
	await r.place(Vector3(bar.x, 19.0, bar.z - 8.0))
	exam.begin(b)
	var origin := bar - Vector3(0, 10.0, 8.0)
	var dir := (bar - origin).normalized()
	exam.gust(b, origin, -dir)
	exam.gust(b, origin, Vector3.UP)
	r.ok(exam.hold == 0.0, "backwards and vertical spells cannot turn the arrow north")
	for rate in [20, 60, 120]:
		exam.begin(b)
		var dt := 1.0 / float(rate)
		for beat in 5:
			exam.gust(b, origin, dir)
			for i in rate:
				exam.tick(b, dt)
			r.ok(absf(exam.count - (beat + 1)) < 0.0001, "seconds track elapsed time at %d Hz" % rate)
		exam.tick(b, dt)
		r.ok(exam.last_number == 5 and _lit(scene) == 5, "stop at five at %d Hz" % rate)
	exam.begin(b)
	for attempt in 5:
		exam.gust(b, origin, dir)
		for i in 121:
			exam.tick(b, 1.0 / 60.0)
		r.ok(exam.resets == attempt + 1 and _lit(scene) == 0 and exam.count == 0.0,
			"breeze %d resets the lamps and count exactly once (resets %d, time %.2f)" % [attempt + 1, exam.resets, exam.count])
	r.ok(exam.need == 3 and exam.tol >= 0.745, "after five resets the hint and goal both change")
	exam.on = false
	await Lesson._vane(r, b)
	await r.f(9)
	r.eq(r.step(), "c_e1_gossip", "passed on real wind casts")
	r.ok(_lit(scene) == 5, "the lights stay on after the exam")
	b.reset(r.step(), true)
	r.ok(_lit(scene) == 5, "trial result survives a stage restore")


static func _spring(r, b) -> void:
	var scene = b.props
	var p: Vector3 = scene.fountain.global_position
	await r.place(p + Vector3(3.84, 0, 0))
	await r.f(21)
	var run = scene._spout_loop
	r.ok(run != null and run.bus == "Ambience" and run.pos.distance_to(p) < 1.0, "one local voice at the taps")
	var lip := p + Vector3(1.54, 0.507, 0)
	r.ok(r.cam.dialogue_blocked(lip + Vector3.RIGHT, lip), "a solid rim at the neighbours' feet")
	# Sweep the complete camera sphere, not just its centre.
	var over: Vector3 = lip + Vector3.UP * (0.12 + r.cam.LENS_R)
	r.ok(not r.cam.dialogue_blocked(over + Vector3.RIGHT, over), "open above the rim")
	r.ok(r.cam.dialogue_blocked(p + Vector3(1.0, 1.3, 0), p + Vector3.UP * 1.3), "a solid central pillar")
	# A previous release allowed walking directly into the column.
	await r.place(p + Vector3(0.32, 0, -0.13))
	await r.f(19)
	r.ok(r.P.pos.y > p.y + 0.37, "standing on stone in the trough")
	r.ok(r.P.pos.distance_to(p) > 0.59, "an old position is pushed off the shaft")
	r.ok(scene._spout_loop == run, "approaching does not layer voices")
	await r.place(p + Vector3(26.0, 0, -10.0))
	await r.f(20)
	r.ok(scene._spout_loop == null and run != null and run.stopping, "fade on leaving the street")


static func _bystander(r, b) -> void:
	var centre: Vector3 = b.props.fountain.global_position
	# From the previous lesson the direct line intersects the bakery.
	await r.place(centre + Vector3(23.37, 0, -12.69))
	await r.f(10)
	var via: Vector3 = r.Q.targets(CHAPTER)[0]
	var aim: Vector3 = b.place("c_e1_gossipSpot")
	var high := Vector3.UP * 1.13
	r.ok(via.z < centre.z - 5.0 and not r.cam.dialogue_blocked(r.P.pos + high, via + high),
		"from the tower lead along the open shopfront")
	await r.place(via)
	await r.f(9)
	r.ok(r.Q.targets(CHAPTER)[0].distance_to(aim) < 0.1 and not r.cam.dialogue_blocked(via + high, aim + high),
		"after the bend the listening spot is in sight")
	r.ok(aim.distance_to(centre) > 3.13 and aim.distance_to(centre) < 7.0,
		"the suggested place is in earshot without disturbing the conversation")
	await r.place(centre + Vector3(4.4, 0, 0))
	await r.f(11)
	r.inp.sim_tap("interact")
	var l = b._listen
	var heard: bool = await r.until(func(): return l.on and l.t > 0.1, 2.0)
	r.ok(heard, "the story hotspot still reaches the pool from the street")
	if not heard:
		return
	r.ok(r.Q.targets(CHAPTER).is_empty(), "the pin steps aside during the exchange")
	var c = G.sys("cast")
	var baker = c.actor(l.BAKER)
	var gardener = c.actor(l.GARDENER)
	var card = r.ui.screens.coach
	r.ok(baker and gardener and baker.pose.speaking and not gardener.pose.speaking, "first line belongs to the baker")
	r.ok(baker and baker.pose.attention.distance_to(c.pos_of(l.GARDENER) + Vector3.UP * 1.5) < 0.38, "eyes toward the listener")
	r.ok(card._subtitle and card._line == l.lines[0].text, "street-sized caption and text agree")
	await r.until(func(): return l.i == 1 and l.t > 0.16, 5.0)
	r.ok(gardener and gardener.pose.speaking and baker and not baker.pose.speaking, "handover at the next line")
	await r.place(centre + Vector3(8.7, 0, 0))
	await r.f(21)
	r.ok(l.i == 1 and l.t == 0.0 and l.stops == 0, "losing earshot keeps this line")
	r.ok(gardener and not gardener.pose.attention.is_finite() and not card._subtitle, "clear both the gesture and the caption")
	await r.place(centre + Vector3(4.4, 0, 0))
	await r.f(10)
	r.ok(l.i == 1 and l.t > 0.0 and card._line == l.lines[1].text, "subtitles return from the same sentence")
	await r.place(centre + Vector3(2.93, 0, -0.08))
	await r.f(9)
	r.ok(l.stops == 1 and r.S.dialogue.active, "one greeting for the approach")
	await r.read(func(): return not r.S.dialogue.active)
	Engine.time_scale = 3.0
	await r.wait(8.6)
	r.ok(l.stop > 0.0 and l.stops == 1 and not r.S.dialogue.active, "standing at 2.93 m never triggers another greeting")
	r.eq(l.hint, "story.ep1.task.listenBack", "a direction instead of a silent pause")
	await r.place(centre + Vector3(4.1, 0, -0.1))
	await r.wait(3.35)
	r.ok(l.i == 0 and l.t > 0.0 and l.stops == 1, "resume from the top after stepping back")
	r.inp.sim_tap("cast")
	r.ok(await r.until(func(): return l.stops == 2 and r.S.dialogue.active, 2.0), "a new disturbance during the opening line")
	await r.read(func(): return not r.S.dialogue.active)
	# The old marker was at the very edge of earshot next to the wall.
	# It remains a valid place to finish the dialogue and take off.
	await r.place(centre + Vector3(5.745, 0, 0.474))
	r.ok(await r.until(func(): return not l.on, 44.0), "ambient lines eventually finish")
	await r.read(func(): return r.step() != "c_e1_gossip")
	Engine.time_scale = 1.0
	await r.f(10)
	r.eq(r.step(), "c_e1_forest", "return to play toward the forest")
	var face := (r.P.pos as Vector3) + Vector3.UP * 1.32
	r.ok(r.cam.cam.global_position.distance_to(face) > 2.28 and not r.cam.dialogue_blocked(face, r.cam.cam.global_position),
		"the exit camera has room for a broom even next to the wall")
	r.ok(not l.on and not l.greeting and not card.vis, "no caption or deferred greeting")
	r.ok(baker and gardener and not baker.pose.speaking and not gardener.pose.speaking, "actors at rest")
	r.ok(c.pos_of(l.GARDENER).distance_to(centre) < 2.6, "no disappearance during the exit shot")


static func _lit(scene) -> int:
	var lit := 0
	for jewel in scene.chimes:
		if jewel.visible:
			lit += 1
	return lit
