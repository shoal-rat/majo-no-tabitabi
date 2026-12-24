extends RefCounted
## The heron's reeds: a dozen stalks and two bulrushes come up round her feet when nobody sees her, and go down again. One mesh.

const Kit := preload("res://systems/world/wonder_mesh.gd")
const GREEN := [Color("8a9a5c"), Color("a3ab69"), Color("6f8455"), Color("b9b27c")]
const HEAD := Color("6a4a35")

static var _mesh: ArrayMesh
var _node: MeshInstance3D
var _k := 0.0
var _to := 0.0


static func mesh() -> ArrayMesh:
	if _mesh == null:
		var k = Kit.new()
		k.rng.seed = 611
		for i in 15:
			var a := i * 2.399
			var foot := Vector3(cos(a), 0.0, sin(a)) * k.jitter(0.52, 0.86)
			var top: Vector3 = foot * k.jitter(0.98, 1.25) + Vector3.UP * k.jitter(0.75, 1.35)
			var bend: Vector3 = foot.lerp(top, 0.55) - foot * 0.06
			k.cord(PackedVector3Array([foot, bend, top]), 0.011, GREEN[i % 4], 0, 4)
			for q in 2:
				k.leaf(foot.lerp(bend, 0.4 + 0.5 * q), Vector3(k.jitter(-0.18, 0.18), k.jitter(0.28, 0.5), k.jitter(-0.18, 0.18)), 0.028, GREEN[(i + q + 1) % 4])
			if i % 6 == 1:
				k.bead(top, 0.028, 0.10, HEAD)
		_mesh = k.build()
	return _mesh


func grow(at: Vector3) -> void:
	if _node == null:
		_node = MeshInstance3D.new()
		_node.mesh = mesh()
		_node.material_override = G.sys("world").details.material()
		_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		G.world_root.add_child(_node)
	_node.global_position = at
	_node.visible = true
	_to = 1.0


func sink() -> void:
	_to = 0.0


func update(dt: float) -> void:
	if _node == null or not _node.visible:
		return
	_k = move_toward(_k, _to, dt * (3.4 if _to > 0.0 else 2.2))
	var e := 1.0 - pow(1.0 - _k, 3.0)
	_node.scale = Vector3(0.7 + 0.3 * e, maxf(0.01, e), 0.7 + 0.3 * e)
	if _k <= 0.0 and _to <= 0.0:
		_node.visible = false
