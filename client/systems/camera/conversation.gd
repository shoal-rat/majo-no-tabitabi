extends RefCounted
## Blocking for conversations. Samples once per change of speaker. Both
## participants keep their places and the player's free camera keeps its yaw.
const UP := Vector3.UP
const FACE_R := 0.46

## A hat or a listener passing between the camera and the speaker can
## cover the entire face even when both world rays are clear.
static func masks_face(eye: Vector3, face: Vector3, other: Vector3) -> bool:
	var ray := eye - face
	var k := ray.dot(other - face) / maxf(0.001, ray.length_squared())
	if k <= 0.07 or k > 1.24:
		return false
	var separation := face + ray * minf(k, 1.0) - other
	separation.y *= 0.65
	return separation.length_squared() < FACE_R * FACE_R


## A more distant head cannot cover the speaker. It can, however, seem
## to be attached to a hat. Compare both centres in the speaker's plane
## and prefer a clear silhouette, retaining a safe fallback in a crowd.
static func stacked(eye: Vector3, face: Vector3, others: Array[Vector3]) -> bool:
	var ray := face - eye
	var length2 := maxf(ray.length_squared(), 0.001)
	for p in others:
		var depth := (p - eye).dot(ray) / length2
		if depth < 1.03 or depth > 4.5:
			continue
		var gap := eye + (p - eye) / depth - face
		gap.y *= 0.73
		var span := 0.29 + 0.19 / depth
		if gap.length_squared() < span * span:
			return true
	return false


static func eyes(actor, feet: Vector3) -> Vector3:
	if actor and actor.has_method("bone_pos"):
		var head = actor.bone_pos("head")
		if head is Vector3 and head.is_finite() and head.distance_squared_to(feet) < 8.0 and head.y > feet.y + 0.36:
			return head + UP * 0.085
	return feet + UP * 1.47


## A two-shot needs room for two hat brims. Portrait viewports move
## back first; if that crosses a wall, cut to the speaking face.
static func width_factor(aspect: float) -> float:
	return clampf(1.58 / maxf(aspect, 0.1), 1.0, 3.2)


## Horizontal axis from her to the other speaker. Use the same side for
## shot and reverse shot. A wall may force the establishing angle to swap.
static func compose(camera, a: Vector3, b: Vector3, facing: Vector3, hero: bool, first: bool, side: float,
		others: Array[Vector3]) -> Dictionary:
	var view_size: Vector2 = camera.cam.get_viewport().get_visible_rect().size
	var widen := width_factor(view_size.x / maxf(view_size.y, 1.0))
	var pair := b.is_finite()
	var d := b - a if pair else facing
	d.y = 0.0
	var gap := d.length()
	pair = pair and gap > 0.35 and gap < 12.0
	d = d.normalized() if pair else facing
	var cross := Vector3(-d.z, 0, d.x)
	var speaking := a if hero or not pair else b
	if first:
		side = 1.0 if cross.dot(camera.cam.global_position - a) > 0.0 else -1.0
	if first and pair and gap < 5.4 and absf(a.y - b.y) < 1.35:
		var centre := a.lerp(b, 0.5)
		var aim := centre - UP * 0.32
		var distance := maxf(2.42, 0.98 * gap + 0.80) * widen
		for hand in [side, -side]:
			for skew: float in [0.16, -0.33, 0.55]:
				var axis := (cross * float(hand) + d * skew).normalized()
				var eye := centre + axis * distance + UP * (0.18 + absf(a.y - b.y) * 0.38)
				if camera.dialogue_blocked(a, eye) or camera.dialogue_blocked(b, eye):
					continue
				if obscured(eye, a, others) or obscured(eye, b, others) or obscured(eye, centre, others):
					continue
				# Small non-solid foreground props may miss all three rays.
				if obscured(eye, centre.lerp(a, 0.52), others) or obscured(eye, centre.lerp(b, 0.52), others):
					continue
				return {eye = eye, aim = aim, fov = 43.0, side = hand, wide = true}
	# Move between the two marks for a medium close shot. A physically
	# short reverse angle is safer than shooting through a listener's back.
	var partner := b if hero else a
	var forward := -d if pair and not hero else d
	var radius := (2.18 if pair else 1.96) * clampf(widen * 0.55, 1.0, 1.42)
	var target := speaking - UP * 0.19
	var best := Vector3.INF
	var best_room := 0.0
	var best_side := side
	var fallback := Vector3.INF
	var fallback_side := side
	for hand in [side, -side]:
		for offset: float in [0.52, 0.87, 0.23, 1.48]:
			var axis := (forward * cos(offset) + cross * float(hand) * sin(offset)).normalized()
			var eye := speaking + axis * radius + UP * 0.12
			if (pair and masks_face(eye, speaking, partner)) or obscured(eye, speaking, others):
				continue
			var safe: Vector3 = camera.dialogue_eye(speaking, eye)
			var space := safe.distance_to(speaking)
			if space > radius - 0.03:
				if stacked(eye, speaking, others):
					if not fallback.is_finite():
						fallback = eye
						fallback_side = float(hand)
					continue
				return {eye = eye, aim = target, fov = 37.0, side = hand, wide = false}
			if space > best_room and not (pair and masks_face(safe, speaking, partner)) and not obscured(safe, speaking, others):
				best_side = float(hand)
				best = safe
				best_room = space
	if fallback.is_finite():
		return {eye = fallback, aim = target, fov = 37.0, side = fallback_side, wide = false}
	if best_room >= 0.97:
		var fov := clampf(rad_to_deg(2.0 * atan(0.70 / best_room)), 38.0, 62.0)
		return {eye = best, aim = target, fov = fov, side = best_side, wide = false}
	# No viable portrait (for instance inside a tiny recess). Keep the
	# normal follow camera rather than invent a position behind the wall.
	return {}


static func obscured(eye: Vector3, face: Vector3, others: Array[Vector3]) -> bool:
	for p in others:
		if masks_face(eye, face, p):
			return true
	return false
