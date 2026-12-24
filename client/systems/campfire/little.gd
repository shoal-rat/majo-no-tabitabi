extends Node3D
## The small guests of a fire, made for it: a hedgehog that trundles up sniffing, a little owl that glides in low over the
## grass and folds its wings, a robin that comes in hops and picks at crumbs. A body and a head of painted mesh, the owl two
## open wings more; they have no skeleton, how they go and sit is reckoned here. They look along +z.

const Kit := preload("res://systems/world/wonder_mesh.gd")
const U := Vector3.UP
const KINDS := {"hedgehog": {"size": 1.2, "speed": 0.55, "from": 5.0, "neck": Vector3(0, 0.072, 0.078)},
	"robin": {"size": 1.4, "speed": 0.95, "from": 5.5, "neck": Vector3(0, 0.100, 0.028)},
	"owl": {"size": 1.25, "speed": 4.6, "from": 17.0, "neck": Vector3(0, 0.200, 0.004)}}
const EYE := Color("17141a")

static var _made := {}

var kind := ""
var _body: Node3D
var _head: Node3D
var _wings: Array[MeshInstance3D] = []
var _t := 0.0
var _gone := 0.0              # m on foot: the waddle and the hops go by it
var _open := 0.0              # the owl's wings, 1 spread .. 0 folded
var _look := Vector2.ZERO     # where the head points: yaw, tilt ..
var _want := Vector2.ZERO     # .. and wants to
var _next := 0.0
var _bow := 0.0               # the robin's beak at a crumb


func _init(k: String) -> void:
	kind = k
	_body = Node3D.new()
	add_child(_body)
	_body.scale = Vector3.ONE * float(KINDS[k].size)
	_part(k, _body)
	_head = Node3D.new()
	_head.position = KINDS[k].neck
	_body.add_child(_head)
	_part(k + "_head", _head)
	if k == "owl":
		_open = 1.0
		for s: float in [1.0, -1.0]:
			var w := _part("wing" if s > 0.0 else "wing_l", _body)
			w.position = Vector3(0.045 * s, 0.165, 0.0)
			_wings.append(w)


