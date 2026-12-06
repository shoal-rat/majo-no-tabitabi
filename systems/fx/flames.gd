extends RefCounted
## fx flame cards: many burning cells (the 2 m grass-fire grid, burning props) in one instanced draw
## (fx_flame.gdshader). set_cell(i, pos, size, strength) each time a cell changes; strength 0 hides it.

const FX_LAYER := 1 << 19      # render layer 20: every fx mesh (decals skip it)

const SHADER := preload("res://systems/fx/fx_flame.gdshader")
const Ribbons := preload("res://systems/fx/ribbons.gd")


class Flames:
	extends RefCounted
	var _f
	var _mm: MultiMesh
	var _mmi: MultiMeshInstance3D
	var _max := 0
	var _last := PackedVector4Array()   # last pos + size*strength sign per cell (skip unchanged writes)
	var removed := false
	var count: int:
		get: return _mm.visible_instance_count if _mm else 0
		set(v):
			if _mm:
				_mm.visible_instance_count = clampi(v, 0, _max)

	func set_cell(i: int, pos: Vector3, size: float, strength: float) -> void:
		if removed or i < 0 or i >= _max:
			return
		var key := Vector4(pos.x + size * 1000.0, pos.y, pos.z, strength)
		if _last[i] == key:
			return
		_last[i] = key
		var s := maxf(size, 0.01)
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), pos))
		_mm.set_instance_custom_data(i, Color(clampf(strength, 0.0, 1.5), float(i % 97) / 97.0, 0.0, 0.0))
		if i >= _mm.visible_instance_count:
			_mm.visible_instance_count = i + 1

	func remove() -> void:
		if removed:
			return
		removed = true
		if _f:
			_f._free(self)


var root: Node3D
var now := 0.0
var _mat: ShaderMaterial
var _mesh: Mesh
var _live: Array = []


func setup(parent: Node3D) -> void:
	root = parent
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	var q := QuadMesh.new()   # x -.5..+.5, y -.5..+.5 (the shader puts the foot at the cell)
	_mesh = q


func add(n: int) -> Flames:
	var h := Flames.new()
	h._f = self
	h._max = clampi(n, 1, 4096)
	h._mm = MultiMesh.new()
	h._mm.transform_format = MultiMesh.TRANSFORM_3D
	h._mm.use_custom_data = true
	h._mm.mesh = _mesh
	h._mm.instance_count = h._max
	h._mm.visible_instance_count = 0
	h._last.resize(h._max)
	for i in h._max:
		h._last[i] = Vector4(INF, 0, 0, 0)
		h._mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	h._mmi = MultiMeshInstance3D.new()
	h._mmi.layers = FX_LAYER
	h._mmi.multimesh = h._mm
	h._mmi.material_override = _mat
	h._mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h._mmi.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	root.add_child(h._mmi)
	_live.append(h)
	return h


func _free(h: Flames) -> void:
	_live.erase(h)
	if h._mmi:
		h._mmi.queue_free()
		h._mmi = null
	h._mm = null


func update(t: float) -> void:
	now = t
	_mat.set_shader_parameter("now", now)


func counts() -> int:
	return _live.size()


func clear() -> void:
	for h in _live.duplicate():
		h.remove()
