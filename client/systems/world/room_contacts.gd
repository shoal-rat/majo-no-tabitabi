extends RefCounted
## Local solids for the furniture of the four rooms: her home, the cottage
## and the two inns. The export only supplies the shell, partitions and the
## inns' counter. Keep a single static body per floor so the camera, feet,
## broom and projectiles agree.
## Measurements follow src/world/builders/journey-rooms.js.

const HALF := preload("res://systems/world/room_portal.gd").HALF
const PREFIX := "RoomSolids"


static func _box(body: StaticBody3D, at: Vector3, size: Vector3, yaw := 0.0) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var part := CollisionShape3D.new()
	part.shape = box
	part.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	body.add_child(part)


static func _bed(body: StaticBody3D, x: float, z: float) -> void:
	_box(body, Vector3(x, 0.45, z), Vector3(1.83, 0.90, 2.88))
	_box(body, Vector3(x, 1.18, z - 1.40), Vector3(1.94, 0.57, 0.15))


static func _chair(body: StaticBody3D, x: float, z: float, yaw: float, scale: float, wing := false) -> void:
	var at := Vector3(x, 0, z)
	var frame := Basis(Vector3.UP, yaw)
	var seat := Vector3(0.95, 0.58, 0.85) if wing else Vector3(0.72, 0.585, 0.66)
	var back := Vector3(0.95, 1.38, 0.18) if wing else Vector3(0.71, 0.67, 0.14)
	_box(body, at + Vector3.UP * (seat.y * scale * 0.5), seat * scale, yaw)
	var offset := Vector3(0, seat.y + back.y * 0.5, -0.40 if wing else -0.33)
	_box(body, at + frame * offset * scale, back * scale, yaw)
	if wing or scale > 1.1:
		for side: int in [-1, 1]:
			var arm := Vector3(side * 0.47, 1.0, -0.12) if wing else Vector3(side * 0.36, 0.67, 0)
			var wood := Vector3(0.14, 0.91, 0.62) if wing else Vector3(0.12, 0.18, 0.70)
			_box(body, at + frame * arm * scale, wood * scale, yaw)


static func _shelf(body: StaticBody3D, x: float, z: float) -> void:
	# The lower shelf almost reaches the wall. Seal that 44 cm pocket
	# so the lens and a dismount cannot slip behind the books.
	_box(body, Vector3(x, 1.38, z + 0.06), Vector3(2.86, 2.76, 0.98))


## A pot and what grows in it, as high as the leaves: too low a box is a step into the plant.
static func _plant(body: StaticBody3D, x: float, z: float, across: float, high: float) -> void:
	_box(body, Vector3(x, high * 0.5, z), Vector3(across, high, across))


## Both rooms open to the south. Keep the rider low until the
## tail of the broom clears the crossbeam. Never slow flight over a roof
## or along its outer wall. The two sides of the doorway share a buffer.
static func threshold(rooms: Array, p: Vector3) -> Vector3:
	for i in mini(rooms.size(), 2):
		var r: Array = rooms[i]
		var dx := absf(p.x - float(r[0]))
		if dx > 8.0:
			continue
		var h: Vector3 = HALF[i]
		var y := p.y - float(r[2])
		var z := p.z - float(r[1])
		if y < -0.65 or y > h.y - 0.45 or dx > h.x or z < -h.z:
			continue
		if z <= h.z or (z <= h.z + 1.56 and dx < 2.26 and y < 3.625):
			return Vector3(r[0],r[2],r[1]+h.z)
	return Vector3.INF


