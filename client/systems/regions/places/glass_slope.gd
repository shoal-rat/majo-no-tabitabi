extends "res://systems/regions/place.gd"
## 琉璃浪, the Glass Wave on the Cinder Crown's western flank (docs/systems/regions.md): lava that ran so thin and cooled so
## fast that it froze to glass in the middle of breaking. It comes down the slope as a stream, shoots over a ledge and
## curls: a shoulder that is only rising at its high end, a tube one can fly through, and at the low end a lip that has
## come down in strands. The froth on its crest is pumice. Its face runs in flutes, each flute has a note and rings as she
## passes. A gust plays it from end to end, fire wakes the heat it still remembers.
## Learnt from the obsidian streams of Lipari and Landmannalaugar, from volcanoes' glass hair and tears, and from the tube
## of a breaking wave.

const F := Forms
const Shore := preload("res://systems/regions/shore.gd")
const U_ := Vector3.UP
const X0 := -1925.0                            # the tube's low end, where the lip has come down
const X1 := -1857.0                            # and its high one, the shoulder
const BLADES := 36                             # flutes
const ROOT := -1046.0                          # z where it leaves the slope
const LEDGE := -1062.0                         # z where the stream leaves the ground
const TOP := -1098.0                           # and where it comes out of it
const SCALE := [0, 2, 3, 5, 7, 8, 10, 12, 14, 15, 17, 19]      # the notes from the low end up, semitones
const COOLS := 24.0                            # s

var glass: ShaderMaterial
var _blade: Array = []                         # each flute: the middle of the hollow under it, its radius
var _at := -1                                  # the flute she is under, -1 outside
var _rung := 0
var _run := -1.0                               # m along the tube a gust has come, -1 none
var _way := 1.0
var _warm := 0.0
var _tick_t := 0.0
var _last := -1


func make_materials() -> void:
	glass = ShaderMaterial.new()
	glass.shader = load("res://render/wave_glass.gdshader")
	glass.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))


