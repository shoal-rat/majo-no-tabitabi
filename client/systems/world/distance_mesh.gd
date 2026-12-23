extends RefCounted
## Swap topology, not transforms, material or instance colours. Baked
## positions on these blocks are in world space. Keep the nearest point
## of the *whole batch* beyond the shader's 16 metre rejection radius.
const ENTER := 25.0
const LEAVE := 20.0
## where the simpler forms of a fresh flower take over, and the share of that at which they give way again: [five plain
## heads, one head] m. A handheld goes to the plain heads at once. At 1080p a head is three pixels wide at 40 m, one at 80.
const PLAIN := {true: [ENTER, 90.0], false: [40.0, 80.0]}
const BACK := 0.87

class Band:
	var live: MultiMesh
	var box: AABB
	var near_mesh: Mesh
	var far_mesh: Mesh
	var fresh: Mesh
	var field: Mesh
	var speck: Mesh
	var far := false
	var form := 0            # 0 the full rim, 1 plain heads, 2 one head
	var steps: Array = PLAIN[false]
	var grey := false
	var stem := 0.0

	func update(p: Vector3) -> void:
		var nearest := p.clamp(box.position, box.end)
		var d2 := p.distance_squared_to(nearest)
		if stem > 0.0:
			# The vertex shader has already collapsed every leaf and stem.
			# Restore before the next metre of travel can make them visible.
			var edge := stem + (2.0 if far else 5.0)
			if far != (d2 > edge * edge):
				far = not far
				live.visible_instance_count = 0 if far else -1
			return
		far = d2 > LEAVE * LEAVE if far else d2 >= ENTER * ENTER
		var next := near_mesh
		if far:
			next = far_mesh
			if not grey and fresh:
				var plain: float = steps[0] * (BACK if form > 0 else 1.0)
				var one: float = steps[1] * (BACK if form > 1 else 1.0)
				form = 2 if d2 >= one * one else 1 if d2 >= plain * plain or steps[0] <= ENTER else 0
				next = [fresh, field, speck][form]
		else:
			form = 0
		if next != live.mesh:
			live.mesh = next


var compact := false
var _bands := {}  # MultiMeshInstance3D -> Band, only enrolled blocks
var _eye := Vector3.INF


func bind(node: MultiMeshInstance3D) -> void:
	var mm := node.multimesh
	var previous: Band = _bands.get(node)
	if previous and previous.stem > 0.0 and previous.far:
		previous.live.visible_instance_count = -1
	_bands.erase(node)
	if not mm or not mm.mesh or not (mm.mesh.has_meta("horizon_mesh") or mm.mesh.has_meta("stalk_limit")):
		return
	var band := Band.new()
	band.live = mm
	band.box = mm.get_aabb()
	band.near_mesh = mm.mesh
	band.stem = mm.mesh.get_meta("stalk_limit", 0.0)
	band.grey = float(node.get_meta("fade_k", 0.0)) > 0.0
	if band.stem <= 0.0:
		band.far_mesh = mm.mesh.get_meta("horizon_mesh")
		if mm.mesh.has_meta("fresh_mesh"):
			band.fresh = mm.mesh.get_meta("fresh_mesh")
			band.field = mm.mesh.get_meta("field_mesh")
			band.speck = mm.mesh.get_meta("speck_mesh")
			band.steps = PLAIN[compact]
	if band.box.size.is_zero_approx() or (band.stem <= 0.0 and not band.far_mesh):
		return
	_bands[node] = band
	_eye = Vector3.INF


## Preserve the main head's ten spokes and two rings in a story fade.
## Re-evaluate without depending on the camera moving during the cut.
func fade(node: MultiMeshInstance3D, grey: bool) -> void:
	var band: Band = _bands.get(node)
	if band and band.grey != grey:
		band.grey = grey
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
