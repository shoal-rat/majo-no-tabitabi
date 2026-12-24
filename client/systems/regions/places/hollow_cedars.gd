extends "res://systems/regions/place.gd"
## 空杉谷, the Hollow Cedars (docs/systems/regions.md): a gorge between cedars two dozen people could not reach round, moss on
## everything that keeps still. In the moss of the boulders in its brook lives a light. She touches the first stone at the
## gorge's mouth and it comes with her, for a few breaths only: every stone she passes takes it in, stays alight and lets
## it go on fresh. Too much wind blows it out. Brought up the stair to the Thousand-Ring (thousand_ring.gd) it climbs into
## the old tree for good, and the stones keep glowing by night.
## Also here: a fallen cedar across the gorge, walked over and flown through; roots that arch over the paths; trees that
## lie and feed a row of young ones; shafts of sun, mist over the brook.
## Learnt from Shiratani Unsuikyo on Yakushima, the Takachiho gorge and the nurse logs of the Hoh forest.

const F := Forms
const Old := preload("res://systems/regions/places/thousand_ring.gd")
const Steam := preload("res://systems/regions/steam.gd")
const Talus := preload("res://systems/regions/talus.gd")
const Bark := Old.Bark
const U_ := Vector3.UP
const HOLD := 22.0                     # s the light stays with her: on foot along the winding bank, some of it wading, 61 m take up to 18
const REACH := 17.5                    # m at which a stone takes it: from the path along either bank
const CALM := 11.0                     # m/s: faster than this and the wind eats it
const IN_BROOK := 15                   # stones standing in the water, the first 50 m from the mouth, one every 61
const GAP := 61.0
const BY_STAIR := 42.0                 # m between the stones beside the way up
const MOTES := 44
const LOG := [Vector3(-842.6, 12.9, -1179.4), Vector3(-857.8, 5.2, -1151.4)]          # the fallen cedar's axis, root end first
const TEAR := Vector2(0.30, 0.72)      # where along it its side is torn open
# roots over the paths: where the path is, which way it goes there, which side the cedar stands (data/regions.json trees)
const ARCHES := [[-642.5, -824.5, -9.0, -23.0, 1.0], [-655.0, -876.0, -4.0, -14.0, -1.0], [-714.5, -959.0, -3.0, -14.0, 1.0], [-740.0, -1105.0, 0.0, -20.0, -1.0], [-912.0, -933.0, 14.0, -30.0, 1.0]]
# fallen trees with young ones on them: middle, yaw, length, radius
const NURSES := [[-667.0, -858.0, 0.5, 17.0, 1.0], [-722.0, -1046.0, 2.2, 14.0, 0.85], [-930.0, -1050.0, 1.1, 16.0, 0.95], [-592.0, -768.0, 2.7, 15.0, 0.9], [-765.0, -1050.0, 0.2, 13.0, 0.8]]
const TUNE := [0, 4, 7, 9, 7, 4, 2, 4, 7, 9, 12, 9, 7, 9, 12, 14, 16, 14, 12, 16, 19, 21, 24]      # semitones: a stone's note

var stone: ShaderMaterial
var boulder: ShaderMaterial
var wood: ShaderMaterial
var shaft: ShaderMaterial
var mist: ShaderMaterial
var at := PackedVector3Array()                 # the stones' tops, in order
var last := 0                                  # the stone where the light rests
var left := 0.0                                # s it will still stay with her; 0: it rests
var _back := 0.0                               # s: on its way back to the stone
var _lamps := PackedFloat32Array()
var _trail := PackedVector3Array()             # where she has been, newest first, 30 a second
var _trail_t := 0.0
var _fly: MultiMeshInstance3D
var _buf := PackedFloat32Array()
var _shine: OmniLight3D
var _hot0
var _run := 0.0                                # s since she took it
var _whole := false              # it was taken at the first stone: only such a run counts for the best time
var _told := 0.0
var _hung := false
var _hard := PackedVector3Array()             # the fallen cedar's faces
var _boulders: Array[PackedVector3Array] = [] # the stones' hulls
var _glade := PackedVector3Array()


func make_materials() -> void:
	stone = ShaderMaterial.new()
	stone.shader = load("res://render/field_stone.gdshader")
	stone.set_shader_parameter("lit_moss", 1.0)
	stone.set_shader_parameter("moss", 1.25)
	stone.set_shader_parameter("lichen", 0.20)
	boulder = ShaderMaterial.new()
	boulder.shader = stone.shader
	boulder.set_shader_parameter("moss", 1.3)
	boulder.set_shader_parameter("lichen", 0.16)
	wood = Old.old_wood()
	var noise: Texture2D = load("res://render/tex/noise4.png")
	shaft = ShaderMaterial.new()
	shaft.shader = load("res://render/light_shaft.gdshader")
	shaft.set_shader_parameter("look_noise", noise)
	mist = Steam.wisp_material(1.0, 0.34)
	_lamps.resize(32)
	_lay()


