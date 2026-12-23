extends "res://systems/regions/wayside.gd"
## A door that stands in a field by itself. Through it one sees the very same field in another season; whoever goes
## through carries a little of it along for a while.
## Learnt from the doors left standing on Teshima and from the four doors of a folding screen of the seasons.

const WIDE := 1.36                              # the opening
const TALL := 2.46
const STAY := 45.0                              # s the season stays with her
const TINT := ["f2b7c4", "e8b545", "d8662c", "a9cbe6"]
const PAINT := ["8fae7c", "3f6f8f", "8a4338", "4d5a86"]
const COUNT := 110

static var _with: MultiMeshInstance3D           # what she carries, one for all four doors
static var _owner = null

var b := Basis()                                # +z the side the path comes from
var _pane: ShaderMaterial
var _was := 0.0                                 # her side of the frame, last frame
var _left := 0.0                                # s the season still stays


func make_materials() -> void:
	_pane = ShaderMaterial.new()
	_pane.shader = preload("res://render/season_pane.gdshader")
	_pane.set_shader_parameter("season", k_from(row))


static func k_from(r: Dictionary) -> int:
	return int(r.get("k", 0))


func plant() -> void:
	super()
	b = F.basis(float(row.get("yaw", 0.0)))


func far() -> void:
	plant()
	var k = part("frame", {"to": 460.0})
	var paint := Color(PAINT[k_])
	var trim := F.CREAM.lerp(Color(TINT[k_]), 0.25)
	for s in [-1.0, 1.0]:                                    # jambs on stone blocks, with a slender column before each
		var x: float = s * (WIDE * 0.5 + 0.10)
		k.block(foot + b * Vector3(x, 0.24 + TALL * 0.5 - 0.10, 0), Vector3(0.20, TALL - 0.02, 0.24), paint, b)
		k.block(foot + b * Vector3(x - s * 0.105, 0.24 + TALL * 0.5 - 0.10, 0), Vector3(0.025, TALL - 0.02, 0.10), trim, b)
		for z in [-1.0, 1.0]:
			k.lathe(foot + b * Vector3(x, 0.24, z * 0.155), PackedVector2Array([Vector2(0.075, 0.0), Vector2(0.075, 0.05), Vector2(0.045, 0.09), Vector2(0.040, TALL * 0.5), Vector2(0.045, TALL - 0.42), Vector2(0.080, TALL - 0.36), Vector2(0.080, TALL - 0.30)]), trim, 9)
	var top := foot + U_ * (0.24 + TALL - 0.10)
	k.block(top + U_ * 0.10, Vector3(WIDE + 0.72, 0.22, 0.34), paint, b)
	k.block(top + U_ * 0.235, Vector3(WIDE + 0.88, 0.055, 0.44), trim, b)
	var arc := PackedVector2Array()                          # the gable over it, a half round with the season's sign
	for i in 15:
		var a := PI * i / 14.0
		arc.append(Vector2(cos(a) * (WIDE * 0.5 + 0.26), sin(a) * 0.62))
	for z in [-0.09, 0.09]:
		F.sheet(k, arc, Transform3D(b, top + U_ * 0.26 + b.z * z), paint.lightened(0.05), 0)
	var rim := PackedVector3Array()
	for i in 19:
		var a := PI * i / 18.0
		rim.append(top + U_ * 0.26 + b * Vector3(cos(a) * (WIDE * 0.5 + 0.27), sin(a) * 0.63, 0))
	F.tube(k, rim, _same(19, 0.055, 0.13), _hues(19, trim), 0, 8)
	for z in [-1.0, 1.0]:
		_sign(k, Transform3D(b * Basis(U_, 0.0 if z > 0.0 else PI), top + U_ * 0.52 + b.z * z * 0.105))
	_climber(k, paint)
	# the leaf, swung wide open
	var hinge := foot + b * Vector3(-WIDE * 0.5 - 0.02, 0.10, 0.13)
	var o := b * Basis(U_, -1.92)
	var mid := hinge + o * Vector3(WIDE * 0.5, TALL * 0.5, 0)
	k.block(mid, Vector3(WIDE - 0.03, TALL - 0.06, 0.055), paint.lightened(0.10), o)
	for z in [-1.0, 1.0]:
		for q: Array in [[0.0, 0.56, 0.86, 1.02], [0.0, -0.66, 0.86, 0.86]]:
			k.block(mid + o * Vector3(q[0], q[1], z * 0.034), Vector3(q[2], q[3], 0.014), trim, o)
			k.block(mid + o * Vector3(q[0], q[1], z * 0.042), Vector3(q[2] - 0.12, q[3] - 0.12, 0.014), paint.lightened(0.18), o)
		k.bead(mid + o * Vector3(WIDE * 0.5 - 0.13, -0.06, z * 0.065), 0.045, 0.045, F.BRASS_KNOB, k.BRASS)
	k = part("stones", {"to": 300.0, "finish": stone()})     # blocks under the jambs, the sill, a step to either side
	for s in [-1.0, 1.0]:
		k.block(foot + b * Vector3(s * (WIDE * 0.5 + 0.10), 0.0, 0), Vector3(0.38, 0.48, 0.48), Color("a4a8ae"), b)
		k.block(foot + b * Vector3(0, -0.065, s * 0.60), Vector3(WIDE + 0.44, 0.22, 0.56), Color("aaa59d", 0.42), b)
	k.block(foot + b * Vector3(0, 0.0, 0), Vector3(WIDE + 0.02, 0.20, 0.60), Color("b2b5b8", 0.35), b)
	for q in k._p.size():
		k._uvs[q] = Vector2(0.0, maxf(0.05, (k._p[q] as Vector3).y - foot.y + 0.08))
	k = part("pane", {"to": 460.0, "finish": _pane, "shadow": false})
	var y0 := 0.10
	var y1 := 0.24 + TALL - 0.11
	var w := WIDE * 0.5
	var f: int = k._p.size()
	for q: Array in [[-w, y0, 0.0, 0.0], [w, y0, 1.0, 0.0], [w, y1, 1.0, 1.0], [-w, y1, 0.0, 1.0]]:
		k.point(Vector3(q[0], q[1], 0), Vector3(0, 0, 1), Color.WHITE, 0, 0.0)
		k._uvs[k._uvs.size() - 1] = Vector2(q[2], q[3])
	k._tri.append_array(PackedInt32Array([f, f + 2, f + 1, f, f + 3, f + 2]))


