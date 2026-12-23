extends RefCounted
## What the places of the Painted Downs share (docs/systems/regions.md): the eight colours of the clay, which of them she
## has found and which are dyed, and the cloth itself. One material for all of it, so that a colour poured into its vat
## climbs in every length, pennant and streamer at once.

const CLOTH := preload("res://render/dyed_cloth.gdshader")
## cream, ochre, persimmon, madder, plum, slate blue, celadon, lotus: the earth, and the deeper colour cloth takes from it.
const EARTH := ["f0debc", "dea054", "da8448", "c85c52", "86506a", "68829e", "96b49c", "e8b496"]
const DYE := ["f4e7c6", "e8a52f", "ee6f2d", "d23b52", "8a4aa0", "2f6db4", "4fae92", "f29a9c"]
enum {LENGTH, STREAMER, PENNANT, LIQUOR, GATE, THREAD, BAND}

static var _cloth: ShaderMaterial
static var _have := PackedFloat32Array()
static var _frame := -1


## On the main thread (make_materials).
static func cloth() -> ShaderMaterial:
	if _cloth == null:
		_have.resize(8)
		var m := ShaderMaterial.new()
		m.shader = CLOTH
		m.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
		var cols := PackedVector3Array()
		for c: String in DYE:
			var q := Color(c).srgb_to_linear()
			cols.append(Vector3(q.r, q.g, q.b))
		m.set_shader_parameter("dye", cols)
		m.set_shader_parameter("have", _have)
		_cloth = m
	return _cloth


static func state() -> Dictionary:
	var R = G.sys("regions")
	return R.state("painted_downs") if R else {}


static func has(which: String, i: int) -> bool:
	return int(state().get(which, 0)) & (1 << i) != 0


static func put(which: String, i: int) -> void:
	var st := state()
	st[which] = int(st.get(which, 0)) | (1 << i)


static func count(which: String) -> int:
	var n := 0
	for i in 8:
		n += 1 if has(which, i) else 0
	return n


## What is dyed stands in its colour at once (a save was loaded, she comes back).
static func show() -> void:
	for i in 8:
		_have[i] = 1.0 if has("dyed", i) else 0.0
	cloth().set_shader_parameter("have", _have)


## Colours on their way up the cloth (whichever place asks first in a frame). True while one still climbs.
static func climb(dt: float) -> bool:
	if _frame == Engine.get_process_frames():
		return false
	_frame = Engine.get_process_frames()
	var moving := false
	for i in 8:
		var to := 1.0 if has("dyed", i) else 0.0
		if _have[i] != to:
			_have[i] = move_toward(_have[i], to, dt / 6.5)
			moving = true
	if moving:
		_cloth.set_shader_parameter("have", _have)
	return moving


## A piece of cloth, 1 x 1, its held edge at the top (y 0 to -1). across, down: how finely it is woven for the waves.
## wind 0..1; pattern 0 none, 0.3 flowers, 0.6 bars, 0.9 diamonds. pointed: a pennant.
static func weave(across: int, down: int, wind := 1.0, pattern := 0.0, pointed := false) -> ArrayMesh:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()
	for j in down + 1:
		for i in across + 1:
			var u := i / float(across)
			var v := j / float(down)
			p.append(Vector3((u - 0.5) * ((1.0 - v) if pointed else 1.0), -v, 0.0))
			n.append(Vector3(0, 0, 1))
			uv.append(Vector2(u, v))
			col.append(Color(wind, pattern, 0.0, 1.0))
			if i and j:
				var a := (j - 1) * (across + 1) + i - 1
				var b := a + across + 1
				ix.append_array(PackedInt32Array([a, a + 1, b + 1, a, b + 1, b]))
	return _mesh(p, n, uv, col, ix)


## A round of liquor, radius 1.
static func liquor() -> ArrayMesh:
	var p := PackedVector3Array([Vector3.ZERO])
	var n := PackedVector3Array([Vector3.UP])
	var uv := PackedVector2Array([Vector2(0, 0)])
	var col := PackedColorArray([Color(0, 0, 0, 1)])
	var ix := PackedInt32Array()
	for i in 18:
		var a := TAU * i / 18.0
		p.append(Vector3(cos(a), 0, sin(a)))
		n.append(Vector3.UP)
		uv.append(Vector2(0, 1))
		col.append(Color(0, 0, 0, 1))
		ix.append_array(PackedInt32Array([0, 1 + i, 1 + (i + 1) % 18]))
	return _mesh(p, n, uv, col, ix)


## Thread wound on a bobbin, radius 1, 1 high.
static func wound() -> ArrayMesh:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()
	for j in 5:
		for i in 25:
			var a := TAU * i / 24.0
			var bow := 1.0 + 0.05 * sin(PI * j / 4.0)
			p.append(Vector3(cos(a) * bow, j / 4.0, sin(a) * bow))
			n.append(Vector3(cos(a), 0, sin(a)))
			uv.append(Vector2(i / 24.0, j / 4.0))
			col.append(Color(0, 0, 0, 1))
			if i and j:
				var q := (j - 1) * 25 + i - 1
				ix.append_array(PackedInt32Array([q, q + 1, q + 26, q, q + 26, q + 25]))
	return _mesh(p, n, uv, col, ix)


static func _mesh(p: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, col: PackedColorArray, ix: PackedInt32Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## Many of one piece. rows: [Transform3D, colour 0..7, phase 0..1, how it hangs, w].
static func many(mesh: ArrayMesh, rows: Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = rows.size()
	for i in rows.size():
		var q: Array = rows[i]
		mm.set_instance_transform(i, q[0])
		mm.set_instance_custom_data(i, Color(int(q[1]) / 8.0, float(q[2]), float(q[3]), float(q[4]) if q.size() > 4 else 0.0))
	return mm


static func earth(i: int) -> Color:
	return Color(EARTH[i % 8])


static func ink(i: int) -> Color:
	return Color(DYE[i % 8])