## Bodies of glass. UV: x flute and place in it, y along the flow (1 = the lip). UV2.x: how thick (m). Colour: r a tone of
## its own, g how much of it is froth.
class Glass:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var tri := PackedInt32Array()
	var faces := PackedVector3Array()              # what is solid
	var rng := RandomNumberGenerator.new()

	func at(v: Vector3, nn: Vector3, u: Vector2, thick: float, tone := 0.5, froth := 0.0) -> int:
		p.append(v)
		n.append(nn)
		uv.append(u)
		uv2.append(Vector2(thick, 0))
		col.append(Color(tone, froth, 0))
		return p.size() - 1

	## A smooth sheet of nx by ny points (row by row) that shows its face to `front`; info: [uv, thickness, froth] each.
	## Every step.x-th column and step.y-th row of it is solid.
	func sheet(pts: PackedVector3Array, info: Array, nx: int, front: Vector3, step := Vector2i.ZERO) -> void:
		var ny := pts.size() / nx
		var o := p.size()
		var m := (ny / 2) * nx + nx / 2
		var turned := (pts[m + 1] - pts[m]).cross(pts[m + nx] - pts[m]).dot(front - pts[m]) < 0.0
		var sum := PackedVector3Array()
		sum.resize(pts.size())
		for j in ny - 1:
			for i in nx - 1:
				var a := j * nx + i
				var nn := (pts[a + 1] - pts[a]).cross(pts[a + nx] - pts[a]) + (pts[a + nx] - pts[a + nx + 1]).cross(pts[a + 1] - pts[a + nx + 1])
				if turned:
					nn = -nn
				for k: int in [a, a + 1, a + nx, a + nx + 1]:
					sum[k] += nn
				if turned:
					tri.append_array(PackedInt32Array([o + a, o + a + 1, o + a + nx + 1, o + a, o + a + nx + 1, o + a + nx]))
				else:
					tri.append_array(PackedInt32Array([o + a, o + a + nx + 1, o + a + 1, o + a, o + a + nx, o + a + nx + 1]))
		for k in pts.size():
			at(pts[k], sum[k].normalized() if sum[k].length_squared() > 1e-9 else U_, info[k][0], info[k][1], float(k % 7) / 7.0, info[k][2])
		if step != Vector2i.ZERO:
			for j in range(0, ny - 1, step.y):
				for i in range(0, nx - 1, step.x):
					var a := pts[j * nx + i]
					var b := pts[j * nx + mini(i + step.x, nx - 1)]
					var c := pts[mini(j + step.y, ny - 1) * nx + mini(i + step.x, nx - 1)]
					var d := pts[mini(j + step.y, ny - 1) * nx + i]
					faces.append_array(PackedVector3Array([a, b, c, a, c, d]))

	## A round body along a line, r metres thick at each point: a strand, a claw, a drop.
	func body(line: PackedVector3Array, r: PackedFloat32Array, sides := 7, froth := 0.0, v0 := 0.6, v1 := 1.0) -> void:
		var o := p.size()
		var last := line.size() - 1
		var x := (line[1] - line[0]).cross(Vector3(0.31, 0.2, 0.93)).normalized()
		var tone := rng.randf()
		for j in line.size():
			var t := (line[mini(j + 1, last)] - line[maxi(j - 1, 0)]).normalized()
			x = x.slide(t).normalized()
			var z := x.cross(t)
			var grow: float = (r[mini(j + 1, last)] - r[maxi(j - 1, 0)]) / maxf(0.01, line[mini(j + 1, last)].distance_to(line[maxi(j - 1, 0)]))
			for i in sides + 1:
				var a := TAU * i / sides
				var d := x * cos(a) + z * sin(a)
				at(line[j] + d * r[j], (d - t * grow).normalized(), Vector2(float(i) / sides, lerpf(v0, v1, float(j) / last)), maxf(0.02, r[j] * 1.6), tone, froth)
		for j in last:
			for i in sides:
				var a := o + j * (sides + 1) + i
				var b := a + sides + 1
				tri.append_array(PackedInt32Array([a, b, b + 1, a, b + 1, a + 1]))

	func drop(c: Vector3, r: float, down := Vector3.DOWN, froth := 0.0) -> void:
		var line := PackedVector3Array()
		var w := PackedFloat32Array()
		for j in 6:
			var u := j / 5.0
			line.append(c + down * r * (-1.35 + 2.4 * u))
			w.append(r * maxf(0.03, sin(PI * pow(u, 1.45 if froth < 0.5 else 1.0))))
		body(line, w, 7, froth)

	## A splinter standing in the ground, leaning along d: five or six flat sides, cut off aslant.
	func shard(foot: Vector3, d: Vector3, long: float, wide: float) -> void:
		var sides := 5 + rng.randi() % 2
		var x := d.cross(Vector3(0.3, 0.1, 1.0)).normalized()
		var z := x.cross(d)
		var low: Array = []
		var top: Array = []
		var cut := x.rotated(d, rng.randf() * TAU) * rng.randf_range(0.6, 1.1)
		for i in sides:
			var a := TAU * (i + rng.randf_range(-0.22, 0.22)) / sides
			var r := wide * rng.randf_range(0.7, 1.15)
			var o := x * cos(a) * r + z * sin(a) * r * 0.62
			low.append(foot + o - d * 0.4)
			top.append(foot + o * rng.randf_range(0.12, 0.40) + d * (long + 2.2 * o.dot(cut)))
		var tone := rng.randf()
		for i in sides + 1:                                      # the sides, then the cut
			var c: Array = [low[i], low[(i + 1) % sides], top[(i + 1) % sides], top[i]] if i < sides else top
			var mid := Vector3.ZERO
			for q: Vector3 in c:
				mid += q / c.size()
			var nn: Vector3 = (c[1] - c[0]).cross(c[2] - c[0]).normalized()
			var out: Vector3 = mid - foot - d * d.dot(mid - foot) if i < sides else d
			var turned := nn.dot(out) < 0.0
			var o := p.size()
			for q in c.size():
				at(c[q], -nn if turned else nn, Vector2([0.0, 1.0, 1.0, 0.0][q] if i < sides else 0.5, (0.2 if q < 2 else 0.9) if i < sides else 1.0), wide * 0.9, tone)
			for q in range(1, c.size() - 1):
				tri.append_array(PackedInt32Array([o, o + q, o + q + 1] if turned else [o, o + q + 1, o + q]))
				if i < sides:
					faces.append_array(PackedVector3Array([c[0], c[q], c[q + 1]]))

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = p
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_INDEX] = tri
		return a