func _part(id: String, to: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _piece(id)
	mi.material_override = G.sys("world").details.material()
	to.add_child(mi)
	return mi


## How high over the ground with `rest` m to go, and how much of its speed it has there.
func lift(rest: float) -> float:
	return 2.7 * smoothstep(0.2, 9.0, rest) if kind == "owl" else 0.0


func pace(rest: float) -> float:
	if kind == "owl":
		return clampf(rest / 3.2, 0.30, 1.0)
	return 1.0 if kind == "hedgehog" else float(fmod(_t, 1.25) < 0.72)       # a few hops, a look round


## On the way, `step` m further.
func go(dt: float, step: float, rest: float) -> void:
	_t += dt
	_gone += step
	match kind:
		"hedgehog":
			_body.rotation.z = sin(_gone * 34.0) * 0.075
			_body.position.y = absf(sin(_gone * 34.0)) * 0.008
			_head.rotation.x = sin(_t * 9.0) * 0.07 + 0.08
		"robin":
			_body.position.y = absf(sin(_gone * PI / 0.17)) * 0.055 if step > 0.0 else 0.0
			_glance(dt, 0.5, 0.7, 0.0)
		"owl":
			var land := 1.0 - smoothstep(0.3, 1.7, rest)
			var beat := maxf(smoothstep(0.35, 0.7, sin(_t * 2.6 - 0.4)), land)
			_body.rotation.x = lerpf(1.15, -0.25, land)
			_head.rotation.x = -_body.rotation.x
			_open = move_toward(_open, 1.0, dt * 6.0)
			for i in 2:
				var s := 1.0 - 2.0 * i
				_wings[i].visible = true
				_wings[i].scale = Vector3(maxf(_open, 0.05), 1.0, 1.0)
				_wings[i].rotation = Vector3(0.0, 0.0, s * (0.14 + sin(_t * TAU * 2.6) * 0.62 * beat))


## There, by the fire.
func stay(dt: float) -> void:
	_t += dt
	var calm := 1.0 - exp(-dt * 7.0)
	_body.rotation.x = lerpf(_body.rotation.x, _bow * 0.95, calm if _bow == 0.0 else 1.0 - exp(-dt * 26.0))
	_body.rotation.z = lerpf(_body.rotation.z, 0.0, calm)
	_body.position.y = lerpf(_body.position.y, 0.0, calm)
	match kind:
		"hedgehog":
			_glance(dt, 1.8, 0.35, 0.05)
			_head.rotation.x = 0.10 + sin(_t * 8.5) * 0.06 * smoothstep(-0.2, 0.5, sin(_t * 0.8))
		"robin":
			_glance(dt, 0.8, 0.85, 0.25)
			var beat := fmod(_t, 4.3)
			_bow = 1.0 if beat > 3.2 and beat < 3.34 or beat > 3.56 and beat < 3.70 else 0.0
		"owl":
			_glance(dt, 2.6, 1.25, 0.28)
			_head.rotation.x = lerpf(_head.rotation.x, 0.0, calm)
			_open = move_toward(_open, 0.0, dt * 3.2)
			for i in 2:
				var s := 1.0 - 2.0 * i
				_wings[i].visible = _open > 0.03
				_wings[i].rotation = Vector3(0.0, s * (1.0 - _open) * 1.3, s * 0.5 * _open)
				_wings[i].scale = Vector3(maxf(_open, 0.05), 1.0, 1.0)


## The head goes somewhere else every so often, at once, as with birds; `tilt`: how far it cocks it.
func _glance(dt: float, every: float, wide: float, tilt: float) -> void:
	_next -= dt
	if _next <= 0.0:
		_next = every * randf_range(0.5, 1.6)
		_want = Vector2(randf_range(-wide, wide), randf_range(-tilt, tilt) if randf() < 0.5 else 0.0)
	_look = _look.lerp(_want, 1.0 - exp(-dt * (5.0 if kind == "hedgehog" else 13.0)))
	_head.rotation.y = _look.x
	_head.rotation.z = _look.y


# ---- what they are made of ---------------------------------------------------------------------------------------------

static func _piece(id: String) -> ArrayMesh:
	if not _made.has(id):
		var k = Kit.new()
		k.rng.seed = 911
		match id:
			"hedgehog": _hedgehog(k)
			"hedgehog_head": _snout(k)
			"robin": _robin(k)
			"robin_head": _robin_head(k)
			"owl": _owl(k)
			"owl_head": _owl_head(k)
			"wing": _wing(k, 1.0)
			"wing_l": _wing(k, -1.0)
		_made[id] = k.build()
	return _made[id]


static func _blade(k, p: Vector3, d: Vector3, w: float, col: Color, n: Vector3, tip := 0.12) -> void:
	var x := d.cross(n).normalized() * w
	k.face(p - x, p + x, p + d + x * tip, p + d - x * tip, col)


static func _egg(k, p: Vector3, rows: Array, col: Color, f := Basis.IDENTITY, n := 10) -> void:
	var line := PackedVector2Array()
	for i in range(0, rows.size(), 2):
		line.append(Vector2(rows[i], rows[i + 1]))
	k.lathe(p, line, col, n, 0, f)


static func _dot(k, p: Vector3, r: float, col: Color, kind_ := 0) -> void:
	k.lathe(p, PackedVector2Array([Vector2(r, 0.0), Vector2(r * 0.8, r * 0.45), Vector2(0.001, r * 0.62)]), col, 8, kind_, Basis(Vector3.RIGHT, PI * 0.5))


static func _hedgehog(k) -> void:
	var along := Basis(Vector3.RIGHT, PI * 0.5)       # its length, nose at +z
	_egg(k, Vector3(0, 0.082, 0), [0.002, -0.128, 0.050, -0.114, 0.084, -0.062, 0.094, 0.0, 0.082, 0.054, 0.054, 0.090, 0.002, 0.100], Color("57443a"), along, 12)
	_egg(k, Vector3(0, 0.060, 0.012), [0.002, -0.090, 0.066, -0.050, 0.074, 0.010, 0.062, 0.064, 0.002, 0.090], Color("b7976f"), along, 10)
	const N := 190
	for i in N:                                        # the spines, laid back, their tips light
		var q := (i + 0.5) / N
		var a := i * 2.39996
		var up := 1.0 - 1.18 * q
		var r := sqrt(maxf(0.0, 1.0 - up * up))
		var n := Vector3(r * cos(a), up, r * sin(a))
		if n.z > 0.80:
			continue
		var p := Vector3(0, 0.080, -0.012) + n * Vector3(0.088, 0.086, 0.112)
		var d: Vector3 = (n * 0.85 + Vector3(0, 0.05, -0.75) + Vector3(k.jitter(-0.18, 0.18), k.jitter(-0.12, 0.12), k.jitter(-0.18, 0.18))).normalized() * k.jitter(0.036, 0.050)
		_blade(k, p, d, 0.0062, [Color("e0c79c"), Color("8a6c50"), Color("c6a578"), Color("4a3a33")][i % 4], n)
	for s: float in [-1.0, 1.0]:
		for z: float in [-0.070, 0.055]:
			_egg(k, Vector3(0.048 * s, 0.0, z), [0.002, 0.0, 0.018, 0.003, 0.016, 0.022, 0.002, 0.030], Color("7a5c48"), Basis.IDENTITY, 6)


static func _snout(k) -> void:
	var along := Basis(Vector3.RIGHT, PI * 0.5)
	_egg(k, Vector3(0, -0.006, -0.012), [0.056, 0.0, 0.050, 0.030, 0.030, 0.058, 0.014, 0.082, 0.007, 0.092], Color("dcbd92"), along, 9)
	k.bead(Vector3(0, -0.004, 0.084), 0.0105, 0.010, EYE)
	for s: float in [-1.0, 1.0]:
		k.bead(Vector3(0.030 * s, 0.017, 0.030), 0.0085, 0.0085, EYE)
		k.bead(Vector3(0.027 * s, 0.021, 0.036), 0.0025, 0.0025, Color("fff6e4"))
		_blade(k, Vector3(0.036 * s, 0.026, 0.006), Vector3(0.012 * s, 0.026, 0.0), 0.013, Color("a07e5e"), Vector3.BACK)


static func _robin(k) -> void:
	var f: Basis = k.axis_basis(Vector3(0, 0.58, 0.81).normalized())
	var c := Vector3(0, 0.064, 0)
	_egg(k, c, [0.002, -0.056, 0.020, -0.044, 0.036, -0.014, 0.039, 0.016, 0.029, 0.044, 0.002, 0.058], Color("8a7660"), f)
	_egg(k, c + Vector3(0, -0.006, 0.003), [0.002, -0.050, 0.018, -0.040, 0.034, -0.012, 0.035, 0.012, 0.002, 0.040], Color("efe4cc"), f)
	_egg(k, c + Vector3(0, 0.001, 0.010), [0.002, -0.012, 0.026, -0.004, 0.036, 0.014, 0.029, 0.040, 0.002, 0.054], Color("dd6a2c"), f)
	for i in 5:
		_blade(k, c - f.y * 0.046 + Vector3((i - 2) * 0.0035, 0.004, 0), Vector3((i - 2) * 0.004, 0.004, -0.060), 0.0065, Color("6d5b4a").lightened(0.05 * (i % 2)), U)
	for s: float in [-1.0, 1.0]:
		_egg(k, c + Vector3(0.034 * s, 0.004, -0.010), [0.002, -0.050, 0.010, -0.036, 0.021, 0.0, 0.017, 0.022, 0.002, 0.034], Color("75634f"), f.scaled_local(Vector3(0.45, 1.0, 1.0)), 7)
		k.cord(PackedVector3Array([Vector3(0.013 * s, 0.036, 0.002), Vector3(0.015 * s, 0.016, -0.006), Vector3(0.016 * s, 0.002, 0.004), Vector3(0.017 * s, 0.002, 0.018)]), 0.0028, Color("5a4238"), 0, 4)


static func _robin_head(k) -> void:
	k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.018, -0.024), Vector2(0.029, -0.004), Vector2(0.027, 0.014), Vector2(0.015, 0.027), Vector2(0.001, 0.030)]), Color("8a7660"), 10)
	k.lathe(Vector3(0, -0.005, 0.0065), PackedVector2Array([Vector2(0.018, -0.020), Vector2(0.027, -0.004), Vector2(0.022, 0.011), Vector2(0.001, 0.019)]), Color("dd6a2c"), 10)
	k.lathe(Vector3(0, -0.001, 0.030), PackedVector2Array([Vector2(0.0050, 0.0), Vector2(0.0030, 0.009), Vector2(0.0008, 0.017)]), Color("3c3230"), 6, 0, Basis(Vector3.RIGHT, PI * 0.5))
	for s: float in [-1.0, 1.0]:
		k.bead(Vector3(0.0235 * s, 0.005, 0.016), 0.0056, 0.0056, EYE)
		k.bead(Vector3(0.0265 * s, 0.0075, 0.018), 0.0016, 0.0016, Color.WHITE)


