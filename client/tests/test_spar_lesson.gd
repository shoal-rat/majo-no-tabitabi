extends RefCounted
## Guide state belongs to this part of the story. World calm, cast
## changes and saving during practice must not silently skip a lesson.
const Route := preload("res://tests/story/route.gd")
const TEST_DIR := "user://test_spar_lesson/"

func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var folder: String = r.sv.dir
	var disabled: bool = r.sv.disabled
	r.sv.dir = TEST_DIR
	r.sv.disabled = false
	r.sv.erase()
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to("apprentice", "duel")
	var base: Vector3 = r.S.anchor("franTrial")
	await r.place(base + Vector3(-2, 0, 3))
	await r.f(8)
	var c = r.g.sys("combat")
	var l = r.S.spar.lessons
	r.ok(l.active and c.spar.active, "the story opens a coached bout")
	if l.active and c.spar.active:
		await _lesson(r, c, l)
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.ok(not l.active and not c.spar.active and c.lock_extras.is_empty(), "a fresh trip has no trainee or lock")
	r.sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	r.sv.dir = folder
	r.sv.disabled = disabled
	r.sv.started = false


func _dodge(r, c, l) -> void:
	var spar = c.spar
	var P = r.P
	var start: Vector3 = P.pos
	var at := start + Vector3.UP
	var hits := []
	var on_avoid := func(ev): hits.append(ev.perfect)
	r.g.on("spar:evaded", on_avoid)
	spar.d.wait = 7.0
	# A personal projectile, an outbound shot and a high shot must never
	# grant the card. The same applies to a projectile clipped by a wall.
	var v := Vector3.RIGHT * 0.32
	var p := {"pos": at - Vector3.RIGHT * 0.24, "vel": v * 60, "age": 0.24, "radius": 0.24, "data": {"fran_spar": spar.d.id}}
	c._shots.evade_from(start)
	c._shots._crossing(p, v, 0.24, false)
	c._shots._crossing(p, -v, 1.0, false)
	p.pos.y += 5.0
	c._shots._crossing(p, v, 1.0, false)
	r.ok(hits.is_empty(), "wrong height, receding and clipped bolts do not count")
	var old: bool = r.g.params.has("nohitstop")
	r.g.params["nohitstop"] = true
	c._shots.shoot({"origin": at + Vector3.RIGHT * 3.0, "dir": Vector3.LEFT, "speed": 15.0, "team": "player", "life": 0.4, "owner": P})
	r.inp.sim_tap("dodge")
	await r.until(func(): return P.iframes > 0.0, 0.23)
	r.ok(P.iframes > 0.0 and l.state.beat == "dodge", "a nearby player bolt cannot teach the dodge")
	for i in 2:
		c._shots.bolt(spar._caster(), at - Vector3.RIGHT * 1.63, Vector3.RIGHT, {"speed": 13.0, "life": 0.37})
	await r.until(func(): return not hits.is_empty(), 0.34)
	r.eq(hits, [true], "a fan counts as one well-timed dodge")
	r.eq(l.state.beat, "guard", "a real bolt crossing her previous capsule advances the drill")
	# The cooldown and crossing window run in physics seconds. At
	# 120 Hz a fixed number of render frames sent the second tap
	# before the cooldown and the bolt to an empty field.
	r.ok(await r.until(func(): return P.dodge_cd <= 0.0, 1.2), "the first sidestep recovers")
	start = P.pos
	r.inp.sim_tap("dodge")
	r.ok(await r.until(func(): return P.dodge_t > 0.0, 0.2), "second sidestep starts")
	await r.until(func(): return c.time-c._shots._evade_t >= 0.24, 0.34)
	c._shots.bolt(spar._caster(), start + Vector3.UP - Vector3.RIGHT * 5.1, Vector3.RIGHT, {"speed": 9.0, "life": 0.8})
	await r.until(func(): return hits.size() >= 2, 0.86)
	r.eq(hits, [true, false], "a sidestep during the release earns credit without the perfect bonus")
	if not old:
		r.g.params.erase("nohitstop")
	r.g.off("spar:evaded", on_avoid)
	await r.place(start)
	spar.d.stage = "rest"


