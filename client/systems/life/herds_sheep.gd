extends RefCounted
## herds_sheep — the hand-built sheep of the flocks: a barrel of wool in curls, a dark face under a fringe, thin dark
## legs, in the manner of the black-nosed mountain breeds. Its clips (standing and chewing, a four-beat walk, a bounding
## run, grazing) are baked through Vat.bake_procedural like the rabbit's. Faces +z, about 1.25 m long, feet at y = 0.
##   var b := HerdsSheep.bake()     # {mesh, tex, clips: {idle, walk, run, eat}, …} (see vat.gd)

const Vat := preload("res://systems/life/vat.gd")
const Rabbit := preload("res://systems/life/herds_rabbit.gd")

static var WOOL := Color.hex(0xfff3dcff).srgb_to_linear()
static var CREASE := Color.hex(0xc9b8b4ff).srgb_to_linear()
static var BELLY := Color.hex(0xb9a7a6ff).srgb_to_linear()
static var FACE := Color.hex(0x4d3d43ff).srgb_to_linear()
static var MUZZLE := Color.hex(0x6b565aff).srgb_to_linear()
static var LEG := Color.hex(0x43353aff).srgb_to_linear()
static var HOOF := Color.hex(0x2a2226ff).srgb_to_linear()
static var EYE := Color.hex(0xf6e6b8ff).srgb_to_linear()
static var PUPIL := Color.hex(0x1b1517ff).srgb_to_linear()

# bone pivots (rest pose, model space)
const BODY := Vector3(0, 0.50, 0)
const NECK := Vector3(0, 0.56, 0.27)
const EAR_L := Vector3(0.075, 0.735, 0.475)
const EAR_R := Vector3(-0.075, 0.735, 0.475)
const LEGS := [Vector3(0.115, 0.38, 0.25), Vector3(-0.115, 0.38, 0.25), Vector3(0.12, 0.38, -0.27), Vector3(-0.12, 0.38, -0.27)]
const TAIL := Vector3(0, 0.60, -0.42)
const N_BONES := 9   # body, head with neck, ear L, ear R, legs (fore L R, hind L R), tail
const CLIPS := {"idle": [3.2, 24], "walk": [1.0, 20], "run": [0.52, 14], "eat": [2.0, 18]}
const BEAT := [0.25, 0.75, 0.0, 0.5]   # walk: when each foot leaves the ground

static var _curls := PackedVector3Array()


static func bake() -> Dictionary:
	_curls.clear()                         # (static: it outlives a return to the title)
	for i in 58:
		var y := 1.0 - 2.0 * (i + 0.5) / 58.0
		var r := sqrt(1.0 - y * y)
		_curls.append(Vector3(cos(i * 2.39996) * r, y, sin(i * 2.39996) * r))
	var fleece := func(p: Vector3) -> Color:
		var c := CREASE.lerp(WOOL, _curl(_unwool(p)))
		return BELLY.lerp(c, smoothstep(0.24, 0.46, p.y))
	var fluff := func(p: Vector3) -> Color:
		return CREASE.lerp(WOOL, smoothstep(-0.2, 0.7, fposmod(sin(p.x * 71.0) + sin(p.z * 63.0 + p.y * 40.0), 1.0)))
	var face := func(p: Vector3) -> Color:
		return FACE.lerp(MUZZLE, smoothstep(0.60, 0.70, p.z))
	var leg := func(p: Vector3) -> Color:
		return HOOF if p.y < 0.055 else LEG
	var parts := [
		{"mesh": _wool(), "bone": 0, "color": fleece},
		{"mesh": Rabbit._ell(0.125, 0.150, 0.175, 0, 0.625, 0.335, -0.55, 11), "bone": 1, "color": fluff},
		{"mesh": Rabbit._ell(0.078, 0.092, 0.125, 0, 0.700, 0.520, 0.42, 11), "bone": 1, "color": face},
		{"mesh": Rabbit._ell(0.054, 0.052, 0.074, 0, 0.640, 0.632, 0.30, 9), "bone": 1, "color": face},
		{"mesh": Rabbit._ell(0.098, 0.060, 0.090, 0, 0.785, 0.462, 0.25, 9), "bone": 1, "color": fluff},
		{"mesh": Rabbit._ell(0.052, 0.040, 0.050, 0.028, 0.800, 0.530, 0.5, 7), "bone": 1, "color": fluff},
		{"mesh": Rabbit._ell(0.052, 0.040, 0.050, -0.030, 0.795, 0.535, 0.5, 7), "bone": 1, "color": fluff},
		{"mesh": _ear(1.0), "bone": 2, "color": FACE},
		{"mesh": _ear(-1.0), "bone": 3, "color": FACE},
		{"mesh": Rabbit._ell(0.045, 0.090, 0.040, 0, 0.545, -0.435, 0.35, 8), "bone": 8, "color": fluff},
	]
	for s in [1.0, -1.0]:
		parts.append({"mesh": Rabbit._ell(0.012, 0.018, 0.016, s * 0.068, 0.722, 0.572, 0.2, 6), "bone": 1, "color": EYE})
		parts.append({"mesh": Rabbit._ell(0.008, 0.011, 0.010, s * 0.077, 0.720, 0.580, 0.2, 5), "bone": 1, "color": PUPIL})
	for i in 4:
		parts.append({"mesh": _leg(LEGS[i], i > 1), "bone": 4 + i, "color": leg})
	var pose_fn := func(state: String, t: float) -> Array:
		return pose(state, t)
	return Vat.bake_procedural(parts, N_BONES, pose_fn, CLIPS)


