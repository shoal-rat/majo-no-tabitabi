extends RefCounted
## Cross two actual reloads, approach under continuous movement and speak
## from beside the table. Do not place the player on top of the speaker.
const Route := preload("res://tests/story/route.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const SLOT := "user://test_yard_table/"
var _samples := 0
var _cuts := 0
var _seat_low := INF


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var sv = r.sv
	var folder: String = sv.dir
	var disabled: bool = sv.disabled
	sv.dir = SLOT
	sv.disabled = false
	sv.erase()
	await sv.flow.start_journey("new")
	await r.f(12)
	var center: Vector3 = r.S.anchor("c_e1_yard")
	var raw: Dictionary = sv.state.duplicate(true)
	# Real old saves have both shapes: no height, or a position down
	# on the paving. The first snap may happen before or after furnishing.
	for y in [null, 0.0]:
		raw.player.merge({"x": center.x, "z": center.z, "y": center.y if y != null else null, "yaw": 0.725}, true)
		r.ok(sv._write_text(sv.save_path(), JSON.stringify(raw)), "old save fixture")
		await sv.flow.start_journey("continue")
		await r.f(24)
		var local: Vector3 = r.P.pos - center
		r.ok(sv.loaded and local.length() > 1.4 and local.length() < 2.1 and absf(local.y) < 0.05,
			"stand clear on the paving (%s saved), now %s" % [y, local])
		r.ok(absf(r.P.yaw - 0.725) < 0.01, "facing survives recovery")
	var root: Node3D = Stage.of(r.S).props.yard
	for p: Vector3 in [Vector3.ZERO, Vector3(-0.4, 0, -0.78), Vector3(0.5, 0, 0.78), Vector3(1.25, 0, -0.2)]:
		var at := center + p
		var h: float = r.P.ground_y_at(at.x, at.z, center.y + 3.2) - center.y
		var target := 2.52 if p.x > 1.1 else (0.799 if p.z == 0 else 0.476)
		r.ok(absf(h - target) < 0.005, "solid furniture at %s (%s m)" % [p, h])
		r.P.teleport(at + Vector3.UP * 0.015, false)
		Stage.Props.Yard.recover(root, r.P, {"y": at.y})
		r.ok(r.P.pos.distance_to(at) > 0.48 and absf(r.P.pos.y - center.y) < 0.04, "clear %s" % p)
		# The table overhangs the inner part of the bench. Stand where the
		# body actually clears it, on the outside slat.
		if target == 0.476:
			at.z += 0.064 * signf(p.z)
		r.P.teleport(at + Vector3.UP * (target + 0.003), false)
		var top: Vector3 = r.P.pos
		Stage.Props.Yard.recover(root, r.P, {"y": top.y})
		r.ok(r.P.pos.is_equal_approx(top), "keep a valid landing at %s" % top)
	r.Q.debug_skip_to("apprentice", "c_e1_dinner")
	await r.place(center + Vector3(-0.4, 0.0, 3.2))
	await r.f(45)
	var cast = r.g.sys("cast")
	var mother = cast.get_npc("mother")
	var father = cast.get_npc("father")
	for i in 74:
		r.cam.yaw = 0.0
		r.inp.sim_move(0.0, 1.0)
		await r.f()
	r.inp.sim_release_all()
	await r.f(5)
	var stop: Vector3 = r.P.pos - center
	r.ok(stop.z > 1.30 and stop.z < 1.43 and absf(stop.y) < 0.05, "walk up without auto-climbing the bench (%s)" % stop)
	await r.place(center + Vector3(-1.62, 0, -0.79))
	await r.f(24)
	r.ok(r._story_offered(), "meet her beside her bench")
	for n in [mother, father]:
		var who: String = n.id
		var seat: Vector3 = r.S.anchor(n.anchor)
		r.ok(n.actor and n.pose == "sit" and n.actor.current == "sit", who + " seated")
		r.ok(n.pos.distance_to(seat) < 0.005 and n.sep.is_zero_approx(), who + " at the actual seat")
		var yaw := 0.0 if n == mother else PI
		r.ok(absf(wrapf(n.cur_yaw - yaw, -PI, PI)) < 0.01, who + " faces the table")
		r.ok(absf(n.holder.global_position.y - seat.y - 0.034) < 0.002, who + " feet aligned with paving")
	if mother.actor and mother.folds:
		mother.actor.skeleton.skeleton_updated.connect(_lap.bind(mother), CONNECT_ONE_SHOT)
		await r.f(5)
	r.ok(_samples > 1200 and _seat_low < 0.49, "skirt supported at %.3f m" % _seat_low)
	r.eq(_cuts, 0, "no seated cloth through the bench or the front rail")
	await _toast(r, father.actor, mother.actor)
	cast.gesture("father", "nod")
	await r.f(7)
	r.eq(father.actor.current, "sit", "a nod does not stand him up")
	r.inp.sim_tap("interact")
	await r.f(6)
	await r.read(func(): return r.step() != "c_e1_dinner")
	r.eq(r.step(), "c_e1_room", "meal conversation works from ground level")
	for id in ["c_e1_home", "c_e1_pack", "c_e1_mirror"]:
		r.Q.debug_skip_to("apprentice", id)
		await r.f(49)
		r.ok(father.actor and father.actor.current == "sit" and father.anchor == "c_e1_yardFather", "still seated at " + id)
		if id == "c_e1_pack":
			var shelf: Vector3 = r.S.target(r.S.current())
			r.ok(shelf.z - r.S.anchor("c_e1_window").z > 1.4, "packing uses the indoor books")
			r.ok(r.Q.targets("apprentice")[0].z > shelf.z + 10, "from outside, the first pin is on the doorway")
			await r.place(r.S.anchor("c_e1_window") + Vector3.FORWARD)
			r.ok(r.S._step_pos(null) == null, "the travel volume cannot be taken through the wall")
			await r.place(shelf + Vector3.BACK * 1.75)
			r.ok(r.S._step_pos(null) == shelf and r.Q.targets("apprentice")[0] == shelf, "inside, aim and pickup use the same shelf")
		if id == "c_e1_mirror":
			r.ok(mother.actor and mother.actor.current != "sit" and mother.actor.pose.seated_lap < 0.01, "unfold on rising")
	r.inp.sim_release_all()
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT))
	sv.dir = folder
	sv.disabled = disabled
	sv.started = false