# ---- where things are ------------------------------------------------------------------------------------------------
## The brook's middle line from the mouth inland: [x, z, half width] every so many metres.
static func brook() -> Array:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/map/regions.json"))
	for r: Dictionary in d.get("rivers", []):
		if str(r.id) == "westbrook":
			return r.pts
	return []


static func along(pts: Array, s: float) -> Vector3:
	for i in range(1, pts.size()):
		var a: Array = pts[i - 1]
		var b: Array = pts[i]
		var l := Vector2(b[0] - a[0], b[1] - a[1]).length()
		if s <= l or i == pts.size() - 1:
			var t := s / maxf(l, 0.01)
			return Vector3(lerpf(a[0], b[0], t), lerpf(a[2], b[2], t), lerpf(a[1], b[1], t))
		s -= l
	return Vector3.ZERO


func _lay() -> void:
	if not at.is_empty():
		return
	var pts := brook()
	if pts.is_empty():
		return
	for i in IN_BROOK:
		var q := along(pts, 50.0 + i * GAP)
		var n := along(pts, 52.0 + i * GAP) - along(pts, 48.0 + i * GAP)
		n = Vector3(-n.z, 0, n.x).normalized()
		var off: float = q.y * (0.62 if i == 0 else 0.22 * [1, -1, 1, 0, -1][i % 5])      # the first stands by the bank where the path comes down
		at.append(Vector3(q.x, 1.25 + 0.25 * sin(i * 2.1), q.z) - n * off)
	var way := _up()
	var run := 14.0
	for i in range(1, way.size()):
		var l := way[i].distance_to(way[i - 1])
		while run < l:
			var p := way[i - 1].lerp(way[i], run / l)
			var d := (way[i] - way[i - 1]).normalized()
			p += Vector2(-d.y, d.x) * 2.6 * (1.0 if at.size() % 2 else -1.0)
			at.append(on_ground(p.x, p.y, 1.05))
			run += BY_STAIR
		run -= l
	if at.size() > 31:
		at.resize(31)


## From the brook to the tree's door: the stair up the flank, the footpath it comes out on, the last steps to the door.
func _up() -> PackedVector2Array:
	var T = W._mp.trails if W and W._mp else null
	var stair := PackedVector2Array()
	var ring := PackedVector2Array()
	if T == null:
		return stair
	for l: Dictionary in T.lines:
		if str(l.id).begins_with("ring_stair") and stair.is_empty():
			stair = (l.pts as PackedVector2Array).duplicate()
		elif str(l.id).begins_with("ring_way") and ring.is_empty():
			ring = l.pts
	if stair.is_empty() or ring.is_empty():
		return stair
	for l: Dictionary in T.lines:
		if str(l.id).begins_with("ring_"):
			continue
		var a := _closest(l.pts, stair[-1])
		var b := _closest(l.pts, ring[0])
		if l.pts[a].distance_to(stair[-1]) < 14.0 and l.pts[b].distance_to(ring[0]) < 14.0:
			for i in absi(b - a) + 1:
				stair.append(l.pts[a + i * signi(b - a)])
			break
	stair.append_array(ring)
	return stair


static func _closest(pts: PackedVector2Array, to: Vector2) -> int:
	var best := 0
	for i in pts.size():
		if pts[i].distance_squared_to(to) < pts[best].distance_squared_to(to):
			best = i
	return best


func door() -> Vector3:
	return on_ground(Old.C.x + cos(Old.DOOR) * 9.5, Old.C.y + sin(Old.DOOR) * 9.5, 1.2)


# ---- always there ----------------------------------------------------------------------------------------------------
func far() -> void:
	_lay()
	var k := part("stones", {"to": 900.0, "finish": stone})
	k.rng.seed = 40
	_boulders.clear()
	for i in at.size():
		var from: int = k._p.size()
		var p := at[i]
		var wet := i < IN_BROOK
		var half := Vector3(2.0, 1.95, 1.75) * (1.0 + 0.16 * sin(i * 3.7)) if wet else Vector3(0.95, 0.82, 0.86)
		var foot := 0.0 if wet else ground(p.x, p.z)
		_boulders.append(F.sack(k, Vector3(p.x, p.y - half.y * 0.96, p.z), half, Basis(U_, i * 1.9), Color("7c8478") if wet else Color("868a7a"), 200 + i, 9 if not low else 6, 3.2, 1.1))
		if wet:                                              # two lesser ones lean on it
			for s in 2:
				var a := i * 1.3 + s * 2.6
				var h: Vector3 = half * [0.52, 0.40][s]
				_boulders.append(F.sack(k, Vector3(p.x + cos(a) * half.x * 1.05, 0.55 - h.y, p.z + sin(a) * half.z * 1.05), h * Vector3(1.1, 1.0, 1.0), Basis(U_, a), Color("747c72"), 260 + i * 2 + s, 6 if not low else 4, 3.2, 1.0))
		for q in range(from, k._p.size()):
			k._uvs[q] = Vector2(i, maxf(0.0, (k._p[q] as Vector3).y - foot + (0.12 if wet else 0.0)))
	var b := Bark.new()
	_log(b)
	surface("fallen", b.arrays(), {"finish": wood, "to": 1000.0})
	_hard = b.faces


