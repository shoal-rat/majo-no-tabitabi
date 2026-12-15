extends RefCounted
## Swap topology, not transforms, material or instance colours. Baked
## positions on these blocks are in world space. Keep the nearest point
## of the *whole batch* beyond the shader's 16 metre rejection radius.
const ENTER := 25.0
const LEAVE := 20.0

class Band:
	var live: MultiMesh
	var box: AABB
	var near_mesh: Mesh
	var far_mesh: Mesh
	var far := false

	func update(p: Vector3) -> void:
		var nearest := p.clamp(box.position, box.end)
		var d2 := p.distance_squared_to(nearest)
		var next := d2 > LEAVE * LEAVE if far else d2 >= ENTER * ENTER
		if next != far:
			far = next
			live.mesh = far_mesh if far else near_mesh


var _bands := {}  # MultiMeshInstance3D -> Band, only enrolled blocks
var _eye := Vector3.INF


func bind(node: MultiMeshInstance3D) -> void:
	var mm := node.multimesh
	_bands.erase(node)
	if not mm or not mm.mesh or not mm.mesh.has_meta("horizon_mesh"):
		return
	var band := Band.new()
	band.live = mm
	band.box = mm.get_aabb()
	band.near_mesh = mm.mesh
	band.far_mesh = mm.mesh.get_meta("horizon_mesh")
	if band.box.size.is_zero_approx() or not band.far_mesh:
		return
	_bands[node] = band
	_eye = Vector3.INF


func drop(parent: Node3D) -> void:
	if _bands.is_empty():
		return
	for node in _bands.keys():
		if not is_instance_valid(node) or node.get_parent() == parent:
			_bands.erase(node)


func follow(p: Vector3) -> void:
	if _bands.is_empty() or p.distance_squared_to(_eye) < 1.0:
		return
	_eye = p
	for node in _bands:
		var band: Band = _bands[node]
		band.update(p)