static func _owl(k) -> void:
	_egg(k, Vector3(0, 0.012, -0.006), [0.002, 0.0, 0.050, 0.006, 0.078, 0.055, 0.083, 0.108, 0.071, 0.162, 0.046, 0.200, 0.002, 0.212], Color("7d6148"), Basis.IDENTITY, 12)
	_egg(k, Vector3(0, 0.016, 0.017), [0.002, 0.0, 0.044, 0.006, 0.066, 0.055, 0.069, 0.106, 0.058, 0.156, 0.002, 0.190], Color("e6d6b3"), Basis.IDENTITY, 12)
	for i in 22:                                       # streaks down the breast
		var y: float = 0.045 + 0.022 * (i / 4) + k.jitter(-0.004, 0.004)
		var a := (i % 4 - 1.5) * 0.42 + 0.21 * ((i / 4) % 2)
		var r := 0.0695 * sqrt(maxf(0.1, 1.0 - pow((y - 0.108) / 0.13, 2.0)))
		_blade(k, Vector3(sin(a) * r, y + 0.012, 0.0185 + cos(a) * r), Vector3(0, -0.026, 0), 0.0052, Color("8a6a4b"), Vector3(sin(a), 0, cos(a)))
	for s: float in [-1.0, 1.0]:
		var f := Basis(Vector3.RIGHT, 0.16) * Basis(Vector3.BACK, 0.10 * s)
		_egg(k, Vector3(0.067 * s, 0.112, -0.010), [0.002, -0.106, 0.016, -0.078, 0.036, -0.010, 0.036, 0.040, 0.002, 0.076], Color("6b523e"), f.scaled_local(Vector3(0.62, 1.0, 1.35)), 9)
		for i in 9:
			var p := Vector3((0.0905 - 0.0012 * absf(i - 4.0)) * s, 0.066 + 0.0115 * i, -0.030 + 0.024 * (i % 3))
			_blade(k, p, Vector3(0, -0.013, -0.003), 0.0050, Color("efe3c8"), Vector3(s, 0.1, 0))
		_egg(k, Vector3(0.028 * s, 0.0, 0.026), [0.002, 0.0, 0.017, 0.004, 0.013, 0.022, 0.012, 0.040], Color("dbc9a4"), Basis.IDENTITY, 6)
		for j in 3:
			k.cord(PackedVector3Array([Vector3(0.028 * s, 0.006, 0.034), Vector3((0.028 + (j - 1) * 0.013) * s, 0.003, 0.058)]), 0.0042, Color("bda173"), 0, 4)
	for i in 5:
		_blade(k, Vector3((i - 2) * 0.010, 0.055, -0.070), Vector3((i - 2) * 0.004, -0.050, -0.030), 0.011, Color("6b523e").lightened(0.10 * (i % 2)), Vector3(0, 0.4, -1).normalized())