## The tube at u (0 its low end .. 1 the shoulder): [its middle, its radius, how far round the lip has come (radians)].
func _tube(u: float) -> Array:
	var x := lerpf(X0, X1, u)
	var r := 5.4 + 6.2 * smoothstep(0.0, 0.34, u) * (1.0 - 0.94 * smoothstep(0.42, 1.0, u))
	var e := lerpf(228.0, 207.0, smoothstep(0.0, 0.25, u)) - 112.0 * smoothstep(0.34, 1.0, u)
	return [Vector3(x, ground(x, ROOT) + 1.2 + r * 0.30, ROOT + r * 0.86), r, deg_to_rad(e)]


func hollow(i: int) -> Array:
	return _tube((i + 0.5) / BLADES).slice(0, 2)


func far() -> void:
	_blade.clear()
	for i in BLADES:
		_blade.append(hollow(i))
	var s := Glass.new()
	s.rng.seed = 1883
	var tips := _wave(s)
	_spray(s, tips)
	surface("wave", s.arrays(), {"finish": glass, "to": 1500.0})
	solid_faces(s.faces)


const FIRST := deg_to_rad(-52.0)               # where the tube's face comes out of the slope
const CREST := deg_to_rad(64.0)                # where the stream has become the wave's back

## The stream, the wave's back, its lip and its fluted face. Returns the points of the lip: [where, which way it hangs, u].
func _wave(s: Glass) -> Array:
	var cut := [0.0, 0.08, 0.27, 0.5, 0.73, 0.92] if not low else [0.0, 0.25, 0.5, 0.75]      # places across a flute
	var nx := BLADES * cut.size() + 1
	var stream := 18 if not low else 9
	var leap := 8 if not low else 5
	var back := 13 if not low else 8
	var face := 22 if not low else 12
	var long := PackedFloat32Array()                         # how far each edge between two flutes is drawn out at the lip
	for i in BLADES + 1:
		long.append(deg_to_rad(s.rng.randf_range(3.0, 11.0) + (12.0 if i % 3 == 1 else 0.0) * s.rng.randf()))
	var over := PackedVector3Array()                         # the outer side, row by row from the top of the slope to the lip
	var over_i := []
	var under_ := PackedVector3Array()                       # the inner, from the foot to the lip
	var under_i := []
	over.resize(nx * (stream + leap + back))
	over_i.resize(over.size())
	under_.resize(nx * face)
	under_i.resize(under_.size())
	var tips := []
	for i in nx:
		var fl := i / cut.size()
		var f: float = cut[i % cut.size()]
		var u := (fl + f) / BLADES
		var side := pow(absf(u * 2.0 - 1.0), 7.0)              # 1 at the two ends
		var t := _tube(u)
		var c: Vector3 = t[0]
		var r: float = t[1]
		var edge := pow(absf(f * 2.0 - 1.0), 2.4)              # 1 on the edge between two flutes
		var claw := pow(absf(f * 2.0 - 1.0), 7.0) * long[fl if f < 0.5 else mini(fl + 1, BLADES)]
		var e: float = t[2] + claw
		var curl := smoothstep(deg_to_rad(140.0), deg_to_rad(205.0), e)
		var lip := lerpf(0.05, 0.55, smoothstep(0.72, 1.0, u))
		var wob := 0.35 * sin(u * 23.0) + 0.22 * sin(u * 61.0 + 1.0)
		var x := c.x
		for j in face:
			var v := j / float(face - 1)
			var a := lerpf(FIRST, e, v)
			var rad := (r + wob * v) * (1.10 - 0.25 * curl * pow(v, 1.5)) - 0.40 * edge * (r / 11.0) * smoothstep(0.0, 0.2, v) * (1.0 - 0.75 * v)
			var k := j * nx + i
			under_[k] = Vector3(x, c.y + sin(a) * rad, c.z - cos(a) * rad)
			under_i[k] = [Vector2(fl + f, v), (lerpf(2.6, lip, pow(v, 0.62)) + 0.5 * edge * (1.0 - v)) * (1.0 - side), 0.75 * smoothstep(0.93, 1.0, v) * edge]
		# behind it: over the slope, off the ledge, up into the crest
		var spread: float = -1880.0 + (u * 2.0 - 1.0) * 9.0
		for j in stream:
			var v := j / float(stream - 1)
			var px := lerpf(spread, x, pow(smoothstep(0.0, 1.0, v), 0.8))
			var pz := lerpf(TOP, LEDGE, v) + 1.6 * sin(u * 11.0) * (1.0 - v) * v
			var fold := v * 27.0 + 3.5 * pow(u * 2.0 - 1.0, 2.0) + 0.8 * sin(u * 17.0)
			var k := j * nx + i
			over[k] = Vector3(px, ground(px, pz) + lerpf(0.75 + 0.55 * absf(sin(fold)) * smoothstep(0.0, 0.1, v) + 0.18 * (1.0 - edge), -0.7, maxf(side, 1.0 - smoothstep(0.0, 0.06, v))), pz)
			over_i[k] = [Vector2(fl + f, v * 0.4), 1.6, 0.0]
		var from := over[(stream - 1) * nx + i]
		var run := from - over[(stream - 2) * nx + i]
		run = run.normalized() * 13.0
		var top := (r + wob * 0.6) * 1.05 + 1.5 * (1.0 - side)
		var to := Vector3(x, c.y + sin(CREST) * top, c.z - cos(CREST) * top)
		var up := Vector3(0, cos(CREST), sin(CREST)) * 13.0
		for j in leap:
			var v := (j + 1.0) / (leap + 1.0)
			var q := from * (2.0 * v * v * v - 3.0 * v * v + 1.0) + run * (v * v * v - 2.0 * v * v + v) + to * (3.0 * v * v - 2.0 * v * v * v) + up * (v * v * v - v * v)
			q.y = maxf(q.y, ground(q.x, q.z) + 0.25) + 0.14 * (1.0 - edge)
			var k := (stream + j) * nx + i
			over[k] = q
			over_i[k] = [Vector2(fl + f, 0.4 + 0.2 * v), 1.6, 0.35 * smoothstep(0.55, 1.0, v) * smoothstep(0.3, 0.8, sin(u * 97.0) * 0.5 + 0.5)]
		for j in back:
			var v := j / float(back - 1)
			var a := lerpf(CREST, e, v)
			var on := (a - FIRST) / (e - FIRST)
			var rad := (r + wob * on) * (1.10 - 0.25 * curl * pow(on, 1.5)) + lerpf(1.5, 0.0 if j == back - 1 else lip, pow(v, 0.6)) * (1.0 - side) + 0.12 * (1.0 - edge) * (1.0 - v)
			if j == back - 1:
				rad = Vector2(under_[(face - 1) * nx + i].y - c.y, under_[(face - 1) * nx + i].z - c.z).length()
			var k := (stream + leap + j) * nx + i
			over[k] = Vector3(x, c.y + sin(a) * rad, c.z - cos(a) * rad)
			over_i[k] = [Vector2(fl + f, 0.6 + 0.4 * v), (lerpf(1.7, lip, pow(v, 0.6)) + 0.3 * edge * (1.0 - v)) * (1.0 - side) + 0.05, clampf(0.45 * smoothstep(0.1, 0.5, v) * smoothstep(0.35, 0.9, sin(u * 97.0) * 0.5 + 0.5) + smoothstep(0.80, 1.0, v) * (0.35 + 0.6 * edge), 0.0, 1.0)]
		if i % cut.size() == 0:
			var a := e
			tips.append([under_[(face - 1) * nx + i], Vector3(0, cos(a), sin(a)), u])
	var mid: Vector3 = _tube(0.5)[0]
	s.sheet(over, over_i, nx, mid + Vector3(0, 200, -60), Vector2i(cut.size(), 2))
	s.sheet(under_, under_i, nx, mid, Vector2i(cut.size(), 3))
	for end in 2:                                            # the two sides, between the face's foot and the leap
		var i := 0 if end == 0 else nx - 1
		var pts := PackedVector3Array()
		var info := []
		for j in leap + 2:
			var v := j / (leap + 1.0)
			var q := (stream - 1 + j) * nx + i
			pts.append(over[q])
			var a := lerpf(FIRST, CREST, v)
			var n_ := clampi(roundi((a - FIRST) / (float(_tube(float(end))[2]) - FIRST) * (face - 1)), 0, face - 1)
			pts.append(under_[n_ * nx + i])
			for q2 in 2:
				info.append([Vector2(0.5, 0.4 + 0.2 * v), 1.4, 0.0])
		s.sheet(pts, info, 2, pts[leap] + Vector3(-60.0 if end == 0 else 60.0, 0, 0))
	return tips


