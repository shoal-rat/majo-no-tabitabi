extends RefCounted
## marks/stains — the fx kit's ground marks (web src/fx/kit.js `mark`): a dark scorch, a feathery frost, a wet sheen or
## a crack, each a disc on the ground plane under it (web world/ground.js groundPlane) that grows a little and is eaten
## away by its noise over its life, the rims of the holes lighter (web fx/shapes.js disc). One MultiMesh draw, its
## slots reused oldest first; a slot past its life collapses in the shader, and the draw is hidden while nothing lives.
## Shader: systems/marks/stains.gdshader.

const SHADER := preload("res://systems/marks/stains.gdshader")
const FX_LAYER := 1 << 19         # render layer 20, as every fx mesh (decals skip it)
const CAP := 32
const KINDS := {"scorch": 0, "frost": 1, "wet": 2, "crack": 3}
const TILE_U := {0: 3.0, 2: 2.0, 3: 3.0}   # the noise's tiles round the disc (frost: max(6, round(r x 4)))
const LIFT := 0.12                # web groundPlane: no sample more than this under the plane
const MAX_GRADE := 0.7            # rise per metre
const WORLD_MASK := 1             # the land, decks, bridges and roofs (systems/player WORLD_MASK)

var _mm: MultiMesh
var _node: MultiMeshInstance3D
var _mat: ShaderMaterial
var _slot := 0
var _until := -1.0                # game time the last live stain ends
var _s := PackedFloat32Array()    # the plane fit's samples: dx, dz, y (25)
var _rq := PhysicsRayQueryParameters3D.new()
var _span := PackedFloat64Array()  # per slot: birth, end (s)
var laid := 0


func setup(parent: Node) -> void:
	_s.resize(25 * 3)
	_rq.collision_mask = WORLD_MASK
	_span.resize(CAP * 2)
	_span.fill(-1.0)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = _disc(33, [0.0, 0.2, 0.4, 0.58, 0.74, 0.87, 1.0])
	_mm.instance_count = CAP
	for i in CAP:
		_mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -1e4, 0)))
		_mm.set_instance_custom_data(i, Color(0, 0, -1e6, 0))
		_mm.set_instance_color(i, Color(0, 0, 0, 0))
	_node = MultiMeshInstance3D.new()
	_node.name = "stains"
	_node.multimesh = _mm
	_node.material_override = _mat
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.layers = FX_LAYER
	_node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	_node.visible = false
	parent.add_child(_node)


## A (u, v) grid: u round the disc (`cols` columns, the first and last meeting), v out from the centre at the given rows.
static func _disc(cols: int, rows: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rows.size():
		for i in cols:
			var u := float(i) / (cols - 1)
			st.set_uv(Vector2(u, rows[j]))
			st.add_vertex(Vector3(cos(u * TAU), 0.0, sin(u * TAU)) * float(rows[j]))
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


## Lay a stain of `kind` (scorch | frost | wet | crack) r m wide at (x, z) for dur s; y: the blast's height (the ground
## when the world has none). false = a kind it does not draw, or a deck, a bridge or a roof under the blast (the land's
## plane would lie hidden beneath it): the caller keeps its own mark, a decal that drapes over them.
func lay(x: float, z: float, y: float, r: float, kind: String, dur: float, now: float) -> bool:
	var k: int = KINDS.get(kind, -1)
	if k < 0 or dur <= 0.0 or r <= 0.0 or _mm == null:
		return false
	var plane := _bed(x, z, r, y)
	if _node.is_inside_tree() and _s[2] > -1e8:
		var land := _s[2]
		_rq.from = Vector3(x, maxf(y, land) + 1.0, z)
		_rq.to = Vector3(x, land - 0.3, z)
		var hit := _node.get_world_3d().direct_space_state.intersect_ray(_rq)
		if not hit.is_empty() and (hit.position as Vector3).y > land + 0.35:
			return false
	var up := Vector3(plane.x, plane.y, plane.z)
	var ref := Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD
	var bz := ref.cross(up).normalized()
	var bx := up.cross(bz)
	var a := randf() * TAU
	var b := Basis(bx * cos(a) + bz * sin(a), up, -bx * sin(a) + bz * cos(a))
	var i := _slot
	_slot = (i + 1) % CAP
	_mm.set_instance_transform(i, Transform3D(b, Vector3(x, plane.w + 0.03, z)))
	_mm.set_instance_custom_data(i, Color(r, float(k), now, dur))
	_span[i * 2] = now
	_span[i * 2 + 1] = now + dur
	_mm.set_instance_color(i, Color(randf(), maxf(6.0, roundf(r * 4.0)) if k == 1 else float(TILE_U[k]), 0.0, 0.0))
	_until = maxf(_until, now + dur)
	_node.visible = true
	laid += 1
	return true


## web world/ground.js groundPlane: least squares over the centre and three rings of 8, tilted at most MAX_GRADE, then
## lowered until no sample lies more than LIFT under it (on a ridge, a bank or a crater's rim the disc sinks into the
## ground instead of hanging in the air). Returns (normal xyz, plane height at the centre).
func _bed(x: float, z: float, r: float, y: float) -> Vector4:
	var W = G.sys("world")
	_s[2] = -1e9
	if W == null or not W.has_method("height_at"):
		return Vector4(0, 1, 0, y)
	var R := maxf(0.3, r)
	var n := 0
	var s := 0.0
	var sx := 0.0
	var sz := 0.0
	var kk := 0.0
	for ring in 4:
		for i in (1 if ring == 0 else 8):
			var dx := 0.0
			var dz := 0.0
			if ring > 0:
				var a := (i + ring * 0.5) * PI / 4.0
				var d := R * ring / 3.0
				dx = cos(a) * d
				dz = sin(a) * d
			var h := float(W.height_at(x + dx, z + dz))
			if not is_finite(h) or h < -1000.0:
				h = y
			_s[n * 3] = dx
			_s[n * 3 + 1] = dz
			_s[n * 3 + 2] = h
			n += 1
			s += h
			sx += h * dx
			sz += h * dz
			kk += dx * dx
	var b := sx / kk
	var c := sz / kk
	var g := sqrt(b * b + c * c)
	if g > MAX_GRADE:
		b *= MAX_GRADE / g
		c *= MAX_GRADE / g
	var y0 := s / n
	var over := 0.0
	for i in n:
		over = maxf(over, y0 + b * _s[i * 3] + c * _s[i * 3 + 1] - _s[i * 3 + 2])
	var nv := Vector3(-b, 1.0, -c).normalized()
	return Vector4(nv.x, nv.y, nv.z, y0 - maxf(0.0, over - LIFT))


func update(now: float) -> void:
	if _node == null or not _node.visible:
		return
	if now > _until + 0.05:
		_node.visible = false
		return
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
	for i in CAP:
		_mm.set_instance_custom_data(i, Color(0, 0, -1e6, 0))
	_span.fill(-1.0)
	_node.visible = false
	_until = -1.0
