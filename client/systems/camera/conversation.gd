extends RefCounted
## Blocking for conversations. Samples once per change of speaker. Both
## participants keep their places and the player's free camera keeps its yaw.
const UP := Vector3.UP
const FACE_R := 0.46

## A post, a pole, a jar on a table: too thin for the rays, or without a solid. The lens keeps it off the faces it films.
static func keep_off(parent: Node3D, at: Vector3) -> void:
	var mark := Node3D.new()
	mark.position = at
	mark.add_to_group(&"dialogue_foreground")
	parent.add_child(mark)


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


## Sitting fixes the hips, not the gaze. Anticipate the head turn while
## the speaker is still facing the previous listener. A shot across the
## wrong shoulder can otherwise end up behind their hair mid-sentence.
static func seat_axis(front: Vector3, to_listener: Vector3) -> Vector3:
	front = front.slide(UP).normalized()
	var d := to_listener.slide(UP)
	if d.length_squared() < 0.01:
		return front
	var yaw := front.signed_angle_to(d.normalized(), UP)
	return front.rotated(UP, clampf(yaw, -deg_to_rad(40.0), deg_to_rad(40.0)) * 0.79)


## Find a clear three-quarter view. Prefer a little room on the side the
## speaker looks toward, with the listener out of the way of both shoulders.
static func seated(camera, face: Vector3, front: Vector3, listener: Vector3, side: float,
		others: Array[Vector3]) -> Dictionary:
	var axis := seat_axis(front, listener - face)
	if axis.is_zero_approx():
		return {}
	var size: Vector2 = camera.cam.get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	var widen := clampf(0.91 / maxf(aspect, 0.1), 1.0, 1.63)
	var reach := 1.86 * widen
	var best := {}
	var cost := INF
	for degrees: float in [-22, 22, -9, 9, -38, 38, -54, 54, 0]:
		var dir := axis.rotated(UP, deg_to_rad(degrees))
		var wanted := face + dir * reach + UP * 0.13
		if obscured(wanted, face, others):
			continue
		var eye: Vector3 = camera.dialogue_eye(face, wanted)
		var span := eye.distance_to(face)
		if span < 0.99 or obscured(eye, face, others):
			continue
		var lateral := dir.cross(UP)
		var look := axis.dot(lateral)
		var aim := face - UP * 0.17 + lateral * (look * 0.263 / widen)
		var cost_here := absf(absf(degrees) - 22.0) * 0.017
		cost_here += 1.4 * maxf(0, reach - span)
		cost_here += maxf(0, 0.64 - dir.dot(front)) * 2.1
		if stacked(eye, face, others):
			cost_here += 1.8
		var hand := signf(dir.dot(UP.cross(listener - face)))
		if hand != side:
			cost_here += 0.13
		# A partial face at either edge is more distracting than the
		# off-camera reply. Check the full horizontal film gate.
		var fov := clampf(rad_to_deg(2.0 * atan(0.583 * widen / span)), 34.0, 61.0)
		var slope := tan(deg_to_rad(fov) * 0.5) * aspect
		var ray := (aim - eye).normalized()
		var across := ray.cross(UP).normalized()
		for mark in others:
			var diff := mark - eye
			var depth := diff.dot(ray)
			if depth <= 0.0 or depth > span * 2.1:
				continue
			var edge := absf(diff.dot(across)) - depth * slope
			cost_here += maxf(0.0, 1.0 - absf(edge) / 0.31) * 0.89
			if edge < 0.0 and depth < span:
				cost_here += 0.87
			elif depth < span:   # who stands beside the lens hangs a hand and a sleeve into the corner of the picture
				cost_here += maxf(0.0, 1.0 - edge / 0.60) * 1.2
		if cost_here < cost:
			cost = cost_here
			best = {eye = eye, aim = aim, fov = fov, side = hand if hand != 0.0 else side, wide = false}
	return best