## What flew off it: strands from the lip down to the ground at the low end, tears on threads, froth along the crest,
## crowns where it struck, splinters round about.
func _spray(s: Glass, tips: Array) -> void:
	var many := 1.0 if not low else 0.5
	for q in tips.size():
		var from: Vector3 = tips[q][0]
		var d: Vector3 = tips[q][1]
		var u: float = tips[q][2]
		if u < 0.24 and q % 2 == 0:                            # the lip has come down here
			var foot := on_ground(from.x + s.rng.randf_range(-0.8, 0.8), from.z + s.rng.randf_range(0.4, 1.6), -0.3)
			var line := PackedVector3Array()
			var w := PackedFloat32Array()
			for j in 9:
				var v := j / 8.0
				line.append(from.lerp(foot, v) + Vector3(0, 0, sin(PI * v) * 0.9) + Vector3(sin(v * 9.0 + q) * 0.10, 0, 0))
				w.append(lerpf(0.10, 0.34, v * v) + 0.05 * sin(v * 21.0 + q))
			s.body(line, w, 8, 0.0, 0.75, 0.95)
			_crown(s, foot + U_ * 0.3, s.rng.randf_range(1.3, 2.6))
		elif q % 2 == 0 or s.rng.randf() < 0.4:
			var line := PackedVector3Array([from - d * 0.1])
			var w := PackedFloat32Array([0.055])
			var far_ := s.rng.randf_range(0.7, 2.6)
			for j in range(1, 6):
				var v := j / 5.0
				line.append(from + d * far_ * v * 0.75 + Vector3(0, -far_ * v * v * 0.8, far_ * 0.25 * v))
				w.append(lerpf(0.05, 0.014, v))
			s.body(line, w, 5)
			s.drop(line[5] + Vector3(0, -0.12, 0), s.rng.randf_range(0.10, 0.24))
	for q in int(280 * many):                                # froth: bubbles thick at the lip, some of them back over the crest, half glass and half foam
		var u := s.rng.randf_range(0.02, 0.93)
		var t := _tube(u)
		var c: Vector3 = t[0]
		var behind := absf(s.rng.randfn(0.0, 0.22))
		var a: float = t[2] - behind + 0.05
		var rad: float = float(t[1]) * (0.88 + 0.10 * minf(1.0, behind * 2.0)) + s.rng.randf_range(-0.05, 0.16)
		var r := lerpf(0.045, 0.24, pow(s.rng.randf(), 2.2)) * (1.0 - 0.5 * minf(1.0, behind))
		s.drop(Vector3(c.x, c.y + sin(a) * rad, c.z - cos(a) * rad), r, Vector3(0, -1, 0), s.rng.randf_range(0.12, 0.85))
	for q in int(12 * many):                                 # splinters, a handful from one root: some fell into the ground when it burst
		var end := q % 2 == 0
		var x := (X0 if end else X1) + s.rng.randfn(0.0, 4.0) + (-4.0 if end else 5.0)
		var z := ROOT + s.rng.randf_range(-6.0, 18.0)
		var steep := Vector2(ground(x + 0.8, z) - ground(x - 0.8, z), ground(x, z + 0.8) - ground(x, z - 0.8)).length() / 1.6
		var tall := s.rng.randf_range(0.7, 2.4)
		for i in 3 + s.rng.randi() % 3:
			var a := s.rng.randf() * TAU
			var far_ := (0.10 + 0.34 * s.rng.randf()) * minf(1.0, tall) if i else 0.0
			var long := tall * (1.0 if i == 0 else s.rng.randf_range(0.25, 0.72))
			var lean := Vector3(cos(a) * (0.12 + far_), 1.0, sin(a) * (0.12 + far_) + 0.22).normalized()
			if steep < 0.9:                                      # (on the cliff they would hang in the air)
				s.shard(on_ground(x + cos(a) * far_, z + sin(a) * far_, -0.12 * long), lean, long, long * s.rng.randf_range(0.075, 0.13) + 0.03)


