class_name CraftSprites
extends MultiMeshInstance3D
## Camera-facing sprites in one MultiMesh (motes, sparkles, stand-in flames): begin(), add(pos, size, colour) per
## sprite, finish(). The buffer is preallocated; nothing is allocated per frame.

var max_n := 64
var count := 0
var _buf := PackedFloat32Array()


func _init(n: int, shader: String, nm: String) -> void:
	max_n = n
	name = nm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mm.mesh = q
	mm.instance_count = n
	mm.visible_instance_count = 0
	multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load(shader)
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0
	_buf.resize(n * 16)
	visible = false


func begin() -> void:
	count = 0


## One sprite at p, size metres (height for flames), colour c (alpha = fade).
func add(p: Vector3, size: float, c: Color, height := -1.0) -> void:
	if count >= max_n:
		return
	var h := size if height < 0.0 else height
	var i := count * 16
	_buf[i] = size
	_buf[i + 1] = 0.0
	_buf[i + 2] = 0.0
	_buf[i + 3] = p.x
	_buf[i + 4] = 0.0
	_buf[i + 5] = h
	_buf[i + 6] = 0.0
	_buf[i + 7] = p.y
	_buf[i + 8] = 0.0
	_buf[i + 9] = 0.0
	_buf[i + 10] = size
	_buf[i + 11] = p.z
	_buf[i + 12] = c.r
	_buf[i + 13] = c.g
	_buf[i + 14] = c.b
	_buf[i + 15] = c.a
	count += 1


func finish() -> void:
	if count > 0:
		multimesh.buffer = _buf
	multimesh.visible_instance_count = count
	visible = count > 0
