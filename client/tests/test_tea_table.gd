extends RefCounted
## Sit, get up and resit across story beats, with an old walk straight
## past Fran's shoulder. Inspect the deformed cloth, not just its AABB.
const Route := preload("res://tests/story/route.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Chapter := "apprentice"
const LINING := preload("res://actors/lap_drape.gd").DARK      # its place on the silk sheet
var _pending := false
var _seat_samples := 0
var _seat_bottom := INF
var _tests := 0
var _cuts := 0
var _wrist := 0.0
var _feet := Vector2(INF, INF)
var _coach


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to(Chapter, "c_e1_day4")
	await r.f(10)
	var e = Stage.of(r.S)
	var meal = e.props.breakfast
	var table: Vector3 = e.place("c_e1_table")
	var seat: Vector3 = e.place("c_e1_tableFran")
	await r.place(seat + Vector3(0.71, 0, -0.21))
	await r.wait(1.00)
	var n = r.g.sys("cast").get_npc("fran")
	r.ok(meal.jar.visible and not meal.dishes.visible, "the glass jar is where she lends it")
	r.ok(r._story_offered(), "old walk around the side still meets the host")
	r.ok(absf(r.S.ground(table.x, table.z) - table.y - 0.798) < 0.025, "table top meets her boots")
	r.ok(absf(r.S.ground(seat.x, seat.z) - seat.y - 0.465) < 0.025, "stool has a seat")
	r.eq(n.actor.current, "sit", "the seated loop plays")
	r.ok(n.wand and not n.wand.visible, "empty palms at breakfast")
	r.ok(n.folds and n.actor.pose.seated_lap > 0.98, "let the arms rest on top of the lap")
	r.ok(absf(n.cur_yaw) < 0.05 and n.sep.is_zero_approx(), "no pivot past her right shoulder")
	_coach = n
	_pending = true
	n.actor.skeleton.skeleton_updated.connect(_sample)
	await r.f(6)
	n.actor.skeleton.skeleton_updated.disconnect(_sample)
	r.ok(_wrist > 0.656, "a resting wrist clears the pleats (%.3f m)" % _wrist)
	r.ok(_tests > 1000 and not _pending, "sample the visible lap and the underside")
	r.eq(_cuts, 0, "no sample cuts the wood or the ground")
	await _pupil(r, e, meal, table)
	await r.place(seat + Vector3(-0.74, 0, -0.48))
	await r.wait(0.52)
	r.ok(absf(n.cur_yaw) < 0.05 and n.sep.is_zero_approx(), "still seated from her left")
	r.Q.debug_skip_to(Chapter, "request")
	await r.wait(0.74)
	r.ok(n.actor.current == "sit_ground" and not n.wand.visible, "sitting in the meadow")
	r.ok(n.folds._pieces.size() == 5 and n.folds._amount.y > 0.98 and n.actor.pose.seated_lap < 0.01, "support under the high knee")
	r.ok(n.holder.basis.y.dot(Vector3.UP) < 0.998 and n.actor.pose.seated_grass > 0.99, "the seated pose rests on the local slope")
	n.actor.skeleton.skeleton_updated.connect(_on_hill, CONNECT_ONE_SHOT)
	await r.f(5)
	r.ok(_feet.abs().x < 0.013 and _feet.abs().y < 0.013, "both boots meet the grass (%s m)" % _feet)
	r.Q.debug_skip_to(Chapter, "c_e1_day9")
	await r.wait(0.70)
	r.ok(meal.dishes.visible and not meal.jar.visible, "the jar yields to breakfast")
	r.ok(n.actor.pose.seated_lap > 0.98 and n.folds._pieces.size() == 5, "keys are reused")
	r.ok(meal.share(r.P), "seated for the ninth morning")
	meal.serve("c_e1_day9")
	r.ok(meal.dishes.position.z > 0.15 and meal.plate.start(r.P.actor, "slide"), "reach for the plate")
	await r.wait(0.52)
	r.ok(meal.dishes.position.z < 0.15 and meal.plate.time > 0.0, "the plate travels along the linen")
	r.ok(meal.cups.position == Vector3.ZERO, "the cups stay with their owners")
	await r.wait(0.92)
	r.ok(meal.dishes.position.z < -0.15 and r.P.actor.reach.R == null, "release the bread across the table")
	r.P.stage_seat()
	r.Q.debug_skip_to(Chapter, "c_e1_drill")
	await r.wait(0.92)
	r.ok(n.actor == null or n.folds == null or n.folds._amount.is_zero_approx(), "original skin after rising")
	_coach = null
	r.inp.sim_release_all()


## Walk in behind the teacher, as one does when returning from the
## woodpile. Neither the dialogue camera nor attention may use that
## off-stage approach once the calendar cuts to breakfast.
func _pupil(r, e, meal, table: Vector3) -> void:
	var p = r.P
	var approach: Vector3 = p.pos
	var heading: float = p.yaw
	r.ok(meal.share(p), "the apprentice uses her live sitting clip")
	await r.wait(0.22)
	var mark := table + Vector3(0, 0, 0.762)
	r.ok(p.talk_mark().slide(Vector3.UP).distance_to(mark.slide(Vector3.UP)) < 0.01, "on the opposite bench")
	r.ok(p.visual_pos == p.talk_mark() and p._visual.basis.z.dot(Vector3.FORWARD) > 0.99, "looks across the table")
	r.ok(p.actor.current == "sit" and p.actor.pose.seated_lap > 0.99, "lower body and hands agree")
	r.ok(p.pos.distance_to(approach) < 0.005 and is_equal_approx(p.yaw, heading), "the save stays on the path")
	p.actor.skeleton.skeleton_updated.connect(_sample_folds.bind(p, mark), CONNECT_ONE_SHOT)
	await r.f(2)
	r.ok(_seat_samples > 320, "both pleated layers and embroidered binding are sampled")
	r.ok(_seat_bottom >= 0.466 and _seat_bottom < 0.49, "on top of the planks (%.4f m)" % _seat_bottom)
	r.ok(p.actor.bone_pos("head").y - table.y < 1.18, "seated head height")
	p.stage_seat()
	r.ok(p.actor.current != "sit" and p.actor.pose.seated_lap == 0.0, "standing hands on exit")
	r.ok(p.talk_mark() == p.pos and p.visual_pos == p.pos, "return to the approach")
	r.ok(meal.share(p), "a new conversation can sit again")
	e.abort()
	r.ok(p.talk_mark() == p.pos and p.actor.pose.seated_lap == 0.0, "interrupting the scene frees the rig")
	p.stage_seat()
	r.ok(meal.share(p), "ready after re-entry")
	p.teleport(approach)
	r.ok(p.talk_mark() == p.pos and p.actor.current != "sit", "no stale seat after a load")


func _sample_folds(p, seat: Vector3) -> void:
	var sk: Skeleton3D = p.actor.skeleton
	var local := Transform3D(Basis.IDENTITY, -seat) * sk.global_transform
	for node: MeshInstance3D in p.actor._seat_panels:
		var jobs: Array[Transform3D] = []
		var skin := node.skin
		for i in skin.get_bind_count():
			var name := skin.get_bind_name(i)
			var bone := sk.find_bone(name) if name != "" else skin.get_bind_bone(i)
			jobs.append(local * sk.get_bone_global_pose(bone) * skin.get_bind_pose(i) if bone >= 0 else Transform3D.IDENTITY)
		for s in node.mesh.get_surface_count():
			var a := node.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var stride := b.size() / v.size()
			for i in v.size():
				if s == 0 and absf(uv[i].y - LINING.y) < 0.0001 and uv[i].x < 0.05:      # it goes with her thighs, out of sight between them and the wood
					continue
				var point := Vector3.ZERO
				for j in range(i * stride, (i + 1) * stride):
					point += (jobs[b[j]] * v[i]) * w[j]
				if absf(point.z) < 0.17 and point.y < 0.56:
					_seat_samples += 1
					_seat_bottom = minf(_seat_bottom, point.y)


func _sample() -> void:
	if not _pending:
		return
	_pending = false
	var sk: Skeleton3D = _coach.actor.skeleton
	var local: Transform3D = Transform3D(Basis.IDENTITY, -_coach.pos) * sk.global_transform
	# Outside skeleton_updated the engine restores the pre-modifier pose.
	_wrist = minf(_coach.actor.bone_pos("handR").y, _coach.actor.bone_pos("handL").y) - _coach.pos.y
	for node: MeshInstance3D in _coach.folds._pieces:
		var skin := node.skin
		var bones: Array[Transform3D] = []
		for i in skin.get_bind_count():
			var name := skin.get_bind_name(i)
			var bone_id := sk.find_bone(name) if name != "" else skin.get_bind_bone(i)
			bones.append(local * sk.get_bone_global_pose(bone_id) * skin.get_bind_pose(i) if bone_id >= 0 else Transform3D.IDENTITY)
		var a := node.mesh.surface_get_arrays(0)
		var key := node.mesh.surface_get_blend_shape_arrays(0)[0] as Array
		var v: PackedVector3Array = key[Mesh.ARRAY_VERTEX]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var tri: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var stride := b.size() / v.size()
		for i in v.size():
			var p := Vector3.ZERO
			for j in range(i * stride, (i + 1) * stride):
				p += (bones[b[j]] * v[i]) * w[j]
			v[i] = p
			_check(p)
		for j in range(0, tri.size(), 3):
			var x := v[tri[j]]
			var y := v[tri[j+1]]
			var z := v[tri[j+2]]
			if minf(x.y, minf(y.y, z.y)) < 0.51:
				for u in 7:
					for h in 7 - u:
						_check(x + (y - x) * (u / 6.0) + (z - x) * (h / 6.0))


func _on_hill() -> void:
	var sk: Skeleton3D = _coach.actor.skeleton
	var shoe := sk.get_node("fran_leather") as MeshInstance3D
	var skin := shoe.skin
	var posed: Array[Transform3D] = []
	for i in skin.get_bind_count():
		var id := sk.find_bone(skin.get_bind_name(i))
		posed.append(sk.global_transform * sk.get_bone_global_pose(id) * skin.get_bind_pose(i) if id >= 0 else Transform3D.IDENTITY)
	var a := shoe.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var stride := b.size() / v.size()
	var world = G.sys("world")
	for i in v.size():
		var p := Vector3.ZERO
		for j in range(i * stride, (i + 1) * stride):
			p += (posed[b[j]] * v[i]) * w[j]
		var side := 0 if v[i].x < 0.0 else 1
		_feet[side] = minf(_feet[side], p.y - world.height_at(p.x, p.z))


func _check(p: Vector3) -> void:
	if p.y > 0.56:
		return
	_tests += 1
	if p.y < -0.006 or (absf(p.x) < 0.346 and absf(p.z) < 0.1695 and p.y > 0.392 and p.y < 0.466):
		_cuts += 1