## A splash that stood still: a ring of claws bending outwards, a tear off the tip of each.
func _crown(s: Glass, foot: Vector3, size: float) -> void:
	var n := 9 + s.rng.randi() % 4
	for i in n:
		var a := TAU * (i + s.rng.randf_range(-0.2, 0.2)) / n
		var out := Vector3(cos(a), 0, sin(a))
		var tall := size * s.rng.randf_range(0.7, 1.15)
		var line := PackedVector3Array()
		var w := PackedFloat32Array()
		for j in 6:
			var v := j / 5.0
			line.append(foot + out * size * (0.24 + 0.50 * v * v) + U_ * (tall * sin(v * 1.75) * 0.62 - 0.35))
			w.append(size * lerpf(0.16, 0.012, pow(v, 0.8)))
		s.body(line, w, 6, 0.0, 0.7, 1.0)
		if i % 2 == 0:
			s.drop(line[5] + (out * 0.5 + U_ * 0.6) * size * 0.22, size * s.rng.randf_range(0.035, 0.07))


## Glass hair: threads as fine as silk that the wind drew off the lip.
func near() -> void:
	var k := part("hair", {"to": 90.0, "shadow": false})
	var rng := RandomNumberGenerator.new()
	rng.seed = 59
	for q in 70 if not low else 24:
		var u := rng.randf_range(0.05, 0.85)
		var t := _tube(u)
		var c: Vector3 = t[0]
		var from := Vector3(c.x, c.y + sin(t[2]) * float(t[1]) * 0.86, c.z - cos(t[2]) * float(t[1]) * 0.86)
		var line := PackedVector3Array()
		var long := rng.randf_range(0.8, 3.0)
		for j in 7:
			var v := j / 6.0
			line.append(from + Vector3(-long * 0.35 * v * v, -long * v * (1.0 - 0.25 * v), long * 0.42 * v) + Vector3(sin(v * 6.0 + q), 0, cos(v * 5.0 + q)) * 0.05 * long * v)
		k.cord(line, 0.008, Color(0.62, 0.42, 0.13).lightened(rng.randf() * 0.2), F.BASE_, 3)