# ---- shapes ----------------------------------------------------------------------------------------------------------

## The barrel without its curls: a little square, deeper in the chest, flat along the back.
static func _barrel(n: Vector3) -> Vector3:
	var q := Vector3(signf(n.x) * pow(absf(n.x), 0.86), signf(n.y) * pow(absf(n.y), 0.90), signf(n.z) * pow(absf(n.z), 0.84))
	return Vector3(q.x * (0.232 + 0.020 * n.z), 0.525 + q.y * (0.232 if n.y > 0.0 else 0.215 + 0.03 * maxf(0.0, n.z)), -0.035 + q.z * 0.405)


static func _unwool(p: Vector3) -> Vector3:
	return Vector3(p.x / 0.232, (p.y - 0.525) / 0.225, (p.z + 0.035) / 0.405).normalized()


## 1 in the middle of a curl, 0 in the crease between two.
static func _curl(n: Vector3) -> float:
	var a := -1.0
	var b := -1.0
	for c in _curls:
		var k := n.dot(c)
		if k > a:
			b = a
			a = k
		elif k > b:
			b = k
	var da := acos(clampf(a, -1.0, 1.0))
	var db := acos(clampf(b, -1.0, 1.0))
	return smoothstep(0.0, 0.34, (db - da) / maxf(0.001, db + da))


static func _wool() -> ArrayMesh:
	var dirs := PackedVector3Array()
	var tri := PackedInt32Array()
	_ball(3, dirs, tri)
	var pos := PackedVector3Array()
	for n in dirs:
		pos.append(_barrel(n) + n * (0.040 * _curl(n) - 0.012))
	var nrm := PackedVector3Array()
	nrm.resize(pos.size())
	for i in range(0, tri.size(), 3):
		var f := (pos[tri[i + 2]] - pos[tri[i]]).cross(pos[tri[i + 1]] - pos[tri[i]])
		for j in 3:
			nrm[tri[i + j]] += f
	for i in nrm.size():
		# the curls show, the light still goes round the whole animal
		nrm[i] = (nrm[i].normalized() * 0.62 + dirs[i] * 0.38).normalized()
	return _mesh(pos, nrm, tri)


## An even ball: an icosahedron cut `cuts` times.
static func _ball(cuts: int, pts: PackedVector3Array, tri: PackedInt32Array) -> void:
	var g := (1.0 + sqrt(5.0)) * 0.5
	for p in [[-1, g, 0], [1, g, 0], [-1, -g, 0], [1, -g, 0], [0, -1, g], [0, 1, g], [0, -1, -g], [0, 1, -g], [g, 0, -1], [g, 0, 1], [-g, 0, -1], [-g, 0, 1]]:
		pts.append(Vector3(p[0], p[1], p[2]).normalized())
	# clockwise from outside, as the engine wants it
	tri.append_array(PackedInt32Array([0, 5, 11, 0, 1, 5, 0, 7, 1, 0, 10, 7, 0, 11, 10, 1, 9, 5, 5, 4, 11, 11, 2, 10, 10, 6, 7, 7, 8, 1,
		3, 4, 9, 3, 2, 4, 3, 6, 2, 3, 8, 6, 3, 9, 8, 4, 5, 9, 2, 11, 4, 6, 10, 2, 8, 7, 6, 9, 1, 8]))
	for c in cuts:
		var mid := {}
		var out := PackedInt32Array()
		for i in range(0, tri.size(), 3):
			var m: Array[int] = []
			for j in 3:
				var a := tri[i + j]
				var b := tri[i + (j + 1) % 3]
				var key := mini(a, b) * 65536 + maxi(a, b)
				if not mid.has(key):
					mid[key] = pts.size()
					pts.append((pts[a] + pts[b]).normalized())
				m.append(mid[key])
			out.append_array(PackedInt32Array([tri[i], m[0], m[2], tri[i + 1], m[1], m[0], tri[i + 2], m[2], m[1], m[0], m[1], m[2]]))
		tri.clear()
		tri.append_array(out)


## A leg from the wool down: knee, shank, hoof; the hind ones bend a little back at the hock.
static func _leg(top: Vector3, hind: bool) -> ArrayMesh:
	var rows := [[0.0, 0.058, 0.0], [-0.12, 0.040, 0.006], [-0.20, 0.032, -0.022 if hind else 0.008], [-0.315, 0.024, -0.012 if hind else 0.0], [-0.325, 0.031, 0.004], [-0.380, 0.036, 0.010]]
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var tri := PackedInt32Array()
	for j in rows.size():
		for i in 7:
			var a := TAU * i / 7.0
			var n := Vector3(sin(a), 0, cos(a))
			pos.append(top + Vector3(0, rows[j][0], rows[j][2]) + n * float(rows[j][1]))
			nrm.append((n + Vector3(0, 0.15, 0)).normalized())
			if j > 0:
				var p := j * 7 + i
				var q := j * 7 + (i + 1) % 7
				tri.append_array(PackedInt32Array([p, p - 7, q - 7, p, q - 7, q]))
	return _mesh(pos, nrm, tri)


