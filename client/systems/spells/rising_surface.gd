extends Node
## Physical motion for the two raised spell surfaces. Only their shapes
## and riders use this clock. Sparks and dust are free to overshoot.
const HEADROOM := 2.01  # capsule, hat and a small separation margin
const SKIN := 0.003

var _hit := KinematicCollision3D.new()


func _ready() -> void:
	name = "spell_support"
	# Input at -100, character motion at 0, combat at 10. Carry after
	# walking and floor snap or Jolt would snap back to the last solid.
	process_physics_priority = 6
	set_physics_process(false)


func _physics_process(dt: float) -> void:
	if dt > 0.0:
		var spells = get_parent()
		spells.entities.update(dt, true)


static func draw(e: Dictionary) -> void:
	# PlayerSystem interpolates the last two solved positions. Match
	# the mesh to those samples, leaving the collision at its true pose.
	var dy: float = e.draw_delta * (1.0 - Engine.get_physics_interpolation_fraction())
	var vis: Node3D = e.vis
	if is_instance_valid(vis) and absf(vis.position.y - dy) > 0.00001:
		vis.position.y = dy


static func ease(t: float) -> float:
	var u := clampf(t, 0.0, 1.0)
	return 1.0 - (1.0 - u) * (1.0 - u) * (1.0 + 1.4 * u)


## Find low roofs over the footprint once, at cast time. Start each ray
## just above its own bit of terrain so a bank isn't treated as a ceiling.
## Retain the underside above head height even for a cast with no rider.
static func limit(at: Vector3, radius: float, height: float) -> float:
	var p = G.sys("player")
	if p == null or not p.get("body"):
		return height
	var world = G.sys("world")
	var rise := height
	for i in 19:
		var step := 0.0 if i == 0 else (0.50 if i <= 6 else 0.95)
		var a := i * PI / 3.0 if i <= 6 else i * PI / 6.0 + PI / 12.0
		var base := at + Vector3(cos(a),0,sin(a)) * (radius * step)
		if world:
			base.y = maxf(base.y, world.height_at(base.x, base.z))
		base.y += 0.085
		var high := Vector3(base.x, at.y + rise + HEADROOM, base.z)
		if high.y <= base.y:
			continue
		var ceiling: Dictionary = p.ray(base, high)
		if not ceiling.is_empty():
			rise = maxf(0.0, minf(rise, ceiling.position.y - at.y - HEADROOM))
			if rise <= 0.0:
				break
	return rise


## Sweep the actual body first, before raising the floor. If a rider
## enters below an overhang between the survey rays, stop that lift at
## the safe height as well. Never scoop somebody through the side.
func carry(at: Vector3, radius: float, old_top: float, new_top: float) -> float:
	if new_top <= old_top:
		return new_top
	var player = G.sys("player")
	if player == null or not player.get("body"):
		return new_top
	var p: Vector3 = player.pos
	if p.y >= new_top + SKIN or p.y < old_top - 0.10:
		return new_top
	var dx := p.x - at.x
	var dz := p.z - at.z
	if dx * dx + dz * dz > radius * radius:
		return new_top
	var gap := new_top + SKIN - p.y
	var dist := gap + maxf(0.0, HEADROOM - float(player.height))
	var reached := dist
	var stop := Vector3.UP * dist
	var body: CharacterBody3D = player.body
	# A test does not alter slide contacts or consume the next jump.
	if body.test_move(body.global_transform, stop, _hit):
		reached = minf(reached, maxf(0.0, _hit.get_travel().y))
	var allowed := clampf(reached - (dist - gap), 0.0, gap)
	if allowed > 0.0:
		player.ride_surface(allowed)
	if player.vel.y < 0.0:
		player.vel.y = 0.0
	return maxf(old_top, minf(new_top, player.pos.y - SKIN))
