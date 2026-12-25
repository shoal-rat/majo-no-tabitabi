extends "res://systems/regions/place.gd"
## 烬冠, the Cinder Crown: a broken crater open to the sea, and in it and on its flanks three wells of warm water, thick
## with colour as thinned paint (docs/systems/regions.md). From the great well a column of steam climbs three hundred
## metres; the whole west sees it, and people below set their day by it. A cast colours the well it strikes, and the steam
## takes the mean of the three. At the seat on the rim hang three cloths, each an order for a colour of the cloud: hold
## that colour a while, and a glass ball over the cloth fills with it.
## Learnt from Kelimutu's three lakes, the Okama of Zao and Stromboli's flank to the sea.

const F := Forms
const Shore := preload("res://systems/regions/shore.gd")
const Steam := preload("res://systems/regions/steam.gd")
const U_ := Vector3.UP
const OWN := [Color("37bdb2"), Color("b04a34"), Color("1f4238")]          # the wells as the mountain mixes them
const PAINT := {"fire": Color("f04a2a"), "water": Color("1f62d8"), "ice": Color("8fe6ee"), "wind": Color("46bd62"),
	"thunder": Color("9048e6"), "earth": Color("b8782a"), "sun": Color("ffcf3a"), "moon": Color("c4c8f4")}
const ORDERS := [["fire", "fire", "wind"], ["wind", "wind", "water"], ["thunder", "fire", "water"]]   # bread crust, shoal, shawl
const NEAR := 0.075                            # how close (OKLab) counts as the colour ordered
const HOLD := 2.6                              # s the cloud must keep it
const RUN := 21.0                              # m/s a new colour runs over a well
const PLUMES := [[1.0, 62], [0.24, 13], [0.20, 12]]     # each well's steam: its size, its puffs
const SEAT := Vector2(-1483.0, -1158.0)
const ASH := Color("4b3a3a")
const CINDER := Color("7a4338")

var lakes: Array = []                          # Rects of water: {at: Vector3, r}
var mats: Array = []                           # one ShaderMaterial a well
var steam_mat: ShaderMaterial
var vent_mat: ShaderMaterial
var wells := ["", "", ""]                      # the element each well was last given
var given := [0, 0, 0]                         # the orders filled
var _steam: MultiMeshInstance3D
var _vents := PackedVector3Array()
var _glow: Array = []                          # OmniLight3D over the wells near her
var _front := [9999.0, 9999.0, 9999.0]
var _reach := [0.0, 0.0, 0.0]
var _now := Color.WHITE                        # the steam's colour as it is, and as it will be
var _goal := Color.WHITE
var _hold := 0.0
var _slow := 0.0
var _hiss := 0.0
var _balls: Array = []
var _night_ := 0.0


func make_materials() -> void:
	var noise: Texture2D = load("res://render/tex/noise4.png")
	for l: Dictionary in row.get("lakes", []):
		var i := lakes.size()
		lakes.append({"at": Vector3(l.x, l.y, l.z), "r": float(l.r)})
		var m := ShaderMaterial.new()
		m.shader = load("res://render/mineral_lake.gdshader")
		m.set_shader_parameter("look_noise", noise)
		m.set_shader_parameter("middle", Vector3(l.x, l.z, l.r))
		m.set_shader_parameter("now", OWN[i])
		m.set_shader_parameter("was", OWN[i])
		m.set_shader_parameter("boil", 1.0 if i == 0 else 0.4)
		mats.append(m)
	steam_mat = Steam.material(300.0, Vector2(13.0, 58.0), 0.021, 0.34, 0.62)
	vent_mat = Steam.material()


# ---- colours ---------------------------------------------------------------------------------------------------------
## The mean of some colours, as light mixes, a little livelier than it.
static func blend(list: Array) -> Color:
	var m := Vector3.ZERO
	for c: Color in list:
		var l := c.srgb_to_linear()
		m += Vector3(l.r, l.g, l.b) / list.size()
	var grey := Vector3.ONE * (m.x + m.y + m.z) / 3.0
	m = (grey + (m - grey) * 1.25).clampf(0.0, 1.0)
	return Color(m.x, m.y, m.z).linear_to_srgb()


static func _lab(c: Color) -> Vector3:
	var q := c.srgb_to_linear()
	var l := pow(0.4122214708 * q.r + 0.5363325363 * q.g + 0.0514459929 * q.b, 1.0 / 3.0)
	var m := pow(0.2119034982 * q.r + 0.6806995451 * q.g + 0.1073969566 * q.b, 1.0 / 3.0)
	var s := pow(0.0883024619 * q.r + 0.2817188376 * q.g + 0.6299787005 * q.b, 1.0 / 3.0)
	return Vector3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


static func apart(a: Color, b: Color) -> float:
	return _lab(a).distance_to(_lab(b))


