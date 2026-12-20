extends RefCounted
## The scene accepts ordinary spells sent by the player. Keep one
## aim correction for the lens, a separate physical ray for the hand,
## and a single permanent answer if a save interrupts the gust.
const Route := preload("res://tests/story/route.gd")
const Synthesis := preload("res://systems/audio/synth.gd")
const TEST_DIR := "user://test_wind_roses/"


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
	r.Q.debug_skip_to("apprentice","practice")
	var scenes = r.S.scenes
	var first: Vector3 = scenes.star_pos(0)
	var seat: Vector3 = r.S.anchor("c_e1_nightFran")
	await r.place(seat+Vector3(2.5,0,-0.9))
	r.P.yaw = -1.98
	r.sv.write(true)
	await r.sv.flow.start_journey("continue")
	await r.f(14)
	var lens: Camera3D = r.g.camera
	var dir := (first-lens.global_position).normalized()
	r.ok((-lens.global_basis.z).dot(dir)>0.96,"the wind rose is in view even from the old stargazing save")
	r.ok(Vector3(sin(r.P.yaw),0,cos(r.P.yaw)).dot(dir)>0.94,"she stands facing the lesson")
	var held: float = r.cam.yaw+0.89
	r.cam.yaw = held
	await r.f(8)
	r.ok(absf(angle_difference(held,r.cam.yaw))<0.015,"the free camera belongs to the player")
	await r.place(first + Vector3.BACK*5)
	await r.f(10)
	var roses = scenes.practice
	r.ok(r.step()=="practice" and roses.roses.size()==3,"all three roses stand in the field")
	if roses.roses.size()==3:
		await _play(r,roses)
	r.inp.sim_release_all()
	if r.cam:
		r.cam.release()
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.ok(not r.g.sys("spells").wind_focus.is_valid() and not scenes.stars.visible,"no old target in the next journey")
	r.sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	r.sv.dir = folder
	r.sv.disabled = disabled
	r.sv.started = false


func _play(r,roses) -> void:
	var shape: ArrayMesh = roses.roses[0].mesh
	var tri_count := shape.surface_get_array_index_len(0)/3
	r.ok(shape.get_surface_count()==1 and tri_count<3200 and tri_count>420,"one modest surface per rose")
	r.ok(roses.roses.all(func(rose): return rose.visible and rose.mesh==shape),"one shared mould")
	var bell := Synthesis.render("rose_chime",24000)
	r.ok(bell.stereo and bell.get_length()>0.77 and r.g.sys("audio").has("rose_chime"),"the wind has a stereo answer")
	var sp = r.g.sys("spells")
	var first: Vector3 = roses.spots[0]
	await r.aim_at(first)
	var hand: Vector3 = sp.hand_pos()
	var dir := (first-hand).normalized()
	r.ok(sp.wind_focus.is_valid() and sp.wind_focus.call(hand,dir).dot(dir) > 0.999,"lens and hand converge on the first rose")
	var cast := {"caster":"player","team":"player","pos":hand,"dir":dir,"spell":"wind"}
	for bad in [{"failed":true},{"prop_miss":true},{"caster":"npc"},{"team":"enemy"},{"spell":"fire"},
			{"dir":-dir},{"dir":Vector3.ZERO},{"pos":first-dir*35.2}]:
		r.g.emit("spell:cast",cast.merged(bad,true))
	r.ok(not roses.launch(hand, Vector3.INF, r.S.vars()),"an unavailable direction is not a gust")
	r.ok(roses.pending.is_empty() and roses.active==0,"a bad cast cannot light a star")
	var wall := StaticBody3D.new()
	var slab := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(3.0,4.0,0.2)
	slab.shape = block
	wall.add_child(slab)
	r.g.world_root.add_child(wall)
	wall.global_position = hand.lerp(first,0.64)
	await r.f(4)
	r.ok(sp.wind_focus.call(hand,dir).is_zero_approx(),"no aim help through a wall")
	r.g.emit("spell:cast",cast)
	r.ok(roses.pending.is_empty(),"no direct credit through a wall")
	wall.queue_free()
	await r.f(5)
	var before: int = r.sv.writes
	sp.cast("wind","small",{"origin":hand,"dir":dir})
	r.ok(not roses.pending.is_empty() and roses.active==0,"let the gust reach the mark")
	var shot: Dictionary = roses.pending
	r.g.emit("spell:cast",cast)
	r.ok(is_same(shot,roses.pending),"do not restart the same gust")
	r.sv.write(true)
	r.ok(r.sv.writes==before+1 and roses.active==1 and roses.pending.is_empty(),"one write during flight, one answer")
	await r.sv.flow.start_journey("continue")
	await r.f(18)
	r.ok(r.sv.loaded and r.step()=="practice" and roses.active==1 and not roses.roses[0].visible,"the second rose wakes on Continue")
	r.eq(r.S.target(r.S.current()),roses.spots[1],"the quest marker and the next star agree")
	for i in [1,2]:
		var aim: Vector3 = roses.spots[i]
		await r.place(aim+Vector3.BACK*5.0)
		await r.aim_at(aim)
		var origin: Vector3 = sp.hand_pos()
		sp.cast("wind","small",{"origin":origin,"dir":(aim-origin).normalized()})
		r.ok(await r.until(func(): return roses.active > i or r.step()=="duel",0.6),"the next rose turns to the wind")
	if r.cam:
		r.cam.release()
	r.ok(await r.until(func():return r.step()=="duel",0.8),"the third note goes straight into the bout")
	await r.wait(0.55)
	r.ok(not r.S.scenes.stars.visible and not sp.wind_focus.is_valid(),"all petals and aim overrides leave the field")