## An ear: a leaf that hangs outwards.
static func _ear(s: float) -> ArrayMesh:
	var m := Rabbit._ell(0.074, 0.017, 0.034, 0, 0, 0, 0.0, 8)
	var arr := m.surface_get_arrays(0)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var b := Basis(Vector3(0, 0, 1), -0.42 * s) * Basis(Vector3.UP, 0.25 * s)
	var at := EAR_L if s > 0.0 else EAR_R
	for i in pos.size():
		pos[i] = at + b * (pos[i] + Vector3(0.058 * s, 0, 0))
		nrm[i] = b * nrm[i]
	return _mesh(pos, nrm, arr[Mesh.ARRAY_INDEX])


static func _mesh(pos: PackedVector3Array, nrm: PackedVector3Array, tri: PackedInt32Array) -> ArrayMesh:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = pos
	out[Mesh.ARRAY_NORMAL] = nrm
	out[Mesh.ARRAY_INDEX] = tri
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return m


# ---- movement --------------------------------------------------------------------------------------------------------

## The nine bone matrices (model space) of a clip at t01.
static func pose(state: String, t: float) -> Array:
	var a := t * TAU
	var lift := 0.0
	var pitch := 0.0
	var roll := 0.0
	var fat := 1.0
	var head := 0.0
	var turn := 0.0
	var ear := 0.0
	var tail := 0.0
	var swing := [0.0, 0.0, 0.0, 0.0]
	var up := [0.0, 0.0, 0.0, 0.0]
	match state:
		"idle":
			fat = 1.0 + 0.012 * sin(a * 2.0)
			head = 0.05 * sin(a) + 0.02 * sin(a * 7.0) * smoothstep(0.45, 0.6, t)   # looks about, then chews
			turn = 0.24 * sin(a) * smoothstep(0.0, 0.3, t) * smoothstep(1.0, 0.7, t)
			ear = 0.45 * maxf(0.0, sin(a * 5.0)) * (1.0 if t > 0.62 and t < 0.86 else 0.0)
			tail = 0.12 * sin(a * 3.0)
		"eat":
			pitch = 0.075
			head = 1.24 + 0.05 * sin(a * 5.0)
			turn = 0.16 * sin(a)
			ear = 0.10 * sin(a * 2.0)
			tail = 0.20 * maxf(0.0, sin(a * 4.0)) * (1.0 if t > 0.5 else 0.0)
			swing = [0.16, -0.06, 0.05, -0.05]
		"walk":
			lift = 0.010 * sin(a * 2.0)
			roll = 0.030 * sin(a)
			head = 0.07 * sin(a * 2.0 + 0.6)
			tail = 0.16 * sin(a * 2.0)
			for i in 4:
				# three quarters of a step on the ground, then quickly forward
				var k := fposmod(t - BEAT[i], 1.0)
				swing[i] = lerpf(-0.40, 0.36, smoothstep(0.0, 0.28, k)) if k < 0.28 else lerpf(0.36, -0.40, (k - 0.28) / 0.72)
				up[i] = 0.055 * sin(PI * clampf(k / 0.28, 0.0, 1.0))
		_:   # run: both forelegs, then both hind legs
			lift = 0.045 + 0.050 * sin(a)
			pitch = 0.13 * cos(a)
			head = -0.10 * cos(a) - 0.06
			ear = -0.5 + 0.2 * sin(a)
			tail = -0.5
			for i in 4:
				var k := a + (0.0 if i < 2 else PI * 0.92) + (0.28 if i % 2 else 0.0)
				swing[i] = 0.72 * sin(k)
				up[i] = 0.05 * maxf(0.0, cos(k))
	var body := Transform3D(Basis(), Vector3(0, lift, 0)) * Rabbit._rot_at(BODY, pitch, 0.0, roll) \
		* Rabbit._rot_at(BODY, 0.0) * Transform3D(Basis.from_scale(Vector3(fat, 1.0, 1.0)), Vector3.ZERO)
	var H := body * Rabbit._rot_at(NECK, head, turn)
	var out := [body, H, H * Rabbit._rot_at(EAR_L, 0.0, 0.0, ear), H * Rabbit._rot_at(EAR_R, 0.0, 0.0, -ear)]
	for i in 4:
		# the hips go with the body, the feet stay level with the ground
		var hip: Vector3 = body * LEGS[i]
		out.append(Transform3D(Basis(), hip - LEGS[i] + Vector3(0, up[i] - (lift if state == "walk" else 0.0), 0)) * Rabbit._rot_at(LEGS[i], -float(swing[i])))
	out.append(body * Rabbit._rot_at(TAIL, tail * 0.4, 0.0, tail))
	return out
