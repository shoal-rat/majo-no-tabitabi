extends RefCounted
## The lens (systems/camera/camera.gd) in the player's arena: a story shot asked for in a wall, behind one, in the grass or under
## water is taken from where its subject is seen, unless it is meant to be so; whoever waits for a shot goes on when it is
## dropped; the follow camera stays above the water she wades in. Heights and places are the arena's (arena.gd): land at 2, a
## wall 8 m wide and 1 m thick at z 18, a tower at (-12, 10), a trunk at (-6, -8), a lake round (-45, 0) with its water at 0.

var t
var g
var P
var cam
var o := Vector3.ZERO      # the arena's origin
var _q := PhysicsShapeQueryParameters3D.new()
var _r := PhysicsRayQueryParameters3D.new()


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	P = g.sys("player")
	cam = g.sys("camera")
	_q.shape = SphereShape3D.new()
	_q.shape.radius = 0.1
	_q.collision_mask = 1
	_r.collision_mask = 1
	o = P.use_arena()
	g.mode = "play"
	await _left_alone()
	await _walls()
	await _low()
	await _cut()
	await _dropped()
	await _wading()
	cam.release(true)
	P.use_world()
	await _tea()
	g.mode = "boot"
	await t.settle_crowds()


# ---- helpers ----------------------------------------------------------------------------------------------------------

func _stand(at: Vector3) -> void:
	P.teleport(o + at)
	cam.snap()
	await t.frames(12)


func _lens() -> Vector3:
	return g.camera.global_position - o


## Where the lens stands when the shot asked for has arrived.
func _shot(from: Vector3, look: Vector3, exact := false) -> Vector3:
	if exact:
		cam.cinematic(o + from, o + look, 0.0, "inOut", true)
	else:
		cam.cinematic(o + from, o + look, 0.0)
	await t.frames(3)
	var eye := _lens()
	cam.release(true)
	await t.frames(2)
	return eye


func _free(eye: Vector3) -> bool:
	_q.transform.origin = o + eye
	_q.exclude = [P.body.get_rid()]
	return P.body.get_world_3d().direct_space_state.intersect_shape(_q, 1).is_empty()


func _sees(eye: Vector3, what: Vector3) -> bool:
	_r.from = o + eye
	_r.to = o + what
	_r.exclude = [P.body.get_rid()]
	return P.body.get_world_3d().direct_space_state.intersect_ray(_r).is_empty()


# ---- the story's shots ------------------------------------------------------------------------------------------------

func _left_alone() -> void:
	await _stand(Vector3(0, 2, 8))
	var chest := Vector3(0, 3.2, 8)
	var ask := Vector3(3, 4, 4)
	var eye := await _shot(ask, chest)
	t.ok(eye.distance_to(ask) < 0.01, "a shot in the open stays where it was asked for (%s)" % eye)
	await _stand(Vector3(-6, 2, -5))
	ask = Vector3(-6, 3.6, -11)
	eye = await _shot(ask, Vector3(-6, 3.2, -5))
	t.ok(eye.distance_to(ask) < 0.01, "a trunk before her is part of the picture (%s)" % eye)
	# she stands behind the tower, but the lens sees all of what it films
	await _stand(Vector3(-12, 2, 7.5))
	ask = Vector3(-12, 3.6, 13.5)
	eye = await _shot(ask, Vector3(-12, 3.2, 30))
	t.ok(eye.distance_to(ask) < 0.01, "a wall between her and the lens does not matter when the shot is of something else (%s)" % eye)


func _walls() -> void:
	await _stand(Vector3(0, 2, 15.4))
	var chest := Vector3(0, 3.2, 15.4)
	var eye := await _shot(Vector3(0, 3.6, 18), Vector3(0, 3.2, 4))
	t.ok(_free(eye) and eye.z < 17.4 and _sees(eye, chest), "asked for inside a wall: in front of it, on her side (%s)" % eye)
	eye = await _shot(Vector3(0, 3.4, 21), chest)
	t.ok(_free(eye) and _sees(eye, chest) and eye.distance_to(chest) > 1.2, "asked for behind it: she is in sight (%s)" % eye)
	eye = await _shot(Vector3(0, 3.4, 21), chest, true)
	t.ok(eye.distance_to(Vector3(0, 3.4, 21)) < 0.01, "a place meant to be so is kept (%s)" % eye)
	await _stand(Vector3(30, 2, 40))
	eye = await _shot(Vector3(-12, 6, 10), Vector3(-12, 3, 40))
	t.ok(_free(eye) and eye.y > 9.0, "a view from afar out of the tower it would stand in: over its roof (%s)" % eye)