## The fallen cedar: hollow, its downstream side torn open in the middle, its root end in the bank.
func _log(b: Bark) -> void:
	var from: Vector3 = LOG[0]
	var to: Vector3 = LOG[1]
	var way := (to - from).normalized()
	var side := way.cross(U_).normalized()                     # to the south-west, down the brook
	var up := side.cross(way).normalized()
	const SIDES := 26
	const ROWS := 34
	var long := from.distance_to(to)
	for inside in [false, true]:
		var pts := PackedVector3Array()
		var info := []
		for j in ROWS + 1:
			var u := j / float(ROWS)
			var o := _tear(u)
			var c := from.lerp(to, u) - U_ * 0.35 * sin(u * PI)
			for i in SIDES + 1:
				var a := lerpf(o, TAU - o, i / float(SIDES)) + 0.10          # from the tear's middle, over the top, round underneath
				var r := lerpf(2.42, 1.86, u) + 0.10 * sin(a * 5.0 + u * 9.0) + 0.07 * sin(a * 9.0 - u * 20.0) + 1.5 * exp(-u * 16.0) * (0.6 + 0.4 * sin(a * 5.0))
				if inside:
					r = lerpf(2.02, 1.52, u) + 0.05 * sin(a * 7.0 + u * 14.0)
				var d := side * cos(a) + up * sin(a)
				pts.append(c + d * r)
				if inside:
					info.append([Vector2(5.0 * a / TAU, u * long / 3.4), 0.10 + 0.5 * maxf(0.0, -d.y), 0.42 + 0.35 * smoothstep(0.32, 0.0, absf(u - 0.51)), 0.0])
				else:
					info.append([Vector2(5.0 * a / TAU, u * long / 3.4), 0.35 + 0.75 * d.y, 0.62 + 0.38 * d.y, 0.0])
		_skin(b, pts, SIDES + 1, info, 2.0 if inside else 0.0, inside)
	var edge := PackedVector3Array()                           # the torn wood between the two skins, and the open end
	var info2 := []
	for end in [0, SIDES]:
		var pts := PackedVector3Array()
		var info := []
		for j in ROWS + 1:
			var outer := b.p[_skin_at + j * (SIDES + 1) + end]
			var inner := b.p[_skin_at + (ROWS + 1) * (SIDES + 1) + j * (SIDES + 1) + end]
			pts.append_array(PackedVector3Array([outer, inner]))
			info.append_array([[Vector2(0.0, j * 0.3), 0.5, 0.7], [Vector2(0.12, j * 0.3), 0.2, 0.6]])
		b.sheet(pts, 2, from.lerp(to, 0.5) + side * 30.0 + up * (6.0 if end == 0 else -6.0), info, false)
	for i in SIDES + 1:
		edge.append_array(PackedVector3Array([b.p[_skin_at + ROWS * (SIDES + 1) + i], b.p[_skin_at + (ROWS + 1) * (SIDES + 1) + ROWS * (SIDES + 1) + i]]))
		info2.append_array([[Vector2(i * 0.4, 0.0), 0.4, 0.8], [Vector2(i * 0.4, 0.12), 0.1, 0.7]])
	b.sheet(edge, 2, to + way * 30.0, info2, false)
	for i in 5:                                                # what is left of its boughs
		var u := [0.16, 0.30, 0.62, 0.80, 0.93][i] as float
		var a := [1.2, 2.3, 1.9, 0.95, 2.5][i] as float
		var d := side * cos(a) + up * sin(a)
		var c := from.lerp(to, u) + d * lerpf(2.2, 1.7, u)
		b.tube(PackedVector3Array([c - d * 0.4, c + d * 0.7 + way * 0.2, c + d * 1.6 + way * 0.7 + U_ * 0.15, c + d * 2.1 + way * 1.3 + U_ * 0.35]), PackedFloat32Array([0.36, 0.27, 0.17, 0.05]), 7, 0.9, 0.9, false)
	for i in 7:                                                # the root plate
		var a := i * TAU / 7.0 + 0.4
		var d := side * cos(a) + up * sin(a)
		var c := from + d * 2.2
		b.tube(PackedVector3Array([c - d * 0.6 + way * 1.2, c + d * 0.8, c + d * 2.0 - way * 0.4, c + d * 3.0 - way * 1.4]), PackedFloat32Array([0.62, 0.44, 0.24, 0.07]), 7, 0.8, 0.8, false)