## What climbs up one side and along the lintel: cherry twigs, morning glories, red vine, or ice.
func _climber(k, paint: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 930 + k_
	var way := PackedVector3Array()
	var top := 0.24 + TALL - 0.10
	for i in 25:
		var t := i / 24.0
		var p := Vector3(WIDE * 0.5 + 0.22 + 0.05 * sin(t * 15.0), t * 1.55 * top, 0.13 * sin(t * 12.0 + 1.0))
		if p.y > top + 0.10:                                 # round the corner and along the top
			p = Vector3(WIDE * 0.5 + 0.26 - (p.y - top - 0.10) * 1.05, top + 0.27 + 0.05 * sin(t * 21.0), 0.12 + 0.03 * sin(t * 17.0))
		way.append(foot + b * p)
	if k_ == 3:                                              # icicles from the lintel, snow on the gable
		for i in 27:
			var x := lerpf(-WIDE * 0.5 - 0.30, WIDE * 0.5 + 0.30, (i + rng.randf() * 0.6) / 27.0)
			for z in [-0.205, 0.205]:
				var long := rng.randf_range(0.05, 0.27)
				k.lathe(foot + b * Vector3(x, top + 0.215 - long, z), PackedVector2Array([Vector2(0.002, 0.0), Vector2(0.016, long * 0.75), Vector2(0.022, long)]), Color("d9ecfb"), 5)
		var cap := PackedVector3Array()
		for i in 19:
			var a := lerpf(0.42, PI - 0.42, i / 18.0)
			cap.append(foot + b * Vector3(cos(a) * (WIDE * 0.5 + 0.30), top + 0.275 + sin(a) * 0.67, 0))
		var wide := PackedVector2Array()
		for i in 19:
			wide.append(Vector2(0.155, 0.075) * (0.35 + 0.65 * sin(PI * i / 18.0)))
		F.tube(k, cap, wide, [Color("f4f9ff")], 0, 8)
		return
	k.cord(way, 0.017, Color("6d5140"), 0, 5)
	var leaves: Array = [Color("8fb35a"), Color("5f9a4a"), Color("d2442c")]
	for i in 150:
		var at := rng.randf() * 23.9
		var p := way[int(at)].lerp(way[int(at) + 1], at - int(at))
		var out := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.7, 0.8), rng.randf_range(-1, 1)).normalized()
		p += out * 0.03
		var long: float = rng.randf_range(0.07, 0.125)
		var tone: Color = (leaves[k_] as Color).lightened(rng.randf_range(-0.10, 0.20))
		if k_ == 2 and rng.randf() < 0.35:
			tone = Color("ee9a35").lightened(rng.randf() * 0.15)
		F.petal(k, p, p + out * long + U_ * -0.03, long * 0.85, tone, (U_ + out * 0.4).normalized())
	for i in [120, 26, 0][k_]:                               # blossoms
		var at := rng.randf() * 23.9
		var p := way[int(at)].lerp(way[int(at) + 1], at - int(at))
		var out := (Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.8), 0) + b.z * (1.0 if rng.randf() < 0.6 else -1.0)).normalized()
		p += out * rng.randf_range(0.05, 0.11)
		var x := U_.cross(out).normalized()
		var y := out.cross(x)
		if k_ == 0:
			for j in 5:
				var d := x * cos(TAU * j / 5.0) + y * sin(TAU * j / 5.0)
				F.petal(k, p, p + d * 0.036 + out * 0.008, 0.032, Color("ffd0dc").lightened(rng.randf() * 0.4), out)
		else:
			for j in 6:                                      # a trumpet, blue with a white throat
				var d := x * cos(TAU * j / 6.0) + y * sin(TAU * j / 6.0)
				var e := x * cos(TAU * (j + 1) / 6.0) + y * sin(TAU * (j + 1) / 6.0)
				F.tri(k, p - out * 0.03, p + d * 0.058 + out * 0.025, p + e * 0.058 + out * 0.025, Color("5f7fe0"))
				F.tri(k, p + out * 0.004, p + d * 0.024 + out * 0.012, p + e * 0.024 + out * 0.012, Color("fff6e0"))