func _stroke(r, spar) -> void:
	var d = spar.d
	var pose = spar._actor.pose
	var sample := {"count": 0, "grip": 0.0, "brim": INF, "front": INF, "high": -INF, "low": INF}
	# Read both hands after the pose modifier, before the skeleton resets
	# the temporary IK poses at the end of the frame.
	var record := func():
		if d.stage != "windup" or d.pattern != "fan":
			return
		var sk: Skeleton3D = pose.get_skeleton()
		var ride = pose.passenger
		if not ride or ride.brace < 0.5:
			return
		var p := sk.get_bone_global_pose(pose._b.handL).origin
		sample.count += 1
		sample.grip = maxf(sample.grip, p.distance_to(ride.targets[1]))
		var head := sk.get_bone_global_pose(pose._b.head)
		var hand := sk.get_bone_global_pose(pose._b.handR)
		var a: Vector3 = pose._held_a[0]
		for i in 9:
			var q: Vector3 = head.affine_inverse() * (hand * a.lerp(pose._held_b[0], i / 8.0))
			var margin := maxf(absf(q.y - pose.hat.y) - 0.06, Vector2(q.x, q.z).length() - pose.hat.x)
			sample.brim = minf(sample.brim, margin)
		var tip: Vector3 = Basis(Vector3.UP, -spar.fran.yaw) * (spar._wand_tip() - spar.fran.pos)
		sample.front = minf(sample.front, tip.z)
		sample.high = maxf(sample.high, tip.y)
		sample.low = minf(sample.low, tip.y)
	var lesson = r.S.spar.lessons
	var coach = r.g.sys("ui").screens.coach
	var n: int = d.log.fired
	r.eq(lesson.L.get("card"), "fan", "tell the first spell on rest")
	r.ok(lesson.L.choice == "wind" and coach.tk.text.contains(r.inp.key_label("cast")), "one usable counter and control")
	var ready: bool = await r.until(func(): return d.stage == "windup", 2.0)
	r.ok(ready and d.draw_time > 1.65, "only this lesson gives a beginner time to respond")
	pose.modification_processed.connect(record)
	var fired: bool = await r.until(func(): return d.log.fired > n, 4.5)
	pose.modification_processed.disconnect(record)
	r.ok(fired and d.pattern == "fan", "the first mounted spell releases")
	await r.f(2)
	r.eq(lesson.L.get("card"), "rain", "missing the interrupt previews the next answer during recovery")
	r.ok(not coach.tk.text.contains("{"), "no unresolved inputs")
	r.ok(sample.count >= 6 and sample.grip < 0.055, "the other hand stays on the shaft %s" % sample)
	r.ok(sample.front > 0.32 and sample.low > 0.56 and sample.high - sample.low > 0.13,
		"winds up in front and extends towards the target %s" % sample)
	r.ok(sample.brim > 0.035, "the full wand clears the brim %s" % sample)