static func place(root: Node3D, at: Vector3, id: int) -> void:
	var body := StaticBody3D.new()
	body.name = PREFIX + str(id)
	body.set_meta("climb", false)
	body.collision_mask = 0
	body.position = at
	var span: Vector3 = HALF[id]
	# The exported wall solids stop either side of the door. Continue
	# them over it, including the deeper oak beam below the plaster.
	_box(body, Vector3(0, (span.y + 3.8)*0.5, span.z), Vector3(4.5, span.y - 3.8, 0.51))
	_box(body, Vector3(0, 3.8, span.z), Vector3(4.9, 0.35, 0.66))
	match mini(id, 2):   # both inns have the same plan
		0:
			_shelf(body, -4.75, -7.39)
			_bed(body, -6.12, 1.50)
			_box(body, Vector3(0.2, 0.455, -3.4), Vector3(2.48, 0.91, 1.17))
			_chair(body, -1.45, -2.65, 0.63, 1.0)
			_chair(body, 2.6, -4.2, -0.63, 1.35)
			_box(body, Vector3(0, 1.565, -7.32), Vector3(3.76, 3.13, 1.0))
			_box(body, Vector3(0, 0.10, -6.50), Vector3(4.30, 0.20, 1.10))
			_box(body, Vector3(0, 0.84, -6.48), Vector3(2.04, 1.30, 0.57))
			_box(body, Vector3(2.95, 0.31, -5.68), Vector3(1.52, 0.62, 0.55))   # the stacked books
			for side: int in [-1, 1]:
				_plant(body, side * 6.65, -5.9, 0.8, 1.5)
		1:
			_bed(body, -6.07, 1.50)
			_box(body, Vector3(0, 0.385, 0.60), Vector3(2.0, 0.77, 1.25))
			_chair(body, -3.5, -2.8, 0.62, 1.15, true)
			_chair(body, 3.3, -2.5, -0.72, 1.15, true)
			_box(body, Vector3(0, 1.70, -7.20), Vector3(4.0, 3.40, 1.38))
			_box(body, Vector3(0, 0.79, -6.46), Vector3(2.13, 1.58, 0.46))
			for j in 3:
				_box(body, Vector3(0, 4.125 + 1.45 * j, -7.43), Vector3(3.57 - 0.53 * j, 1.45, 0.94 - 0.1 * j))
			_plant(body, 6.3, -5.8, 0.84, 3.6)
			_plant(body, -6.3, -3.4, 0.84, 2.8)
			_box(body, Vector3(2.0, 1.15, -3.4), Vector3(0.36, 2.3, 0.36))   # the standing lamp
		2:
			_shelf(body, -5.0, -9.83)
			_bed(body, 4.4, -7.0)
			_bed(body, -4.6, -7.3)
			_box(body, Vector3(-4.5, 0.465, 2.7), Vector3(2.1, 0.93, 1.4))
			_chair(body, -5.1, 3.9, 0.2, 1.0)
			_plant(body, -6.7, 7.3, 0.8, 1.6)
	root.add_child(body)


## Project just the capsule spine onto each yawed box, including both
## rounded ends. A player already standing on a seat or a table is clear.
static func _inside(body: StaticBody3D, feet: Vector3, radius: float, height: float) -> bool:
	for bit: CollisionShape3D in body.get_children():
		var extent: Vector3 = bit.shape.size * 0.5
		var point := (bit.transform.affine_inverse() * feet).abs()
		var delta := point - extent
		delta.y = maxf(feet.y + radius - bit.position.y, bit.position.y - (feet.y + height - radius)) - extent.y
		var limit := radius - 0.004
		if delta.max(Vector3.ZERO).length_squared() < limit * limit:
			return true
	return false


## Old saves can occupy a now-solid seat or cupboard. Only displace
## intersecting capsules. Scan the same floor from nearest to farthest
## and validate each candidate against the shell and all other contacts.
static func recover(root: Node3D, rooms: Array, player, at: Vector3) -> Vector3:
	if not player.body:
		return at
	for id in rooms.size():
		var r: Array = rooms[id]
		var floor_at := Vector3(r[0], r[2], r[1])
		var pos := at - floor_at
		var half: Vector3 = HALF[id]
		if absf(pos.x) >= half.x or (pos.z <= -half.z or pos.z >= half.z + player.radius + 0.33) or pos.y < -0.5 or pos.y > half.y:
			continue
		var body := root.get_node_or_null(PREFIX + str(id)) as StaticBody3D
		if not body or not _inside(body, pos, player.radius, player.height):
			return at
		for ring in range(1, 16):
			for i in 16:
				var p := pos + Vector3(sin(i * TAU / 16.0), 0.0, cos(i * TAU / 16.0)) * (0.25 * ring)
				if absf(p.x) > half.x - 0.69 or absf(p.z) > half.z - 0.69:
					continue
				p.y = 0.04
				if _inside(body, p, player.radius, player.height):
					continue
				var t: Transform3D = player.body.global_transform
				t.origin = p + floor_at
				if not player.body.test_move(t, Vector3.ZERO, null, 0.01, true, 4):
					return t.origin
	return at
