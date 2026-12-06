class_name CraftKnots
extends MultiMeshInstance3D
## Star knots 「结星」 (web src/craft/knots.js): small four-pointed gold glints where tied parts meet, and brighter,
## pulsing ones where a held part would tie. One MultiMesh of camera-facing quads; the star is drawn in the shader.
## Positions are written each frame into the preallocated buffer (no allocation).

var max_n := 100
var count := 0
var _buf := PackedFloat32Array()


func _init(n: int = 100) -> void:
	max_n = n
	name = "craft_knots"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(0.42, 0.42)
	mm.mesh = q
	mm.instance_count = n
	mm.visible_instance_count = 0
	multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load("res://systems/craft/knot.gdshader")
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0
	_buf.resize(n * 16)


func begin() -> void:
	count = 0


## One glint at p, brightness k (0..1.6).
func add(p: Vector3, k: float) -> void:
	if count >= max_n:
		return
	var i := count * 16
	_buf[i] = 1.0
	_buf[i + 1] = 0.0
	_buf[i + 2] = 0.0
	_buf[i + 3] = p.x
	_buf[i + 4] = 0.0
	_buf[i + 5] = 1.0
	_buf[i + 6] = 0.0
	_buf[i + 7] = p.y
	_buf[i + 8] = 0.0
	_buf[i + 9] = 0.0
	_buf[i + 10] = 1.0
	_buf[i + 11] = p.z
	_buf[i + 12] = k
	_buf[i + 13] = k * 0.86
	_buf[i + 14] = k * 0.58
	_buf[i + 15] = 1.0
	count += 1


func finish() -> void:
	if count > 0:
		multimesh.buffer = _buf
	multimesh.visible_instance_count = count
	visible = count > 0