# ---- in her presence -------------------------------------------------------------------------------------------------
func wake() -> void:
	G.on("spell:cast", _cast)
	var m: Vector3 = _blade[BLADES / 2][0]
	hotspot(on_ground(X0 + 3.0, -1036.0, 1.0), 3.6, "regions.glass_slope.touch", _touch.bind(0))
	hotspot(on_ground(X1 + 1.0, -1038.0, 1.0), 3.6, "regions.glass_slope.touch", _touch.bind(BLADES - 1))
	guests("swallows", PackedVector2Array([Vector2(m.x, m.z), Vector2(X0, -1030)]), 6.0, 18.5)


func sleep() -> void:
	G.off("spell:cast", _cast)
	_at = -1
	_run = -1.0
	_warm = 0.0
	glass.set_shader_parameter("wave", Vector4.ZERO)
	glass.set_shader_parameter("heat", Vector4(0, 0, 1, 0))


## A flute sounds, and light runs through it.
func ring(i: int, loud := 0.6) -> void:
	var c: Vector3 = _blade[clampi(i, 0, BLADES - 1)][0]
	var step := int(float(i) / BLADES * SCALE.size())
	sound("crystal_chime", c + Vector3(0, _blade[i][1], 0), loud, 0.62 * pow(2.0, SCALE[clampi(step, 0, SCALE.size() - 1)] / 12.0))
	_lit = i
	_glow = 1.0