static func _owl_head(k) -> void:
	var f := Basis.IDENTITY.scaled(Vector3(1.0, 1.0, 0.88))
	_egg(k, Vector3.ZERO, [0.040, -0.026, 0.068, -0.012, 0.080, 0.014, 0.073, 0.048, 0.046, 0.070, 0.002, 0.077], Color("7d6148"), f, 12)
	for i in 16:                                       # the crown is dotted with white
		var a := i * 2.4
		var r := 0.012 + 0.0032 * i
		var y := 0.0775 * sqrt(maxf(0.0, 1.0 - pow(r / 0.082, 2.0)))
		_blade(k, Vector3(sin(a) * r, y + 0.0015, cos(a) * r * 0.88), Vector3(0, 0.001, -0.009), 0.0030, Color("efe3c8"), U)
	for s: float in [-1.0, 1.0]:
		var at := Vector3(0.031 * s, 0.017, 0.053)
		k.lathe(at, PackedVector2Array([Vector2(0.040, 0.0), Vector2(0.034, 0.012), Vector2(0.018, 0.013)]), Color("f0e5ca"), 11, 0, Basis(U, 0.28 * s) * Basis(Vector3.RIGHT, PI * 0.5))
		_dot(k, at + Vector3(0.0045 * s, 0.0, 0.0125), 0.0190, Color("3a2c26"))
		_dot(k, at + Vector3(0.0050 * s, 0.0, 0.0165), 0.0165, Color("ffc23d"))
		_dot(k, at + Vector3(0.0055 * s, 0.0, 0.0235), 0.0092, EYE)
		k.bead(at + Vector3(0.0095 * s, 0.0055, 0.0275), 0.0026, 0.0026, Color.WHITE)
		_blade(k, Vector3(0.004 * s, 0.028, 0.071), Vector3(0.048 * s, 0.024, -0.014), 0.0065, Color("fbf4e2"), Vector3.BACK)      # the stern brows
	k.lathe(Vector3(0, 0.012, 0.070), PackedVector2Array([Vector2(0.0085, 0.0), Vector2(0.0070, 0.010), Vector2(0.0008, 0.026)]), Color("d9a441"), 6, 0, Basis(Vector3.RIGHT, PI * 0.86))


