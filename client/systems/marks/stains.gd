extends RefCounted
## Short-lived scorch, frost, wet and crack marks. Keep the land's exact
## two-metre grid and triangle diagonal in one shared MultiMesh. A mark and
## a crater can arrive in either order. Sample only changed slots after
## the ground settles. The shader handles growth and erosion in between.
const SHADER := preload("res://systems/marks/stains.gdshader")
const FX_LAYER := 1 << 19
const CAP := 32
const KINDS := {"scorch": 0, "frost": 1, "wet": 2, "crack": 3}
const WORLD_MASK := 1
const STEP := 2.0
const SIDE := 6
const WIDTH := SIDE * 2 + 1
const MAX_R := STEP * (SIDE - 0.5)

var _mm: MultiMesh
var _node: MultiMeshInstance3D
var _mat: ShaderMaterial
var _slot := 0
var _until := -1.0
var _rq := PhysicsRayQueryParameters3D.new()
var _span := PackedFloat64Array()
var _at := PackedVector3Array()
var _params := PackedColorArray()
var _heights: Image
var _tex: ImageTexture
var _dirty := 0
var uploads := 0
var laid := 0


func setup(parent: Node) -> void:
	_rq.collision_mask = WORLD_MASK
	_span.resize(CAP * 2)
	_span.fill(-1.0)
	_at.resize(CAP)
	_params.resize(CAP)
	_heights = Image.create_empty(WIDTH, WIDTH * CAP, false, Image.FORMAT_RF)
	_heights.fill(Color(0,0,0,1))
	_tex = ImageTexture.create_from_image(_heights)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("bed", _tex)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = _patch()
	_mm.instance_count = CAP
	_mm.visible_instance_count = 0
	_node = MultiMeshInstance3D.new()
	_node.name = "stains"
	_node.multimesh = _mm
	_node.material_override = _mat
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.layers = FX_LAYER
	_node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	_node.visible = false
	parent.add_child(_node)


# Match world._build_tile LOD 0, including the direction of the diagonal.
# The static lattice is in sample units. The vertex shader collapses
# cells beyond the actual radius, so a small scorch has only 2x2 quads.
static func _patch() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in WIDTH:
		for x in WIDTH:
			st.add_vertex(Vector3(x - SIDE, 0.0, z - SIDE))
	for z in WIDTH - 1:
		for x in WIDTH - 1:
			var a := z * WIDTH + x
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + WIDTH)
			st.add_index(a + 1)
			st.add_index(a + WIDTH + 1)
			st.add_index(a + WIDTH)
	return st.commit()


# Above-ground architecture and larger fields keep the projector fallback.
func lay(x: float, z: float, y: float, r: float, kind: String, dur: float, now: float) -> bool:
	var k: int = KINDS.get(kind, -1)
	if k < 0 or dur <= 0.0 or r <= 0.0 or r > MAX_R or _mm == null:
		return false
	var world = G.sys("world")
	var land: float = world.height_at(x,z) if world and world.has_method("height_at") else y
	if not is_finite(land):
		return false
	if _node.is_inside_tree() and world:
		_rq.from = Vector3(x,maxf(y,land) + 1.0,z)
		_rq.to = Vector3(x,land - 0.3,z)
		var hit := _node.get_world_3d().direct_space_state.intersect_ray(_rq)
		if not hit.is_empty() and (hit.position as Vector3).y > land + 0.35:
			return false
	var angle := randf() * TAU
	var i := _slot
	_slot = (i + 1) % CAP
	_at[i] = Vector3(x, land, z)
	_span[i * 2] = now
	_span[i * 2 + 1] = now + dur
	_params[i] = Color(r, float(k), now, dur)
	# Rotate the grain, never the supporting lattice.
	_mm.set_instance_color(i, Color(randf(), cos(angle)*0.5+0.5, sin(angle)*0.5+0.5, 1.0))
	_dirty |= 1 << i
	_until = maxf(_until, now + dur)
	_node.visible = true
	laid += 1
	return true


static func centre(v: float) -> float:
	return floorf(v / STEP + 0.5) * STEP


func reshape(x0: float, z0: float, x1: float, z1: float, now: float) -> void:
	if now > _until:
		return
	for i in CAP:
		if now >= _span[i * 2 + 1]:
			continue
		var p := _at[i]
		var pad := _params[i].r + STEP
		if p.x + pad >= x0 and p.x - pad <= x1 and p.z + pad >= z0 and p.z - pad <= z1:
			_dirty |= 1 << i


func _sample(i: int, world) -> void:
	var p := _at[i]
	var h := ceili(_params[i].r / STEP + 0.5)
	var cx := centre(p.x)
	var cz := centre(p.z)
	for z in range(-h, h + 1):
		for x in range(-h, h + 1):
			var y: float = world.height_at(cx + x*STEP, cz + z*STEP) if world else p.y
			_heights.set_pixel(x + SIDE, i * WIDTH + z + SIDE, Color(y - p.y, 0, 0))
	_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
	_mm.set_instance_custom_data(i, _params[i])
	if _mm.visible_instance_count <= i:
		_mm.visible_instance_count = i + 1


func update(now: float) -> void:
	if _node == null or not _node.visible:
		return
	if now > _until + 0.05:
		_node.visible = false
		_mm.visible_instance_count = 0
		_slot = 0
		_dirty = 0
		return
	if _dirty:
		var world = G.sys("world")
		for i in CAP:
			if (_dirty & (1 << i)) and now < _span[i * 2 + 1]:
				_sample(i, world)
		_tex.update(_heights)
		uploads += 1
		_dirty = 0
	_mat.set_shader_parameter("now", now)


func live(now: float) -> int:
	if _mm == null or now > _until:
		return 0
	var c := 0
	for i in CAP:
		if now >= _span[i * 2] and now < _span[i * 2 + 1]:
			c += 1
	return c


func clear() -> void:
	if _mm == null:
		return
	_mm.visible_instance_count = 0
	_span.fill(-1.0)
	_node.visible = false
	_slot = 0
	_dirty = 0
	_until = -1.0
