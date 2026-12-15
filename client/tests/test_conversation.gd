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
	var first := Lens.compose(cam, a, b, dir, true, true, 1.0, extra)
	t.ok(first.get("wide", false), "establish the pair")
	if first.is_empty():
		return
	var mid := a.lerp(b, 0.5)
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
	cam.release()
	t.ok(cam._cine == null and cam._release_t == 0.0 and cam.yaw == yaw, "return without crossing a wall")
	wall.queue_free()
