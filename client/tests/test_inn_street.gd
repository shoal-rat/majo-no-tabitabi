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
		var prior_yaw: float = p.yaw
		var face: Vector3 = host.pos - p.pos
		p.yaw = atan2(face.x, face.z) - 0.9
		var start_yaw: float = p.yaw
		var line := "Before the bell, follow the broken path beside the river!"
		t.ok(d.accent_at("Fine.") < 0 and d.accent_at(line) > 10, "reserve a gesture for the next important phrase")
		var box = g.sys("ui").screens.dialogue
		d.play([{"who":"doorhost", "text":line}, {"who":"loaves", "text":line, "act":"talk"}],
			{"npc":"doorhost", "cam":false, "skippable":true})
		await t.frames(4)
		var pose: ActorPose = p.actor.pose
		t.ok(pose._eyes.length() > 0.5 and absf(angle_difference(start_yaw, p.yaw)) < 0.01,
			"the gaze leads the standing listener")
		t.ok(pose._eye_l >= 0 and pose._eye_r >= 0 and not pose.speaking, "two animated eyes on the listening rig")
		var peak := 0.0
		var early := false
		var nodded := false
		for i in 121:
			await t.process_frame
			if box.cur and box.cur.n <= 16 and host.actor.pose.emphasis > 0.01:
				early = true
			peak = maxf(peak, host.actor.pose.emphasis)
			nodded = nodded or (pose._listen_age > 0.31 and pose._listen_age < 0.64)
		t.ok(not early and peak > 0.85 and host.actor.pose.emphasis == 0.0, "one gesture after the pause then return to rest")
		t.ok(nodded and absf(angle_difference(start_yaw, p.yaw)) > 0.44 and pose._conversation.x > 0.9,
			"hands down, slight nod, then body follows the speaker")
		box._advance()
		await t.frames(2)
		t.ok(pose.attention.distance_to(baker.pos + Vector3.UP * 1.46) < 1.1 and host.actor.upper_state == "listen",
			"live three-way exchange transfers focus")
		# The standing turn drives little steps on the lower layer. Sample
		# both solved wrists throughout the turn, including spring substeps.
		var wrists := [0, INF, -INF]
		var listen_probe := func():
			var sk := pose.get_skeleton()
			var b := pose._b
			var pelvis := sk.get_bone_global_pose(b.hips).origin
			var l := sk.get_bone_global_pose(b.handL).origin - pelvis
			var r := sk.get_bone_global_pose(b.handR).origin - pelvis
			wrists[0] += 1
			wrists[1] = minf(wrists[1], minf(l.x, -r.x))
			wrists[2] = maxf(wrists[2], maxf(l.z, r.z))
		pose.modification_processed.connect(listen_probe)
		box._advance()
		await t.frames(31)
		pose.modification_processed.disconnect(listen_probe)
		print("[street] turning listener samples, minimum lateral and maximum forward reach ", wrists)
		t.ok(wrists[0] > 15 and wrists[1] > 0.14 and wrists[2] < 0.19, "wrists stay by their own hip through the pivot")
		t.ok(baker.actor.pose.emphasis == 0.0, "skip-to-end does not deliver a pending gesture")
		# Handover and skip in one frame must release even a prior gaze.
		pose.attend(host.pos + Vector3.UP * 1.46, false)
		d.reset()
		await t.frames(26)
		t.ok(pose._gaze.length() < 0.1 and pose._eyes.length() < 0.1, "same-frame skip releases eyes and head")
		t.ok(not d.active and not pose.attention.is_finite() and not pose.speaking, "cancelling releases every participant")
		p.yaw = prior_yaw
	else:
		t.fail("street dialogue needs present actors")
	sv.state = before
	sv.started = was_started
	sv.disabled = disabled
	g.mode = old_mode
	p.set_control(true)       # (the talk above began outside "play": whoever set that mode gives her back)
	p.teleport(old)
	street._reset(null)
