extends RefCounted
## Regression coverage for the streamed foliage / joinery, foot support,
## real Jolt sweeps, elemental fields and play controls. No save mutation.
const Debris := preload("res://systems/physics/debris.gd")
const Floes := preload("res://systems/elements/floes.gd")
const Fusions := preload("res://systems/spells/fusions.gd")
var hits := []


func _hit(_p, hit: Dictionary) -> String:
	hits.append(hit.reason)
	return "pierce"


func _world(t, w) -> void:
	w.settle(w.anchor("home"))
	var chunk = w._static.get("18_10")
	var trim = chunk.get_node_or_null("chunk_18_10/WindowTrim") if chunk else null
	t.ok(trim is MultiMeshInstance3D, "an intact baked chunk gets window relief")
	if trim:
		var frame: Transform3D = trim.global_transform * w.trim.frame(w.trim._rows["18_10"].panes[0])
		print("  [canopy] window ", frame.origin)
		t.ok(frame.origin.distance_to(Vector3(2197.69, 23.964, 32.672)) < 0.02, "window faces use chunk coordinates")
		t.ok(trim.multimesh.instance_count >= 160, "one batch for the village")
		t.ok(frame.basis.determinant() > 0.0, "window trim faces out")
	var linked := 0
	var valid := true
	for holder in w._instances.values():
		for m in holder.get_children():
			if m is MultiMeshInstance3D and not m.visibility_parent.is_empty():
				var far = m.get_node(m.visibility_parent)
				linked += 1
				valid = valid and far.multimesh.instance_count == m.multimesh.instance_count
				valid = valid and far.visibility_range_begin_margin > 0.0 and far.visibility_range_begin < m.visibility_range_end
				valid = valid and far.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				valid = valid and far.multimesh.mesh.surface_get_array_index_len(0) <= 64 * 3
	t.ok(linked > 20 and valid, "far meshes share tree transforms, keep shadows near and stay within 64 triangles (%d links)" % linked)
	t.ok(w.canopy.meshes.size() <= 20, "shared far mesh cache bounded by species")


func _contacts(t) -> void:
	var heel := Vector4(0, 1, 0, -0.07)
	var toe := Vector4(0, 1, 0, 0.14)
	t.eq(ActorPose.boot_plane(heel, toe), toe, "a riser lifts the toe")
	t.eq(ActorPose.boot_plane(toe, heel), toe, "a heel on the top tread stays supported")
	t.eq(ActorPose.boot_plane(heel, Vector4.ZERO), heel, "toe over an edge")
	t.eq(ActorPose.boot_plane(Vector4.ZERO, Vector4.ZERO), ActorPose.FLAT, "unsupported foot releases")
	t.ok(is_equal_approx(Debris.displaced(0.25), 0.15625), "submerged spherical cap")
	t.ok(is_equal_approx(Debris.displaced(0.8) + Debris.displaced(0.2), 1.0), "symmetric displaced volume")
	var air := Vector3(7, 16, 0)
	var chip := Debris.air_dv(air, 0.1, 0.04, 0.3)
	t.ok(chip.length() < air.length() and chip.length() > Debris.air_dv(air, 0.1, 1.0, 0.3).length(), "drag bounded and weight dependent")
	var v := Debris.entrainment(air, Vector3.ZERO, 0.1, 0.04, 1.0 / 60.0)
	t.ok(v.y > 22.0 / 60.0 and v.x > 0.0, "a light chip rises into a swirling updraft")
	t.ok(Debris.entrainment(air, Vector3.ZERO, 0.1, 3.0, 1.0 / 60.0).y < 22.0 / 60.0, "a heavy stone stays down")
	t.eq(Debris.entrainment(Vector3.RIGHT, Vector3.ZERO, 0.1, 0.1, 0.2), Vector3.ZERO, "no lift in the breeze")
	var near := Floes.load_at(Vector3(1.0, 0.31, 0.4), 1.5, 0.3)
	t.ok(near.y < 0 and near.z < 0 and near.x > 0, "ice gives way on the loaded edge")
	t.eq(Floes.load_at(Vector3(0, 2, 0), 1.5, 0.3), Vector3.ZERO, "a jump unloads the ice")
	var whole := {"load": Vector3.ZERO, "velocity": Vector3.ZERO}
	var split := whole.duplicate()
	Floes.settle(whole, near, 0.25)
	for i in 15:
		Floes.settle(split, near, 1.0 / 60.0)
	t.ok(whole.load.distance_to(split.load) < 1e-5, "ice spring is invariant across step sizes")
	var a := Vector3(-8, 3, 0)
	var d := Vector3(16, 0, 0)
	t.ok(Fusions.enter_funnel(a, d, 2.0, 6.0) < 0.5, "a single long tick crosses the funnel")
	t.eq(Fusions.enter_funnel(a + Vector3.UP * 5, d, 2.0, 6.0), 2.0, "a pass over the funnel misses")
	t.eq(Fusions.enter_funnel(Vector3(0, 4, 0), Vector3.DOWN, 2.0, 6.0), 0.0, "a vertical cast starts inside")


