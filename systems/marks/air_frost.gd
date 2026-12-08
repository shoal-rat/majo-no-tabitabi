extends RefCounted
## marks/air_frost — the shapes the web draws for a gust and an ice hit (src/fx/air-frost.js on the instanced fx grid):
##   wind_wake: tapering air sheets (2 on low quality, else 3) twisting down the cast direction, centre left open
##   frost_bloom: a cluster of faceted ice prisms (4 | 7) round a point, the middle one tallest, leaning outward
## Two MultiMesh draws (one per kind) with fixed slots reused oldest first; a slot past its life collapses in the
## shader, and a kind with nothing alive is hidden (no draw). Shader: systems/marks/air_frost.gdshader.

const SHADER := preload("res://systems/marks/air_frost.gdshader")
const FX_LAYER := 1 << 19         # render layer 20, as every fx mesh (decals skip it)
const CAP := {7: 24, 8: 64}       # ribbons, prisms
const TAU_ := TAU
const GOLDEN := 2.399963

var _mm := {}                     # kind → MultiMesh
var _node := {}                   # kind → MultiMeshInstance3D
var _mat := {}                    # kind → ShaderMaterial
var _slot := {7: 0, 8: 0}
var _until := {7: -1.0, 8: -1.0}  # game time the last live shape of a kind ends
var _q := 1.0
var spawned := 0


func setup(parent: Node) -> void:
	var qd: Dictionary = G.quality if G.quality is Dictionary else {}
	_q = clampf(float(qd.get("particles", qd.get("flora_density", 1.0))), 0.4, 1.3)
	for kind in [7, 8]:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("kind", kind)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _grid(9, [0.0, 0.19, 0.42, 0.66, 1.0]) if kind == 8 else _grid(25, [0.0, 0.25, 0.5, 0.75, 1.0])
		mm.instance_count = CAP[kind]
		for i in CAP[kind]:
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -1e4, 0)))
			mm.set_instance_custom_data(i, Color(0, 0, -1e6, 0))
			mm.set_instance_color(i, Color(0, 0, 0, 0))
		var n := MultiMeshInstance3D.new()
		n.name = "air_frost_%d" % kind
		n.multimesh = mm
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.layers = FX_LAYER
		n.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
		n.visible = false
		parent.add_child(n)
		_mm[kind] = mm
		_node[kind] = n
		_mat[kind] = m


## A (u, v) grid: `cols` columns evenly over u, rows at the given v.
static func _grid(cols: int, rows: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rows.size():
		for i in cols:
			st.set_uv(Vector2(float(i) / (cols - 1), rows[j]))
			st.add_vertex(Vector3(float(i) / (cols - 1), rows[j], 0.0))
	for j in rows.size() - 1:
		for i in cols - 1:
			var a := j * cols + i
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + cols)
			st.add_index(a + 1)
			st.add_index(a + cols + 1)
			st.add_index(a + cols)
	return st.commit()


## Basis with Y along `up`, turned by `start` round it.
static func _basis(up: Vector3, start: float) -> Basis:
	var y := up.normalized() if up.length_squared() > 1e-8 else Vector3.UP
	var ref := Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y)
	var xs := x * cos(start) + z * sin(start)
	var zs := -x * sin(start) + z * cos(start)
	return Basis(xs, y, zs)


func _put(kind: int, b: Basis, pos: Vector3, custom: Color, col: Color, now: float) -> void:
	var mm: MultiMesh = _mm.get(kind)
	if mm == null:
		return
	var i: int = _slot[kind]
	_slot[kind] = (i + 1) % CAP[kind]
	mm.set_instance_transform(i, Transform3D(b, pos))
	mm.set_instance_custom_data(i, custom)
	mm.set_instance_color(i, col)
	_until[kind] = maxf(_until[kind], custom.b + custom.a)
	_node[kind].visible = true
	spawned += 1


## web kit.frostBloom(pos, r, h, {dur})
func frost_bloom(pos: Vector3, r: float, h: float, dur: float, now: float) -> void:
	var count := 4 if _q < 0.65 else 7
	var phase := randf() * TAU_
	for i in count:
		var a := phase + i * GOLDEN
		var center := i == 0
		var span := 0.06 if center else (0.51 if i % 2 == 1 else 0.90)
		var spread := 0.09 if center else 0.38 + 0.38 * span
		var height := h * (1.15 if center else (0.81 if i % 2 == 1 else 0.58))
		var up := Vector3(sin(a) * spread, 1.0, cos(a) * spread).normalized()
		var p := pos + Vector3(sin(a) * r * span, -0.07 * h, cos(a) * r * span)
		var d := dur * (1.0 if center else 0.85)
		_put(8, _basis(up, a), p, Color(height * (0.2 if center else 0.16), height, now + span * 0.13, d),
			Color(randf(), 0.0, 0.0, 0.0), now)


## web kit.windWake(pos, dir, len, r, {dur})
func wind_wake(pos: Vector3, dir: Vector3, length: float, r: float, dur: float, now: float) -> void:
	var count := 2 if _q < 0.65 else 3
	for i in count:
		var start := i * TAU_ / count - 0.35
		_put(7, _basis(dir, start), pos, Color(r * (0.19 if i == 0 else 0.095), r * (1.05 if i == 0 else 0.77),
			now + i * 0.028, dur * (1.0 - 0.06 * i)), Color(length, 4.4 + i * 0.7, 0.68 if i == 0 else 0.5, 0.0 if i == 0 else 1.0), now)


func update(now: float) -> void:
	for kind in _mat:
		var n: MultiMeshInstance3D = _node[kind]
		if not n.visible:
			continue
		if now > _until[kind] + 0.05:
			n.visible = false
			continue
		(_mat[kind] as ShaderMaterial).set_shader_parameter("now", now)


func count() -> int:
	return spawned


func clear() -> void:
	for kind in _mm:
		var mm: MultiMesh = _mm[kind]
		for i in CAP[kind]:
			mm.set_instance_custom_data(i, Color(0, 0, -1e6, 0))
		_node[kind].visible = false
		_until[kind] = -1.0