func _low() -> void:
	await _stand(Vector3(0, 2, 8))
	var chest := Vector3(0, 3.2, 8)
	var eye := await _shot(Vector3(3, 2.05, 4), chest)
	t.ok(eye.y > 3.15 and eye.distance_to(Vector3(3, 3.2, 4)) < 0.1, "asked for in the grass: 1.2 m over the land (%s)" % eye)
	eye = await _shot(Vector3(3, 2.3, 4), chest, true)
	t.ok(absf(eye.y - 2.3) < 0.01, "a low place meant to be so is kept (%s)" % eye)
	eye = await _shot(Vector3(-45, -2, 0), Vector3(-20, 3, 0))
	t.ok(eye.y > 0.3, "asked for under water: over it (%s)" % eye)


## A pan does not go through a house: the shot is cut.
func _cut() -> void:
	await _stand(Vector3(0, 2, 14))
	cam.set_behind(0.0)
	cam.snap()
	await t.frames(4)
	var last := _lens()
	var through := 0
	cam.cinematic(o + Vector3(0, 3.6, 22), o + Vector3(0, 3.2, 40), 0.8)
	for i in 60:
		await t.process_frame
		var eye := _lens()
		through += int(not _free(eye) or (eye.distance_to(last) < 2.0 and not _sees(last, eye)))
		last = eye
	t.ok(through == 0 and last.distance_to(Vector3(0, 3.6, 22)) < 0.01, "from one side of a wall to the other in a cut (%d frames in it)" % through)
	cam.release(true)
	await t.frames(2)


func _wait_for(from: Vector3, dur: float, done: Array) -> void:
	await cam.cinematic(o + from, o + Vector3(0, 3.2, 8), dur)
	done.append(true)


func _dropped() -> void:
	await _stand(Vector3(0, 2, 8))
	for how: String in ["release", "cut", "talk", "journey", "shot"]:
		var done := []
		_wait_for(Vector3(4, 4, 2), 5.0, done)
		await t.frames(5)
		var early := done.size()
		var next := []
		match how:
			"release": cam.release()
			"cut": cam.release(true)
			"talk": cam.conversation({"eye": o + Vector3(2, 3.4, 6), "aim": o + Vector3(0, 3.2, 8), "fov": 40.0})
			"journey": cam.reset_journey()
			"shot": _wait_for(Vector3(-4, 4, 2), 0.5, next)
		await t.frames(3)
		t.ok(early == 0 and done.size() == 1, "dropped on its way (%s): who waited for the shot goes on, once" % how)
		if how == "shot":
			t.eq(next.size(), 0, "the next shot is still on its way then")
			await t.frames(40)
			t.ok(next.size() == 1 and done.size() == 1 and _lens().distance_to(Vector3(-4, 4, 2)) < 0.01, "and arrives in its own time")
		cam.release(true)
		await t.frames(2)


# ---- the follow camera ------------------------------------------------------------------------------------------------

func _wading() -> void:
	var at := Vector3(-45, 0, 0)
	for d in 60:
		at.z = 26.0 - d * 0.2
		at.y = P.height_at(o.x + at.x, o.z + at.z) - o.y
		if at.y < -0.75:
			break
	await _stand(at)
	t.eq(P.state, "ground", "she wades %.2f m deep" % -at.y)
	var views := 0
	var under := 0
	var worst := 0.0
	for i in 8:
		for pitch: float in [-0.2, 0.0, 0.15, 0.4, 0.8]:
			cam.yaw = i * TAU / 8.0
			cam.pitch = pitch
			cam.snap()
			await t.frames(3)
			var eye := _lens()
			if P.world_is_water(o.x + eye.x, o.z + eye.z):
				views += 1
				under += int(eye.y < 0.05)
				worst = minf(worst, eye.y)
	t.ok(views > 10 and under == 0, "the lens stays above the water she wades in (%d of %d views under it, lowest %.2f)" % [under, views, worst])


# ---- one shot of the journey ------------------------------------------------------------------------------------------

## The end of the tea in episode one: the light in the forest, over the roofs.
func _tea() -> void:
	o = Vector3.ZERO
	var view: Vector3 = g.sys("story").anchor("c_e1_teaView")
	g.sys("world").settle(view)
	await t.frames(3)
	var light := Vector3(2090, 31, -20)     # ep1_props.gd forest_light
	var eye := await _shot(view, light)
	t.ok(eye.distance_to(view) < 0.01 and _free(eye) and _sees(eye, light), "the light in the forest is in sight from %s" % eye)