## Half the angle (rad) its side stands open at u along it.
static func _tear(u: float) -> float:
	var t := clampf((u - TEAR.x) / (TEAR.y - TEAR.x), 0.0, 1.0)
	return 0.94 * pow(sin(t * PI), 0.55) * (1.0 + 0.10 * sin(u * 61.0) + 0.07 * sin(u * 113.0)) if t > 0.0 and t < 1.0 else 0.0


var _skin_at := 0


## A skin of the log, looking away from its axis or towards it.
func _skin(b: Bark, pts: PackedVector3Array, nx: int, info: Array, kind: float, inwards: bool) -> void:
	var o := b.p.size()
	if not inwards:
		_skin_at = o
	var mid := (pts[0] + pts[pts.size() - 1]) * 0.5
	var ny := pts.size() / nx
	var c := Vector3.ZERO
	for i in nx:
		c += pts[(ny / 2) * nx + i] / nx
	mid = c
	var front := mid if inwards else mid + (pts[(ny / 2) * nx + nx / 2] - mid) * 50.0
	b.sheet(pts, nx, front, info)
	for q in range(o, b.p.size()):
		b.uv2[q] = Vector2(kind, 0)


# ---- when she is there -----------------------------------------------------------------------------------------------
func near() -> void:
	_lay()
	solid_faces(_hard)
	for corners: PackedVector3Array in _boulders:
		solid_hull(corners)
	var b := Bark.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for q: Array in ARCHES:
		var c := on_ground(q[0], q[1])
		var d := Vector3(q[2], 0, q[3]).normalized()
		var n := Vector3(-d.z, 0, d.x) * float(q[4])
		for s in 3:                                          # one great root and two that go with it
			var o: Vector3 = d * [0.0, 1.5, -1.7][s]
			var big: float = [1.0, 0.55, 0.42][s]
			var line := PackedVector3Array()
			var r := PackedFloat32Array()
			for j in 15:
				var u := j / 14.0
				var x := lerpf(5.6, -4.6 - 1.4 * s, u)
				# they part from one another as they leave the bole
				var p: Vector3 = c + n * x + o * smoothstep(0.0, 0.34, u) * (1.0 + 0.5 * sin(u * 3.0)) + d * 0.35 * smoothstep(0.0, 0.3, u) * sin(u * 8.0 + s * 2.0)
				var high := 4.3 - 0.35 * s - 0.9 * u - 5.2 * pow(maxf(0.0, u - 0.52) / 0.48, 1.9)
				p.y = maxf(c.y + high, ground(p.x, p.z) - 0.25)
				if s > 0:
					p.y = minf(p.y, c.y + high)
				line.append(p)
				r.append(lerpf(0.86, 0.40, u) * big * (1.0 + 0.12 * sin(u * 13.0 + s)))
			b.tube(line, r, 9, 1.0, 0.9)
			if s == 0:                                         # it forks where it finds the ground
				for e in 3:
					var g := line[11]
					var way: Vector3 = (-n + d * [-0.9, 0.2, 1.1][e]).normalized()
					var l2 := PackedVector3Array([g, g + way * 0.9 - U_ * 0.5])
					for z in range(1, 5):
						var p: Vector3 = g + way * (0.9 + z * 0.85)
						l2.append(on_ground(p.x, p.z, 0.10 - 0.05 * z))
					b.tube(l2, PackedFloat32Array([0.42, 0.40, 0.32, 0.24, 0.16, 0.08]), 7, 1.0, 0.85, false)
	for q: Array in NURSES:
		var d := Vector3(sin(q[2]), 0, cos(q[2]))
		var line := PackedVector3Array()
		var r := PackedFloat32Array()
		for j in 12:
			var u := j / 11.0
			var p := Vector3(q[0], 0, q[1]) + d * (u - 0.5) * float(q[3])
			line.append(on_ground(p.x, p.z, float(q[4]) * 0.42 + 0.10 * sin(u * 9.0)))
			r.append(float(q[4]) * lerpf(1.12, 0.72, u) * (1.0 + 0.05 * sin(u * 23.0)) * (0.55 if j == 11 else 1.0))
		b.tube(line, r, 10, 1.25, 0.95)
	surface("roots", b.arrays(), {"finish": wood, "to": 320.0})
	solid_faces(b.faces)
	_foot(rng)
	surface("shafts", Old.shaft_arrays(_shafts(rng)), {"finish": shaft, "shadow": false, "to": 900.0})
	surface("mist", _mist(rng), {"finish": mist, "shadow": false, "to": 800.0})


