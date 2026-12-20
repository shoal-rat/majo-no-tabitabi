extends RefCounted
## Contact only. The directional key still owns long cast shadows. One
## depth-tested batch for the hero and the loaded speaking cast in range.
## Probe the actual receiver at their drawn position, not their destination.
const Pools := preload("res://systems/world/room_light.gd")
const CAP := 12
const UP := Vector3.UP
const FAR := 19.0
const EPS := 0.012

var node: MultiMeshInstance3D
var batch: MultiMesh
var _query := PhysicsRayQueryParameters3D.new()
var _at := PackedVector3Array()
var _point := PackedVector3Array()
var _normal := PackedVector3Array()
var _frame := 0
var _slot := 0
var _drawn := 0
var _space: PhysicsDirectSpaceState3D


func setup(parent: Node3D) -> void:
	var kit := Pools.new()
	kit.patch(Vector3.ZERO, Vector3.RIGHT * 0.68, Vector3.BACK * 0.48, 0.37)
	kit.patch(UP * 0.0004, Vector3.RIGHT * 0.356, Vector3.BACK * 0.243, 0.41)
	var mat := ShaderMaterial.new()
	mat.shader = Pools.MATERIAL
	mat.render_priority = -3
	batch = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = kit.build()
	batch.instance_count = CAP
	batch.visible_instance_count = 0
	node = MultiMeshInstance3D.new()
	node.name = "FootContacts"
	node.multimesh = batch
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	_query.collision_mask = 1
	_at.resize(CAP)
	_at.fill(Vector3.INF)
	_point.resize(CAP)
	_normal.resize(CAP)


## The baked floorboards, seams and rugs sit slightly over the flat
## foundation collider. Never snap a higher receiver (stool, upper floor).
static func floor_offset(p: Vector3, room: Array) -> float:
	var x := absf(p.x - float(room[0]))
	var z := absf(p.z - float(room[1]))
	if absf(p.y - float(room[2])) >= 0.1 or x > float(room[3]) - 0.15 or z > float(room[4]):
		return 0.0
	var inn: bool = room[4] > 9.0
	var rug := x < (3.15 if inn else 3.91) and z < (6.0 if inn else 4.6)
	return maxf(0.0, float(room[2]) + (0.079 if rug else 0.049) - p.y)


static func frame_at(normal: Vector3, yaw: float) -> Basis:
	var x := normal.cross(Vector3(sin(yaw), 0.0, cos(yaw))).normalized()
	return Basis(x, normal, x.cross(normal))


func _register(p: Vector3, yaw: float, eye: Vector3, room: Array) -> void:
	var d2 := p.distance_squared_to(eye)
	if d2 > FAR * FAR or _slot >= CAP:
		return
	var i := _slot
	_slot += 1
	# Stagger stationary anchors. Re-query immediately on steps, turns
	# around a stair landing, or an actor swapping slots.
	if p.distance_squared_to(_at[i]) > 0.000625 or (_frame + i) % 12 == 0:
		_at[i] = p
		_query.from = p + UP * 0.27
		_query.to = p - UP * 1.18
		var hit := _space.intersect_ray(_query)
		_normal[i] = hit.get("normal", Vector3.ZERO)
		_point[i] = hit.get("position", Vector3.ZERO)
	var n := _normal[i]
	if n.y < 0.56:
		return
	var centre := p - UP * ((p - _point[i]).dot(n) / n.y)
	var h := p.y - centre.y
	if h < -0.162 or h > 1.06:
		return
	var fade := (1.0 - smoothstep(0.06, 1.06, h)) * (1.0 - smoothstep(144.0, FAR * FAR, d2))
	var spread := 1.0 + 0.36 * maxf(0.0, h)
	if not room.is_empty():
		centre.y += floor_offset(centre, room)
	var basis := frame_at(n, yaw).scaled_local(Vector3(spread, 1, spread))
	batch.set_instance_transform(_drawn, Transform3D(basis, centre + n * EPS))
	batch.set_instance_color(_drawn, Color(1.0, 1.0, 1.0, fade))
	_drawn += 1


const OUTSIDE := []


func update(camera: Vector3, player, cast, room_index: int, rooms: Array) -> void:
	if not node:
		return
	if not player or not camera.is_finite() or G.mode in ["boot", "menu", "title"]:
		batch.visible_instance_count = 0
		return
	_space = node.get_world_3d().direct_space_state
	_frame += 1
	_slot = 0
	_drawn = 0
	var room: Array = rooms[room_index] if room_index >= 0 else OUTSIDE
	if player.actor and player.actor.is_visible_in_tree() and not player.on_broom:
		_register(player.visual_pos, player.yaw, camera, room)
	if cast:
		for n in cast.list:
			if n.holder and n.actor and not n.mounted and not n.air and n.actor.is_visible_in_tree():
				_register(n.holder.global_position, n.cur_yaw, camera, room)
			if _slot >= CAP:
				break
	batch.visible_instance_count = _drawn
