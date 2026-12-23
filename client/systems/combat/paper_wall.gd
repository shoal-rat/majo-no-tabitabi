extends Node3D
## The wall wandering pages make when three of them line up: loose leaves hung edge to edge between them. It stops her
## light bolts, turns slowly after her, bows and rushes forward, burns from where the fire touched it, tears in a gust.
## One draw; the leaves move on the GPU. tricks.gd tells it what happens, `meets()` answers whether a path crosses it.
const SHADER := preload("res://systems/combat/paper_wall.gdshader")
const TALL := 3.1
const LEAF := Vector2(0.62, 0.80)
const PACE := 9.5              # m/s of the rush

static var _leaf: ArrayMesh

var half := 2.6
var speed := 0.0
var mat := ShaderMaterial.new()
var _mm := MultiMesh.new()
var _cols := 0
var _rows := 0
var _t := 0.0
var _open := 0.0
var _lean := 0.0
var _end := ""                 # "" | fire | wind | fold
var _end_t := 0.0


static func leaf() -> ArrayMesh:
	if _leaf == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in 5:
			for i in 4:
				st.set_uv(Vector2(i / 3.0, j / 4.0))
				st.set_normal(Vector3.BACK)
				st.add_vertex(Vector3((i / 3.0 - 0.5) * LEAF.x, (0.5 - j / 4.0) * LEAF.y, 0.03 * sin(i * 2.1 + j)))
		for j in 4:
			for i in 3:
				var a := j * 4 + i
				for k in [a, a + 1, a + 4, a + 1, a + 5, a + 4]:
					st.add_index(k)
		st.generate_normals()
		_leaf = st.commit()
	return _leaf


func setup(members: int, tex: Texture2D) -> void:
	name = "paper_wall"
	half = 1.25 + 0.75 * members
	_cols = roundi(half * 2.0 / 0.50)
	_rows = 5 if float(G.quality.get("particles", 1.0)) >= 0.7 else 4
	mat.shader = SHADER
	mat.set_shader_parameter("page", tex)
	mat.set_shader_parameter("look_noise", Look.noise())
	mat.set_shader_parameter("look_trans", 0.55)
	mat.set_shader_parameter("span", Vector2(half * 2.0, TALL))
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = leaf()
	_mm.instance_count = _cols * _rows
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = mat
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.custom_aabb = AABB(Vector3(-half - 2.0, -1.5, -7.0), Vector3(half * 2.0 + 4.0, TALL + 4.0, 14.0))
	add_child(mi)


## Hang the leaves over the ground it stands on (land: Callable(x, z) -> y).
func drape(land: Callable) -> void:
	for i in _cols:
		var u := (i + 0.5) / _cols
		var x := (u - 0.5) * half * 2.0
		var foot := to_global(Vector3(x, 0, 0))
		var dy := clampf(float(land.call(foot.x, foot.z)) - global_position.y, -1.6, 1.6)
		for j in _rows:
			var n := i * _rows + j
			var v := (j + 0.5) / _rows
			var r := fmod(n * 0.6180339, 1.0)
			var q := fmod(n * 0.7548777 + 0.3, 1.0)
			var s := fmod(n * 0.5698403 + 0.7, 1.0)
			# no two hang alike: size, turn, height and depth all wander, so that it never reads as a grid
			var at := Vector3(x + (q - 0.5) * 0.46, dy + 0.34 + v * (TALL - 0.4) + (s - 0.5) * 0.44, (r - 0.5) * 0.62)
			var turn := Basis.from_euler(Vector3((s - 0.5) * 0.5, (r - 0.5) * 1.5, (q - 0.5) * 0.95))
			_mm.set_instance_transform(n, Transform3D(turn.scaled(Vector3.ONE * (0.74 + 0.56 * s)), at))
			_mm.set_instance_custom_data(n, Color(r, u, v, absf(u - 0.5) * 1.2 + v * 0.4))


## Where the path a -> b goes through the leaves, or INF.
func meets(a: Vector3, b: Vector3) -> Vector3:
	if _open < 0.35 or _end != "":
		return Vector3.INF
	var p := to_local(a)
	var q := to_local(b)
	if p.z * q.z > 0.0 or absf(p.z - q.z) < 1e-5:
		return Vector3.INF
	var at := p.lerp(q, p.z / (p.z - q.z))
	return to_global(at) if absf(at.x) < half + 0.2 and at.y > -0.8 and at.y < TALL + 0.2 else Vector3.INF


## Where member i of n stands: just behind the leaves.
func post(i: int, n: int) -> Vector3:
	return to_global(Vector3((i - (n - 1) * 0.5) * (half * 2.0 - 1.2) / maxf(1.0, n - 1.0), 0.0, -0.75))


func finish(how: String, at := Vector3.INF, blow := 1.0) -> void:
	if _end != "":
		return
	_end = how
	_end_t = 0.0
	speed = 0.0
	if how == "fire":
		var p := to_local(at) if at.is_finite() else Vector3(0, 1, 0)
		mat.set_shader_parameter("seat", Vector2(clampf(p.x / (half * 2.0) + 0.5, 0.0, 1.0), clampf(p.y / TALL, 0.0, 1.0)))
	elif how == "wind":
		mat.set_shader_parameter("side", blow)


func ended() -> bool:
	return _end != ""


## True once nothing is left of it.
func step(dt: float, lean: float) -> bool:
	_t += dt
	_open = move_toward(_open, 1.0 if _end != "fold" else 0.0, dt / 0.75)
	mat.set_shader_parameter("open", _open)
	if lean != _lean:
		_lean = lean
		mat.set_shader_parameter("lean", lean)
	if speed > 0.0:
		global_position += global_basis.z * speed * dt
	if _end == "":
		return false
	_end_t += dt
	if _end == "fire":
		mat.set_shader_parameter("burnt", _end_t * half * 2.6)
		return _end_t > 1.05
	if _end == "wind":
		mat.set_shader_parameter("torn", _end_t / 1.1)
		return _end_t > 1.1
	return _open <= 0.0