var _glow := 0.0
var _lit := 0


func _touch(i: int) -> void:
	var P = G.sys("player")
	if P:
		P.act("interact")
	ring(i, 0.7)
	say("hum%d" % (randi() % 2), {}, 4.6)


## The flute she is under, -1 when she is not in the barrel.
func under(p: Vector3) -> int:
	if p.x < X0 or p.x > X1 or _blade.is_empty():
		return -1
	var i := clampi(int((p.x - X0) / (X1 - X0) * BLADES), 0, BLADES - 1)
	var c: Vector3 = _blade[i][0]
	return i if Vector2(p.z - c.z, p.y - c.y).length() < float(_blade[i][1]) + 1.0 or (absf(p.z - c.z) < float(_blade[i][1]) and p.y < c.y) else -1


func _cast(e) -> void:
	var wind := Shore.cast_of(e, "wind")
	var c: Vector3 = _blade[BLADES / 2][0]
	if not wind.is_empty() and Vector2(wind.from.x - c.x, wind.from.z - c.z).length() < 75.0:
		_way = 1.0 if wind.from.x < c.x else -1.0
		_run = 0.0
		_last = -1
		return
	var fire := Shore.cast_of(e, "fire")
	if fire.is_empty():
		return
	var p := Vector2(fire.from.x, fire.from.z) + (fire.to as Vector2) * 9.0
	if p.x > X0 - 12.0 and p.x < X1 + 12.0 and p.y > TOP - 2.0 and p.y < -1012.0:
		_warm = 1.0
		glass.set_shader_parameter("heat", Vector4(p.x, p.y, 17.0 if not fire.big else 26.0, 1.0))
		if not state().get("warm", false):
			state()["warm"] = true
			say("warm", {}, 5.5)


func tick(dt: float, her: Vector3) -> void:
	var i := under(her)
	if i != _at:
		if i >= 0:
			if _at < 0:
				_rung = 0
			_rung += 1
			if i % 2 == 0 or absi(i - _at) > 1:
				ring(i, 0.55)
			if _rung == BLADES - 5:
				if not state().get("done", false):
					done()
					say("rode", {}, 6.0)
		_at = i
	if _run >= 0.0:                                          # a gust goes from one end to the other
		_run += dt * 30.0
		var u := _run / (X1 - X0)
		var b := int((u if _way > 0.0 else 1.0 - u) * BLADES)
		if u >= 1.0:
			_run = -1.0
		elif b != _last and b % 3 == 0 and b >= 0 and b < BLADES:
			_last = b
			ring(b, 0.75)
	if _glow > 0.0:
		_glow = maxf(0.0, _glow - dt * 1.7)
		glass.set_shader_parameter("wave", Vector4(_lit + 0.5, 1.0 - _glow, 1.1, _glow))
	if _warm > 0.0:
		_warm = maxf(0.0, _warm - dt / COOLS)
		var h: Vector4 = glass.get_shader_parameter("heat")
		h.w = smoothstep(0.0, 0.85, _warm)
		glass.set_shader_parameter("heat", h)
		_tick_t -= dt
		if _tick_t < 0.0:                                    # glass that cools ticks
			_tick_t = randf_range(0.25, 0.9) / maxf(0.25, _warm)
			sound("glass", Vector3(h.x, ground(h.x, h.y) + 2.0, h.y), 0.16, randf_range(1.5, 2.3))
	elif _run < 0.0 and _at < 0:
		_tick_t -= dt
		if _tick_t < 0.0:                                    # the wind by itself, now and then one note
			_tick_t = randf_range(7.0, 15.0)
			if her.distance_to(_blade[BLADES / 2][0]) < 70.0:
				ring(randi() % BLADES, 0.22)