func _lesson(r, c, l) -> void:
	var spar = c.spar
	var d = spar.d
	r.eq(l.state.beat, "lock", "fresh bout")
	r.ok(r.Q.targets("apprentice").is_empty(), "the approach marker retires for the fight")
	r.ok(d.has("stance") and r.P.pos.distance_to(d.stance) >= 5.0, "space for a lock and a spell")
	r.ok(d.motion.pace > 0.1 and not r.g.sys("cast").get_npc("fran").air, "the teacher walks out on foot")
	var cam = r.g.sys("camera")
	r.inp.sim_look(36.0, -4.0)
	await r.f(2)
	r.eq(cam._face_left, 0.0, "looking away cancels the invitation")
	r.ok(c.lock_target == null, "framing never acquires the lock for her")
	c.lock_target = l.L.proxy
	var partner = c.spawn("wolf", r.P.pos + Vector3.RIGHT * 4.0, {"persistent": true})
	c.despawn(partner)
	r.ok(partner.dead and is_same(c.lock_target, l.L.proxy), "a despawn while locked to the teacher releases the foe only")
	await r.f(2)
	r.eq(l.state.beat, "dodge", "locking the teacher advances")
	r.ok(not l.L.has("reply"), "the lock clasp stands alone")
	var aim = r.g.sys("ui").screens.hud.aim
	r.ok(aim.lock_on and aim.lock_duel and not aim.lock_sq.visible, "the lock has no second fixed health bar")
	await _dodge(r, c, l)
	for id in ["guard", "counter"]:
		l.complete(id)
		r.ok(l.L.has("reply"), "the chord waits for the impact")
		await r.f(2)
	r.ok(await r.until(func(): return l.L.bridge_shown, 2.0), "the gap before the next movement has a playable prompt")
	r.ok(not l.L.shown and l.L.t == 0.0, "an interlude cannot start the next lesson clock")
	r.ok(not l.L.has("reply"), "the reply sounds during the interlude")
	d.hp = 34.0
	d.log.hits = 71.0
	d.wait = 1.0
	await r.f(5)
	r.eq(l.state.beat, "answer", "second movement begins")
	await _stroke(r, spar)
	l.complete("answer")
	await r.f(4)
	r.eq(l.state.beat, "weave", "a practice partner")
	r.ok(r.g.sys("cast").get_npc("fran").air and d.motion.air.is_finite(), "the second movement uses the saddle")
	var wolf = l.L.phantom
	r.ok(wolf != null and wolf.phantom and wolf.no_drop and wolf.ignore_calm, "the conjuration is not wildlife")
	if wolf == null:
		return
	r.ok(wolf.stardust_wolf and wolf.parts.has("crest") and wolf.parts.crest.skin != null,
		"the constellation has a single articulated crest")
	r.ok(not partner.stardust_wolf and FoeBody.key_of(wolf) != FoeBody.key_of(partner),
		"reusing the ordinary rig never dresses a wild pack")
	CombatBeasts.wolf_damaged(wolf, 1.0, {"element": "fire"})
	r.eq(wolf.fear_t, 0.0, "fire from the preceding drill cannot drive the partner away")
	d.stage = "opening"
	d.wait = 0.6
	d.budget = 16.0
	c.hit(spar.fran, {"amount": 18.0, "source": r.P, "element": "fire"})
	r.eq(d.hp, 30.0, "preserve the lesson floor")
	r.eq(float(d.log.hits), 75.0, "record only paid hits")
	await r.f(17)
	c.hit(spar.fran, {"amount": 18.0, "source": r.P, "element": "fire"})
	r.eq(float(d.log.hits), 75.0, "bonus hits against a protected phase never debit the next")
	l.complete("weave")
	await r.f(3)
	r.eq(l.state.beat, "read", "now the lunge")
	await r.checkpoint("between the two wolf drills")
	r.ok(wolf.dead and not c.enemies.has(wolf), "the previous apparition cannot attack after Continue")
	r.ok(l.active and spar.active, "resumed the same encounter")
	if not l.active or not spar.active:
		return
	r.eq(l.state.beat, "read", "Continue retains the current card")
	r.eq(spar.d.phase, 1, "Continue keeps the trainer on the right movement")
	r.eq(spar.d.hp, 30.0, "Continue respects the floor")
	var teacher = r.g.sys("cast").get_npc("fran")
	r.ok(spar.fran.node == null and spar._actor == teacher.actor and teacher.air, "Continue shares the visible rider with combat")
	wolf = l.L.phantom
	r.ok(wolf != null and c.enemies.has(wolf), "Continue recreates a single training partner")
	if wolf == null:
		return
	r.ok(c.calm and wolf.aggro, "wolf stays alert in the quiet clearing")
	r.ok(await r.until(func(): return cam._face_left <= 0.0, 0.85), "the introductory turn finishes")
	r.ok(c.lock_target == null and cam.cam.is_position_in_frustum(wolf.center()), "after Continue the trainer is visible without an automatic lock")
	r.inp.sim_tap("lock")
	await r.f(4)
	r.ok(is_same(c.lock_target, wolf), "one tap reaches the practice partner")
	r.ok(c._return_to_teacher(wolf) == null, "free aim before the wolf does not opt into a new lock")
	c.lock_target = null
	c.lock_target = l.L.proxy
	c.lock_target = wolf
	r.ok(is_same(c._return_to_teacher(wolf), l.L.proxy), "a previously selected, visible instructor can resume the lesson")
	c.lock_target = null
	r.ok(c._return_to_teacher(wolf) == null, "manually unlocking cancels the return")
	c.lock_target = wolf
	var ready: bool = await r.until(func(): return wolf.atk != null and wolf.atk.name == "lunge", 9.0)
	r.ok(ready, "actual AI telegraphs a lunge in the clearing")
	if ready:
		var age: float = wolf.atk.t
		var timer: float = l.L.t
		r.g.mode = "pause"
		await r.f(32)
		r.ok(wolf.atk != null and wolf.atk.t == age and l.L.t == timer, "pause freezes both clocks")
		r.g.mode = "play"
		r.ok(await r.until(func(): return float(wolf.data.get("bite", 0.0)) > 0.0, 2.0), "the lunge follows the tell")
		var hp: float = r.P.hp
		r.ok(await r.until(func(): return wolf.pos.distance_to(r.P.pos) < 4.65, 0.57), "front paws close in")
		r.inp.sim_move(-1.0, 0.0)
		r.inp.sim_tap("dodge")
		r.ok(await r.until(func(): return l.state.beat == "rally", 0.5), "an actual sidestep reads the advancing bite")
		r.inp.sim_release_all()
		r.eq(r.P.hp, hp, "the spent bite cannot strike twice")
		r.ok(wolf.exposed_t > 0.0, "a read gives the player a real opening")
	c.lock_target = wolf
	l.skip_all()
	await r.f(3)
	r.ok(wolf.dead and wolf.atk == null and not c.enemies.has(wolf), "skip cancels the lunge")
	r.ok(c.lock_target == null and c.lock_extras.is_empty() and not l.active, "skip frees both locks")
	r.ok(spar.active and r.sv.flag("spar_lessons"), "the bout itself continues")
	await _final_gust(r, c, teacher)