## What the walls have let go of: a slope at their foot, blocks under moss that rolled a little further, here in a heap and there
## none for thirty metres, and ferns wherever a root finds a gap.
func _foot(rng: RandomNumberGenerator) -> void:
	var pts := brook()
	if pts.is_empty():
		return
	var way := PackedVector2Array()
	for s in range(196, 884, 8):
		var q := along(pts, s)
		way.append(Vector2(q.x, q.z))
	var T = W._mp.trails if W._mp else null
	var talus := Talus.new(self, way, {"step": 1.0, "start": 4.0, "reach": 25.0, "stone": true, "keep": func(p: Vector2) -> float:
		for d: Vector2 in [Vector2.ZERO, Vector2(2.4, 0), Vector2(-2.4, 0), Vector2(0, 2.4), Vector2(0, -2.4)]:
			if T and T.cleared(p.x + d.x, p.y + d.y):         # (a path goes up there)
				return 0.0
		return 1.0})
	surface("talus", talus.arrays, {"finish": "rock", "to": 420.0})
	var hard: PackedVector3Array = talus.faces
	var skin: PackedVector3Array = talus.arrays[Mesh.ARRAY_VERTEX] if not talus.arrays.is_empty() else PackedVector3Array()
	var many := FastNoiseLite.new()
	many.seed = 3
	many.frequency = 0.021
	var rows := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]      # the big ones, two of middle size, what broke off them
	var ferns := PackedFloat32Array()
	var plain := PackedVector3Array()                      # one block's faces, for her feet
	var lump = Kit.new()
	F.sack(lump, Vector3.ZERO, Vector3(1.0, 0.78, 0.86), Basis(), Color.WHITE, 71, 2, 3.0, 0.6)
	for i: int in lump._tri:
		plain.append(lump._p[i])
	for i in talus.feet.size():
		var toe: Vector3 = talus.feet[i][0]
		var out := Vector3(talus.feet[i][1].x, 0, talus.feet[i][1].y)
		var heap := smoothstep(-0.12, 0.42, many.get_noise_2d(toe.x * 1.7, toe.z * 1.7))
		if rng.randf() < 0.05 + 0.34 * heap:
			for e in rng.randi_range(1, 4):
				var size := rng.randf_range(0.45, 1.45) if e == 0 else rng.randf_range(0.18, 0.55)
				var p := toe + out * (rng.randf_range(-0.7, 0.5) if e == 0 else rng.randf_range(-0.2, 1.9)) + out.cross(U_) * rng.randf_range(-1.6, 1.6)
				var lean := Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.0, 0.34))
				var xf := Transform3D((lean * Basis(U_, rng.randf() * TAU)).scaled(Vector3.ONE * size), on_ground(p.x, p.z, size * 0.24))
				rows[0 if size > 1.0 else 1 + rng.randi() % 2 if size > 0.55 else 3].append_array(row_of(xf))
				if size > 0.5:
					hard.append_array(xf * plain)
		if rng.randf() < 0.24 + 0.22 * heap:
			var v := rng.randi_range(1, 4)
			var p := skin[int(talus.feet[i][2]) + v].lerp(skin[int(talus.feet[i][2]) + v + 1], rng.randf())
			var lean := Basis(out.cross(U_).normalized(), -0.42)
			ferns.append_array(row_of(Transform3D((lean * Basis(U_, rng.randf() * TAU)).scaled(Vector3.ONE * rng.randf_range(0.7, 1.75)), p - U_ * 0.05)))
	for i in 4:
		var k = Kit.new()
		F.sack(k, Vector3.ZERO, [Vector3(1.0, 0.78, 0.86), Vector3(0.92, 0.64, 1.05), Vector3(0.84, 0.95, 0.80), Vector3(1.0, 0.70, 0.86)][i], Basis(), Color("7b8278").lerp(Color("8d897c"), 0.5 * (i % 3)), 71 + 5 * i,
			[6, 4, 4, 2][i] if not low else [4, 3, 3, 2][i], [3.0, 2.7, 3.5, 3.0][i], 1.2)
		for q in k._p.size():
			k._uvs[q] = Vector2(0.0, maxf(0.0, k._p[q].y + 0.3))
		sow("blocks %d" % i, k.build(), rows[i], {"finish": boulder, "to": (90.0 if i == 3 else 260.0) * (0.5 if low else 1.0), "cell": 64.0 if i == 3 else 128.0, "shadow": i < 3})
	sow("ferns", F.fern(), ferns, {"to": 70.0 if not low else 40.0, "cell": 48.0, "shadow": false})
	solid_faces(hard)