static func order(i: int) -> Color:
	return blend(ORDERS[i].map(func(e: String) -> Color: return PAINT[e]))


func well(i: int) -> Color:
	return PAINT.get(wells[i], OWN[i])


func mixed() -> Color:
	return blend([well(0), well(1), well(2)])


## The steam: white with the wells' colour in it, the more of them she has coloured the more.
func _cloud() -> Color:
	var many := 3 - wells.count("")
	return Color.WHITE.lerp(mixed(), [0.26, 0.55, 0.74, 0.88][many])


# ---- always there ----------------------------------------------------------------------------------------------------
func far() -> void:
	for i in lakes.size():
		var c: Vector3 = lakes[i].at
		var r: float = lakes[i].r + 9.0
		var p := PackedVector3Array([c])
		var tri := PackedInt32Array()
		for q in 40:
			p.append(c + Vector3(cos(TAU * q / 40.0), 0.0, sin(TAU * q / 40.0)) * r)
			tri.append_array(PackedInt32Array([0, 1 + q, 1 + (q + 1) % 40]))
		var up := PackedVector3Array()
		up.resize(p.size())
		up.fill(U_)
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = p
		a[Mesh.ARRAY_NORMAL] = up
		a[Mesh.ARRAY_INDEX] = tri
		surface("well%d" % i, a, {"finish": mats[i], "shadow": false, "to": 3000.0})


func _found() -> void:
	for l: Dictionary in lakes:                              # wet, warm, level: but it is painted by the discs of far()
		var m := pool(l.at.x, l.at.z, l.r + 7.0, l.at.y, 1.0, true)
		if m:
			m.visible = false
	var feet := []
	for i in lakes.size():
		feet.append([lakes[i].at + U_ * 0.5, PLUMES[i][0], maxi(6, int(PLUMES[i][1]) / (2 if low else 1))])
	_steam = Steam.plumes(feet, steam_mat, 71)
	_steam.name = "steam"
	_steam.visibility_range_end = 3600.0
	root.add_child(_steam)


## The steam's colour: the great column takes the mean, the two small ones their own well's.
func _tint() -> void:
	if _steam == null:
		return
	var mm := _steam.multimesh
	var at := 0
	for i in lakes.size():
		var c := _now if i == 0 else Color.WHITE.lerp(well(i), 0.62)
		for q in maxi(6, int(PLUMES[i][1]) / (2 if low else 1)):
			mm.set_instance_color(at, c)
			at += 1


# ---- the small things ------------------------------------------------------------------------------------------------
func near() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	_seat(part("seat", {"to": 260.0}))
	_find_vents(rng)
	_sow_vents(rng)
	_road()
	_slope(rng)


## Where the wells breathe: level spots on the benches and on the shores.
func _find_vents(rng: RandomNumberGenerator) -> void:
	_vents.clear()
	for i in lakes.size():
		var c: Vector3 = lakes[i].at
		var want: int = [22, 6, 5][i]
		var most: float = [60.0, 15.0, 13.0][i]
		var got := 0
		for q in 700:
			if got >= want:
				break
			var a := rng.randf() * TAU
			var r: float = lakes[i].r + 5.0 + most * rng.randf()
			var x := c.x + cos(a) * r
			var z := c.z + sin(a) * r
			var y := ground(x, z)
			if y < c.y + 0.7 or Vector2(ground(x + 2.0, z) - ground(x - 2.0, z), ground(x, z + 2.0) - ground(x, z - 2.0)).length() > 1.9:
				continue
			var p := Vector3(x, y, z)
			var alone := true
			for v in _vents:
				if v.distance_squared_to(p) < 190.0:
					alone = false
					break
			if alone:
				_vents.append(p)
				got += 1


