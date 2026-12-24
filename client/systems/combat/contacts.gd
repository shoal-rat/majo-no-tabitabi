extends RefCounted
## Virtual Jolt sweeps for foes, those on wings and brooms too. A short waist cylinder leaves the existing
## foot ray responsible for stairs, water and falling. One probe per radius
## is shared across every foe, parked off the map on layer zero.
const SKIN := 0.015
const Mass := preload("res://systems/physics/physics.gd")
var _probes := {}
var _query := PhysicsTestMotionParameters3D.new()
var _hit := PhysicsTestMotionResult3D.new()
var normal := Vector3.ZERO
var parent: Node3D


func setup(root: Node3D, except: Array[RID]) -> void:
	parent = root
	_query.exclude_bodies = except
	_query.margin = SKIN
	_query.max_collisions = 3


func prepare(e: Foe) -> void:
	e.inverse_mass = 1.0 / Mass.foe_mass(e.radius, e.height)
	if _probes.has(e.radius):
		return
	var probe := CharacterBody3D.new()
	probe.name = "foe_sweep"
	probe.collision_layer = 0
	probe.collision_mask = PlayerSystem.WORLD_MASK
	probe.position = Vector3(0, -5000, 0)
	var hull := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = e.radius
	shape.height = 0.28
	hull.shape = shape
	probe.add_child(hull)
	parent.add_child(probe, true)
	_probes[e.radius] = probe.get_rid()


## Returns a travel fraction, leaving the most opposing wall normal for
## the caller. Ignore shallow ground and contacts we're moving away from.
func sweep(e: Foe, from: Vector3, travel: Vector3) -> float:
	normal = Vector3.ZERO
	if travel.length_squared() < 1e-10 or not _probes.has(e.radius):
		return 1.0
	_query.from = Transform3D(Basis.IDENTITY, from + Vector3.UP * clampf(e.height * 0.52, 0.53, 1.26))
	_query.motion = travel
	if not PhysicsServer3D.body_test_motion(_probes[e.radius], _query, _hit):
		return 1.0
	var best := -0.00001
	for i in _hit.get_collision_count():
		var n := _hit.get_collision_normal(i)
		if absf(n.y) > 0.5:
			continue
		n.y = 0
		var dot := travel.dot(n)
		if dot < best:
			normal = n.normalized()
			best = dot
	return 1.0 if normal == Vector3.ZERO else clampf(_hit.get_collision_safe_fraction(), 0.0, 1.0)


## No impulse on positional correction. A second sweep protects the slide
## at corners. Only a foe on its way (no charge, no attack) chooses a way around a head-on obstruction.
func travel(e: Foe, delta: Vector3, roaming := false) -> Vector3:
	var f := sweep(e, e.pos, delta)
	if normal == Vector3.ZERO:
		return delta
	var n := normal
	var first := delta * f
	var rest := (delta - first).slide(n)
	if roaming and rest.length_squared() < delta.length_squared() * 0.16:
		var side := Vector3(-n.z, 0.0, n.x)
		if e.skirt_t <= 0.0:
			e.skirt = signf(side.dot(delta)) if absf(side.dot(delta)) > 0.01 else (1.0 if e.id % 2 else -1.0)
		e.skirt_t = 0.4
		rest = side * e.skirt * (1.0 - f) * delta.length() * 0.62
	if rest.length_squared() > 1e-9:
		rest *= sweep(e, e.pos + first, rest)
	normal = n
	return first + rest


func _weight(e: Foe) -> float:
	if e.boss or e.def.get("anchored", false) or e.k <= 0.0 or e.frozen:
		return 0.0
	return e.inverse_mass * (0.2 if float(e.data.get("charge", 0.0)) > 0.0 else 1.0)


func separate(a: Foe, b: Foe) -> void:
	var gap := b.pos - a.pos
	if absf(gap.y) > 2.0:
		return
	gap.y = 0.0
	var rr := a.radius + b.radius
	var d2 := gap.length_squared()
	if d2 >= rr * rr:
		return
	var wa := _weight(a)
	var wb := _weight(b)
	if wa + wb <= 0.0:
		return
	var d := sqrt(d2)
	var axis := gap / d if d > 0.0001 else Vector3.RIGHT.rotated(Vector3.UP, (a.id + b.id) * 2.4)
	var depth := minf(rr - d, 0.38)
	var share := depth * wa / (wa + wb)
	var da := travel(a, -axis * share) if wa > 0.0 else Vector3.ZERO
	a.pos += da
	a.shoved = maxf(a.shoved, da.length() * Engine.physics_ticks_per_second)
	if wb > 0.0:
		var db := travel(b, axis * maxf(0.0, depth + da.dot(axis)))
		b.pos += db
		b.shoved = maxf(b.shoved, db.length() * Engine.physics_ticks_per_second)


## A radius at the feet cannot represent a galloping body. The second
## horizontal capsule runs along the spine, including the snout and the
## leading paws. Full stretch and rest were measured on the skinned clips.
## Keep the old side clearance. Push the creature,
## never the camera or the player, and preserve tangential movement.
func _forequarters(a: Foe, at: Vector3, facing: Vector3, reach: float, half_width: float) -> void:
	var gap := a.pos - at
	gap.y = 0.0
	var along := -gap.dot(facing)
	if along <= 0.0:
		return
	gap += facing * minf(reach, along)
	var stop := PlayerSystem.RADIUS + half_width
	if gap.length_squared() >= stop * stop:
		return
	var distance := gap.length()
	var axis := gap / distance if distance > 0.0001 else -facing
	a.pos += travel(a, axis * minf(stop - distance, 0.38))
	var approaching := a.vel.dot(axis)
	if approaching < 0.0:
		a.vel -= axis * (approaching * 1.10)


func clear_player(a: Foe, at: Vector3) -> void:
	if a.fly or a.def.get("anchored", false) or absf(a.pos.y - at.y) >= 1.6 or a.k <= 0.0:
		return
	var gap := a.pos - at
	gap.y = 0
	if gap.length_squared() < 7.84:
		var extension := smoothstep(0.0, 0.16, a.reach_hold)
		if a.type == "wolf":
			_forequarters(a, at, Vector3(sin(a.yaw), 0, cos(a.yaw)), lerpf(0.94, 0.87, extension), 0.42)
		elif a.type == "froststag":
			_forequarters(a, at, Vector3(sin(a.yaw), 0, cos(a.yaw)), lerpf(0.75, 1.08, extension), 0.48)
		gap = a.pos - at
		gap.y = 0.0
	var rr := a.radius + PlayerSystem.RADIUS + 0.02
	if gap.length_squared() >= rr * rr:
		return
	var d := gap.length()
	var axis := gap / d if d > 0.0001 else -Vector3(sin(a.yaw), 0, cos(a.yaw))
	a.pos += travel(a, axis * minf(rr - d, 0.38))