## Where the sun finds a way in: over the brook, over the paths. (The old tree stands in the open.)
func _shafts(rng: RandomNumberGenerator) -> Array:
	var rows := []
	var pts := brook()
	var put := func(x: float, z: float, up: float, wide: float, k: float) -> void:
		var y := maxf(ground(x, z), 0.0)
		for i in rng.randi_range(1, 3):                       # they come in bundles
			rows.append([Vector3(x + rng.randf_range(-4.5, 4.5), y + up + rng.randf_range(-4.0, 4.0), z + rng.randf_range(-4.5, 4.5)), up * rng.randf_range(1.10, 1.35), wide * rng.randf_range(0.45, 1.25), k * rng.randf_range(0.6, 1.1)])
	if not pts.is_empty():
		for i in 13:
			var q := along(pts, 90.0 + i * 67.0)
			put.call(q.x + rng.randf_range(-9.0, 9.0), q.z + rng.randf_range(-9.0, 9.0), rng.randf_range(30.0, 40.0), 6.5, 0.55)
	for q: Array in ARCHES + NURSES:
		put.call(q[0], q[1], rng.randf_range(26.0, 34.0), 2.2, 0.95)
	for q: Vector2 in [Vector2(-692, -1020), Vector2(-903, -1083), Vector2(-829, -1046)]:
		put.call(q.x, q.y, 32.0, 2.4, 1.0)
	return rows


## Wisps over the brook and its banks, drifting down the gorge.
func _mist(rng: RandomNumberGenerator) -> Array:
	var rows := []
	var pts := brook()
	if pts.is_empty():
		return Steam.wisps([])
	for i in 78:
		var s := 30.0 + i * 13.0
		var q := along(pts, s)
		var e := along(pts, s + 6.0)
		var d := Vector3(e.x - q.x, 0, e.z - q.z)
		if d.length_squared() < 1.0:                          # past the spring
			break
		var side := Vector3(-d.z, 0, d.x).normalized() * rng.randf_range(-1.0, 1.0) * (q.y + 7.0)
		var wide := rng.randf_range(6.0, 12.5)
		rows.append([Vector3(q.x, rng.randf_range(0.7, 2.3), q.z) + side, -d, wide, wide * rng.randf_range(0.15, 0.23), rng.randf_range(0.30, 0.62)])
	return Steam.wisps(rows)


## The young trees on the fallen ones are the wood's own.
func _hang() -> void:
	if _hung or W == null or not ("grove" in W) or W.grove == null:
		return
	_hung = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var by := {}
	var put := func(species: String, p: Vector3, k: float) -> void:
		if not W.grove.takes("flora_" + species):
			return
		var a := rng.randf() * TAU
		var hue := rng.randf()
		if not by.has(species):
			by[species] = PackedFloat32Array()
		by[species].append_array(PackedFloat32Array([cos(a) * k, 0.0, sin(a) * k, p.x, 0.0, k, 0.0, p.y, -sin(a) * k, 0.0, cos(a) * k, p.z, 0.14 + 0.16 * hue, 0.34 + 0.12 * hue, 0.10, 0.0, 1.0, 1.0, 1.0, 0.0]))
	for q: Array in NURSES:
		var d := Vector3(sin(q[2]), 0, cos(q[2]))
		for i in 6:
			var u := (i + 0.5 + rng.randf_range(-0.25, 0.25)) / 6.0 - 0.5
			var p := Vector3(q[0], 0, q[1]) + d * u * float(q[3])
			put.call(["cedar", "cedar", "maple3", "cedar", "hawthorn", "cedar"][i], on_ground(p.x, p.z, float(q[4]) * 1.15), rng.randf_range(0.06, 0.16) if i % 3 != 2 else rng.randf_range(0.22, 0.38))
	var side := ((LOG[1] - LOG[0]) as Vector3).cross(U_).normalized()
	for i in 5:
		var u := [0.10, 0.27, 0.55, 0.74, 0.90][i] as float
		var p := (LOG[0] as Vector3).lerp(LOG[1], u) - side * 1.15 + U_ * lerpf(1.95, 1.35, u)
		put.call(["cedar", "maple2", "cedar", "maple1", "cedar"][i], p, [0.07, 0.30, 0.10, 0.26, 0.06][i])
	for species: String in by:
		W.grove.add("the_hollow_cedars", "flora_" + species, by[species])


func leave() -> void:
	if _hung and W and "grove" in W and W.grove:
		W.grove.drop("the_hollow_cedars")
	_hung = false
	super()


