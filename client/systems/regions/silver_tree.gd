extends RefCounted
## The Tree Below (systems/regions/places/glass_flats.gd): a bare tree of silver wood, 74 m high, grown from its twigs
## inwards. The ends of its twigs lie on a dome; they are gathered in two groups, each of those again in two, down to the
## single twig, and every parting is a fork, as thick as what it bears (Leonardo's rule). So the crown is full all round and
## no limb is there for nothing. `sprays` says where leaves may hang, for whoever wears them.
## Everything here is safe on a worker thread.

const U := Vector3.UP
const HIGH := 74.0
const FORK := 15.5                              # m to the first parting
const DOME := Vector3(34.0, 30.0, 34.0)
const HEART := Vector3(0.0, 42.0, 0.0)          # the dome's middle

var p := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()                     # r how open to the sky, g how thick (1 the trunk), b a number of its own
var tri := PackedInt32Array()
var sprays: Array[Transform3D] = []
var hull := PackedVector3Array()                # triangles to bump into: the trunk, its roots and every limb thicker than a hand
var rng := RandomNumberGenerator.new()


func arrays() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = tri
	return a


func grow(seed_: int, ends := 230) -> void:
	rng.seed = seed_
	var list := PackedVector3Array()
	for i in ends:
		var y := lerpf(1.0, -0.36, (i + 0.5) / ends)
		var r := sqrt(1.0 - y * y)
		var a := i * 2.39996 + rng.randf_range(-0.12, 0.12)
		var k := rng.randf_range(0.86, 1.03) * (rng.randf_range(0.52, 0.80) if i % 4 == 3 else 1.0)       # one in four ends inside
		list.append(HEART + Vector3(cos(a) * r, y, sin(a) * r) * DOME * k)
	var fork := Vector3(1.1, FORK, -0.7)
	_tube(Vector3(0, -1.8, 0), Vector3(-0.05, 1, 0.03).normalized(), fork, Vector3(0.07, 1, -0.02).normalized(), 3.1, _girth(ends), 15, 11, 1.0)
	_part(fork, U, list)
	for i in 12:
		_root(i, 12)


static func _girth(count: int) -> float:
	return 0.082 * pow(count, 0.60)


## Everything that hangs on this fork.
func _part(at: Vector3, on: Vector3, list: PackedVector3Array) -> void:
	var count := list.size()
	if count == 1:
		var out := (list[0] - Vector3(0, 27, 0)).normalized()
		_tube(at, on, list[0], (out + U * 0.30).normalized(), _girth(1), 0.03, 4, 4)
		_twigs(list[0], out)
		_hang(list[0] + out * 0.4, 1.0)
		return
	var mid := _middle(list)
	# the two that lie furthest apart as seen from here gather the others round them
	var one := 0
	var two := 0
	var ways := PackedVector3Array()
	for q in list:
		ways.append((q - at).normalized())
	var lead := (mid - at).normalized()
	for i in count:
		if ways[i].dot(lead) < ways[one].dot(lead):
			one = i
	for i in count:
		if ways[i].dot(ways[one]) < ways[two].dot(ways[one]) or two == one:
			two = i
	var a := ways[one]
	var b := ways[two]
	var first := PackedVector3Array()
	var second := PackedVector3Array()
	for turn in 4:
		first.clear()
		second.clear()
		var sa := Vector3.ZERO
		var sb := Vector3.ZERO
		for i in count:
			if ways[i].dot(a) >= ways[i].dot(b) if i != two else false:
				first.append(list[i])
				sa += ways[i]
			else:
				second.append(list[i])
				sb += ways[i]
		if first.is_empty() or second.is_empty():
			break
		a = sa.normalized()
		b = sb.normalized()
	if first.is_empty() or second.is_empty():
		first = list.slice(0, count / 2)
		second = list.slice(count / 2)
	for group: PackedVector3Array in [first, second]:
		var many := group.size()
		var goal := _middle(group)
		var far := goal - at
		var reach := 0.62 if many == 1 else lerpf(0.52, 0.27, clampf(log(many) / 5.0, 0.0, 1.0))
		if many == 1:                                 # (a twig is drawn whole, by its own call)
			_part(at, (on * 0.5 + far.normalized() * 0.5).normalized(), group)
			continue
		var to := at + far * reach + U * far.length() * 0.05 + _some(far.length() * 0.035)
		var end := ((goal - to).normalized() + U * (0.10 + 0.22 * clampf(many / 60.0, 0.0, 1.0))).normalized()
		var r0 := _girth(many) * 1.08
		var sides := 11 if many > 60 else 8 if many > 14 else 6 if many > 4 else 4
		_tube(at - on * minf(0.5 * r0, 0.7), (on * 0.55 + far.normalized() * 0.45).normalized(), to, end, r0, _girth(many) * 0.95, sides, 8 if many > 14 else 5 if many > 4 else 4, 0.0, _girth(count) * 0.97)
		if many < 7:
			_hang(to, 0.9)
		_part(to, end, group)