func _sweep(t, g) -> void:
	var p = g.sys("spells").proj
	var e = g.sys("elements")
	var w = g.sys("world")
	var a := Vector3(-455.0, w.height_at(-455, 150) + 35.0, 150.0)
	var b := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.08, 3, 3)
	b.add_child(shape)
	g.world_root.add_child(b)
	b.global_position = a + Vector3.RIGHT * 5.0
	await t.physics_frame
	var foes := []
	for x in [1.2, 3.3, 6.2]:
		foes.append(e.register({"kind": "creature", "pos": a + Vector3.RIGHT * x, "center": true,
			"radius": 0.32, "height": 1.6, "team": "enemy"}))
	var shot = p.spawn({"pos": a, "vel": Vector3.RIGHT * 80, "el": "ice", "radius": 0.2, "pierce": 3, "impact": _hit})
	p._step(shot, 0.10)
	t.eq(hits, ["reactor", "reactor", "body"], "two ordered contacts before a thin wall, none beyond")
	t.ok(not shot.alive and shot.pos.x < b.global_position.x, "pierce stops at the wall")
	for r in foes:
		e.unregister(r)
	hits.clear()
	shot = p.spawn({"pos": a + Vector3.BACK * 1.58, "vel": Vector3.RIGHT * 80, "el": "water", "radius": 0.4, "impact": _hit})
	p._step(shot, 0.10)
	t.eq(hits, ["body"], "core grazes a wall the centre ray misses")
	var flat = e.register({"kind": "creature", "pos": a + Vector3.RIGHT * 2.5, "center": true,
		"radius": 1.0, "height": 0.4, "team": "enemy"})
	t.ok(p._seg_reactor(a + Vector3.UP * 0.6, Vector3.RIGHT * 8, 8, flat, 0.1) < 0, "a low target does not block a high cast")
	e.unregister(flat)
	var spells = g.sys("spells")
	var owner := {"team": "player", "caster": "player"}
	var rear = spells.entities.spawn_tornado(a + Vector3.RIGHT * 10.4, owner).tornado
	hits.clear()
	shot = p.spawn({"pos": a, "vel": Vector3.RIGHT * 80, "el": "fire", "impact": _hit})
	p._step(shot, 0.10)
	t.ok(rear.tw.el == null and hits == ["body"], "the wall screens the rear funnel")
	var front = spells.entities.spawn_tornado(a + Vector3.RIGHT * 6.9, owner).tornado
	hits.clear()
	shot = p.spawn({"pos": a, "vel": Vector3.RIGHT * 80, "el": "fire", "impact": _hit})
	p._step(shot, 0.10)
	t.ok(front.tw.el == "fire" and rear.tw.el == null and hits.is_empty(), "the nearest funnel intercepts the spell first")
	spells.entities.clear()
	t.ok(front.tw == null and rear.tw == null and spells.fusions.tornadoes.is_empty(), "expired funnels release the fusion link")
	b.queue_free()
	p.clear()
	hits.clear()
	var water = g.sys("water")
	var pond = water.add_body(a.x, a.z, a.y, 6, 6)
	var floe = e.floes.freeze(a.x, a.z, 1.8, 2.0)
	t.ok(floe != null and is_equal_approx(floe.y, a.y), "ice forms on an elevated live pool")
	t.ok(floe.body is AnimatableBody3D and floe.mesh.get_parent() == floe.body, "the ice mesh rides the collider")
	e.floes.update(0.15)
	t.ok(floe.pr > 1.8 * 0.2 and floe.pr < 1.8 * 0.86, "the walkable disc grows with the spell")
	e.floes.clear()
	await t.physics_frame
	shot = p.spawn({"pos": a + Vector3(-5, -0.15, 0), "vel": Vector3.RIGHT * 100, "el": "fire", "impact": _hit})
	p._step(shot, 0.10)
	t.eq(hits, ["water"], "a lateral pass through a narrow pond splashes once")
	t.ok(absf(shot.pos.x - (a.x - 3.0)) < 0.025 and is_equal_approx(shot.pos.y, a.y), "splash attached to actual entry")
	water.remove_body(pond)
	p.clear()