## Horizontal axis from her to the other speaker. Use the same side for
## shot and reverse shot. A wall may force the establishing angle to swap.
static func compose(camera, a: Vector3, b: Vector3, facing: Vector3, hero: bool, first: bool, side: float,
		others: Array[Vector3], on_ground := false, brim := false) -> Dictionary:
	var view_size: Vector2 = camera.cam.get_viewport().get_visible_rect().size
	var aspect := view_size.x / maxf(view_size.y, 1.0)
	var widen := width_factor(aspect)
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
		# One sits and the other stands, or one stands higher on a roof: room for both heads, the higher one with its hat.
		var rise := absf(a.y - b.y)
		var aim := centre - UP * ((0.244 if brim else 0.32) - 0.34 * rise)
		var distance := (maxf(2.42, 0.98 * gap + 0.80) + 0.55 * rise) * widen
		# Looking from the listener's end gives the first line a face,
		# even when the speaker is taller and wears a broad brim.
		var bias := 1.0 if hero else -1.0
		for hand in [side, -side]:
			for skew: float in [0.62, 0.28, -0.16, -0.44]:
				var axis := (cross * float(hand) + d * (skew * bias)).normalized()
				var eye := centre + axis * distance + UP * ((0.016 if brim else 0.18) + rise * 0.38)
				# Lower the opening shot under the reader's brim. If the
				# hillside rises behind the camera, raise the lens on the
				# same side of the line before considering a reverse.
				# Without a brim there is nothing to look under: the lens
				# stays between the two and does not look up at who stands.
				if on_ground and brim:
					for lift in [0.32, 0.59, 0.87]:
						var low := Vector3(eye.x, minf(eye.y, b.y + float(lift)), eye.z)
						if not camera.dialogue_blocked(a, low) and not camera.dialogue_blocked(b, low):
							eye = low
							break
				if masks_face(eye, a, b) or masks_face(eye, b, a):
					continue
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
	var target := speaking - UP * (0.107 if brim else 0.19)
	var best := Vector3.INF
	var best_room := 0.0
	var best_side := side
	var picked := {}
	var cost := INF
	# Beside somebody on a seat the listener stands head and shoulders over the speaker: from farther off and higher, over
	# her shoulder, the picture has room for both heads.
	var over := partner.y - speaking.y if pair else 0.0
	var steps: Array = [1.0,0.82,0.67] if pair else [1.0]
	if over > 0.24 and over < 0.9:
		steps = [1.3] + steps
	# A last-resort profile can hide every feature behind a curl or
	# the edge of a bonnet. Look across the line before accepting it.
	var angles := [0.52,0.79,0.31]
	if pair and brim and gap >= 1.99 and radius < 2.26:
		# A brim over the far eye can make even a three-quarter view
		# unreadable. Fit the lens between the two hats when possible.
		angles = [0.226,0.38,0.56,0.79]
		radius = minf(radius,gap-0.64)
	for i in 4:
		var hand := side if i % 2 == 0 else -side
		var fan: Array = angles if i < 2 else [1.08,1.48]
		for k in fan.size():
			var axis := (forward * cos(fan[k]) + cross * float(hand) * sin(fan[k])).normalized()
			# The listener stands wholly in the picture or out of it. Where its
			# edge would run through her face, the lens comes nearer and past her.
			for step: float in steps:
				var reach := radius * step
				var lift := UP * (over * 0.62) if step > 1.0 else Vector3.ZERO
				var price := 0.7 * i + 0.11 * k + 0.4 * (1.0 - step)
				if price >= cost:
					break
				var eye := speaking + axis * reach + UP * (0.012 if brim else 0.12) + lift
				if (pair and masks_face(eye, speaking, partner)) or obscured(eye, speaking, others):
					continue
				var safe: Vector3 = camera.dialogue_eye(speaking, eye)
				var space := safe.distance_to(speaking)
				if space <= reach - 0.03:
					if step == 1.0 and space > best_room and not (pair and masks_face(safe, speaking, partner)) \
							and not obscured(safe, speaking, others):
						best_side = float(hand)
						best = safe
						best_room = space
					continue
				var angle := maxf(31.0, rad_to_deg(2.0*atan(0.575/reach)))
				if pair:
					price += cut(eye, target + lift, angle, aspect, partner)
				if stacked(eye, speaking, others):
					price += 3.0
				if price < cost:
					cost = price
					picked = {eye = eye, aim = target + lift, fov = angle, side = hand, wide = false}
	if picked:
		return picked
	if best_room >= 0.97:
		var fov := clampf(rad_to_deg(2.0 * atan(0.61 / best_room)), 34.0, 60.0)
		return {eye = best, aim = target, fov = fov, side = best_side, wide = false}
	# No viable portrait (for instance inside a tiny recess). Keep the
	# normal follow camera rather than invent a position behind the wall.
	return {}


## How far the picture's left or right edge runs through a head: 1 through the middle of the face, 0 with all of it in or out.
## Worse is somebody whose body is in the picture and whose eyes are over its upper edge (2).
static func cut(eye: Vector3, aim: Vector3, fov: float, aspect: float, head: Vector3) -> float:
	var ray := (aim - eye).normalized()
	var to := head - eye
	var depth := to.dot(ray)
	if depth < 0.05:
		return 0.0
	var half := depth * tan(deg_to_rad(fov) * 0.5)
	var across := ray.cross(UP).normalized()
	var edge := absf(to.dot(across)) - half * aspect
	var through := maxf(0.0, 1.0 - absf(edge + 0.02) / 0.17)
	if edge < -0.1:
		through = maxf(through, 2.0 * clampf((to.dot(across.cross(ray)) + 0.04 - half) / 0.1, 0.0, 1.0))
	return through


static func obscured(eye: Vector3, face: Vector3, others: Array[Vector3]) -> bool:
	for p in others:
		if masks_face(eye, face, p):
			return true
	return false
