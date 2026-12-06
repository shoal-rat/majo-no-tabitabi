extends RefCounted
## herds_rabbit — the hand-built wild rabbit of the herds (port of web src/world/life/rabbit.js): soft ellipsoid body,
## head, long ears, powder-puff tail, with procedural clips (idle sniffing, grazing, alert, the hop) baked through
## Vat.bake_procedural into the same bone texture format as the rigged animals. Faces +z, about 0.45 m long.
##   var b := HerdsRabbit.bake()     # {mesh, tex, clips: {idle, eat, alert, hop}, …} (see vat.gd)

const Vat := preload("res://systems/life/vat.gd")

# linear colours (web lin(hex): sRGB hex -> linear)
static var FUR := Color.hex(0x9b8770ff).srgb_to_linear()
static var DARK := Color.hex(0x6e5d4cff).srgb_to_linear()
static var BELLY := Color.hex(0xd9cfc0ff).srgb_to_linear()
static var WHITE := Color.hex(0xf2efe8ff).srgb_to_linear()
static var PINK := Color.hex(0xd9a89cff).srgb_to_linear()
static var EYE := Color.hex(0x1d1714ff).srgb_to_linear()

# bone pivots (rest pose, model space)
const HEAD := Vector3(0, 0.24, 0.13)
const EAR_L := Vector3(0.035, 0.33, 0.15)
const EAR_R := Vector3(-0.035, 0.33, 0.15)
const HIND := Vector3(0, 0.1, -0.06)
const FORE := Vector3(0, 0.1, 0.12)
const TAIL := Vector3(0, 0.18, -0.19)
const BODY := Vector3(0, 0.16, 0)
const N_BONES := 7   # body, head, ear L, ear R, hind legs, fore legs, tail
const CLIPS := {"idle": [2.4, 24], "eat": [1.6, 16], "alert": [1.0, 4], "hop": [0.42, 10]}


static func bake() -> Dictionary:
	var body_col := func(p: Vector3) -> Color:
		return BELLY if p.y < 0.12 else FUR
	var head_col := func(p: Vector3) -> Color:
		return DARK if p.z > 0.26 else FUR
	var ear_col := func(p: Vector3) -> Color:
		return PINK if p.z > 0.152 else FUR
	var parts := [
		{"mesh": _ell(0.115, 0.115, 0.19, 0, 0.16, 0, -0.18, 12), "bone": 0, "color": body_col},
		{"mesh": _ell(0.078, 0.075, 0.09, 0, 0.27, 0.19, 0.2, 10), "bone": 1, "color": head_col},
		{"mesh": _ell(0.013, 0.013, 0.013, 0.05, 0.29, 0.24, 0, 5), "bone": 1, "color": EYE},
		{"mesh": _ell(0.013, 0.013, 0.013, -0.05, 0.29, 0.24, 0, 5), "bone": 1, "color": EYE},
		{"mesh": _ell(0.022, 0.085, 0.012, 0.035, 0.41, 0.15, -0.35, 7), "bone": 2, "color": ear_col},
		{"mesh": _ell(0.022, 0.085, 0.012, -0.035, 0.41, 0.15, -0.35, 7), "bone": 3, "color": ear_col},
		{"mesh": _ell(0.045, 0.06, 0.1, 0.075, 0.07, -0.07, 0.2, 8), "bone": 4, "color": FUR},
		{"mesh": _ell(0.045, 0.06, 0.1, -0.075, 0.07, -0.07, 0.2, 8), "bone": 4, "color": FUR},
		{"mesh": _ell(0.022, 0.07, 0.025, 0.045, 0.05, 0.13, 0, 6), "bone": 5, "color": BELLY},
		{"mesh": _ell(0.022, 0.07, 0.025, -0.045, 0.05, 0.13, 0, 6), "bone": 5, "color": BELLY},
		{"mesh": _ell(0.04, 0.04, 0.035, 0, 0.19, -0.2, 0, 7), "bone": 6, "color": WHITE},
	]
	var pose_fn := func(state: String, t: float) -> Array:
		return pose(state, t)
	return Vat.bake_procedural(parts, N_BONES, pose_fn, CLIPS)


## An ellipsoid (radii rx, ry, rz), tilted about x by rot_x, centred at (x, y, z): web ell() (scale, rotateX, translate).
static func _ell(rx: float, ry: float, rz: float, x: float, y: float, z: float, rot_x := 0.0, seg := 10) -> ArrayMesh:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = seg
	s.rings = maxi(6, seg - 3)
	var arr := s.get_mesh_arrays()
	var R := Basis(Vector3.RIGHT, rot_x)
	var xf := Transform3D(R * Basis.from_scale(Vector3(rx, ry, rz)), Vector3(x, y, z))
	var nb := R * Basis.from_scale(Vector3(1.0 / rx, 1.0 / ry, 1.0 / rz))
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in pos.size():
		pos[i] = xf * pos[i]
		nrm[i] = (nb * nrm[i]).normalized()
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = pos
	out[Mesh.ARRAY_NORMAL] = nrm
	out[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return m


## Rotation (three.js Euler XYZ: Rx · Ry · Rz) about pivot p.
static func _rot_at(p: Vector3, rx: float, ry := 0.0, rz := 0.0) -> Transform3D:
	var b := Basis(Vector3.RIGHT, rx) * Basis(Vector3.UP, ry) * Basis(Vector3(0, 0, 1), rz)
	return Transform3D(Basis(), p) * Transform3D(b, Vector3.ZERO) * Transform3D(Basis(), -p)


## The seven bone matrices (model space) of a clip at t01 (web rabbit.js pose()).
static func pose(state: String, t: float) -> Array:
	var T2 := t * TAU
	var lift := 0.0
	var pitch := 0.0
	var head := 0.0
	var ear := 0.0
	var ear_s := 0.0
	var hind := 0.0
	var fore := 0.0
	var tail := 0.0
	var stretch := 1.0
	if state == "idle":
		head = 0.06 * sin(T2 * 3.0) * (1.0 if t > 0.5 else 0.2)
		ear = 0.12 * maxf(0.0, sin(T2 * 2.0 - 1.0))
		ear_s = 0.1 * sin(T2)
		tail = 0.1 * sin(T2 * 4.0)
	elif state == "eat":
		head = 0.55 + 0.06 * sin(T2 * 6.0)
		pitch = 0.12
		ear = -0.25
	elif state == "alert":
		head = -0.25
		pitch = -0.22
		lift = 0.05
		ear = -0.15
	else:   # hop
		var s := sin(PI * t)
		lift = 0.13 * s
		pitch = -0.28 * cos(T2)
		stretch = 1.0 + 0.18 * s
		hind = -0.9 * s
		fore = 0.7 * sin(PI * minf(1.0, t * 1.3))
		ear = -0.45 * s
		head = 0.1 * cos(T2)
	var body := Transform3D(Basis(), Vector3(0, lift, 0)) * _rot_at(BODY, pitch) \
		* Transform3D(Basis.from_scale(Vector3(1.0, 1.0 / sqrt(stretch), stretch)), Vector3.ZERO)
	var H := body * _rot_at(HEAD, head)
	return [
		body, H,
		H * _rot_at(EAR_L, ear, 0.0, ear_s), H * _rot_at(EAR_R, ear, 0.0, -ear_s),
		body * _rot_at(HIND, hind), body * _rot_at(FORE, fore),
		body * _rot_at(TAIL, tail),
	]