func _toast(r, father, mother) -> void:
	var service = Stage.of(r.S).props.supper
	var cups: Dictionary = service.cups
	r.ok(service.seat(r.P), "sit at the third place setting")
	await r.f(6)
	r.ok(not service.serve("mother", null, mother), "there is no toast on the first reply")
	r.ok(service.serve("father", "cheer", father), "the scripted toast owns a real cup")
	await r.f(61)
	var mug = cups.father
	r.ok(father.current == "sit" and mug._carrying, "an upper-body toast")
	r.ok(mug.piece.position.y - mug.rest.origin.y > 0.22, "the tea leaves the table")
	father.skeleton.skeleton_updated.connect(_handle.bind(mug), CONNECT_ONE_SHOT)
	await r.f(3)
	r.ok(_handle_error < 0.002, "the rim follows the final wrist, not just its target")
	r.ok(service.serve("mother", null, mother), "she answers with her own cup")
	await r.f(61)
	r.ok(cups.mother._carrying and cups.mother.piece.position.y > 0.94, "a lower answering toast (%.3f m)" % cups.mother.piece.position.y)
	r.ok(service.serve("elaina", null, r.P.actor), "a sip with the free hand")
	await r.f(68)
	r.ok(cups.elaina._carrying and cups.elaina.piece.rotation.x > 0.15, "tip the rim to drink")
	r.ok(mug.time < 0.0 and mug.piece.transform.is_equal_approx(mug.rest) and father.reach.R == null,
		"put the cup back in its own saucer")
	service.clear()
	for cup in cups.values():
		r.ok(cup.time < 0.0 and cup.piece.transform.is_equal_approx(cup.rest), "skip resets an in-flight cup")
	r.ok(mother.reach.R == null and r.P.actor.reach.L == null, "skip frees both hands")
	r.P.stage_seat()


var _handle_error := INF


func _handle(mug) -> void:
	var wrist: Transform3D = mug._sk.global_transform * mug._sk.get_bone_global_pose(mug._wrist)
	_handle_error = (wrist * (mug._hold.grip as Vector3)).distance_to(mug.piece.to_global(mug._offset))


func _lap(n) -> void:
	var sk: Skeleton3D = n.actor.skeleton
	var from_skin: Transform3D = Transform3D(Basis.IDENTITY, -n.pos) * sk.global_transform
	for item: MeshInstance3D in n.folds._pieces:
		var transforms: Array[Transform3D] = []
		var skin := item.skin
		for i in skin.get_bind_count():
			var name := skin.get_bind_name(i)
			var id := sk.find_bone(name) if name != "" else skin.get_bind_bone(i)
			transforms.append(from_skin * sk.get_bone_global_pose(id) * skin.get_bind_pose(i) if id >= 0 else Transform3D.IDENTITY)
		var arrays := item.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = item.mesh.surface_get_blend_shape_arrays(0)[0][Mesh.ARRAY_VERTEX]
		var b: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var tri: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var stride := b.size() / v.size()
		for i in v.size():
			var p := Vector3.ZERO
			for j in range(i * stride, (i + 1) * stride):
				p += (transforms[b[j]] * v[i]) * w[j]
			v[i] = p
			_sample(p)
		for j in range(0, tri.size(), 3):
			var a := v[tri[j]]
			var x := v[tri[j + 1]] - a
			var y := v[tri[j + 2]] - a
			for u in 5:
				for h in 5 - u:
					_sample(a + x * (u * 0.25) + y * (h * 0.25))


func _sample(p: Vector3) -> void:
	_samples += 1
	if absf(p.z) < 0.168:
		_seat_low = minf(_seat_low, p.y)
		if p.y < 0.475:
			_cuts += 1
	if p.z > 0.336 and p.y > 0.731 or p.z > 0.375 and p.z < 0.425 and p.y > 0.670:
		_cuts += 1
