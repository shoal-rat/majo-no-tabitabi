extends RefCounted
## Coverage for the presentation layer, independent of damage and hit stop.
const Ink := preload("res://systems/fx/spellwork.gd")
const Lines := preload("res://systems/fx/spell_lines.gd")
const Book := preload("res://systems/spells/book.gd")


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var fx = g.sys("fx")
	var s = g.sys("spells")
	var ink = fx.work
	var p: Vector3 = g.camera.global_position - g.camera.global_basis.z * 5.0
	fx.clear()
	var sw := Lines.new().swallow()
	t.ok(sw.get_aabb().get_volume() > 0.01, "the paper projectile has a keel and folded wings")
	t.eq(ink.meshes.size(), Ink.DESIGN.size(), "the stroke library is complete")
	for k in Ink.DESIGN:
		var mesh: ArrayMesh = ink.meshes[k]
		t.ok(mesh != null and mesh.get_surface_count() == 1, k + " is one draw")
		var a := mesh.surface_get_arrays(0)
		var valid: bool = a[Mesh.ARRAY_INDEX].size() % 3 == 0
		for v in a[Mesh.ARRAY_VERTEX]:
			valid = valid and v.is_finite()
		for i in a[Mesh.ARRAY_INDEX]:
			valid = valid and i >= 0 and i < a[Mesh.ARRAY_VERTEX].size()
		t.ok(valid, k + " has finite vertices and valid triangles")
		ink.play(k, p, Vector3.ZERO, 1.0, 0.5)
		ink.update(0.1, 0.1, null)
		t.ok(ink._live[0].node.transform.is_finite(), k + " tolerates a zero normal")
		ink.clear()
	_check_impacts(t, g, fx, p)
	var forms := 0
	for id in s.LIST_IDS:
		for f in ["small","big"]:
			if not Book.BOOK[id].has(f):
				continue
			forms += 1
			t.ok(Ink.PALETTE.has(id), "palette for %s/%s" % [id,f])
			var e := {"spell":id,"form":f,"pos":p,"dir":Vector3.UP,"team":"player"}
			ink.cast(e)
			if id not in ["guard","shikigami"]:
				t.eq(ink.count(), 1, "%s/%s draws at release" % [id,f])
			ink.clear()
	t.eq(forms, 20, "all types in the spell book")
	var c := {"spell":"charm","form":"small","pos":p,"dir":Vector3.RIGHT,"team":"player"}
	for i in 3:
		g.emit("spell:cast", c)
		t.eq(ink._live[i].kind, Ink.BEATS[i], "ordinary shot %d" % i)
	fx.step(1.2)
	t.eq(ink.count(), 0, "strokes expire in game time")
	fx.flourish("wings", p, Vector3.FORWARD, 1.0, 0.5, "", "", Vector3(0, 0, -8.0))
	fx.step(0.25)
	t.ok(absf(ink._live[0].p.z - p.z + 2.0) < 0.01, "the first beat of the wings goes along with her")
	ink.clear()
	g.emit("spell:cast", c)
	t.eq(ink._live[0].kind, "flick", "pause resets rhythm")
	ink.clear()
	g.emit("spell:cast", {"spell":"moon","pos":p,"failed":true})
	t.eq(ink.count(), 0, "a missed grasp has no release flourish")
	s.arts.start_guard({"caster":"player"})
	fx.step(0.05)
	t.ok(ink._guard.visible and ink._guard.position.is_equal_approx(s.arts._guard_center()), "shield follows gameplay")
	s.arts.stop_guard()
	fx.step(0.02)
	t.ok(not ink._guard.visible, "no shield after release")
	g.emit("spell:clash", {"a":"guard","b":"fire","pos":p,"result":"reflect"})
	t.eq(ink.count(), 1, "one clash draws both pigments")
	g.emit("element:combo", {"els":["fire","water"],"pos":p,"quiet":true})
	t.eq(ink.count(), 1, "quiet ticks suppressed")
	for i in 2:
		g.emit("element:combo", {"els":["fire","water"],"pos":p})
	t.eq(ink.count(), 2, "one flourish per reaction beat")
	fx.flourish("water",p + Vector3.UP*2000,Vector3.UP,2.0,0.5)
	t.eq(ink.count(), 2, "distant impacts culled")
	var piece := RigidBody3D.new()
	g.world_root.add_child(piece)
	piece.global_position = p
	fx._thread({"body":piece})
	fx._tied({"body":piece})
	fx._snip({"body":piece})
	t.eq(ink.count(), 5, "grab, tie and cut use separate strokes")
	piece.queue_free()
	fx.burst("broom_call",p)
	t.eq(ink.count(), 6, "summoning the broom")
	for i in 100:
		ink.play("cross",p,Vector3.UP,1.0,0.5)
	t.eq(ink.count(), ink.cap, "the budget is hard")
	fx.clear()
	t.eq(ink.count(), 0, "clear drops all effects")
	t.eq(ink._pool.size(), ink.cap, "all the nodes can be reused")