func _same(n: int, x: float, y: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(Vector2(x, y))
	return out


func _hues(n: int, c: Color) -> Array:
	var out := []
	for i in n:
		out.append(c)
	return out


## Over the lintel: a blossom, a sun, a leaf, a star of ice.
func _sign(k, xf: Transform3D) -> void:
	var gold := Color("f3cf7a")
	match k_:
		0:
			for i in 5:
				F.sheet(k, F.oval(Vector2(0, 0.105), 0.062, 0.088, 10), xf * Transform3D(Basis(Vector3.BACK, TAU * i / 5.0), Vector3.ZERO), Color("ffd3dc"), F.PAINTED)
			F.sheet(k, F.oval(Vector2.ZERO, 0.045, 0.045, 10), xf * Transform3D(Basis(), Vector3(0, 0, 0.01)), gold, F.PAINTED)
		1:
			F.sheet(k, F.oval(Vector2.ZERO, 0.105, 0.105, 16), xf, gold, F.PAINTED)
			for i in 12:
				F.sheet(k, PackedVector2Array([Vector2(-0.018, 0.125), Vector2(0.018, 0.125), Vector2(0.0, 0.20 + 0.03 * (i % 2))]), xf * Transform3D(Basis(Vector3.BACK, TAU * i / 12.0), Vector3.ZERO), gold, F.PAINTED)
		2:
			for q: Array in [[0.0, 0.20, 0.060], [0.95, 0.165, 0.052], [-0.95, 0.165, 0.052], [1.95, 0.105, 0.040], [-1.95, 0.105, 0.040]]:
				F.sheet(k, PackedVector2Array([Vector2(0, -0.02), Vector2(q[2], q[1] * 0.45), Vector2(0, q[1]), Vector2(-q[2], q[1] * 0.45)]), xf * Transform3D(Basis(Vector3.BACK, q[0]), Vector3(0, -0.02, 0)), Color("f2a04a"), F.PAINTED)
			k.beam(xf * Vector3(0, -0.02, 0.004), xf * Vector3(0.03, -0.15, 0.004), 0.014, Color("c8773a"), F.PAINTED)
		_:
			for i in 6:
				var at := xf * Transform3D(Basis(Vector3.BACK, TAU * i / 6.0), Vector3.ZERO)
				k.beam(at.origin, at * Vector3(0, 0.20, 0), 0.016, Color("eef6ff"), F.PAINTED)
				for s in [-1.0, 1.0]:
					k.beam(at * Vector3(0, 0.115, 0), at * Vector3(s * 0.055, 0.17, 0), 0.012, Color("eef6ff"), F.PAINTED)


func near() -> void:
	plant()
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + k_
	var k = part("foot", {"to": 140.0, "finish": stone()})
	for i in 8:                                              # flat stones up to the sill from both sides
		var z := (1.35 + 0.74 * (i / 2)) * (1.0 if i % 2 else -1.0)
		var p := foot + b * Vector3(rng.randf_range(-0.24, 0.24), 0, z)
		p.y = ground(p.x, p.z) + 0.005
		F.crag(k, p, Vector3(rng.randf_range(0.30, 0.42), 0.045, rng.randf_range(0.24, 0.31)), rng.randf() * TAU, Color("b3ada4").darkened(rng.randf() * 0.12), i, -1000.0, 2)
	for q in k._p.size():                                    # walked on: hardly any moss
		k._uvs[q] = Vector2(0.0, 0.34)
		k._colors[q].a = 0.42
	k = part("green", {"to": 120.0, "shadow": false})
	for s in [-1.0, 1.0]:                                    # what grows round it is the season's
		for i in 11:
			var p: Vector3 = foot + b * Vector3(s * (WIDE * 0.5 + rng.randf_range(0.28, 1.1)), 0, rng.randf_range(-0.85, 0.85))
			p.y = ground(p.x, p.z)
			match k_:
				3: F.crag(k, p + U_ * 0.01, Vector3(1.0, 0.30, 0.8) * rng.randf_range(0.18, 0.40), rng.randf() * TAU, Color("f2f7ff"), 30 + i, -1000.0, 2)
				_: k.flowers(p, rng.randf_range(0.34, 0.52), i * 3 + k_, Color(["ffc4d2", "ffd45e", "f0813c"][k_]))


func wake() -> void:
	for s in [-1.0, 1.0]:
		solid_box(Transform3D(b, foot + b * Vector3(s * (WIDE * 0.5 + 0.12), 1.4, 0)), Vector3(0.26, 2.8, 0.36))
	var o := b * Basis(U_, -1.92)
	solid_box(Transform3D(o, foot + b * Vector3(-WIDE * 0.5 - 0.02, 0.10, 0.13) + o * Vector3(WIDE * 0.5, TALL * 0.5, 0)), Vector3(WIDE, TALL, 0.09))
	solid_box(Transform3D(b, foot + U_ * (0.24 + TALL + 0.12)), Vector3(WIDE + 0.8, 0.40, 0.34))
	solid_box(Transform3D(b, foot + b * Vector3(0, -0.05, 0)), Vector3(WIDE + 0.10, 0.30, 0.62))
	solid_box(Transform3D(b, foot + b * Vector3(0, -0.105, 0)), Vector3(WIDE + 0.36, 0.30, 1.76))
	guests("butterflies" if k_ < 2 else "songbirds", PackedVector2Array([Vector2(foot.x + 4.0, foot.z + 3.0)]), 7.0, 18.0)


func begin() -> void:
	super()
	var p: MeshInstance3D = root.get_node_or_null("pane")
	if p:
		p.transform = Transform3D(b, foot)
		_pane.set_shader_parameter("floor_y", foot.y)
	_was = 0.0


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	var l := b.inverse() * (her - foot)
	if absf(l.x) < WIDE * 0.5 and l.y > -0.6 and l.y < TALL and absf(l.z) < 1.6:
		if _was != 0.0 and signf(_was) != signf(l.z) and absf(_was) < 1.6:
			_through()
		_was = l.z
	else:
		_was = 0.0


func _through() -> void:
	sound("crystal_chime", foot + U_ * 1.4, 0.55, [1.12, 1.0, 0.89, 1.33][k_])
	sound(["petals", "wind_chime", "leaves", "step_snow"][k_], foot + U_, 0.8)
	_left = STAY
	_owner = self
	if _with == null or not is_instance_valid(_with):
		_with = MultiMeshInstance3D.new()
		_with.name = "carried"
		var quad := ArrayMesh.new()
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)])
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
		quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = quad
		mm.instance_count = COUNT / 2 if low else COUNT
		for i in mm.instance_count:
			mm.set_instance_transform(i, Transform3D())
		_with.multimesh = mm
		_with.custom_aabb = AABB(Vector3(-6, -4, -6), Vector3(12, 8, 12))
		_with.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = preload("res://render/carried.gdshader")
		_with.material_override = m
		sys.root.add_child(_with)
	_with.material_override.set_shader_parameter("season", k_)
	if not bool(state().get("done", false)):
		finish("k%d" % k_)


func drift(dt: float) -> void:
	if _left <= 0.0:
		return
	_left -= dt
	if _owner != self or _with == null or not is_instance_valid(_with):
		_left = 0.0
		return
	var her: Vector3 = sys._her
	_with.visible = _left > 0.0 and her.is_finite()
	if _with.visible:
		_with.global_position = her + U_ * 1.1
		_with.material_override.set_shader_parameter("amount", smoothstep(0.0, 6.0, _left) * smoothstep(0.0, 1.5, STAY - _left))