func begin() -> void:
	_hang()
	left = 0.0
	_back = 0.0
	last = clampi(int(state().get("n", 0)), 0, maxi(0, at.size() - 1)) if not state().get("done", false) else 0
	for i in _lamps.size():
		_lamps[i] = _want(i)
	stone.set_shader_parameter("lamps", _lamps)
	if _hot0:
		_hot0.o.pos = _touch()


func wake() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	mm.mesh = quad
	mm.instance_count = MOTES + 1
	mm.custom_aabb = AABB(Vector3(-1100, -10, -1500), Vector3(800, 260, 1200))
	_fly = MultiMeshInstance3D.new()
	_fly.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load("res://render/moss_mote.gdshader")
	_fly.material_override = m
	_fly.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near_root.add_child(_fly)
	_buf.resize((MOTES + 1) * 16)
	_buf.fill(0.0)
	for i in MOTES + 1:
		for q: int in [0, 5, 10]:
			_buf[i * 16 + q] = 1.0
	mm.buffer = _buf
	_shine = OmniLight3D.new()
	_shine.light_color = Color("d6ff8a")
	_shine.omni_range = 9.0
	_shine.omni_attenuation = 1.4
	_shine.light_energy = 0.0
	_shine.shadow_enabled = false
	near_root.add_child(_shine)
	for q: Array in [["shafts", 70.0], ["mist", 16.0]]:      # their cards unfold in the shader
		var s := near_root.get_node_or_null(str(q[0])) as GeometryInstance3D
		if s:
			s.extra_cull_margin = q[1]
	if at.is_empty():
		return
	_hot0 = hotspot(_touch(), 5.6, "regions.hollow_cedars.touch", take, func() -> bool: return left <= 0.0 and _back <= 0.0)
	var pts := brook()
	var wet := PackedVector2Array()
	for i in 9:
		var q := along(pts, 120.0 + i * 90.0)
		wet.append(Vector2(q.x + q.y * 0.8, q.z))
	guests("glowmoths", wet, 19.0, 5.0)
	guests("dragonflies", wet, 8.0, 18.0)
	guests("frogs", wet, 0.0, 24.0)
	guests("treebirds", PackedVector2Array([Vector2(-700, -900), Vector2(-820, -980), Vector2(-880, -1180), Vector2(-690, -760)]), 5.5, 18.5)
	guests("leapers", PackedVector2Array([Vector2(-790, -930), Vector2(-770, -840), Vector2(-782, -770)]), 5.0, 21.0)


func sleep() -> void:
	left = 0.0
	_back = 0.0
	_fly = null
	_shine = null
	_hot0 = null


# ---- the light of the moss -------------------------------------------------------------------------------------------
func _touch() -> Vector3:
	return at[last] + U_ * 0.3 if last < at.size() else Vector3.INF


func carrying() -> bool:
	return left > 0.0


## How brightly stone i would like to shine.
func _want(i: int) -> float:
	if i >= at.size():
		return 0.0
	if left > 0.0:
		return 1.0 if i <= last else 0.0
	if state().get("done", false):
		return 0.75
	return 1.0 if i <= last and last > 0 or i == 0 else 0.0


func take() -> void:
	var P = G.sys("player")
	if P == null or at.is_empty():
		return
	P.act("interact")
	left = HOLD
	_run = 0.0
	_whole = last == 0
	_told = 0.0
	_trail.clear()
	_trail_t = 0.0
	_flash(last)
	var before := int(state().get("tries", 0))
	state()["tries"] = before + 1
	say("take" if before == 0 else "take_%d" % (1 + randi() % 2), {}, 6.0)


func _flash(i: int) -> void:
	var fx = G.sys("fx")
	if fx:
		fx.burst("moon_motes", at[i] + U_ * 0.4, {})
		fx.ring(at[i] + U_ * 0.1, {"radius": 4.2, "color": Color("c8ff7a"), "dur": 0.9, "width": 0.35, "intensity": 0.8})
	sound("crystal_chime", at[i], 0.55, 0.62 * pow(2.0, TUNE[i % TUNE.size()] / 12.0))


## A stone takes it in and gives it back fresh.
func _reach(i: int) -> void:
	last = i
	left = HOLD
	state()["n"] = maxi(int(state().get("n", 0)), i)
	_flash(i)
	if _hot0:
		_hot0.o.pos = _touch()


func _arrive() -> void:
	var first := not bool(state().get("done", false))
	var best := float(state().get("best", 0.0))
	left = 0.0
	last = 0
	if _hot0:
		_hot0.o.pos = _touch()
	var tree = sys.place("thousand_ring")
	if tree:
		tree.light()
	if first:
		done()
	elif _whole:
		if best <= 0.0 or _run < best:
			state()["best"] = snappedf(_run, 0.1)
		say("time", {"s": "%.0f" % _run}, 6.0)