func _sow_vents(rng: RandomNumberGenerator) -> void:
	# a breathing hole: crusts of sulphur one over the other, needles of it standing round the mouth
	var k = Kit.new()
	k.rng.seed = 5
	var crust := [Color("a88c52"), Color("d9bb4a"), Color("efdc7c"), Color("f7efbe")]
	for j in 4:
		var r: float = [1.15, 0.86, 0.60, 0.40][j]
		var y: float = [0.0, 0.10, 0.20, 0.30][j]
		k.lathe(U_ * (y - 0.14), PackedVector2Array([Vector2(r * 1.22, -0.06), Vector2(r * 1.02, 0.11), Vector2(r * 0.82, 0.17), Vector2(r * 0.40, 0.18)]), crust[j], 11, F.WORN, Basis(U_, j * 1.3).scaled(Vector3(1.0, 1.0, 0.82 + 0.10 * j)))
	k.lathe(U_ * 0.10, PackedVector2Array([Vector2(0.19, 0.252), Vector2(0.10, 0.262), Vector2(0.002, 0.264)]), Color("3a2a24"), 9)
	for i in 26:
		var a: float = i * 2.399
		var r: float = 0.24 + 0.62 * sqrt(i / 26.0)
		var foot := Vector3(cos(a) * r, 0.36 - 0.36 * r, sin(a) * r)
		var d := (Vector3(cos(a), 0, sin(a)) * k.jitter(0.2, 0.9) + U_).normalized()
		var long: float = k.jitter(0.08, 0.26) * (1.25 - 0.6 * r)
		F.tube(k, PackedVector3Array([foot - d * 0.03, foot + d * long * 0.62, foot + d * long]), PackedVector2Array([Vector2.ONE * 0.022, Vector2.ONE * 0.018, Vector2.ONE * 0.002]), [crust[2 + i % 2].lerp(Color("e8c62e"), 0.35)], 0, 4)
	var rows := PackedFloat32Array()
	for v in _vents:
		var s := rng.randf_range(0.75, 1.5)
		rows.append_array(row_of(Transform3D(Basis(U_, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.15), s)), v)))
	if rows.size() > 0:
		sow("vents", k.build(), rows, {"to": 230.0, "cell": 90.0})


## Little stone men along the ash road, a red cap on each: the way in fog and steam.
func _road() -> void:
	var pts: Array = (row.get("trails", [{}])[0] as Dictionary).get("pts", [])
	if pts.size() < 20:
		return
	var k = Kit.new()
	k.rng.seed = 12
	var y := 0.0
	for j in 6:
		var r: float = [0.42, 0.36, 0.30, 0.23, 0.18, 0.13][j]
		var h: float = [0.20, 0.17, 0.17, 0.14, 0.13, 0.12][j]
		k.lathe(Vector3(k.jitter(-0.04, 0.04), y, k.jitter(-0.04, 0.04)), PackedVector2Array([Vector2(r * 0.80, 0.0), Vector2(r, h * 0.32), Vector2(r * 0.96, h * 0.72), Vector2(r * 0.60, h), Vector2(0.002, h * 1.02)]),
			F.RED if j == 5 else [ASH, Color("5d4a47"), CINDER][j % 3], 8, F.PAINTED if j == 5 else F.WORN, Basis(U_, j * 0.9).scaled(Vector3(1.0, 1.0, 0.84)))
		y += h * 0.94
	var rows := PackedFloat32Array()
	var last := Vector3(pts[4][0], 0, pts[4][2])
	for i in range(4, pts.size() - 24):
		var p := Vector3(pts[i][0], 0, pts[i][2])
		if p.distance_to(last) < 38.0:
			continue
		last = p
		var d := Vector3(float(pts[i + 1][0]) - float(pts[i - 1][0]), 0, float(pts[i + 1][2]) - float(pts[i - 1][2])).normalized()
		var side := Vector3(d.z, 0, -d.x)
		if ground(p.x + side.x * 2.0, p.z + side.z * 2.0) > ground(p.x - side.x * 2.0, p.z - side.z * 2.0):
			side = -side                                     # on the side where it falls away
		var at := on_ground(p.x + side.x * 1.9, p.z + side.z * 1.9, -0.05)
		rows.append_array(row_of(Transform3D(Basis(U_, i * 1.7), at)))
	sow("cairns", k.build(), rows, {"to": 340.0, "cell": 160.0})


func _off_road(x: float, z: float, pts: Array) -> float:
	var m := 1e9
	for i in range(0, pts.size(), 2):
		var dx := x - float(pts[i][0])
		var dz := z - float(pts[i][2])
		m = minf(m, dx * dx + dz * dz)
	return sqrt(m)