func _middle(list: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for q in list:
		sum += q
	return sum / list.size()


func _some(k: float) -> Vector3:
	return Vector3(rng.randf_range(-k, k), rng.randf_range(-k, k), rng.randf_range(-k, k))


func _hang(at: Vector3, size: float) -> void:
	var s := size * rng.randf_range(0.82, 1.22)
	sprays.append(Transform3D((Basis(U, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5))).scaled(Vector3.ONE * s), at))


## A limb from a to b that leaves along da and arrives along db (unit), its girth from ra to rb; flare: how much its foot spreads;
## bears: the girth of the wood it grows out of, which it leaves within a few spans.
func _tube(a: Vector3, da: Vector3, b: Vector3, db: Vector3, ra: float, rb: float, sides: int, rows: int, flare := 0.0, bears := 0.0) -> void:
	var long := a.distance_to(b)
	var bow := _some(long * 0.05)
	var o := p.size()
	var x := da.cross(Vector3(0.31, 0.17, 0.93)).normalized()
	var own := rng.randf()
	for r in rows + 1:
		var t := float(r) / rows
		var t2 := t * t
		var t3 := t2 * t
		var at := a * (2.0 * t3 - 3.0 * t2 + 1.0) + da * long * (t3 - 2.0 * t2 + t) + b * (3.0 * t2 - 2.0 * t3) + db * long * (t3 - t2) + bow * sin(PI * t) * sin(PI * t)
		var on := (a * (6.0 * t2 - 6.0 * t) + da * long * (3.0 * t2 - 4.0 * t + 1.0) + b * (6.0 * t - 6.0 * t2) + db * long * (3.0 * t2 - 2.0 * t)).normalized()
		x = (x - on * x.dot(on)).normalized()
		var y := on.cross(x)
		var girth := lerpf(ra, rb, t) * (1.0 + 0.10 * exp(-6.0 * t))
		if bears > girth:
			girth = lerpf(girth, bears, exp(-pow(t * long / (1.9 * bears), 2.0)))
		for s in sides + 1:
			var e := TAU * (s % sides) / sides
			var m := x * cos(e) + y * sin(e)
			var wide := girth
			if flare > 0.0:                           # the trunk: ribs that run down into its roots
				wide *= 1.0 + flare * (0.62 * exp(-7.5 * t) + (0.05 + 0.20 * exp(-4.0 * t)) * cos(e * 5.0 + 1.7 * t))
			p.append(at + m * wide)
			n.append((m + (on * -0.35 * flare * exp(-6.0 * t))).normalized())
			c.append(Color(clampf(0.45 + 0.55 * (Vector2(at.x, at.z).length() / 30.0 + maxf(0.0, at.y - 40.0) / 40.0), 0.0, 1.0), clampf(girth / 3.0, 0.0, 1.0), own, 1.0))
			if r < rows and s < sides:
				var q := o + r * (sides + 1) + s
				tri.append_array(PackedInt32Array([q, q + sides + 1, q + 1, q + 1, q + sides + 1, q + sides + 2]))
	if ra < 0.34:
		return
	var by := maxi(1, sides / 5)
	for r in range(0, rows, 2):
		var up := mini(r + 2, rows)
		for s in range(0, sides, by):
			var e := mini(s + by, sides)
			var a0 := p[o + r * (sides + 1) + s]
			var a1 := p[o + r * (sides + 1) + e]
			var b0 := p[o + up * (sides + 1) + s]
			var b1 := p[o + up * (sides + 1) + e]
			hull.append_array(PackedVector3Array([a0, b0, a1, a1, b0, b1]))