func tick(dt: float, her: Vector3) -> void:
	_shades()
	if at.is_empty() or _fly == null:
		return
	var P = G.sys("player")
	var changed := false
	for i in at.size():
		var want := _want(i)
		if left > 0.0 and i == last + 1:                     # the next one breathes
			want = 0.42 + 0.30 * sin(Time.get_ticks_msec() * 0.006)
		if absf(_lamps[i] - want) > 0.004:
			_lamps[i] = lerpf(_lamps[i], want, 1.0 - exp(-3.5 * dt))
			changed = true
	if changed:
		stone.set_shader_parameter("lamps", _lamps)
	if left > 0.0 and P:
		_run += dt
		_told += dt
		var fast: float = maxf(0.0, (P.speed - CALM) / 4.0)
		left -= dt * (1.0 + pow(fast, 1.5))
		if fast > 1.6 and _told > 9.0:
			_told = 0.0
			say("wind", {}, 3.4)
		for i in range(last + 1, at.size()):
			if her.distance_squared_to(at[i] - U_) < REACH * REACH:
				_reach(i)
				break
		if her.distance_to(door()) < 11.0:
			_arrive()
		elif left <= 0.0:
			left = 0.0
			_back = 1.6
			say("lost" if last > 0 else "lost_first", {}, 4.6)
			sound("extinguish", her + U_, 0.35, 1.3)
	_motes(dt, her)


## The swarm behind her, the one mote that shows the way.
func _motes(dt: float, her: Vector3) -> void:
	var t := Time.get_ticks_msec() * 0.001
	_trail_t += dt
	if left > 0.0 and (_trail.is_empty() or _trail_t > 1.0 / 30.0):
		_trail_t = 0.0
		if _trail.size() > 60:
			_trail.resize(60)
		_trail.insert(0, her + U_ * 1.15)
	if _back > 0.0:
		_back = maxf(0.0, _back - dt)
	var alive := left > 0.0 or _back > 0.0
	if not alive and _shine.light_energy <= 0.001 and _buf[12] <= 0.001:
		return
	var many := MOTES * clampf(left / HOLD, 0.0, 1.0) if left > 0.0 else MOTES * 0.5 * _back / 1.6
	var mid := Vector3.ZERO
	for i in MOTES:
		var o := i * 16
		var k := clampf(many - i, 0.0, 1.0)
		if _trail.is_empty():
			k = 0.0
		else:
			var h := fposmod(i * 0.618, 1.0)
			var behind := _trail[mini(_trail.size() - 1, int(i * 1.3))]
			var r := 0.45 + 0.75 * h
			var a := t * (0.8 + h) + i * 2.4
			var p := behind + Vector3(cos(a) * r, 0.45 * sin(t * 1.3 + i * 1.7) + 0.35 * h, sin(a) * r)
			if _back > 0.0 and left <= 0.0:                    # home, in a string
				p = p.lerp(at[last] + U_ * 0.3, smoothstep(0.0, 1.0, clampf((1.6 - _back) * 1.25 - 0.4 * h, 0.0, 1.0)))
			_buf[o + 3] = p.x
			_buf[o + 7] = p.y
			_buf[o + 11] = p.z
			if i == 0:
				mid = p
			_buf[o + 13] = 0.045 + 0.05 * h
			_buf[o + 14] = h
		_buf[o + 12] = k
	var o := MOTES * 16                                      # from the last stone to the next, over and over
	_buf[o + 12] = 0.0
	if left > 0.0 and last + 1 < at.size():
		var u := fposmod(_run, 2.4) / 1.7
		if u < 1.0:
			var from := at[last] + U_ * 0.6
			var to := at[last + 1] + U_ * 0.6
			var p := from.lerp(to, smoothstep(0.0, 1.0, u)) + U_ * 3.4 * sin(u * PI)
			_buf[o + 3] = p.x
			_buf[o + 7] = p.y
			_buf[o + 11] = p.z
			_buf[o + 12] = 1.5 * sin(u * PI)
			_buf[o + 13] = 0.12
	_fly.multimesh.buffer = _buf
	_shine.position = mid
	_shine.light_energy = 1.5 * clampf(many / MOTES, 0.0, 1.0)


## Mist and light follow the hour.
func _shades() -> void:
	var sky = G.sys("sky")
	var h: float = sky.hour() if sky else 12.0
	var early := smoothstep(4.0, 5.5, h) * (1.0 - smoothstep(8.0, 10.5, h))
	var late := smoothstep(17.5, 19.5, h)
	mist.set_shader_parameter("thick", 0.34 + 0.56 * maxf(early, 0.75 * late))
	var p := _shine.position if _shine else Vector3.ZERO
	mist.set_shader_parameter("glow", Vector4(p.x, p.z, 1.6 * clampf(left / HOLD, 0.0, 1.0), 14.0))