func _traverse(t, g) -> void:
	var P = g.sys("player")
	var I = g.sys("input")
	var e = g.sys("elements")
	var o: Vector3 = P.use_arena()
	g.mode = "play"
	P.teleport(o + Vector3(4, 4, 0))
	P.yaw = PI / 2.0
	g.sys("camera").set_behind(P.yaw)
	g.sys("camera").snap()
	for i in 12:
		await t.physics_frame
	var spells = g.sys("spells")
	spells._update_aim()
	t.ok(is_same(P.aim, spells.aim) and P.aim.point.is_finite(), "the beam follows the live aiming solution")
	I.sim_move(0, 1)
	I.sim_down("sprint")
	var peak := 0.0
	var dip := 0.0
	var first := false
	var second := false
	var ticks := 0
	for i in 90:
		await t.physics_frame
		var q: Vector3 = P.pos - o
		peak = maxf(peak, q.y)
		dip = maxf(dip, P.step_vis)
		if P.actor.pose.support > 0.28 and P.speed > 6.6:
			ticks += 1
		if q.x > 7.5 and q.x < 8.5 and q.y > 2.2:
			first = true
		if q.x > 10.5 and q.x < 11.5 and q.y > 2.40:
			second = true
		if q.x > 12.7:
			break
	I.sim_release_all()
	print("  [canopy] stairs ", P.pos - o, " peak ", peak, " drop ", dip, " support ", ticks)
	t.ok(first and second, "live controller clears the 25 cm and 45 cm treads")
	t.ok(ticks > 8, "running retains reduced support through contact")
	t.ok(dip > 0.02 and dip <= 0.31, "lower tread eases the body without moving the collider")
	if e.player_r:
		e.player_r.muddy = 1.0
		t.ok(is_equal_approx(P._stride_factor(), 0.45), "mud affects actual player movement")
		e.player_r.muddy = 0.0
		e.player_r.chilled = 1.0
		t.ok(is_equal_approx(P._stride_factor(), 0.7), "chill affects stride")
		e.player_r.frozen = 0.5
		I.sim_move(0, 1)
		I.sim_down("sprint")
		I.sim_down("broom")
		await t.physics_frame
		t.ok(P._stride_factor() == 0.0 and P._I.wish == 0.0 and not P.sprinting and not P.on_broom, "ice blocks stride and mount input")
		I.sim_release_all()
		e.player_r.chilled = 0.0
		e.player_r.frozen = 0.0
	P.use_world()


func _effects(t, g) -> void:
	var fx = g.sys("fx")
	fx.clear()
	var at: Vector3 = g.camera.global_position + Vector3.FORWARD
	for element in fx.MOTIF:
		var mesh: ArrayMesh = fx.shapes._mesh(fx.MOTIF[element])
		var arrays := mesh.surface_get_arrays(0)
		var valid := mesh.surface_get_array_index_len(0) > 36
		for p in arrays[Mesh.ARRAY_VERTEX]:
			valid = valid and p.is_finite() and p.length() < 2.5
		t.ok(valid, "bounded strip mesh for " + element)
	g.emit("element:combo", {"pos": at, "els": ["water", "ice"], "quiet": true})
	t.eq(fx.shapes.counts(), 0, "silent ticks stay quiet")
	for i in 5:
		g.emit("element:combo", {"pos": at, "els": ["water", "ice"]})
	t.eq(fx.shapes.counts(), 2, "one two-colour response to a chain")
	fx.step(1.0)
	t.eq(fx.shapes.counts(), 0, "the reaction returns both slots")
	var steam = fx.shape({"kind": "vapour", "pos": at, "radius": 6.0, "height": 2.0, "life": 0.6})
	t.ok(steam.node.scale.y < steam.node.scale.x, "steam height is independent of its radius")
	fx.clear()


func run(t) -> void:
	_contacts(t)
	await t.boot()
	var g = t.root.get_node("G")
	_world(t, g.sys("world"))
	_effects(t, g)
	await _sweep(t, g)
	await _traverse(t, g)
	# Returning from the stairs arena starts the town crowd bake. Let the
	# outstanding animation jobs release their temporary rigs before exit.
	await t.frames(2)
	for id in ["city", "folk"]:
		var mod = g.sys("life").modules.get(id)
		if mod and mod.phase == "loading":
			await mod.load_now()
	await t.frames(2)
