extends RefCounted
## Physical camera checks in a clear volume above the streamed village.
const Lens := preload("res://systems/camera/conversation.gd")


class Head:
	var p: Vector3
	func bone_pos(_key: String) -> Vector3:
		return p


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var cam = g.sys("camera")
	var a := Vector3(2220.0, 100.0, 46.0)
	var b := a + Vector3(2.4, 0.26, 0.0)
	var dir := Vector3.RIGHT
	var extra: Array[Vector3] = []
	var head := Head.new()
	head.p = a + Vector3.UP * 1.18
	t.ok(absf(Lens.eyes(head, a).y - a.y - 1.265) < 0.001, "use the shorter reader's actual eyes")
	head.p = Vector3.ZERO
	t.ok(Lens.eyes(head, a).y > a.y + 1.4, "unloaded skeleton has a local fallback")
	t.ok(Lens.width_factor(0.6) > 2.4 and Lens.width_factor(1.7) == 1.0, "room for two hats in portrait")
	t.ok(not Lens.masks_face(a, b, b + dir), "a person behind the speaker is clear")
	# A listener behind the rider must not draw the camera behind her.
	for k in 12:
		var forward := dir.rotated(Vector3.UP,k*PI/6.0)
		var rider := Lens.seated(cam, a, forward, b, 1.0, [b])
		t.ok(not rider.is_empty() and (rider.eye - a).normalized().dot(forward) > 0.33, "rider stays visible on bearing %d" % k)
	var first := Lens.compose(cam, a, b, dir, true, true, 1.0, extra)
	t.ok(first.get("wide", false), "establish the pair")
	if first.is_empty():
		return
	var reader := b - Vector3.UP * 1.18
	var ground := Lens.compose(cam, a, reader, dir, false, true, 1.0, extra, true, true)
	t.ok(ground.get("wide", false) and absf(ground.eye.y - reader.y) < 0.35,
		"open under the seated reader's brim, with both actors in frame")
	# without a hat nobody needs a lens at the knees of who stands beside her
	var sitter := Lens.compose(cam, a, reader, dir, false, true, 1.0, extra, true)
	t.ok(sitter.get("wide", false) and sitter.eye.y > lerpf(a.y, reader.y, 0.5) - 0.02, "a bareheaded sitter is met from between the two")
	if sitter:
		var high := _frame_y(cam, sitter, a + Vector3.UP * 0.43)
		var low := _frame_y(cam, sitter, reader - Vector3.UP * 0.12)
		t.ok(high < 1.0 and low > -0.5, "the standing one's hat and the sitter's chin are in the picture (%.2f, %.2f)" % [high, low])
	var mid := a.lerp(b, 0.5)
	var teacher := Lens.compose(cam, a, b, dir, false, true, 1.0, extra, false, true)
	t.ok(teacher.get("wide", false) and dir.dot(teacher.eye - mid) < 0.0, "from the pupil's end when her teacher speaks")
	var hat := Lens.compose(cam, a, b, dir, false, false, 1.0, extra, false, true)
	t.ok(hat and hat.aim.y > b.y - 0.15 and hat.eye.y <= b.y + 0.06, "room above the crown, eyes below the brim")
	extra.append(mid.lerp(first.eye, 0.63))
	var second := Lens.compose(cam, a, b, dir, false, true, 1.0, extra)
	t.ok(not second.is_empty() and not Lens.obscured(second.eye, mid, extra), "avoid a foreground board")
	extra.clear()
	var reverse := Lens.compose(cam, a, b, dir, false, false, first.side, extra)
	t.ok(not reverse.is_empty() and reverse.side == first.side and reverse.aim.distance_to(b) < 0.3,
		"reverse keeps the axis and frames the speaker")
	extra.append(b.lerp(reverse.eye, 0.7))
	var clean := Lens.compose(cam, a, b, dir, false, false, first.side, extra)
	t.ok(not clean.is_empty() and not Lens.obscured(clean.eye, b, extra), "third listener cannot cover the speaker")
	extra.clear()
	var portrait := Lens.compose(cam, a, Vector3.INF, dir, true, true, 1.0, extra)
	var behind: Vector3 = a + (a - portrait.eye) * 1.18 + Vector3.UP * 0.29
	extra.append(behind)
	t.ok(Lens.stacked(portrait.eye, a, extra) and not Lens.obscured(portrait.eye, a, extra),
		"a resident immediately above her head is a composition issue, not a wall")
	var better := Lens.compose(cam, a, Vector3.INF, dir, true, true, 1.0, extra)
	t.ok(not better.is_empty() and not Lens.stacked(better.eye, a, extra), "choose another open bearing")
	for i in 64:
		extra.append(a + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 64.0) * 3.0)
	var crowd := Lens.compose(cam, a, Vector3.INF, dir, true, true, 1.0, extra)
	t.ok(not crowd.is_empty() and not Lens.obscured(crowd.eye, a, extra), "never lose the subject for an impossible background")
	extra.clear()
	# At supper one parent faces the other, then turns to address the
	# child at the near end. Repeat from either end and from behind.
	for j in 12:
		var guest := a + Vector3.BACK.rotated(Vector3.UP, (j + 0.3) * TAU / 12.0) * 1.64 + Vector3.UP * 0.21
		var observers: Array[Vector3] = [guest, a + Vector3(0.89, 0.11, 1.56)]
		var close := Lens.seated(cam, a, Vector3.BACK, guest, 1.0, observers)
		t.ok(not close.is_empty() and not Lens.obscured(close.eye, a, observers), "seated reply past both listeners %d" % j)
		if close.is_empty():
			continue
		var axis := Lens.seat_axis(Vector3.BACK, guest - a)
		var eye: Vector3 = (close.eye - a).normalized()
		t.ok(axis.dot(eye) > 0.56 and not cam.dialogue_blocked(a, close.eye), "visible on completing turn %d" % j)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var panel := BoxShape3D.new()
	panel.size = Vector3(15, 6, 0.13)
	shape.shape = panel
	wall.add_child(shape)
	wall.position = mid + Vector3.BACK * first.side * 1.47
	g.sys("world").root.add_child(wall)
	await t.frames(3)
	t.ok(cam.dialogue_blocked(a, first.eye), "real panel crosses the original lens sweep")
	var safe := Lens.compose(cam, a, b, dir, false, true, 1.0, extra)
	t.ok(not safe.is_empty() and safe.wide and safe.side == -first.side, "switch sides if the first is walled off")
	var single := Lens.compose(cam, a, Vector3.INF, Vector3.BACK * first.side, true, true, 1.0, extra)
	t.ok(not single.is_empty() and not cam.dialogue_blocked(a, single.eye), "solo avoids the door")
	var yaw: float = cam.yaw
	cam.conversation(safe)
	t.ok(cam._cine != null and cam._cine.cur_pos == safe.eye, "direct cut")
	# somebody who comes down from her broom during the line stays where the shot had her; a shift of weight moves nothing
	wall.position.y -= 40.0
	await t.frames(3)
	var where := {"at": b}
	safe["with"] = func(): return where.at
	cam.conversation(safe)
	where.at = b + Vector3(0.07, 0.03, 0.0)
	await t.frames(20)
	t.ok(cam.shot_drift() == Vector3.ZERO and cam._cine.cur_pos == safe.eye, "a shift of weight leaves the lens alone")
	where.at = b + Vector3(0.4, -0.8, 0.1)
	await t.frames(90)
	t.ok(cam.shot_drift().distance_to(where.at - b) < 0.03 and cam._cine.cur_look.distance_to(safe.aim + where.at - b) < 0.03,
		"the lens goes with the landing")
	where.at = b + Vector3(0.0, 9.0, 0.0)
	await t.frames(20)
	t.ok(cam.shot_drift().length() < 1.2, "and not after somebody who flies off")
	where.at = b
	cam.conversation(safe)
	var lag := 0.0
	for i in 15:   # twelve metres a second
		where.at += Vector3(0.2, 0.0, 0.0)
		await t.frames(1)
		lag = maxf(lag, cam.shot_drift().distance_to(where.at - b))
	t.ok(lag < 0.55, "it keeps step with a rider who still has way on her (%.2f m behind)" % lag)
	wall.position.y += 40.0
	await t.frames(3)
	cam.release()
	t.ok(cam._cine == null and cam._release_t == 0.0 and cam.yaw == yaw, "return without crossing a wall")
	var blocked: Vector3 = Vector3.BACK * first.side
	var listen := a + blocked * 2.7
	var people: Array[Vector3] = [listen]
	var seat := Lens.seated(cam, a, blocked, listen, first.side, people)
	t.ok(not seat.is_empty() and not cam.dialogue_blocked(a, seat.eye), "a wall shortens the seated reverse")
	wall.queue_free()


## Height of a point in the picture: 1 its upper edge, -1 the lower.
static func _frame_y(cam, shot: Dictionary, p: Vector3) -> float:
	var view := Transform3D(Basis.IDENTITY, shot.eye).looking_at(shot.aim, Vector3.UP)
	var v: Vector3 = view.affine_inverse() * p
	return v.y / (-v.z * tan(deg_to_rad(float(shot.fov) * 0.5)))
