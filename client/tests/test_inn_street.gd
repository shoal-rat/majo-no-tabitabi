extends RefCounted
## A clock and a rain gauge move the existing people. The dialogue checks exercise
## real, streamed actors. Never use a player's save for this neighbourhood.
func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var street = g.sys("cast").street
	var p = g.sys("player")
	var sv = g.sys("save")
	var before: Dictionary = sv.state.duplicate(true)
	var old: Vector3 = p.pos
	var old_mode: String = g.mode
	var was_started: bool = sv.started
	var disabled: bool = sv.disabled
	sv.disabled = true
	sv.started = true
	sv.state = sv.default_state()
	g.mode = "play"
	p.teleport(street.INN + Vector3(-2, 0, 3.6))
	await t.frames(55)
	street.update(0, 10.0, 0, true)
	var guest = street.people.porter
	var baker = street.people.loaves
	var host = street.people.doorhost
	var shop: Vector3 = street.tray.position
	var dry: String = street.line("loaves")
	var morning: String = street.line("porter")
	t.ok(guest.pos.is_equal_approx(street.CORNER) and not street.room.visible, "corner at breakfast")
	t.ok(guest.actor and baker.actor and host.actor, "all three neighbours are resident")
	street.update(0.7, 11.0, 0.84)
	t.ok(baker.walking and baker.pose == "carry" and street.tray.position.y > shop.y, "picks up both baskets")
	street.update(2.0, 11.0, 0.14)
	t.ok(street.wet and not baker.walking and street.tray.position.z < shop.z - 1.0, "drizzle keeps bread under cover")
	t.ok(street.line("loaves") != dry, "talks about the rain")
	street.update(3.0, 12.0, 0.0)
	t.ok(street.tray.position.is_equal_approx(shop), "dry street gets the bread back")
	street.update(1.0, 18.0, 0)
	t.ok(guest.walking and host.walking and guest.pos.x < street.CORNER.x, "walk to dinner and light the threshold")
	t.ok(street.room.visible and street.light.visible and street.glow.visible, "warm lights at dusk")
	street.update(5.1, 18.03, 0)
	t.ok(guest.pos.distance_to(street.INN) < 0.45, "walk crosses the open door")
	street.update(3.0, 18.04, 0)
	t.ok(guest == street.people.porter and guest.pose == "sit" and street.supper.visible, "same porter at the table")
	t.ok(street.line("porter") != morning, "invitation replaces directions")
	street.update(9.0, 7.0, 0)
	t.ok(guest.pos.is_equal_approx(street.CORNER) and not street.supper.visible, "returns on the next morning")
	if baker.actor and host.actor and p.actor:
		var d = g.sys("story").dialogue
		g.mode = "talk"
		var ctx := {"partner": "loaves", "voices": ["elaina", "loaves", "doorhost"], "talk_n": 0}
		d._turn(ctx, "loaves")
		d._gesture("loaves", "talk", ctx, dry)
		t.ok(baker.actor.upper_state == "talk" and p.actor.upper_state == "listen", "first turn")
		d._turn(ctx, "doorhost")
		d._gesture("doorhost", "talk_b", ctx, street.line("doorhost"))
		t.ok(baker.actor.upper_state == "listen" and host.actor.upper_state == "talk_b", "hands return to rest on handover")
		var gaze: Vector3 = p.actor.pose.attention
		t.ok(gaze.is_finite() and gaze.distance_to(host.pos + Vector3.UP * 1.46) < 1.1, "look follows new speaker")
		d._release(ctx)
		t.ok(not p.actor.pose.attention.is_finite() and host.actor.upper_state == "", "skip clears gesture and gaze")
	else:
		t.fail("street dialogue needs present actors")
	sv.state = before
	sv.started = was_started
	sv.disabled = disabled
	g.mode = old_mode
	p.teleport(old)
	street._reset(null)