func _check_impacts(t, g, fx, p: Vector3) -> void:
	var ink = fx.work
	var forms = g.sys("spells").forms
	var cam: Camera3D = g.camera
	ink.play("quill", cam.global_position - cam.global_basis.z * 1.2, Vector3.RIGHT, 1.3, 0.3)
	t.ok(ink._live[0].size < 0.62, "point blank quill cannot cover the target")
	ink.clear()
	ink.play("quill", cam.global_position - cam.global_basis.z * 42.0, Vector3.RIGHT, 1.3, 0.3)
	t.ok(is_equal_approx(ink._live[0].size, 1.3), "distant quill retains its reach")
	ink.clear()
	ink.play("inferno", p, Vector3.UP, 6.65, 1.0)
	var pressure = ink._live[0]
	ink.update(0.18,0.18,null)
	var low: Basis = pressure.node.basis
	ink.update(0.56,0.38,null)
	var high: Basis = pressure.node.basis
	t.ok(low.x.length() > 2.0 * low.y.length(), "the initial explosion runs across the floor")
	t.ok(high.y.length() > low.y.length() * 2.0, "thermal plume rolls up after impact")
	t.ok(pressure.node.position.y-p.y < 0.65, "no floating high halo")
	var jet := false
	var arrays: Array = ink.meshes.inferno.surface_get_arrays(0)
	for v in arrays[Mesh.ARRAY_COLOR]:
		jet = jet or (v.g > 0.18 and v.g < 0.32)
	t.ok(jet and arrays[Mesh.ARRAY_INDEX].size() < 6000, "folded tongues, one draw within the flame budget")
	ink.clear()
	var plane := Vector3(0.26, 0.93, -0.07).normalized()
	forms._water_lip(p, plane, {"water":false, "ground":true})
	t.eq(ink.count(), 1, "one crown at the contact")
	if ink.count():
		var top = ink._live[0]
		t.ok(top.frame.y.is_equal_approx(plane), "bank normal sets the splash plane")
		ink.update(0.23,0.23,null)
		var rise: Basis = top.node.basis
		ink.update(0.55,0.32,null)
		var fall: Basis = top.node.basis
		t.ok(fall.x.length() > rise.x.length() and fall.y.length() < rise.y.length() * 0.6,
			"the rim moves outward as the crest falls")
	fx.clear()
	var sky := p + Vector3.UP * 43.0
	forms._water_lip(sky, Vector3.LEFT, {"water":false,"ground":false})
	t.eq(ink.count(), 0, "an airborne hit cannot grow a vertical ring")
	var e = g.sys("elements")
	var caster = e.register({"pos":sky, "team":"player", "material":"flesh", "kind":"creature"})
	var victim = e.register({"pos":sky+Vector3.RIGHT*2.0, "team":"enemy", "material":"flesh", "kind":"creature"})
	var event := {"team":"player", "spell":"water", "no_ground":true}
	e.apply("water",sky,3.8,1.0,event)
	t.ok(e.st(caster,"wet") > 0.0 and e.st(victim,"wet") > 0.0, "both stay wet for later reactions")
	t.eq(fx.stats().bursts, 1, "only the newly drenched bystander gets a secondary spray")
	e.apply("water",sky,3.8,1.0,event)
	t.eq(fx.stats().bursts, 1, "refreshing an existing status adds no new splash")
	e.unregister(caster)
	e.unregister(victim)
	fx.clear()