## What grows and lies on the cone: silver plumes that take the light, stones the mountain threw.
func _slope(rng: RandomNumberGenerator) -> void:
	var pts: Array = (row.get("trails", [{}])[0] as Dictionary).get("pts", [])
	var c: Vector3 = lakes[0].at
	var plume := PackedFloat32Array()
	var bomb := PackedFloat32Array()
	var patchy := FastNoiseLite.new()
	patchy.seed = 9
	patchy.frequency = 1.0 / 46.0
	for i in (2600 if not low else 1000):
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf_range(0.10, 1.0)) * 430.0
		var x := c.x + cos(a) * r
		var z := c.z + sin(a) * r
		var y := ground(x, z)
		if y < 6.0 or (r < 175.0 and y < c.y + 1.5):
			continue
		var tilt := Vector3(ground(x - 1.5, z) - ground(x + 1.5, z), 3.0, ground(x, z - 1.5) - ground(x, z + 1.5)).normalized()
		if tilt.y < 0.66:
			continue
		var wet := false
		for l: Dictionary in lakes:
			if Vector2(x - l.at.x, z - l.at.z).length() < l.r + 5.0:
				wet = true
		if wet:
			continue
		var road := _off_road(x, z, pts) if a > -PI else 99.0
		var here := patchy.get_noise_2d(x, z)
		if here > 0.02 and road > 1.9 and i % 5 != 0:
			var s := rng.randf_range(0.78, 1.32) * (0.85 + 0.5 * here)
			plume.append_array(row_of(Transform3D(Basis(U_, rng.randf_range(-0.6, 0.6)).scaled(Vector3(s, s, s)), Vector3(x, y - 0.05, z))))
		elif here < 0.0 and road > 2.4 and i % 2 == 0:
			var s := rng.randf_range(0.22, 0.62) * (1.0 + 1.2 * float(rng.randf() < 0.08))
			bomb.append_array(row_of(Transform3D((Basis(Quaternion(U_, tilt)) * Basis(U_, rng.randf() * TAU)).scaled(Vector3(s, s, s)), Vector3(x, y - 0.10 * s, z))))
	if plume.size() > 0:
		sow("plumes", _plume(), plume, {"to": 150.0, "cell": 60.0, "shadow": false})
	if bomb.size() > 0:
		sow("bombs", _bomb(), bomb, {"to": 130.0, "cell": 70.0})


## A stool of silver grass, its plumes all blown to one side (+x: the way the wind goes).
func _plume() -> ArrayMesh:
	var k = Kit.new()
	k.rng.seed = 33
	for i in 16:
		var a: float = i * 2.399
		var foot := Vector3(cos(a), 0, sin(a)) * 0.16 * sqrt(i / 16.0)
		var long: float = k.jitter(0.75, 1.25)
		var out := Vector3(cos(a) * 0.45 + 0.35, 0, sin(a) * 0.45 + 0.20) * long * 0.62
		var mid := foot + out * 0.34 + U_ * long * 0.74
		var tip := foot + out + U_ * long * 0.80
		var side := out.cross(U_).normalized() * 0.014
		var col := Color("8e8a4e").lerp(Color("c9a564"), k.jitter(0.0, 0.9))
		k.face(foot - side, foot + side, mid + side, mid - side, col.darkened(0.18), 5, 0.0, 0.40)
		k.face(mid - side, mid + side, tip + side * 0.1, tip - side * 0.1, col, 5, 0.40, 1.0)
	for i in 6:
		var a: float = i * 2.399 + 0.7
		var foot := Vector3(cos(a), 0, sin(a)) * 0.10
		var long: float = k.jitter(1.45, 1.95)
		var top := foot + Vector3(0.22 + 0.10 * cos(a), long, 0.13 + 0.10 * sin(a))
		var side := Vector3(-0.5, 0, 0.86) * 0.008
		k.face(foot - side, foot + side, top + side, top - side, Color("b59a62"), 5, 0.0, 0.9)
		for q in 7:                                          # the plume: soft fingers, combed over by the wind
			var u := q / 6.0
			var root_ := foot.lerp(top, 0.90 + 0.10 * u)
			var d := Vector3(0.62 + 0.25 * u, 0.62 - 0.85 * u + 0.25 * sin(q * 2.3), 0.36 + 0.32 * sin(q * 4.1 + i)).normalized() * k.jitter(0.24, 0.40)
			F.petal(k, root_, root_ + d, 0.030, Color("f3e9da").lerp(Color("d9bfae"), k.jitter(0.0, 0.5)), Vector3(-d.z, 0.6, d.x))
	return k.build()


## A stone thrown out hot: a dark crust cracked like bread.
func _bomb() -> ArrayMesh:
	var k = Kit.new()
	k.rng.seed = 8
	F.crag(k, U_ * 0.26, Vector3(0.62, 0.44, 0.50), 0.4, ASH, 77, -1000.0, 1)
	return k.build()


# ---- the seat on the rim ---------------------------------------------------------------------------------------------
func _seat_xf() -> Transform3D:
	var to := Vector2(lakes[0].at.x, lakes[0].at.z) - SEAT
	return Transform3D(F.basis(atan2(to.x, to.y)), on_ground(SEAT.x, SEAT.y))


func _hang(i: int) -> Vector3:                               # the middle of a cloth's upper hem
	return Vector3(-2.55 - 1.12 * i, 2.02, 0.35 - 0.22 * i)


func _seat(k) -> void:
	k.rng.seed = 64
	var xf := _seat_xf()
	var b := xf.basis
	var at := func(x: float, y: float, z: float) -> Vector3:
		var p := xf * Vector3(x, 0, z)
		return Vector3(p.x, ground(p.x, p.z) + y, p.z)
	F.bench(k, at.call(0.0, 0.0, 0.0), atan2(b.z.x, b.z.z), 2.2, Color("a8483c"))
	F.path_lamp(k, at.call(1.75, 0.0, 0.1), 1.0)
	# a kettle that the ground keeps warm, on a slab over a crack
	F.crag(k, at.call(1.65, 0.05, 1.25), Vector3(0.52, 0.17, 0.42), 0.8, Color("6b5650"), 21, -1000.0, 1)
	k.lathe(at.call(1.62, 0.22, 1.22), PackedVector2Array([Vector2(0.10, 0.0), Vector2(0.155, 0.05), Vector2(0.150, 0.13), Vector2(0.085, 0.185), Vector2(0.030, 0.195), Vector2(0.030, 0.225), Vector2(0.002, 0.235)]), Color("33303a"), 14, 4)
	k.beam(at.call(1.50, 0.32, 1.30), at.call(1.40, 0.42, 1.36), 0.028, Color("33303a"), 4)
	k.hoop(at.call(1.62, 0.42, 1.22), 0.105, 0.012, Color("33303a"), k.axis_basis(b.z), 14, 0)
	# the rack: two posts, a rail for the cloths, a rail for the glass
	var a := _hang(0)
	var z := _hang(2)
	var l: Vector3 = at.call(a.x + 0.72, -0.35, a.z + 0.14)
	var r: Vector3 = at.call(z.x - 0.72, -0.35, z.z - 0.14)
	var top := maxf(l.y, r.y) + 0.35
	for p: Vector3 in [l, r]:
		k.beam(p, Vector3(p.x, top + 2.82, p.z), 0.095, F.OAK, F.WOOD)
		F.crag(k, p + U_ * 0.42, Vector3(0.27, 0.17, 0.25), p.x, ASH, 5 + int(p.z), -1000.0, 1)
	for h in [2.10, 2.70]:
		k.beam(Vector3(l.x, top + h, l.z) + (l - r).normalized() * 0.16, Vector3(r.x, top + h, r.z) - (l - r).normalized() * 0.16, 0.062, F.DARK_OAK, F.WOOD)
	var along := Vector3(r.x - l.x, 0, r.z - l.z).normalized()
	var face_ := along.cross(U_).normalized()
	if face_.dot(b.z) > 0.0:
		face_ = -face_                                       # the painted side looks at whoever sits
	for i in 3:
		var h := _hang(i)
		var m: Vector3 = xf * Vector3(h.x, 0, h.z)
		_cloth(k, Vector3(m.x, top + 2.06, m.z), along, face_, i)
		k.cord(PackedVector3Array([Vector3(m.x, top + 2.70, m.z), Vector3(m.x, top + 2.50, m.z)]), 0.008, F.ROPE_PALE)
		for q in 4:                                          # the net round the glass
			var d: Vector3 = Basis(U_, PI * q / 4.0) * along
			var ring := PackedVector3Array()
			for e in 13:
				ring.append(Vector3(m.x, top + 2.355, m.z) + (d * sin(TAU * e / 12.0) + U_ * cos(TAU * e / 12.0)) * 0.152)
			k.cord(ring, 0.0045, F.ROPE_PALE, 0, 3)


## A dyed cloth on the rail, stamped in white with what it was ordered for.
func _cloth(k, m: Vector3, along: Vector3, out: Vector3, i: int) -> void:
	var col := Color.WHITE.lerp(order(i), 0.88)
	const W_ := 0.46
	const H_ := 1.30
	var at := func(u: float, v: float) -> Vector3:           # u -1..1 over its width, v 0..1 down
		return m + along * u * W_ + out * (0.035 * sin(u * 5.0 + i) * (0.35 + v)) - U_ * v * H_
	var n := 6
	for j in 7:
		var v0 := j / 7.0
		var v1 := (j + 1) / 7.0
		for q in n:
			var u0 := lerpf(-1.0, 1.0, q / float(n))
			var u1 := lerpf(-1.0, 1.0, (q + 1) / float(n))
			for s in [1.0, -1.0]:
				var a: Vector3 = at.call(u0, v0) + out * 0.004 * s
				var b: Vector3 = at.call(u1, v0) + out * 0.004 * s
				var c: Vector3 = at.call(u1, v1) + out * 0.004 * s
				var d: Vector3 = at.call(u0, v1) + out * 0.004 * s
				var shade: Color = col.darkened(0.05 * (q % 2))
				if ((b - a).cross(d - a)).dot(out * s) > 0.0:
					k.face(a, b, c, d, shade, 1, v0 * 0.55, v1 * 0.55)
				else:
					k.face(b, a, d, c, shade, 1, v0 * 0.55, v1 * 0.55)
	var stamp := func(list: Array) -> void:                  # a strip of points (u, v) as wide as its third number
		for q in range(1, list.size()):
			var p: Vector3 = list[q - 1]
			var e: Vector3 = list[q]
			var d := Vector2((e.x - p.x) * W_, (e.y - p.y) * H_).normalized()
			var side := Vector2(-d.y / W_, d.x / H_)
			var a: Vector3 = at.call(p.x + side.x * p.z, p.y + side.y * p.z) + out * 0.010
			var b: Vector3 = at.call(p.x - side.x * p.z, p.y - side.y * p.z) + out * 0.010
			var c: Vector3 = at.call(e.x - side.x * e.z, e.y - side.y * e.z) + out * 0.010
			var f: Vector3 = at.call(e.x + side.x * e.z, e.y + side.y * e.z) + out * 0.010
			if ((b - a).cross(f - a)).dot(out) > 0.0:
				k.face(a, b, c, f, Color("fff6e6"), 1, p.y * 0.55, e.y * 0.55)
			else:
				k.face(b, a, f, c, Color("fff6e6"), 1, p.y * 0.55, e.y * 0.55)
	match i:
		0:                                                   # a loaf with three cuts
			var loaf := []
			for q in 17:
				var w := TAU * q / 16.0
				loaf.append(Vector3(cos(w) * 0.56, 0.52 + sin(w) * 0.135 - 0.03 * cos(w * 2.0), 0.013))
			stamp.call(loaf)
			for q in 3:
				var u := -0.26 + 0.26 * q
				stamp.call([Vector3(u - 0.10, 0.575, 0.003), Vector3(u, 0.52, 0.014), Vector3(u + 0.10, 0.455, 0.003)])
		1:                                                   # three shallow waves, a shell under them
			for j in 3:
				var wave := []
				for q in 13:
					var u := -0.66 + 1.32 * q / 12.0
					wave.append(Vector3(u, 0.40 + 0.095 * j + 0.026 * sin(u * 9.5 + j * 1.2), 0.012 * sin(PI * (q + 0.6) / 13.2) + 0.002))
				stamp.call(wave)
			for q in 5:
				var w := lerpf(-0.75, 0.75, q / 4.0)
				stamp.call([Vector3(0.0, 0.82, 0.004), Vector3(sin(w) * 0.26, 0.82 - cos(w) * 0.095, 0.013)])
		2:                                                   # a fringe and a row of small flowers
			for q in 11:
				var u := -0.86 + 1.72 * q / 10.0
				stamp.call([Vector3(u, 0.86, 0.007), Vector3(u + 0.02, 0.965, 0.003)])
			for q in 3:
				for e in 5:
					var w := TAU * e / 5.0 + q
					var c := Vector2(-0.52 + 0.52 * q, 0.42 + 0.10 * (q % 2))
					stamp.call([Vector3(c.x + cos(w) * 0.03, c.y + sin(w) * 0.011, 0.004), Vector3(c.x + cos(w) * 0.17, c.y + sin(w) * 0.060, 0.017)])


# ---- in her presence -------------------------------------------------------------------------------------------------
func wake() -> void:
	G.on("spell:cast", _cast)
	var xf := _seat_xf()
	solid_box(xf * Transform3D(Basis(), Vector3(0, 0.24, 0)), Vector3(2.2, 0.48, 0.5))
	for s in [[_hang(0), 0.72, 0.14], [_hang(2), -0.72, -0.14]]:
		var p: Vector3 = xf * Vector3(s[0].x + s[1], 0, s[0].z + s[2])
		solid_cylinder(on_ground(p.x, p.z, -0.3), 0.12, 3.2)
	hotspot(xf * Vector3(0, 0.6, 0.35), 1.5, "regions.cinder_crown.sit", _sit)
	for i in 3:
		var h := _hang(i)
		var p: Vector3 = xf * Vector3(h.x, 0, h.z - 0.55)
		hotspot(on_ground(p.x, p.z, 1.2), 0.95, "regions.cinder_crown.look", _look.bind(i))
	var feet := []
	for v in _vents:
		feet.append([v + U_ * 0.25, 0.75 + 0.5 * fposmod(v.x * 0.37, 1.0), 6 if not low else 3])
	if not feet.is_empty():
		var m := Steam.plumes(feet, vent_mat, 5)
		m.name = "breath"
		m.visibility_range_end = 420.0
		near_root.add_child(m)
	_glass(xf)
	for i in 2:                                              # what the two wells she can see from the seat throw on their walls
		var o := OmniLight3D.new()
		o.shadow_enabled = false
		o.omni_range = [150.0, 62.0][i]
		o.omni_attenuation = 0.8
		o.position = lakes[i].at + U_ * [24.0, 9.0][i]
		o.light_energy = 0.0
		near_root.add_child(o)
		wide_lamp(o)
		_glow.append(o)
	guests("swallows", PackedVector2Array([Vector2(-1600, -1230), Vector2(-1740, -1180), Vector2(-1500, -1150)]), 6.0, 19.0)
	guests("eagles", PackedVector2Array([Vector2(-1560, -1330), Vector2(-1800, -1240)]), 8.0, 17.0)
	_show()


## Three glass floats over the cloths: empty, or holding a breath of the cloud.
func _glass(xf: Transform3D) -> void:
	_balls.clear()
	var ball := orb(0.145, 0.29, 20, 10)
	var a := _hang(0)
	var z := _hang(2)
	var l: Vector3 = xf * Vector3(a.x + 0.72, 0, a.z + 0.14)
	var r: Vector3 = xf * Vector3(z.x - 0.72, 0, z.z - 0.14)
	var top := maxf(ground(l.x, l.z), ground(r.x, r.z))
	for i in 3:
		var h := _hang(i)
		var m: Vector3 = xf * Vector3(h.x, 0, h.z)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.80, 0.90, 0.92, 0.30)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.12
		mat.rim_enabled = true
		mat.rim = 0.8
		mat.emission_enabled = true
		mat.emission_energy_multiplier = 0.0
		var mi := MeshInstance3D.new()
		mi.mesh = ball
		mi.material_override = mat
		mi.position = Vector3(m.x, top + 2.355, m.z)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 120.0
		near_root.add_child(mi)
		_balls.append(mi)


func _fill(i: int) -> void:
	if i >= _balls.size() or not is_instance_valid(_balls[i]):
		return
	var m: StandardMaterial3D = _balls[i].material_override
	var full := int(given[i]) == 1
	var c := order(i)
	m.albedo_color = Color(c.r, c.g, c.b, 0.86) if full else Color(0.80, 0.90, 0.92, 0.30)
	m.emission = c
	m.emission_energy_multiplier = (0.25 + 1.3 * _night_) if full else 0.0


func sleep() -> void:
	G.off("spell:cast", _cast)
	_glow.clear()
	_balls.clear()
	for i in 3:
		_front[i] = 9999.0
	_now = _goal


func begin() -> void:
	if far_ready and _steam == null:
		_found()
	var st := state()
	if not (st.get("wells") is Array) or (st["wells"] as Array).size() != 3:
		st["wells"] = ["", "", ""]
	if not (st.get("given") is Array) or (st["given"] as Array).size() != 3:
		st["given"] = [0, 0, 0]
	for i in 3:
		var e := str(st["wells"][i])
		wells[i] = e if PAINT.has(e) else ""
		given[i] = int(st["given"][i])
		_front[i] = 9999.0
	_goal = _cloud()
	_now = _goal
	_show()


func _show() -> void:
	for i in mats.size():
		var c := well(i)
		mats[i].set_shader_parameter("now", c)
		if float(_front[i]) > 9000.0:
			mats[i].set_shader_parameter("was", c)
			mats[i].set_shader_parameter("front", Vector4(0, 0, 9999.0, 0.0))
	_tint()
	for i in 3:
		_fill(i)


## Which well a cast goes into, and where it strikes: she stands over it, or by its rim and looks its way.
func struck(e) -> Dictionary:
	if not (e is Dictionary) or not PAINT.has(str(e.get("spell", ""))):
		return {}
	var c := Shore.cast_of(e, str(e.spell))
	if c.is_empty():
		return {}
	var from := Vector2(c.from.x, c.from.z)
	var to: Vector2 = c.to
	for i in lakes.size():
		var l: Dictionary = lakes[i]
		var mid := Vector2(l.at.x, l.at.z)
		var r: float = l.r
		var way := mid - from
		var d := way.length()
		if c.from.y < l.at.y - 1.5 or c.from.y > l.at.y + 150.0:
			continue
		if d < r:
			var b := from.dot(to) - mid.dot(to)
			var shore := -b + sqrt(maxf(0.0, b * b - d * d + r * r))    # to the far shore
			var p := from + to * minf(12.0, shore * 0.5)
			return {"well": i, "at": Vector3(p.x, l.at.y, p.y)}
		if d < r + 62.0 and absf(to.angle_to(way)) < asin(r / d):
			var p := from + to * (way.dot(to) - sqrt(maxf(0.0, r * r - pow(way.cross(to), 2.0))) + minf(15.0, r * 0.4))
			return {"well": i, "at": Vector3(p.x, l.at.y, p.y)}
	return {}


func _cast(e) -> void:
	var hit := struck(e)
	if hit.is_empty():
		return
	give(hit.well, str(e.spell), hit.at)


## A well takes an element's colour, from where it was struck outwards.
func give(i: int, element: String, at: Vector3) -> void:
	var was: Color = well(i)
	var first: bool = wells.count("") == 3 and not state().get("told", false)
	wells[i] = element
	state()["wells"] = wells.duplicate()
	mats[i].set_shader_parameter("was", was)
	mats[i].set_shader_parameter("now", well(i))
	_front[i] = 1.0
	_reach[i] = Vector2(at.x - lakes[i].at.x, at.z - lakes[i].at.z).length() + float(lakes[i].r) + 12.0
	mats[i].set_shader_parameter("front", Vector4(at.x, at.z, 1.0, 1.0))
	_goal = _cloud()
	_hold = 0.0
	var fx = G.sys("fx")
	if fx:
		fx.burst("steam", at, {})
		fx.ring(at + U_ * 0.15, {"radius": 9.0, "color": well(i).to_rgba32() >> 8, "dur": 1.1})
	sound("splash_big", at, 0.55, 0.9)
	sound("steam_sizzle", at, 0.40, 0.85, 0.15)
	if first:
		state()["told"] = true
		say("takes", {}, 5.5)


func _sit() -> void:
	var P = G.sys("player")
	if P:
		P.act("sit_ground")
	say("rest%d" % (randi() % 3), {}, 5.0)


func _look(i: int) -> void:
	var P = G.sys("player")
	if P:
		P.act("interact")
	say(("done%d" if int(given[i]) == 1 else "order%d") % i, {}, 7.5)


## The order the cloud answers now, -1 none: three wells of hers, and the colour near enough.
func answers() -> int:
	if wells.has(""):
		return -1
	var c := mixed()
	for i in 3:
		if int(given[i]) == 0 and apart(c, order(i)) < NEAR:
			return i
	return -1


func _fulfil(i: int) -> void:
	given[i] = 1
	state()["given"] = given.duplicate()
	_fill(i)
	if i < _balls.size() and is_instance_valid(_balls[i]):
		var at: Vector3 = _balls[i].global_position
		var fx = G.sys("fx")
		if fx:
			fx.burst("moon_motes", at, {})
		sound("crystal_chime", at, 0.8)
	for q in 3:                                              # somebody far below has seen it
		var P = G.sys("player")
		if P:
			sound("bell_small", P.pos + Vector3(26, -16, 22), 0.5, 0.94, 1.2 + 0.55 * q)
	say("thanks%d" % i, {}, 6.5)
	if not given.has(0):
		done()


func tick(dt: float, her: Vector3) -> void:
	var running := false
	for i in 3:
		if float(_front[i]) < 9000.0:
			running = true
			_front[i] += RUN * dt
			var f: Vector4 = mats[i].get_shader_parameter("front")
			f.z = _front[i]
			f.w = clampf(1.0 - float(_front[i]) / float(_reach[i]), 0.0, 1.0)
			if _front[i] > _reach[i]:
				_front[i] = 9999.0
				mats[i].set_shader_parameter("was", well(i))
				f = Vector4(0, 0, 9999.0, 0.0)
			mats[i].set_shader_parameter("front", f)
	if _now != _goal:
		_now = _now.lerp(_goal, 1.0 - exp(-dt * 0.65))
		if absf(_now.r - _goal.r) + absf(_now.g - _goal.g) + absf(_now.b - _goal.b) < 0.012:
			_now = _goal
		_tint()
	_slow += dt
	if _slow < 0.25:
		return
	if not running and _now == _goal or absf(_now.r - _goal.r) + absf(_now.g - _goal.g) + absf(_now.b - _goal.b) < 0.10:
		var i := answers()
		_hold = _hold + _slow if i >= 0 else 0.0
		if _hold > HOLD:
			_hold = 0.0
			_fulfil(i)
	_hiss -= _slow
	if _hiss < 0.0 and _vents.size() > 0:
		_hiss = randf_range(1.6, 4.2)
		var v := _vents[randi() % _vents.size()]
		for q in 5:                                          # the nearest of a few
			var o := _vents[randi() % _vents.size()]
			if o.distance_squared_to(her) < v.distance_squared_to(her):
				v = o
		if v.distance_to(her) < 60.0:
			sound("steam", v, 0.22, randf_range(0.75, 1.1))
		elif Vector2(her.x - lakes[0].at.x, her.z - lakes[0].at.z).length() < 120.0:
			sound("bubble", lakes[0].at, 0.35, randf_range(0.55, 0.8))
	_slow = 0.0


## The light of the wells on their walls and under the steam.
func drift(_dt: float) -> void:
	var sky = G.sys("sky")
	var n := clampf(float(sky.weather.get("night", 0.0)) + 0.35 * float(sky.info.get("dusk", 0.0)), 0.0, 1.0) if sky else 0.0
	if absf(n - _night_) > 0.004 or (n == 0.0 and _night_ != 0.0):
		_night_ = n
		steam_mat.set_shader_parameter("glow", 0.62 * n)
		for i in 3:
			_fill(i)
	if awake:
		for i in _glow.size():
			_glow[i].light_energy = [3.0, 2.2][i] * _night_
			_glow[i].light_color = well(i)
			_glow[i].visible = _night_ > 0.02