## The right wing spread (its left one mirrored): an arm and two rows of feathers, painted on both sides.
static func _wing(k, s: float) -> void:
	k.cord(PackedVector3Array([Vector3.ZERO, Vector3(0.105 * s, 0.010, 0.030), Vector3(0.200 * s, 0.004, 0.010)]), 0.013, Color("6b523e"), 0, 6)
	for i in 13:
		var t := i / 12.0
		var p := Vector3(lerpf(0.0, 0.205, t) * s, 0.004, 0.030 * sin(t * PI) + 0.004)
		var d := Vector3(sin(t * 1.35) * s, 0.0, -cos(t * 1.35)) * lerpf(0.105, 0.165, sin(t * 2.2))
		for n: Vector3 in [U, -U]:
			_blade(k, p + n * 0.0015, d, 0.0170, (Color("7d6148") if n.y > 0.0 else Color("e6d6b3")).darkened(0.12 * (i % 2)), n, 0.72)
			_blade(k, p + d + n * 0.0015, d * 0.09, 0.0122, (Color("7d6148") if n.y > 0.0 else Color("e6d6b3")).darkened(0.12 * (i % 2)), n, 0.35)
			_blade(k, p + d * 0.58 + n * 0.0030, d * 0.12, 0.0130, Color("efe3c8") if n.y > 0.0 else Color("8a6a4b"), n, 0.95)
			_blade(k, p + n * 0.0035, d * 0.42, 0.0185, Color("6b523e") if n.y > 0.0 else Color("f3e8cd"), n, 0.80)