## The last fine wood: three-sided spikes. They stand on the last piece of the twig that `_tube` has just drawn (its two
## last rings of four): the twig bends, and a spike set straight behind its end hung beside it in the air.
func _twigs(at: Vector3, out: Vector3) -> void:
	var o0 := p.size() - 10
	var knee := (p[o0] + p[o0 + 1] + p[o0 + 2] + p[o0 + 3]) * 0.25
	for i in 5:
		var d := (out + _some(0.9)).normalized()
		var from := at.move_toward(knee, rng.randf_range(0.0, 2.2))
		var tip := from + (d + U * 0.25).normalized() * rng.randf_range(1.7, 3.4)
		var x := d.cross(U).normalized() * 0.055
		var y := d.cross(x).normalized() * 0.055
		var o := p.size()
		for q: Vector3 in [from + x, from - x * 0.5 + y, from - x * 0.5 - y, tip]:
			p.append(q)
			n.append((q - from).normalized() if q != tip else d)
			c.append(Color(1.0, 0.0, 0.5, 1.0))
		tri.append_array(PackedInt32Array([o, o + 3, o + 1, o + 1, o + 3, o + 2, o + 2, o + 3, o]))


## Roots that leave the trunk high up, bend over the water and go under far out.
func _root(i: int, count: int) -> void:
	var a := TAU * (i + rng.randf_range(-0.25, 0.25)) / count
	var d := Vector3(cos(a), 0, sin(a))
	var far := rng.randf_range(8.0, 17.0)
	var from := d * 2.3 + U * rng.randf_range(1.6, 4.6)
	var girth := rng.randf_range(0.62, 1.15)
	var to := d.rotated(U, rng.randf_range(-0.3, 0.3)) * far - U * 0.75
	_tube(from - d * 0.8, (d * 0.55 - U * 0.75).normalized(), to, (d - U * 0.10).normalized(), girth, 0.12, 8, 8)
	if girth > 0.8:                                   # one that parts
		var side := d.rotated(U, 0.7 if i % 2 == 0 else -0.7)
		var knee := from.lerp(to, 0.42)
		knee.y = 0.35
		_tube(knee, (d + side).normalized(), knee + side * rng.randf_range(4.0, 7.0) - U * 1.0, side, girth * 0.5, 0.08, 6, 6)


## A tuft of leaf cards for a MultiMesh at the sprays (render/mirror_leaf.gdshader turns them to the eye): VERTEX the card's
## middle, UV2 its corner from there, UV the painted clump (render/tex/canopy_atlas.png). COLOR: r a number of its own, g 1 blossom,
## b how far out.
static func spray(seed_: int, cards := 6) -> ArrayMesh:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_
	var v := PackedVector3Array()
	var m := PackedVector3Array()
	var k := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var t := PackedInt32Array()
	for i in cards:
		var y := lerpf(0.85, -0.70, (i + 0.5) / cards)
		var e := i * 2.39996
		var d := Vector3(cos(e) * sqrt(1.0 - y * y), y, sin(e) * sqrt(1.0 - y * y))
		var out := dice.randf_range(0.35, 1.0)
		var at := d * Vector3(2.5, 1.7, 2.5) * out
		var half := dice.randf_range(1.45, 2.20)
		var bloom := i % 2 == 1
		var tile: Vector2 = Vector2(2, 3) if bloom else [Vector2(0, 0), Vector2(1, 0), Vector2(3, 3), Vector2(2, 0)][(i >> 1) % 4]
		var o := v.size()
		for c: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			v.append(at)
			m.append(d)
			k.append(Color((i + 0.5) / cards, 1.0 if bloom else 0.0, out))
			uv.append((tile + Vector2(0.5 + 0.485 * c.x, 0.5 - 0.485 * c.y)) * 0.25)
			uv2.append(c * half * (0.82 if bloom else 1.0))
		t.append_array(PackedInt32Array([o, o + 1, o + 2, o, o + 2, o + 3]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = m
	a[Mesh.ARRAY_COLOR] = k
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_INDEX] = t
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh
