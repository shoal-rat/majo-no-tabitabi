extends "res://systems/regions/place.gd"
## 碎星冰湖, the Calf Water: behind the Frostwatch a glacier comes down to the sea and breaks (docs/systems/regions.md).
## Towers of old ice stand along its front, now and then one leans out and falls; what has fallen drifts in a lagoon
## behind a bar of black sand, and the smallest pieces lie on that sand like cut glass. Out of the front an arch reaches
## into the lagoon: one walks over it, or flies through.
##
## The glacier is a postman: what fell into the crevasse at the upper bridge comes out at the front sixty-one years later.
## An ice cutter has done the sum and left a ledger in the hut on the west shore. Five things drift out there in clear ice:
## she pushes them to the slip (a gust, or the bow of her broom), the winch hauls them up, fire thaws them. One of them
## is the post, and in it a letter of the ice cutter's own. With all five on the shelf the ice sings, and on clear nights
## there are northern lights.
## Learnt from Jokulsarlon and its diamond beach, the ice bridge of Perito Moreno, the Bossons glacier (which gave back
## its lost mail sacks after forty years) and the ice harvest of northern lakes.

const F := Forms
const Ice := preload("res://systems/regions/ice.gd")
const Shore := preload("res://systems/regions/shore.gd")
const StoneSong := preload("res://systems/audio/stone_song.gd")
const U_ := Vector3.UP
const MIDDLE := Vector2(20.0, -1168.0)           # the glacier's back; its front is looked for from here
const FRONT := [-164.0, -47.0]                   # degrees: from the wall in the west round to the rock in the east
const WAY_UP := Vector2(18.0, -1250.0)           # where the footpath over the ice reaches the arch
# the frozen falls: the line of each down the wall [height, x, half its width], the ledges it breaks over. The great one
# comes over the saddle between the two summits and keeps to the gully under it, the one in the east over the plateau's brow
const FALLS := [
	[[[584.0, -138.0, 3.4], [500.0, -141.0, 4.6], [420.0, -141.0, 5.6], [340.0, -136.0, 7.4], [260.0, -139.0, 9.6], [150.0, -140.0, 13.0], [40.0, -139.0, 18.0]], [446.0, 318.0, 176.0]],
	[[[392.0, 298.0, 4.6], [300.0, 297.0, 5.4], [180.0, 295.0, 7.6], [30.0, 292.0, 12.0]], [286.0, 152.0]],
	[[[352.0, -236.0, 2.6], [260.0, -236.0, 4.6], [150.0, -234.0, 6.4], [30.0, -233.0, 10.0]], [254.0, 134.0]]]
const SLIP := [Vector3(-303.5, 5.2, -1237.0), Vector3(-279.0, -0.5, -1243.5)]      # the cradle by the hut, the end in the water
const HUT := Vector3(-321.0, 0.0, -1226.0)
const HUT_YAW := 1.32
const REACH := 7.5                               # m from the slip's end at which the hook catches
const CURRENT := Vector2(-128.0, -1322.0)        # what drifts turns about this
const DRY := 1.5                                 # m of water a find needs
## what fell in, where it drifts now, the height of its block over the water
const FINDS := [
	{"id": "bag", "at": Vector2(-196.0, -1306.0)},
	{"id": "watch", "at": Vector2(-150.0, -1352.0)},
	{"id": "lamp", "at": Vector2(-118.0, -1290.0)},
	{"id": "sledge", "at": Vector2(-72.0, -1338.0)},
	{"id": "bell", "at": Vector2(-14.0, -1366.0)},
]
const SIZE := Vector3(1.75, 1.25, 1.55)
## bergs: x, z, half its width, how far it stands out of the water, a seed
const BERGS := [
	[-168.0, -1262.0, 9.0, 7.4, 3], [-92.0, -1318.0, 13.0, 11.0, 5], [-44.0, -1376.0, 10.0, 6.2, 8], [66.0, -1372.0, 12.5, 9.2, 2],
	[84.0, -1326.0, 7.0, 6.6, 13], [-216.0, -1268.0, 5.4, 3.6, 21], [-214.0, -1320.0, 4.6, 3.0, 34], [-178.0, -1378.0, 6.4, 4.8, 55],
	[-128.0, -1384.0, 4.2, 2.4, 6], [-126.0, -1262.0, 5.0, 4.2, 9], [-38.0, -1330.0, 4.4, 2.9, 14], [12.0, -1384.0, 5.0, 3.4, 17],
	[104.0, -1356.0, 4.4, 2.6, 18], [70.0, -1290.0, 5.6, 5.2, 20], [-62.0, -1303.0, 5.4, 6.0, 24], [-252.0, -1262.0, 3.4, 2.0, 27],
	[-90.0, -1362.0, 3.4, 1.9, 29], [118.0, -1322.0, 3.2, 2.0, 31],
	[-70.0, -1536.0, 11.0, 8.4, 41], [146.0, -1526.0, 14.0, 12.0, 43], [40.0, -1568.0, 6.0, 4.0, 47], [226.0, -1486.0, 6.6, 5.2, 48], [-250.0, -1500.0, 8.0, 6.0, 52],
]
## The arch: z, x, its deck, its underside, how wide it is on either side of the way (m).
const ARCH := [
	[-1239.0, 17.3, 43.6, -6.0, 1.6], [-1243.5, 17.5, 42.0, -6.0, 1.8], [-1250.0, 18.0, 40.7, -6.0, 2.4], [-1257.0, 18.7, 39.8, -6.0, 3.0], [-1264.0, 19.8, 39.2, -6.0, 3.4],
	[-1271.0, 21.2, 38.8, 9.0, 3.0], [-1278.0, 22.8, 38.7, 23.0, 2.4], [-1285.0, 24.6, 38.8, 29.2, 2.0], [-1292.0, 26.6, 38.8, 31.6, 1.9], [-1299.0, 28.8, 38.6, 31.6, 2.0],
	[-1306.0, 31.0, 38.0, 28.6, 2.6], [-1312.0, 33.0, 37.2, 22.6, 3.4], [-1318.0, 35.2, 36.2, 12.0, 4.4], [-1324.0, 37.4, 35.4, -7.0, 5.2], [-1330.0, 39.4, 34.9, -7.0, 5.6],
	[-1336.0, 41.0, 34.6, -7.0, 5.2], [-1342.0, 42.4, 34.3, -7.0, 3.6],
]
const DECK := 3.3                                # half the way over it, m
## towers that may fall while she looks on: degrees round MIDDLE, height
const LOOSE := [[-122.0, 34.0], [-72.0, 36.0], [-148.0, 27.0], [-104.0, 38.0]]

var ice: ShaderMaterial
var floating: ShaderMaterial
var small: ShaderMaterial
var white: ShaderMaterial                        # the frozen falls
var glass: ShaderMaterial                        # what one looks through (render/clear_ice.gdshader) …
var window: ShaderMaterial                       # … the same for the blocks with something in them
var core: ShaderMaterial                         # … and the far walls of those
var sawn: ShaderMaterial                         # the harvest by the hut
var lights: ShaderMaterial
var finds: Array = []             # {id, at, v, y, turn, node, body, state: "drift" | "haul" | "cradle" | "thaw" | "home", t}
var front := PackedVector2Array() # the front's line, one point a degree
var _way := PackedVector2Array()  # the footpath over the ice
var _shelf: Array = []            # a node for each find on its shelf
var _loose: Array = []            # {node, foot, out, high, t, said}
var _calm := 24.0                 # s to the next tower
var _swell := 0.0
var _show := 0.0
var _song: Array = []             # [s, pitch]
var _off: Array = []
var _hint := 0.0
var _t := 0.0
var _oven = null
var _letter = null


func make_materials() -> void:
	var sh: Shader = load("res://render/glacier_ice.gdshader")
	var noise = load("res://render/tex/noise4.png")
	var make := func(clear: float, bob: float, inner: float) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("look_noise", noise)
		m.set_shader_parameter("clear", clear)
		m.set_shader_parameter("bob", bob)
		m.set_shader_parameter("inner", inner)
		return m
	ice = make.call(0.0, 0.0, 0.14)
	floating = make.call(0.0, 0.06, 0.24)
	floating.set_shader_parameter("own", 1.0)
	small = make.call(0.35, 0.05, 0.20)
	core = make.call(1.0, 0.0, 0.30)
	white = make.call(0.0, 0.0, 0.10)
	white.set_shader_parameter("flute", 1.0)
	glass = pane(0.8)
	window = pane(1.5)
	window.set_shader_parameter("plain", 1.0)
	sawn = pane(0.7)                                 # winter's ice from the lagoon: milky, hardly a ray bends in it
	sawn.set_shader_parameter("plain", 0.85)
	sawn.set_shader_parameter("milk", 0.62)
	lights = ShaderMaterial.new()
	lights.shader = load("res://render/aurora.gdshader")
	lights.set_shader_parameter("look_noise", noise)


## Ice to look through; girth: m across at scale 1.
static func pane(girth: float, light := 0.30) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://render/clear_ice.gdshader")
	m.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	m.set_shader_parameter("girth", girth)
	m.set_shader_parameter("inner", light)
	return m


# ---- the glacier -----------------------------------------------------------------------------------------------------
## The line on which its towers stand, and the ground a little behind it: [x, z, y].
func _trace() -> void:
	if not front.is_empty():
		return
	var line := PackedVector2Array()
	for a in range(int(FRONT[0]), int(FRONT[1]) + 1):
		var d := Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a)))
		var far_ := 60.0
		for s in range(60, 175):
			if ground(MIDDLE.x + d.x * s, MIDDLE.y + d.y * s) > 6.0:
				far_ = s
		line.append(MIDDLE + d * far_)
	for n in 2:
		var o := line.duplicate()
		for i in range(1, line.size() - 1):
			line[i] = (o[i - 1] + o[i] * 2.0 + o[i + 1]) * 0.25
	front = line


## The front at a degree: where, which way is out.
func _front_at(deg: float) -> Array:
	var u := clampf(deg - FRONT[0], 0.0, front.size() - 1.001)
	var i := int(u)
	var at := front[i].lerp(front[i + 1], u - i)
	var on := (front[mini(i + 2, front.size() - 1)] - front[maxi(i - 1, 0)]).normalized()
	var out := Vector2(on.y, -on.x)
	return [at, out if out.dot(at - MIDDLE) > 0.0 else -out]


## The whole front in blocks that stand side by side, none flush with the next, their crest torn; before some of them what
## has slid down, against others a splinter leans.
func _wall(b, rng: RandomNumberGenerator) -> void:
	var degree := 0.0
	var last := 0.0
	var n := 0
	while degree < front.size() - 2.0:
		var wide := rng.randf_range(4.0, 9.2)
		# how many degrees make that width just here
		var i := int(degree)
		var step := wide / maxf(0.5, front[i].distance_to(front[mini(i + 1, front.size() - 1)]))
		var f := _front_at(FRONT[0] + degree + step * 0.5)
		degree += step
		n += 1
		var at: Vector2 = f[0]
		var out: Vector2 = f[1]
		var push := rng.randf_range(-2.0, 3.6)
		if absf(push - last) < 1.4:
			push += 2.4 if last < 0.8 else -2.4
		last = push
		var edge := 0.0                              # how far the rock's own foot stands before this line: no dark stone between the towers
		for q in [-3.4, 0.0, 3.4]:
			var s := 7.0
			while s > edge and ground(at.x + out.x * s + out.y * q, at.y + out.y * s - out.x * q) < 0.6:
				s -= 0.5
			edge = maxf(edge, s)
		push += edge + 1.0
		var b1 := at - out * 8.0
		var b2 := at - out * 13.0
		var top := maxf(ground(b1.x, b1.y), ground(b2.x, b2.y)) + rng.randf_range(0.8, 6.0)
		if rng.randf() < 0.16:
			top += rng.randf_range(3.5, 8.0)
		if _off_arch(at) < 9.5:                      # the way over the arch goes here
			top = minf(top, 37.0)
		_stand(b, rng, at, out, wide, push, top, 8.5, n)
		var back := at + out * (edge - 4.8)          # (nothing shows between their feet but more ice)
		var half_ := Vector3(wide * 0.5 + 3.4, clampf(top * 0.45 + 1.8, 6.0, 13.0), 5.6)
		b.hewn(Transform3D(Basis(U_, atan2(out.x, out.y)), Vector3(back.x, half_.y - 4.4, back.y)), half_, [], fposmod(n * 0.31, 1.0), 0.0, 0.6, 0.18)
		if rng.randf() < 0.50:
			_stand(b, rng, at + Vector2(out.y, -out.x) * rng.randf_range(-0.3, 0.3) * wide, out, wide * rng.randf_range(0.45, 0.9), push + rng.randf_range(2.0, 4.4), maxf(5.0, top * rng.randf_range(0.22, 0.66)), 5.0, n + 300)
		if rng.randf() < 0.55:
			var half := Vector3(rng.randf_range(0.8, 2.0), rng.randf_range(2.2, 6.4), rng.randf_range(0.8, 1.7))
			var foot := at + out * (push + 2.0 + half.y * rng.randf_range(0.25, 0.55)) + Vector2(out.y, -out.x) * rng.randf_range(-0.5, 0.5) * wide
			var lean := Basis(U_, atan2(out.x, out.y) + rng.randf_range(-0.5, 0.5)) * Basis(Vector3.RIGHT, -rng.randf_range(0.10, 0.55)) * Basis(Vector3(0, 0, 1), rng.randf_range(-0.3, 0.3))
			b.hewn(Transform3D(lean, Vector3(foot.x, half.y * 0.62 - 1.0, foot.y)), half, Ice.cut_flat(rng, half, 5), rng.randf(), 0.8, 0.45, 0.62)


## One block of the front: its face broken into three planes, its crown splintered, its foot eaten back by the waves.
func _stand(b, rng: RandomNumberGenerator, at: Vector2, out: Vector2, wide: float, push: float, top: float, deep: float, n: int) -> void:
	var foot := -3.6
	var half := Vector3(wide * 0.5 + 0.8, (top - foot) * 0.5, deep)
	var c := at + out * (push + 1.6 - deep)
	var mid_y := (top + foot) * 0.5
	var planes: Array = []
	for side in [-1.0, 1.0]:
		var a := rng.randf_range(0.30, 1.05)
		var m := Vector3(side * sin(a), rng.randf_range(-0.03, 0.06), cos(a)).normalized()
		planes.append([m, m.dot(Vector3(side * half.x, 0, half.z)) - rng.randf_range(0.5, 2.5)])
	var m := Vector3(rng.randf_range(-0.14, 0.14), rng.randf_range(-0.05, 0.06), 1.0).normalized()
	planes.append([m, m.dot(Vector3(0, 0, half.z - 0.4))])
	m = Vector3(rng.randf_range(-0.34, 0.34), 1.0, rng.randf_range(-0.12, 0.42)).normalized()
	planes.append([m, m.dot(Vector3(0, half.y - 0.5, half.z * 0.4))])
	for side in [-1.0, 1.0]:
		if rng.randf() < 0.7:
			m = Vector3(side * rng.randf_range(0.5, 1.1), rng.randf_range(0.5, 1.1), rng.randf_range(0.1, 0.9)).normalized()
			planes.append([m, m.dot(Vector3(side * half.x, half.y, half.z)) - rng.randf_range(1.0, 1.0 + minf(4.2, half.y * 0.4))])
	m = Vector3(0, -rng.randf_range(0.26, 0.46), 1.0).normalized()
	planes.append([m, m.dot(Vector3(0, rng.randf_range(1.0, 2.2) - mid_y, half.z - 0.2))])
	b.hewn(Transform3D(Basis(U_, atan2(out.x, out.y) + rng.randf_range(-0.14, 0.14)), Vector3(c.x, mid_y, c.y)), half, planes, fposmod(n * 0.137 + 0.31 * rng.randf(), 1.0), 1.0, clampf(wide * 0.14, 0.45, 1.1), 0.34)


## m from the arch's middle line, in plan.
func _off_arch(p: Vector2) -> float:
	var least := 1e9
	for i in ARCH.size() - 1:
		least = minf(least, Geometry2D.get_closest_point_to_segment(p, Vector2(ARCH[i][1], ARCH[i][0]), Vector2(ARCH[i + 1][1], ARCH[i + 1][0])).distance_to(p))
	return least


## The way over the arch, from the glacier to the tower at its end.
func arch_line() -> PackedVector3Array:
	var out := PackedVector3Array()
	for q: Array in ARCH:
		out.append(Vector3(q[1], q[2], q[0]))
	return out


## The arch in blocks like the front it grew from: along its middle one that bears the way, on either side others that stand
## higher or hang lower; the end is a tower with its feet in the sea.
func _arch(b, rng: RandomNumberGenerator) -> void:
	for i in ARCH.size() - 1:
		var q: Array = ARCH[i]
		var r: Array = ARCH[i + 1]
		var on := Vector2(float(r[1]) - q[1], float(r[0]) - q[0])
		var long := on.length()
		on = on.normalized()
		var turn := Basis(U_, atan2(on.x, on.y))
		var at := Vector2((q[1] + r[1]) * 0.5, (q[0] + r[0]) * 0.5)
		for part_ in 3:
			var side: float = [0.0, -1.0, 1.0][part_]
			var over := 0.0 if part_ == 0 else rng.randf_range(-2.6, 1.0)
			var hang := rng.randf_range(-0.6, 0.6) if part_ == 0 else rng.randf_range(-1.8, 2.6)
			var y0: float = q[2] + over
			var y1: float = r[2] + over
			var u0: float = q[3] + hang
			var u1: float = r[3] + hang
			var top := maxf(y0, y1) + 0.6
			var low_ := minf(u0, u1) - 0.6
			var reach: float = DECK if part_ == 0 else ((q[4] + r[4]) * 0.25 + 0.9 + rng.randf_range(0.0, 0.8))
			var half := Vector3(reach, (top - low_) * 0.5, long * 0.5 + (0.35 if part_ == 0 else rng.randf_range(0.2, 1.1)))
			var c := Vector3(at.x, (top + low_) * 0.5, at.y) + turn.x * (side * (DECK + reach - 0.7))
			var planes: Array = []
			var m := Vector3(0, long, -(y1 - y0)).normalized()
			planes.append([m, m.dot(Vector3(0, (y0 + y1) * 0.5 - c.y, 0))])
			m = Vector3(0, -long, u1 - u0).normalized()
			planes.append([m, m.dot(Vector3(0, (u0 + u1) * 0.5 - c.y, 0))])
			if part_ > 0:                            # its outer edges are broken
				for s in [-1.0, 1.0]:
					var a := rng.randf_range(0.35, 1.0)
					m = Vector3(side * cos(a), rng.randf_range(-0.10, 0.10), s * sin(a)).normalized()
					planes.append([m, m.dot(Vector3(side * half.x, 0, s * half.z)) - rng.randf_range(0.3, 1.5)])
				m = Vector3(side, rng.randf_range(0.3, 1.0), rng.randf_range(-0.3, 0.3)).normalized()
				planes.append([m, m.dot(Vector3(side * half.x, half.y, 0)) - rng.randf_range(0.6, 2.0)])
				m = Vector3(side, -rng.randf_range(0.5, 1.2), 0).normalized()
				planes.append([m, m.dot(Vector3(side * half.x, -half.y, 0)) - rng.randf_range(0.6, 2.2)])
			b.hewn(Transform3D(turn, c), half, planes, fposmod(0.31 + i * 0.173 + part_ * 0.29, 1.0), 1.0, 0.7, 0.62)
	# the tower at its end wears a skirt of blocks that have slid down its sides
	for n in 13:
		var a := TAU * n / 13.0 + rng.randf_range(-0.2, 0.2)
		var out := Vector2(cos(a), sin(a))
		if out.y > 0.55:                             # (the way through stays open)
			continue
		var high := rng.randf_range(7.0, 27.0)
		_stand(b, rng, Vector2(40.0, -1332.0) + out * 7.0, out, rng.randf_range(4.0, 6.6), rng.randf_range(0.4, 2.6), high, 5.0, n + 700)


func far() -> void:
	_trace()
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	var b = Ice.new()
	_wall(b, rng)
	_arch(b, rng)
	surface("glacier", b.arrays(), {"finish": ice})
	b = Ice.new()
	for i in FALLS.size():
		_fall(b, FALLS[i], i)
	surface("frozen falls", b.arrays(), {"finish": white})
	var f = Ice.new()
	for q in BERGS:
		_berg(f, q)
	surface("bergs", f.arrays(), {"finish": floating, "margin": 1.0})
	surface("northern lights", _curtains(), {"finish": lights, "shadow": false, "margin": 120.0})


## The outermost rock of the wall behind the ice, x across it, y up (m).
func _rock_at(x: float, y: float) -> float:
	var z := -1216.0
	while z < -960.0 and ground(x, z) < y:
		z += 1.5
	return z


## The height at which the snow under the cliff ends and the rock begins.
func _snow_line(x: float) -> float:
	var z := -1216.0
	while z < -1180.0 and ground(x, z + 3.0) - ground(x, z) < 5.0:
		z += 1.5
	return ground(x, z)


## A fall's middle and half its width at height y.
static func _course(line: Array, y: float) -> Vector2:
	for i in range(1, line.size()):
		if y > line[i][0] or i == line.size() - 1:
			var k := clampf(inverse_lerp(line[i - 1][0], line[i][0], y), 0.0, 1.0)
			return Vector2(lerpf(line[i - 1][1], line[i][1], k), lerpf(line[i - 1][2], line[i][2], k))
	return Vector2(line[0][1], line[0][2])


## A frozen fall: the water froze as it ran, string beside string, clear and blue where it comes over the brow, white with
## air further down. At every ledge it swells, hangs over in a curtain of icicles and goes on wider behind them; its splash
## has frozen into a fan on the snow.
func _fall(b, q: Array, n: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + n
	var line: Array = q[0]
	var last: Array = line[-1]
	var steps: Array = [line[0][0]] + q[1] + [_snow_line(last[1])]
	var tiers := steps.size() - 1
	for j in tiers:
		var y0: float = steps[j]
		var y1: float = steps[j + 1]
		var thick := 0.95 + 0.34 * j
		var open := lerpf(0.66, 0.94, (j + 0.5) / tiers)
		var many := maxi(4, int(2.0 * _course(line, lerpf(y0, y1, 0.4)).y / (1.25 * thick)))
		for i in many + many / 2:                          # side by side against the rock, and some before the gaps
			var before := i >= many
			if j and not before and rng.randf() < 0.14:       # here and there the rock looks through
				continue
			var u := ((i + 0.5) / many if not before else (i - many + 0.5) / (many / 2)) * 2.0 - 1.0 + rng.randf_range(-0.9, 0.9) / many
			var ends := absf(u) > rng.randf_range(0.45, 0.95) or before and rng.randf() < 0.6      # it hangs, or runs on to the next ledge
			var to := lerpf(y0, y1, rng.randf_range(0.38, 0.93)) if ends else y1 - 2.0
			_string(b, rng, line, u, y0 + rng.randf_range(0.0, 3.0 + 4.0 * j) + (4.0 if j else 0.0), to, thick * lerpf(0.55, 1.65, pow(rng.randf(), 1.5)), 0.45 * j + (0.9 * thick if before else 0.0), ends, open)
		if j == tiers - 1:
			break
		for i in 9 + 4 * j:                                # the curtain on the ledge: free in the air, longest in the middle
			var u := ((i + rng.randf_range(0.2, 0.8)) / (9.0 + 4.0 * j)) * 2.0 - 1.0
			var c := _course(line, y1)
			var x := c.x + u * (c.y * 1.15 + 1.0)
			var y := y1 + (3.0 + 2.2 * j) * (0.8 * sin(u * 2.1 + n * 2.0 + j) + 0.5 * sin(u * 5.3 + j * 1.7)) + rng.randf_range(-1.0, 1.0)
			var long := (5.0 + 4.5 * j) * rng.randf_range(0.5, 2.2) * (1.25 - 0.7 * absf(u))
			var r := thick * rng.randf_range(0.40, 0.85)
			var z := _rock_at(x, y) - 0.45 * j - long / 6.5
			var top := y + rng.randf_range(3.0, 9.0)
			b.pipe(PackedVector3Array([Vector3(x, top, _rock_at(x, top) + 0.3 * r), Vector3(x, y + 1.5, lerpf(z, _rock_at(x, y + 1.5), 0.35)), Vector3(x, y - long * 0.2, z), Vector3(x + 0.1 * r, y - long * 0.6, z), Vector3(x, y - long, z)]),
				PackedFloat32Array([r * 0.18, r * 1.05, r, r * 0.55, 0.05]), Vector3(0, 0, -1), rng.randf(), open + 0.03)
	for i in 17:
		var u := (i + rng.randf_range(0.2, 0.8)) / 17.0 * 2.0 - 1.0
		var x: float = last[1] + u * last[2] * 1.15
		var snow := _snow_line(x)
		var from_ := Vector3(x, snow + rng.randf_range(4.0, 12.0) * (1.2 - 0.7 * absf(u)), 0.0)
		from_.z = _rock_at(from_.x, from_.y)
		var on := Vector2(u * 0.9 + rng.randf_range(-0.2, 0.2), -1.0).normalized()
		var long: float = rng.randf_range(8.0, 17.0) * (0.45 + float(last[2]) / 26.0)
		var thick := rng.randf_range(1.3, 2.7)
		var path := PackedVector3Array([from_ + Vector3(0, 0, thick)])
		var radii := PackedFloat32Array([thick * 0.5])
		var foot := Vector2(x, _rock_at(x, snow + 0.5))
		for r in 5:
			var p := foot + on * long * (r / 4.0)
			path.append(Vector3(p.x, ground(p.x, p.y) + thick * (0.15 if r else 0.5), p.y))
			radii.append(thick * lerpf(1.15, 0.22, pow(r / 4.0, 1.3)))
		b.pipe(path, radii, Vector3(0, 0.75, -0.66), rng.randf())


## One string of a fall down the wall between two heights, at u (-1 .. 1) across it, `out` m before the rock. ends: it hangs
## to a point; else it swells towards the ledge it runs on to.
func _string(b, rng: RandomNumberGenerator, line: Array, u: float, from: float, to: float, thick: float, out: float, ends: bool, open: float) -> void:
	const RINGS := 7
	var own := rng.randf() * TAU
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	for r in RINGS:
		var t := float(r) / (RINGS - 1)
		var y := lerpf(from, to, t)
		var c := _course(line, y)
		var x := c.x + (u + 0.10 * sin(y * 0.034 + c.x)) * c.y * (1.0 + 0.14 * sin(y * 0.051 + c.x)) + 0.22 * thick * sin(y * 0.11 + own)
		path.append(Vector3(x, y, _rock_at(x, y) - out - thick * 0.2 + (thick * 1.9 if r == 0 else 0.0)))
		radii.append(thick * (0.35 if r == 0 else 1.0 - 0.95 * smoothstep(0.30, 1.0, t) if ends else lerpf(0.85, 1.35, t * t)) * (1.0 + 0.14 * sin(y * 0.27 + own)))
	for r in range(2, RINGS - 1):                          # (over the rock's hollows, not into them)
		path[r].z = minf(path[r].z, (path[r - 1].z + path[r + 1].z) * 0.5)
	b.pipe(path, radii, Vector3(0, 0, -1), rng.randf(), open)


## A berg: what stands out of the water, hewn, its crown under snow; below it, a hand's breadth further in, the foot that
## carries it and spreads in the deep.
func _berg(b, q: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(q[4]) * 977
	var wide: float = q[2]
	var high: float = q[3]
	b.mid = Vector2(q[0], q[1])
	var turn := Basis(U_, rng.randf() * TAU)
	var deep := wide * rng.randf_range(0.62, 0.90)
	var id := rng.randf()
	var half := Vector3(wide, high * 0.5 + 0.3, deep)
	b.hewn(Transform3D(turn, Vector3(q[0], high * 0.5, q[1])), half, _sides(rng, half, rng.randi_range(6, 8), 0.05, 0.42, Vector3(rng.randf_range(-0.3, 0.3), 1.0, rng.randf_range(-0.3, 0.3))), id, 1.0, clampf(wide * 0.12, 0.3, 1.0), 0.8)
	if wide > 6.0:                                    # a horn beside its shoulder, a lower step on the other side
		var horn := Vector3(wide * 0.40, high * 0.82, deep * 0.50)
		b.hewn(Transform3D(turn * Basis(Vector3(0, 0, 1), rng.randf_range(-0.12, 0.12)), Vector3(q[0], horn.y - 0.4, q[1]) + turn.x * wide * 0.40), horn, _sides(rng, horn, 6, 0.10, 0.34, Vector3(rng.randf_range(-0.5, 0.5), 0.8, rng.randf_range(-0.5, 0.5))), fposmod(id + 0.21, 1.0), 1.0, 0.7, 0.8)
		var step := Vector3(wide * 0.46, high * 0.24 + 0.4, deep * 0.62)
		b.hewn(Transform3D(turn, Vector3(q[0], step.y - 0.4, q[1]) - turn.x * wide * 0.66 + turn.z * deep * 0.25), step, _sides(rng, step, 6, 0.0, 0.2, U_), fposmod(id + 0.43, 1.0), 1.0, 0.6, 0.8)
	var under := minf(6.4, high * 0.8 + 1.8)
	half = Vector3(wide * 1.12, under * 0.5, deep * 1.12)
	b.hewn(Transform3D(turn, Vector3(q[0], 0.25 - under * 0.5, q[1])), half, _sides(rng, half, 9, -0.30, 0.55, U_), id, 0.0, 1.0, 0.7)
	b.mid = Vector2.ZERO


## Planes that make a hewn block of a box: n sides round an oval, each leaning by some of lean0 .. lean1, a crown that looks
## along `crown`, two corners broken off.
static func _sides(rng: RandomNumberGenerator, half: Vector3, n: int, lean0: float, lean1: float, crown: Vector3) -> Array:
	var out: Array = []
	var turn := rng.randf() * TAU
	for i in n:
		var a := turn + TAU * (i + rng.randf_range(-0.26, 0.26)) / n
		var lean := rng.randf_range(lean0, lean1)
		var d := Vector2(cos(a), sin(a))
		var far_ := Vector2(d.x * half.x, d.y * half.z).length() * rng.randf_range(0.84, 1.0)
		var m := Vector3(d.x, lean, d.y).normalized()
		out.append([m, m.dot(Vector3(d.x * far_, 0, d.y * far_))])
	var m := crown.normalized()
	out.append([m, m.y * half.y * rng.randf_range(0.72, 0.95)])
	for i in 2:
		var a := rng.randf() * TAU
		m = Vector3(cos(a), rng.randf_range(0.7, 1.5), sin(a)).normalized()
		out.append([m, (absf(m.x) * half.x + m.y * half.y + absf(m.z) * half.z) * rng.randf_range(0.56, 0.72)])
	return out


func _curtains() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var p := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var tri := PackedInt32Array()
	# from the west to the east over the sea: middle, length, height of the hem, how high it hangs, its share
	for q: Array in [[Vector2(-260, -2010), 1900.0, 300.0, 330.0, 1.0, 0.15], [Vector2(420, -2240), 1700.0, 380.0, 380.0, 0.8, 0.53], [Vector2(-900, -2330), 1200.0, 420.0, 300.0, 0.6, 0.81]]:
		var o := p.size()
		var n := 84
		for i in n + 1:
			var u := float(i) / n
			var x: float = (u - 0.5) * q[1]
			var at := Vector3(q[0].x + x, 0, q[0].y + 150.0 * sin(u * 5.1 + q[5] * 9.0) + 60.0 * sin(u * 12.3))
			for r in 5:
				var v := r / 4.0
				p.append(at + Vector3(40.0 * v, q[2] + q[3] * v, 30.0 * v))
				uv.append(Vector2(u * q[1] / q[3], v))
				uv2.append(Vector2((1.0 - u) * q[1] / q[3], 0.0))
				c.append(Color(q[4], q[5], 0, 1))
				if i < n and r < 4:
					var e := o + i * 5 + r
					tri.append_array(PackedInt32Array([e, e + 1, e + 5, e + 1, e + 6, e + 5]))
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = tri
	return a


# ---- close by --------------------------------------------------------------------------------------------------------
func near() -> void:
	_trace()
	_seracs()
	_diamonds()
	_floes()
	_hut()
	_hard()


## Broken towers on the glacier's back, thicker towards the front; the footpath stays free.
func _seracs() -> void:
	_way.clear()
	for t: Dictionary in W._mp.trails.lines if W._mp and W._mp.trails else []:
		if str(t.get("id", "")).begins_with("bird_way"):
			for q: Vector2 in t.pts:
				if absf(q.x - MIDDLE.x) < 260.0 and q.y < -1150.0:
					_way.append(q)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var kinds: Array = []
	for i in 3:
		var b = Ice.new()
		var half := Vector3(0.5, 1.0, 0.42 + 0.06 * i)
		b.hewn(Transform3D(Basis(), U_ * 0.72), half, _sides(rng, half, 5 + i, 0.0, 0.24, Vector3(rng.randf_range(-0.4, 0.4), 1.0, 0.3)), 0.2 + 0.3 * i, 1.0, 0.10, 0.6)
		kinds.append([b.mesh(), PackedFloat32Array()])
	var n := 0
	for i in 2600:
		if n >= (46 if low else 92):
			break
		var a := deg_to_rad(rng.randf_range(FRONT[0] + 6.0, FRONT[1] - 4.0))
		var f := _front_at(rad_to_deg(a))
		var back := 9.0 + 46.0 * pow(rng.randf(), 1.7)
		var at: Vector2 = f[0] - f[1] * back + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		var y := ground(at.x, at.y)
		if y < 22.0 or _to_way(at) < 5.5 or normal_at(at.x, at.y).y < 0.72:
			continue
		var high := rng.randf_range(1.4, 4.2) * lerpf(1.5, 0.7, back / 55.0)
		var wide := high * rng.randf_range(0.55, 1.0)
		var b := Basis(U_, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.16, 0.16))
		var xf := Transform3D(b.scaled_local(Vector3(wide, high, wide)), Vector3(at.x, y - 0.3, at.y))
		kinds[rng.randi() % 3][1].append_array(row_of(xf))
		solid_box(Transform3D(b, Vector3(at.x, y - 0.3, at.y) + b.y * high * 0.72), Vector3(wide * 0.80, high * 1.7, wide * 0.72))
		n += 1
	for i in 3:
		sow("seracs %d" % i, kinds[i][0], kinds[i][1], {"finish": ice, "to": 520.0, "cell": 130.0})


## m from the footpath over the ice and from the arch.
func _to_way(p: Vector2) -> float:
	var least := WAY_UP.distance_to(p) - 3.0
	for i in _way.size() - 1:
		least = minf(least, Geometry2D.get_closest_point_to_segment(p, _way[i], _way[i + 1]).distance_to(p))
	return least


## What the tide leaves on the black sand: clear pieces in all sizes, thick where the shore bends in; one kind to a cell of
## the sowing, so that a cell is one draw.
func _diamonds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var kinds: Array = []
	for i in 3:                                       # two broken, one that the sea has rounded
		var b = Ice.new()
		var far_ = Ice.new()
		var half := Vector3(0.5, 0.36 + 0.07 * i, 0.40)
		var xf := Transform3D(Basis(), U_ * 0.27)
		var id := rng.randf()
		var planes: Array = Ice.cut_flat(rng, half, 5 + i) if i < 2 else Ice.cut(rng, 6)
		if i < 2:
			b.hewn(xf, half, planes, id, 0.0, 0.09, 0.9)
			far_.plain(xf, half, planes, id, 0.0, 0.9)
		else:
			b.block(xf, half, planes, id, 6.0, 0.0, 11 if low else 14, 7 if low else 9)
			far_.block(xf, half, planes, id, 6.0, 0.0, 6, 4)
		kinds.append([b.mesh(), PackedFloat32Array(), far_.mesh()])
	var want := 260 if low else 760
	var n := 0
	for i in 60000:
		if n >= want:
			break
		var x := rng.randf_range(-356.0, 384.0)
		var z := rng.randf_range(-1496.0, -1262.0)
		var y := ground(x, z)
		if y < 0.05 or y > 2.6:
			continue
		var crowd := sin(x * 0.061 + 1.0) + sin(z * 0.083 + x * 0.021) + 0.6 * sin(x * 0.19 - z * 0.11)
		if crowd < rng.randf_range(-1.0, 1.9):
			continue
		var s := 0.16 + 0.85 * pow(rng.randf(), 3.2) + (0.9 if rng.randf() < 0.03 else 0.0)
		var up := normal_at(x, z)
		var b := lying(up, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5))
		kinds[posmod(floori(x / 150.0) + 2 * floori(z / 150.0), 3)][1].append_array(row_of(Transform3D(b.scaled_local(Vector3(s * rng.randf_range(0.8, 1.6), s * rng.randf_range(0.7, 1.25), s)), Vector3(x, y - 0.05 * s, z))))
		if s > 0.95:
			solid_box(Transform3D(b, Vector3(x, y + 0.25 * s, z)), Vector3(s * 0.9, s * 0.62, s * 0.7))
		n += 1
	for i in 3:
		sow("diamonds %d" % i, kinds[i][0], kinds[i][1], {"finish": glass, "to": 150.0, "cell": 150.0, "shadow": false, "lite": kinds[i][2], "fine": 80.0})


## Small ice on the water: thickest under the front, some in strings where the current turns.
func _floes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var kinds: Array = []
	for i in 2:
		var b = Ice.new()
		var far_ = Ice.new()
		var half := Vector3(1.0, 0.30 + 0.12 * i, 0.82)
		var xf := Transform3D(Basis(), Vector3(0, -0.03, 0))
		var planes := _sides(rng, half, 6 + i, -0.1, 0.3, Vector3(0.12 * i, 1.0, 0.1))
		var id := rng.randf()
		b.hewn(xf, half, planes, id, 1.0, 0.14, 0.85)
		far_.plain(xf, half, planes, id, 1.0, 0.85)
		kinds.append([b.mesh(), PackedFloat32Array(), far_.mesh()])
	for i in 230 if low else 560:
		var at: Vector2
		if rng.randf() < 0.5:
			var f := _front_at(rng.randf_range(FRONT[0], FRONT[1]))
			at = f[0] + f[1] * (7.0 + 34.0 * pow(rng.randf(), 2.0))
		else:
			var a := rng.randf() * TAU
			var r := (62.0 + 26.0 * sin(a * 3.0) + rng.randfn(0.0, 9.0)) * (1.0 if rng.randf() < 0.6 else 1.5)
			at = CURRENT + Vector2(cos(a) * r * 1.35, sin(a) * r * 0.62)
			if rng.randf() < 0.35:
				at = Vector2(rng.randf_range(10.0, 120.0), rng.randf_range(-1384.0, -1300.0))
		if ground(at.x, at.y) > -0.8 or at.x > 128.0 or _in_berg(at, 0.5):
			continue
		var s := 0.28 + 1.5 * pow(rng.randf(), 2.6)
		kinds[posmod(floori(at.x / 160.0) + floori(at.y / 160.0), 2)][1].append_array(row_of(Transform3D(Basis(U_, rng.randf() * TAU).scaled_local(Vector3(s, s * 0.75, s)), Vector3(at.x, 0.0, at.y))))
	for i in 2:
		sow("floes %d" % i, kinds[i][0], kinds[i][1], {"finish": small, "to": 330.0, "cell": 160.0, "margin": 0.8, "shadow": false, "lite": kinds[i][2], "fine": 90.0})


func _in_berg(p: Vector2, room: float) -> bool:
	for q: Array in BERGS:
		if p.distance_squared_to(Vector2(q[0], q[1])) < pow(float(q[2]) + room, 2.0):
			return true
	return false


## What bears her weight: the arch, the blocks of the front, the bergs. (One after the other, as far() makes them: the same
## dice, the same ice.)
func _hard() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	var t = Ice.new()
	_wall(t, rng)
	var split: int = t.tri.size()
	_arch(t, rng)
	var all: PackedVector3Array = t.faces()
	solid_faces(all.slice(split))
	for i in range(0, split, 6000):
		solid_faces(all.slice(i, mini(i + 6000, split)))
	var b = Ice.new()
	for q in BERGS:
		_berg(b, q)
	all = b.faces()
	for i in range(0, all.size(), 6000):
		solid_faces(all.slice(i, mini(i + 6000, all.size())))


# ---- the hut ---------------------------------------------------------------------------------------------------------
func _hut_at() -> Vector3:
	return on_ground(HUT.x, HUT.z)


## The shelf on the wall by the door: where each find stands.
func _place_on_shelf(i: int) -> Vector3:
	return _hut_at() + F.basis(HUT_YAW) * Vector3(1.0 + 0.50 * (i % 3) + (0.25 if i > 2 else 0.0), 1.42 if i > 2 else 0.92, 2.72)


func _hut() -> void:
	var k := part("hut", {"to": 420.0})
	k.rng.seed = 5
	var at := _hut_at()
	var b := F.basis(HUT_YAW)
	for s: Array in F.hut(k, at, HUT_YAW, Vector3(6.4, 2.5, 4.8), Color("7f8f58"), false, 2.4):        # turf on the roof
		solid_box(s[0], s[1])
	# a chimney of field stones, ice tools on the gable, a drying rack
	k.block(at + b * Vector3(-1.9, 3.9, -0.9), Vector3(0.74, 2.3, 0.74), F.SLATE_STONE, b, F.FIELD_STONE)
	for i in 3:
		var foot := at + b * Vector3(3.62, 0.35, -1.5 + 0.7 * i)
		k.beam(foot, foot + b * Vector3(-0.16, 1.9, 0.0), 0.05, F.PALE_WOOD, F.WOOD)
		if i == 0:                                    # the saw: a long blade with a cross grip
			k.block(foot + b * Vector3(-0.10, 1.0, 0), Vector3(0.02, 1.5, 0.20), Color("9fb0b8"), b, 4)
			k.beam(foot + b * Vector3(-0.16, 1.9, -0.22), foot + b * Vector3(-0.16, 1.9, 0.22), 0.05, F.OAK, F.WOOD)
		elif i == 1:                                  # the pike
			k.limb(foot + b * Vector3(-0.16, 1.9, 0), foot + b * Vector3(-0.10, 2.12, 0.10), foot + b * Vector3(-0.16, 2.02, 0.24), 0.02, 0.008, 5, F.IRON)
		else:                                         # the tongs
			k.limb(foot + b * Vector3(-0.16, 1.9, 0), foot + b * Vector3(-0.2, 2.1, 0.16), foot + b * Vector3(-0.16, 2.36, 0.02), 0.018, 0.010, 5, F.IRON)
			k.limb(foot + b * Vector3(-0.16, 1.9, 0), foot + b * Vector3(-0.2, 2.1, -0.16), foot + b * Vector3(-0.16, 2.36, -0.02), 0.018, 0.010, 5, F.IRON)
	# the shelf with its two boards and the slate over it
	for y in [0.78, 1.28]:
		k.block(at + b * Vector3(1.55, y, 2.72), Vector3(1.75, 0.05, 0.42), F.PALE_WOOD, b, F.WOOD)
	for x in [0.72, 2.38]:
		k.beam(at + b * Vector3(x, 0.32, 2.88), at + b * Vector3(x, 1.32, 2.88), 0.07, F.OAK, F.WOOD)
	# the ledger on its stand
	var desk := at + b * Vector3(-0.35, 0.0, 3.7)
	desk.y = ground(desk.x, desk.z)
	k.beam(desk - U_ * 0.2, desk + U_ * 0.98, 0.12, F.OAK, F.WOOD)
	var top := b * Basis(Vector3.RIGHT, 0.36)
	k.block(desk + U_ * 1.02, Vector3(0.66, 0.05, 0.50), F.PALE_WOOD, top, F.WOOD)
	k.block(desk + U_ * 1.065 + b * Vector3(-0.145, 0, 0), Vector3(0.28, 0.05, 0.38), Color("f4ead2"), top * Basis(Vector3(0, 0, 1), 0.08))
	k.block(desk + U_ * 1.065 + b * Vector3(0.145, 0, 0), Vector3(0.28, 0.05, 0.38), Color("f4ead2"), top * Basis(Vector3(0, 0, 1), -0.08))
	for i in 6:
		for s in [-0.145, 0.145]:
			k.block(desk + U_ * (1.098 - 0.0) + top * Vector3(s, 0.0, -0.13 + 0.05 * i), Vector3(0.20, 0.004, 0.008), Color("5a6274"), top)
	# the bench that looks over the lagoon to the north
	for s: Array in F.bench(k, _bench(), _bench_yaw(), 2.1, Color("a8493f")):
		solid_box(s[0], s[1])
	F.path_lamp(k, _bench() + F.basis(_bench_yaw()) * Vector3(1.6, 0, 0.1), 1.05, true)
	# the slip: two rails on sleepers, the cradle at the top, the winch behind it
	var a: Vector3 = SLIP[0]
	var e: Vector3 = SLIP[1]
	a.y = ground(a.x, a.z) + 0.22
	var on := (e - a).normalized()
	var side := on.cross(U_).normalized()
	for s in [-0.62, 0.62]:
		k.beam(a + side * s - on * 1.4, e + side * s, 0.13, F.DRIFT, F.WOOD, 0.13)
	var n := int(a.distance_to(e) / 1.25)
	for i in n:
		var p := a.lerp(e, float(i) / n)
		k.beam(p - side * 0.95 - U_ * 0.13, p + side * 0.95 - U_ * 0.13, 0.12, F.OAK, F.WOOD, 0.16)
	var w := a - on * 3.4
	w.y = ground(w.x, w.z)
	for s in [-0.8, 0.8]:
		k.beam(w + side * s - U_ * 0.3, w + side * s + U_ * 1.1, 0.16, F.OAK, F.WOOD)
		k.beam(w + side * s + on * 0.9 - U_ * 0.2, w + side * s + U_ * 0.9, 0.11, F.OAK, F.WOOD)
	k.limb(w - side * 0.95 + U_ * 0.86, w + U_ * 0.862, w + side * 0.95 + U_ * 0.86, 0.17, 0.17, 10, F.PALE_WOOD)
	for i in 6:
		k.hoop(w + side * (-0.42 + 0.17 * i) + U_ * 0.86, 0.19, 0.028, F.ROPE_PALE, Basis(U_.cross(side).normalized(), side, U_), 12, 0)
	k.cord(PackedVector3Array([w + U_ * 1.03 + on * 0.1, a + U_ * 0.5 - on * 0.5, a + U_ * 0.42]), 0.022, F.ROPE_PALE, 0, 5)
	solid_box(Transform3D(Basis(side, U_, -on), w + U_ * 0.5), Vector3(2.0, 1.2, 0.6))
	# a hand sledge with a block, and the harvest under straw
	var blocks := Ice.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var pile := at + b * Vector3(-4.6, 0, 1.4)
	pile.y = ground(pile.x, pile.z)
	for l in 3:
		for i in 4 - l:
			for j in 2:
				var c := pile + b * Vector3((i - (3 - l) * 0.5) * 0.86, 0.26 + 0.53 * l, (j - 0.5) * 0.66)
				blocks.block(Transform3D(b * Basis(U_, rng.randf_range(-0.05, 0.05)), c), Vector3(0.41, 0.26, 0.31), _brick(), rng.randf(), 22.0, 0.0, 16, 8)
	solid_box(Transform3D(b, pile + U_ * 0.8), Vector3(3.4, 1.6, 1.4))
	surface("harvest", blocks.arrays(), {"finish": sawn, "to": 160.0})
	for i in 60:                                      # loose straw over it
		var p := pile + b * Vector3(k.jitter(-1.4, 1.4), 0, k.jitter(-0.6, 0.6))
		p.y = pile.y + 0.55 + 1.08 * (1.0 - absf((b.inverse() * (p - pile)).x) / 1.9) + k.jitter(-0.04, 0.06)
		var d := Vector3(k.jitter(-1, 1), k.jitter(-0.3, 0.2), k.jitter(-1, 1)).normalized() * 0.34
		k.beam(p - d, p + d, 0.014, Color("d9bd72").darkened(k.jitter(0.0, 0.2)), 0, 0.014)


static func _brick() -> Array:
	return [[U_, 1.0], [-U_, 1.0], [Vector3.RIGHT, 1.0], [Vector3.LEFT, 1.0], [Vector3(0, 0, 1), 1.0], [Vector3(0, 0, -1), 1.0]]


func _bench() -> Vector3:
	return on_ground(-311.0, -1246.0)


func _bench_yaw() -> float:
	return atan2(-128.0 + 311.0, -1420.0 + 1246.0)


## The things themselves, about half a metre each, standing at the origin.
func _thing(what: String) -> ArrayMesh:
	var k = Kit.new()
	k.rng.seed = 3
	match what:
		"bag":
			F.sack(k, U_ * 0.17, Vector3(0.27, 0.17, 0.19), Basis(), Color("8a6a45"), 4)
			k.block(Vector3(0, 0.24, 0.12), Vector3(0.42, 0.18, 0.12), Color("9a774e"), Basis(Vector3.RIGHT, 0.35))
			k.block(Vector3(0, 0.22, 0.195), Vector3(0.07, 0.07, 0.03), Color("dfa855"), Basis(Vector3.RIGHT, 0.35), 4)
			k.hoop(Vector3(0, 0.36, -0.02), 0.17, 0.016, Color("5e4630"), Basis(Vector3.RIGHT, PI * 0.5), 14, 0)
			for i in 3:
				k.block(Vector3(-0.12 + 0.11 * i, 0.36, 0.05), Vector3(0.15, 0.10, 0.006), Color("f3e9d4").darkened(0.05 * i), Basis(Vector3.RIGHT, -0.2) * Basis(Vector3(0, 0, 1), -0.2 + 0.2 * i))
		"watch":
			k.hoop(Vector3(0, 0.17, 0), 0.13, 0.03, Color("dfa855"), Basis(Vector3.RIGHT, PI * 0.5), 20, 4)
			k.lathe(Vector3(0, 0.17, -0.03), PackedVector2Array([Vector2(0.13, 0.0), Vector2(0.125, 0.045), Vector2(0.0, 0.05)]), Color("f6f1e4"), 20, 0, Basis(Vector3.RIGHT, PI * 0.5))
			for i in 12:
				var a := TAU * i / 12.0
				k.block(Vector3(sin(a) * 0.098, 0.17 + cos(a) * 0.098, 0.022), Vector3(0.006, 0.02, 0.004), Color("3a4152"), Basis(Vector3(0, 0, 1), -a))
			for h: Array in [[2.24, 0.055, 0.010], [1.78, 0.085, 0.007]]:
				var d := Vector3(sin(h[0]), cos(h[0]), 0.0) * float(h[1])
				k.beam(Vector3(0, 0.17, 0.026), Vector3(0, 0.17, 0.026) + d, h[2], Color("2b3142"), 0, 0.004)
			k.hoop(Vector3(0, 0.335, 0), 0.03, 0.008, Color("dfa855"), Basis(Vector3.RIGHT, PI * 0.5), 10, 4)
			k.cord(PackedVector3Array([Vector3(0, 0.36, 0), Vector3(0.10, 0.30, 0.06), Vector3(0.17, 0.12, 0.08), Vector3(0.20, 0.012, 0.05), Vector3(0.28, 0.012, 0.0)]), 0.008, Color("dfa855"), 4, 5)
		"lamp":
			k.lamp(Vector3(0, 0.40, 0), 0.95)
			k.block(Vector3(0, 0.02, 0), Vector3(0.20, 0.04, 0.20), F.IRON)
		"sledge":
			for s in [-0.15, 0.15]:
				k.limb(Vector3(s, 0.02, -0.34), Vector3(s, 0.02, 0.10), Vector3(s, 0.17, 0.42), 0.016, 0.014, 6, Color("a8493f"))
				for z in [-0.22, 0.12]:
					k.beam(Vector3(s, 0.02, z), Vector3(s, 0.13, z), 0.024, F.OAK, F.WOOD)
			for i in 4:
				k.block(Vector3(-0.135 + 0.09 * i, 0.145, -0.05), Vector3(0.08, 0.02, 0.60), Color("d9a25a").lightened(0.06 * (i % 2)), Basis(), F.WOOD)
			k.cord(PackedVector3Array([Vector3(-0.15, 0.17, 0.41), Vector3(-0.05, 0.06, 0.52), Vector3(0.05, 0.05, 0.53), Vector3(0.15, 0.17, 0.41)]), 0.008, F.ROPE_PALE, 0, 5)
		"bell":
			k.lathe(U_ * 0.02, PackedVector2Array([Vector2(0.155, 0.0), Vector2(0.150, 0.03), Vector2(0.112, 0.10), Vector2(0.096, 0.18), Vector2(0.060, 0.235), Vector2(0.0, 0.25)]), Color("e2a94e"), 18, 4)
			k.bead(U_ * 0.02, 0.035, 0.06, F.IRON, 4)
			k.hoop(U_ * 0.29, 0.035, 0.010, Color("e2a94e"), Basis(Vector3.RIGHT, PI * 0.5), 10, 4)
			k.block(U_ * 0.32 + Vector3(0, 0.02, 0), Vector3(0.34, 0.035, 0.07), Color("8f3b34"), Basis(Vector3(0, 0, 1), 0.08))
	return k.build()


# ---- what happens ----------------------------------------------------------------------------------------------------
func _home(i: int) -> bool:
	return int(state().get("home", 0)) & (1 << i) != 0


func _all_home() -> bool:
	return int(state().get("home", 0)) == (1 << FINDS.size()) - 1


func wake() -> void:
	finds.clear()
	_shelf.clear()
	_loose.clear()
	_swell = 0.0
	_calm = 26.0
	var b := F.basis(HUT_YAW)
	for i in FINDS.size():
		var rng := RandomNumberGenerator.new()
		rng.seed = 200 + i * 31
		var half: Vector3 = SIZE * rng.randf_range(0.94, 1.08)
		var planes: Array = Ice.cut(rng, 6)
		var node := Node3D.new()
		var skins: Array = []
		for n in 2:                                   # its far walls, and before what it holds its skin
			var body := Ice.new()
			body.block(Transform3D(), half, planes, 0.13 * i, 9.0, 0.0, 20, 12, 0.0, 0.0, n == 0)
			var skin := MeshInstance3D.new()
			skin.mesh = body.mesh()
			skin.material_override = core if n == 0 else window
			skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if n == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			skin.set_instance_shader_parameter("held", 0.0)
			skin.visibility_range_end = 420.0
			node.add_child(skin)
			skins.append(skin)
		var thing := MeshInstance3D.new()
		thing.mesh = _thing(FINDS[i].id)
		thing.material_override = paint()
		thing.scale = Vector3.ONE * 1.7
		thing.position = Vector3(0, 0.12, 0)
		thing.visibility_range_end = 160.0
		node.add_child(thing)
		near_root.add_child(node)
		var s := SphereShape3D.new()
		s.radius = 1.45
		finds.append({"id": FINDS[i].id, "at": FINDS[i].at, "v": Vector2.ZERO, "turn": rng.randf() * TAU, "node": node, "skins": skins, "thing": thing, "body": solid(s, Transform3D(Basis(), Vector3(0, -50, 0))), "state": "drift", "t": 0.0, "rolled": 0.0})
		var kept := MeshInstance3D.new()
		kept.mesh = thing.mesh
		kept.material_override = paint()
		kept.scale = Vector3.ONE * 0.92
		kept.visibility_range_end = 90.0
		near_root.add_child(kept)
		kept.global_transform = Transform3D(b.scaled(Vector3.ONE * 0.92), _place_on_shelf(i))
		_shelf.append(kept)
	for q: Array in LOOSE:
		var f := _front_at(q[0])
		var rng := RandomNumberGenerator.new()
		rng.seed = int(absf(q[0]))
		var t := Ice.new()
		var high: float = q[1]
		var half := Vector3(rng.randf_range(2.8, 4.0), high * 0.5, 3.0)
		t.hewn(Transform3D(Basis(), U_ * high * 0.5), half, _sides(rng, half, 6, -0.02, 0.03, Vector3(0.25, 1.0, 0.2)), rng.randf(), 1.0, 0.8, 0.4)
		var node := MeshInstance3D.new()
		node.mesh = t.mesh()
		node.material_override = ice
		node.extra_cull_margin = 12.0
		near_root.add_child(node)
		var out: Vector2 = f[1]
		var foot: Vector2 = f[0] + out * 7.6
		_loose.append({"node": node, "foot": Vector3(foot.x, -3.0, foot.y), "out": Vector3(out.x, 0, out.y), "high": high, "t": -1.0, "said": 0})
		node.position = _loose[-1].foot
		node.basis = Basis(U_, atan2(out.x, out.y))
	var desk := _hut_at() + b * Vector3(-0.35, 0, 3.7)
	hotspot(on_ground(desk.x, desk.z, 1.0), 2.2, "regions.calf_water.ledger", _read)
	_oven = hotspot(SLIP[0] + U_ * 0.8, 3.4, "regions.calf_water.stove", _stove, func() -> bool: return finds.any(func(f: Dictionary) -> bool: return f.state == "cradle"))
	_letter = hotspot(_place_on_shelf(4) + b * Vector3(0.4, 0.1, 0.5), 2.0, "regions.calf_water.answer", _answer, _answer_there)
	var on := func(e) -> void: _cast(e)
	G.on("spell:cast", on)
	_off = [["spell:cast", on]]
	guests("gulls", PackedVector2Array([Vector2(-60, -1448), Vector2(40, -1440), Vector2(-250, -1370)]), 6.0, 20.0)
	guests("gullsky", PackedVector2Array([Vector2(0, -1330), Vector2(-150, -1350)]), 6.0, 20.0)


func begin() -> void:
	if near_state != 2:
		return
	for i in finds.size():
		var f: Dictionary = finds[i]
		var got := _home(i)
		f.state = "home" if got else "drift"
		f.at = FINDS[i].at
		f.v = Vector2.ZERO
		f.node.visible = not got
		for skin: MeshInstance3D in f.skins:
			skin.scale = Vector3.ONE
		_shelf[i].visible = got
		_set_down(f, 0.0)


func sleep() -> void:
	for e in _off:
		G.off(e[0], e[1])
	_off.clear()
	_song.clear()
	finds.clear()
	_shelf.clear()
	_loose.clear()
	_oven = null
	_letter = null


func _day() -> int:
	var save = G.sys("save")
	return int(float(save.state.get("playTime", 0.0)) / 1440.0) if save and save.state is Dictionary else 0


## The ledger: the first time all of it, later what is still missing.
func _read() -> void:
	var st := state()
	var dialogue = G.sys("story").dialogue if G.sys("story") else null
	if dialogue == null:
		return
	var lines: Array = []
	var n := 0
	for i in FINDS.size():
		n += 1 if _home(i) else 0
	if not bool(st.get("read", false)):
		for i in 6:
			lines.append({"who": "ledger", "text": G.t("regions.calf_water.book_%d" % i)})
		lines.append({"who": "elaina", "text": G.t("regions.calf_water.book_her"), "expr": "think"})
		st["read"] = true
		_hint = 7.0
	elif n < FINDS.size():
		lines.append({"who": "ledger", "text": G.t("regions.calf_water.book_left", {"n": FINDS.size() - n})})
	else:
		lines.append({"who": "ledger", "text": G.t("regions.calf_water.book_last")})
		lines.append({"who": "elaina", "text": G.t("regions.calf_water.book_last_her"), "expr": "smile"})
	dialogue.play(lines, {"id": "calf_ledger", "skippable": true})


## The answer to the ice cutter's letter lies on the shelf a day after the post has gone on.
func _answer_there() -> bool:
	var st := state()
	return _home(0) and _day() > int(st.get("posted", 1 << 30)) and not bool(st.get("answered", false))


func _answer() -> void:
	var dialogue = G.sys("story").dialogue if G.sys("story") else null
	if dialogue == null or not _answer_there():
		return
	state()["answered"] = true
	var lines: Array = []
	for i in 3:
		lines.append({"who": "letter", "text": G.t("regions.calf_water.answer_%d" % i)})
	lines.append({"who": "elaina", "text": G.t("regions.calf_water.answer_her"), "expr": "smile"})
	dialogue.play(lines, {"id": "calf_answer", "skippable": true})


func _cast(e) -> void:
	var gust := Shore.cast_of(e, "wind")
	if not gust.is_empty():
		for f: Dictionary in finds:
			if f.state != "drift":
				continue
			var d: Vector2 = f.at - Vector2(gust.from.x, gust.from.z)
			var far_ := d.length()
			if far_ > (46.0 if gust.big else 30.0) or d.normalized().dot(gust.to) < 0.78:
				continue
			f.v += (gust.to as Vector2) * (9.5 if gust.big else 6.0) * (1.0 - 0.5 * far_ / 46.0)
			var ws = G.sys("water")
			if ws:
				ws.spray(Vector3(f.at.x, 0.2, f.at.y), 0.7, Vector3(gust.to.x, 0.5, gust.to.y) * 3.0)
	var fire := Shore.cast_of(e, "fire")
	if not fire.is_empty():
		for f: Dictionary in finds:
			var d := Vector2(f.node.position.x - fire.from.x, f.node.position.z - fire.from.z)
			if d.length() > 26.0 or (d.length() > 2.5 and d.normalized().dot(fire.to) < 0.72):
				continue
			if f.state == "cradle":
				_thaw(f)
			elif f.state == "drift" and _hint <= 0.0:
				_hint = 9.0
				say("not_here")                     # out there it would only go to the bottom
				break


func _stove() -> void:
	for f: Dictionary in finds:
		if f.state == "cradle":
			_thaw(f)
			return


func _thaw(f: Dictionary) -> void:
	f.state = "thaw"
	f.t = 0.0
	var at: Vector3 = f.node.position
	sound("steam", at, 0.55, 0.9)
	var fx = G.sys("fx")
	if fx:
		fx.burst("steam", at + U_ * 0.8, {"scale": 1.6, "count": 26})


## A find on the water, on the slip or in the cradle: its place from its state.
func _set_down(f: Dictionary, dt: float) -> void:
	var node: Node3D = f.node
	var t := _t
	match f.state:
		"drift":
			f.turn += dt * (0.05 + 0.05 * f.v.length())
			var bob := 0.07 * sin(t * 0.9 + f.at.x) + 0.05 * sin(t * 1.43 + f.at.y)
			f.rolled = lerpf(f.rolled, clampf(f.v.length() * 0.045, 0.0, 0.3), 1.0 - exp(-2.0 * dt))
			var way: Vector2 = f.v.normalized() if f.v.length_squared() > 0.01 else Vector2.RIGHT
			var lean := Basis(Vector3(way.y, 0, -way.x), f.rolled)
			node.transform = Transform3D(lean * Basis(U_, f.turn), Vector3(f.at.x, 0.36 + bob, f.at.y))
			if f.body:
				f.body.position = node.position
		"haul", "cradle", "thaw":
			var u := 1.0 if f.state != "haul" else smoothstep(0.0, 1.0, clampf(f.t / 3.6, 0.0, 1.0))
			var a: Vector3 = SLIP[1]
			var e: Vector3 = SLIP[0]
			e.y = ground(e.x, e.z) + 0.22
			var p := a.lerp(e, u) + U_ * 1.18
			var from := Vector3(f.at.x, 0.36, f.at.y)
			p = from.lerp(p, smoothstep(0.0, 0.25, u))
			node.transform = Transform3D(Basis(U_, f.turn), p)
			if f.body:
				f.body.position = p


func tick(dt: float, her: Vector3) -> void:
	_t += dt
	_hint = maxf(0.0, _hint - dt)
	var read := bool(state().get("read", false))
	for i in finds.size():
		var f: Dictionary = finds[i]
		match f.state:
			"drift":
				_drift(f, dt, her)
			"haul":
				f.t += dt
				if f.t >= 3.6:
					f.state = "cradle"
					f.t = 0.0
					sound("hit_wood", f.node.position, 0.6, 0.7)
					say("cradle")
			"thaw":
				f.t += dt
				var k := clampf(f.t / 2.4, 0.0, 1.0)
				for skin: MeshInstance3D in f.skins:
					skin.scale = Vector3.ONE * lerpf(1.0, 0.12, k * k)
					skin.set_instance_shader_parameter("held", 0.7 * (1.0 - k) + 0.3)
				if k >= 1.0:
					_bring_home(i)
		if f.state != "home":
			_set_down(f, dt)
			if f.state == "drift":
				# once she has read the ledger she knows what to look for: they gleam, more at dusk
				var show: float = (0.42 + 0.22 * sin(_t * 1.7 + i)) if read else 0.10
				for skin: MeshInstance3D in f.skins:
					skin.set_instance_shader_parameter("held", show)
	_calving(dt, her)
	for i in range(_song.size() - 1, -1, -1):
		_song[i][0] -= dt
		if _song[i][0] <= 0.0:
			sound("crystal_chime", _song[i][2], 0.55, _song[i][1])
			_song.remove_at(i)
	if not bool(state().get("arch", false)) and her.distance_squared_to(arch_line()[7]) < 90.0:
		state()["arch"] = true
		say("arch", {}, 5.5)


func _drift(f: Dictionary, dt: float, her: Vector3) -> void:
	var at: Vector2 = f.at
	var v: Vector2 = f.v
	# the current goes round the lagoon, very slowly
	var c := at - CURRENT
	var flow := Vector2(-c.y, c.x).normalized() * 0.22 * smoothstep(8.0, 60.0, c.length())
	v = flow + (v - flow) * exp(-0.30 * dt)
	# her broom's bow, her hands
	var d := at - Vector2(her.x, her.z)
	var P = G.sys("player")
	if her.y < 3.2 and d.length() < 3.0 and P:
		var n := d.normalized()
		var push := Vector2(P.vel.x, P.vel.z).dot(n)
		if push > v.dot(n):
			v += n * (minf(push * 1.05, 11.0) - v.dot(n))
	# shores, bergs, the rink's edge
	var next := at + v * dt
	for q: Array in BERGS:
		var r := next - Vector2(q[0], q[1])
		var room := float(q[2]) * 0.86 + 1.5
		if r.length_squared() < room * room:
			var out := r.normalized()
			next = Vector2(q[0], q[1]) + out * room
			if v.dot(out) < 0.0:
				v -= out * v.dot(out) * 1.4
	if next.x > 126.0:
		next.x = 126.0
		v.x = -absf(v.x) * 0.4
	if ground(next.x, next.y) > -DRY:                 # too shallow: it slides along the shore, and back where it is deep
		var m := normal_at(next.x, next.y, 3.0)
		var out := Vector2(m.x, m.z).normalized()
		if v.dot(out) < 0.0:
			v -= out * v.dot(out) * 1.35
		next = at + (v - out * minf(0.0, v.dot(out))) * dt
		if ground(next.x, next.y) > minf(-DRY, ground(at.x, at.y)):
			next = at + out * minf(1.5 * dt, 0.5) if ground(at.x, at.y) > -DRY else at
	for o: Dictionary in finds:                       # two of them knock together
		if o == f or o.state != "drift":
			continue
		var r: Vector2 = next - o.at
		if r.length_squared() < 9.6 and r.length_squared() > 0.001:
			var out := r.normalized()
			var hit: float = (v - o.v).dot(out)
			if hit < 0.0:
				v -= out * hit * 0.9
				o.v += out * hit * 0.9
				sound("glass", Vector3(next.x, 0.5, next.y), 0.3, 0.6)
	f.at = next
	f.v = v
	var ws = G.sys("water")
	if ws and v.length() > 1.2:
		f.t -= dt * v.length()
		if f.t <= 0.0:
			f.t = 2.2
			ws.ripple(next.x + v.x * 0.2, next.y + v.y * 0.2, 0.6)
	# within reach of the hook, and the cradle is free
	if next.distance_to(Vector2(SLIP[1].x, SLIP[1].z)) < REACH and not finds.any(func(o: Dictionary) -> bool: return o.state in ["haul", "cradle", "thaw"]):
		f.state = "haul"
		f.t = 0.0
		f.v = Vector2.ZERO
		sound("door_creak", SLIP[0], 0.6, 0.6)
		sound("splash", Vector3(next.x, 0.2, next.y), 0.5, 0.9)
		if not bool(state().get("read", false)):
			say("winch_unread", {}, 6.0)


func _bring_home(i: int) -> void:
	var f: Dictionary = finds[i]
	f.state = "home"
	f.node.visible = false
	if f.body:
		f.body.position = Vector3(0, -50, 0)
	_shelf[i].visible = true
	var st := state()
	st["home"] = int(st.get("home", 0)) | (1 << i)
	if f.id == "bag":
		st["posted"] = _day()
	var fx = G.sys("fx")
	if fx:
		fx.burst("pickup", _place_on_shelf(i) + U_ * 0.2, {"scale": 1.2})
		fx.burst("splash", f.node.position - U_ * 0.8, {"scale": 0.7})
	sound("chime", _place_on_shelf(i), 0.6)
	say("got_" + str(f.id), {}, 6.5)
	if _all_home():
		_sing()
		done()


## The tune the holed stones know, from the ice.
func _sing() -> void:
	var at := 3.2
	for line: Array in StoneSong.LINES:
		for note: Array in line:
			for o in 2:
				var a := deg_to_rad(-150.0 + 30.0 * ((_song.size() * 7) % 4))
				_song.append([at + 0.05 * o, pow(2.0, (float(note[0]) + 12.0 * o - 5.0) / 12.0), Vector3(MIDDLE.x + cos(a) * 120.0, 20.0, MIDDLE.y + sin(a) * 120.0)])
			at += float(note[1]) * StoneSong.BEAT
	say("all_home", {}, 8.0)


# ---- a tower falls ---------------------------------------------------------------------------------------------------
func _calving(dt: float, her: Vector3) -> void:
	_swell = maxf(0.0, _swell - dt * 0.085)
	var heave := _swell * _swell
	floating.set_shader_parameter("bob", 0.06 + 0.30 * heave)
	small.set_shader_parameter("bob", 0.05 + 0.34 * heave)
	_calm -= dt
	var busy := false
	for l: Dictionary in _loose:
		if l.t >= 0.0:
			_fall_on(l, dt)
			busy = busy or l.t < 9.0
	if _calm > 0.0 or busy:
		return
	_calm = 14.0
	var d := Vector2(her.x, her.z).distance_to(Vector2(0.0, -1290.0))
	if d > 330.0:
		return
	var cam = G.sys("camera")
	for l: Dictionary in _loose:
		if l.t >= 0.0:
			continue
		var to: Vector3 = l.foot - her
		to.y = 0.0
		# only where she is looking, and never onto her
		if to.length() < 30.0 or (cam and to.normalized().dot(Vector3(sin(cam.yaw + PI), 0, cos(cam.yaw + PI))) < 0.62):
			continue
		l.t = 0.0
		l.said = 0
		_calm = 52.0
		return


func _fall_on(l: Dictionary, dt: float) -> void:
	l.t += dt
	var node: Node3D = l.node
	var t: float = l.t
	var foot: Vector3 = l.foot
	var out: Vector3 = l.out
	var yaw := atan2(out.x, out.z)
	var fx = G.sys("fx")
	var ws = G.sys("water")
	if l.said == 0:
		l.said = 1
		sound("ice_shatter", foot + U_ * 20.0, 0.75, 0.5)
		sound("rock_fall", foot + U_ * 12.0, 0.6, 0.7, 0.5)
		if fx:
			fx.burst("shatter_ice", foot + U_ * (l.high * 0.85) + out * 3.0, {"scale": 2.6, "count": 26})
	if t < 1.5:
		node.basis = Basis(U_, yaw) * Basis(Vector3(0, 0, 1), 0.006 * sin(t * 37.0)) * Basis(Vector3.RIGHT, 0.02 * t)
		return
	var s := t - 1.5
	var lean := minf(0.03 + 0.17 * s * s, 1.48)                    # it tips out over its foot
	var sink := 0.0
	if lean >= 1.0 and l.said == 1:
		l.said = 2
		_swell = 1.0
		sound("splash_big", foot + out * 16.0, 0.95, 0.55)
		sound("rock_fall", foot + out * 16.0, 0.8, 0.5)
		for i in 5:
			var p: Vector3 = foot + out * (6.0 + i * 6.0)
			p.y = 0.2
			if ws:
				ws.spray(p, 1.5, out * 5.0 + U_ * 9.0)
			if fx:
				fx.burst("splash", p, {"scale": 5.0 + i, "count": 34})
				fx.ring(p, {"radius": 12.0 + 5.0 * i, "color": 0xdff4ff, "dur": 1.6, "delay": 0.12 * i, "width": 1.2, "intensity": 0.5})
		var P = G.sys("player")
		if fx and P:
			fx.shake(clampf(1.0 - P.pos.distance_to(foot) / 260.0, 0.0, 1.0) * 0.5, 0.9)
	if l.said == 2:
		var q := s - 2.4
		# it goes under, comes up again and rocks itself quiet; then it is one more berg and melts
		sink = -2.6 * exp(-0.7 * q) * cos(q * 1.9) + 2.4 + minf(q * 0.03, 1.8)
		lean = 1.48 + 0.16 * exp(-0.5 * q) * sin(q * 1.7)
	var drift := out * clampf(s - 3.0, 0.0, 40.0) * 0.35
	node.transform = Transform3D(Basis(U_, yaw) * Basis(Vector3.RIGHT, lean), foot + drift + U_ * sink)
	if t > 34.0:                                                   # what is left of it slips under
		node.position.y -= (t - 34.0) * 0.35
	if t > 52.0:
		node.visible = false


# ---- always ----------------------------------------------------------------------------------------------------------
func drift(dt: float) -> void:
	var sky = G.sys("sky")
	if sky == null:
		return
	# one night in three has northern lights; every clear one, once the lost things are home
	var due := _all_home() or _day() % 3 == 1
	_show = move_toward(_show, 1.0 if due else 0.0, dt * 0.12)
	lights.set_shader_parameter("show", _show)
	var night: float = sky.weather.get("night", 0.0)
	var glow := 0.55 * _show * night
	floating.set_shader_parameter("inner", 0.24 + glow)
	small.set_shader_parameter("inner", 0.20 + glow)
	glass.set_shader_parameter("inner", 0.30 + glow)