func _final_gust(r, c, teacher) -> void:
	var fight = c.spar
	if not fight.active:
		return
	var d = fight.d
	d.hp = 8.0
	d.log.hits = 97.0
	d.phase = 2
	d.stage = "opening"
	d.budget = 16.0
	d.wait = 2.1
	d.hit_lock = 0.0
	await r.f(11)
	var mark: Vector3 = d.cur
	c.hit(fight.fran, {"amount": 18.0, "source": r.P, "element": "wind"})
	var scene = r.S.finale
	r.ok(await r.until(func(): return scene.time > 0.78, 3.0), "the last gust goes through to the close-up")
	if not scene.active:
		return
	r.ok(teacher.pos.distance_to(Vector3(mark.x, teacher.pos.y, mark.z)) < 0.01, "no teleport on the winning frame")
	r.ok(teacher.actor.current == "idle" and not teacher.mounted and not teacher.air, "feet stay planted for the incantation")
	r.ok(teacher.wand.visible and teacher.actor.upper_state == "cast_raise", "hold the wand after the short combat gesture")
	var tip: Vector3 = teacher.wand.to_global(Vector3(0.009, 0.275, -0.003))
	r.ok(scene.focus.global_position.distance_to(tip) < 0.045, "focus follows the tip through the raise")
	r.ok(c.ctext.live_count() == 0, "the old damage text cannot cover the next shot")
	var sk: Skeleton3D = teacher.actor.skeleton
	var head := sk.get_bone_global_pose(sk.find_bone("J_Bip_C_Head")).origin
	r.ok(sk.to_local(tip).x < head.x-0.18 and sk.to_local(tip).y > head.y+0.12, "one-handed lift clears the face")
	r.g.sys("ui").input.press("Enter")
	await r.f(6)
	r.eq(r.step(), "invest", "skipping returns to the diploma")
	r.ok(not scene.active and not teacher.walking and not r.cam.cinematic_active, "no aerial return pan or stuck pose")
	r.ok(r.sv.flag("majo_trial_lake") and r.g.sys("world").flooded, "a skipped strike still creates the lake")
	r.ok(teacher.actor.pose.stage_wand.raise_time < 0 and not scene.source.playing, "skip releases hands and cue")
	# Replay the presentation only on the already-flooded fixture.
	# Its visual clock cannot grant a second impact or change a save.
	var duplicate := []
	var on_hit := func(ev): duplicate.append(ev)
	r.g.on("journey:trial-impact", on_hit)
	scene._start()
	scene.tick(2.4)
	await r.f(2)
	r.ok(scene.fall.visible and scene.art.rock.visible and scene.art.mantle.visible, "ring resolves into a lit stone")
	r.ok(scene.source.bus == &"Sfx" and scene.source.stream == scene.DESCENT, "wind follows the effects setting")
	scene.tick(2.5)
	r.ok(scene.wave.visible and not scene.art.rock.visible and scene.fall.visible, "plume follows through on impact")
	r.ok(scene.source.stream == scene.WATER, "the water answers on contact")
	var ground = r.g.sys("world")._terrain_mat
	r.ok(ground.get_shader_parameter("lake_front").z >= 0.0, "lake propagates from the strike")
	scene.tick(0.69)
	r.ok(scene.art.lip.visible and not scene.fall.visible and scene.art.rings.visible, "foam overtakes the tail")
	scene.tick(2.6)
	r.ok(not scene.art.lip.visible and not scene.art.shards.visible, "unobstructed islands after the splash")
	scene.tick(1.3)
	r.g.off("journey:trial-impact", on_hit)
	r.ok(not scene.active and not scene.source.playing and not scene.fx.visible, "no residual effects at the diploma")
	r.ok(duplicate.is_empty() and ground.get_shader_parameter("lake_front").z < 0.0, "one permanent change")
