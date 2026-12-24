extends "res://systems/world/atelier_mesh.gd"
## A small number of reusable silhouettes. Vertex pigment, bent ribs and
## folded petals. No cutout cards. The field shader bends the whole tuft.
## Petals of kind BLOOM carry only their shading: the shader gives them the
## colour of the land's own flowers, so one spike is a foxglove in the vale
## and an iris on the terraces. UV.y says how much of its own light a vertex
## keeps: 0 the lawn's, from above, 1 the normal of the round form it is on.
const JADE := Color("2d8165")
const SEDGE := Color("7baf4b")
const SHADE := Color("205258")
const TIP := Color("b2cb5c")
const FROND := Color("1f6b48")
const FROND_TIP := Color("5f9a3e")
const FROND_SUN := Color("8fb046")
const ROSE := Color("ff7c9f")
const STRAW := Color("d9c58c")
const SILVER := Color("f4ead4")
const BLOOM := 7
const FAR := 0.001      # the engine's measure of the plain level's error: so small that every square of plants the camera is
						# not in is drawn plain (understory.gd CLOSE), with a third to half of the faces

var _fine := PackedInt32Array()       # pairs in _tri: the faces from .. to which the plain level goes without
var _plain := PackedInt32Array()      # faces it has instead


func make(which: int) -> ArrayMesh:
	match which:
		0: umbel()
		1: fern()
		2: reeds()
		3: thrift()
		4: shingle()
		5: spikes()
		6: heath()
		7: gorse()
		8: plume()
		9: cotton()
		10: cushion()
		11: iris()
		12: toadstool()
	var far := PackedInt32Array()
	var at := 0
	for k in range(0, _fine.size(), 2):
		far.append_array(_tri.slice(at, _fine[k]))
		at = _fine[k + 1]
	far.append_array(_tri.slice(at))
	far.append_array(_plain)
	return _surface({FAR: far})


# The faces made since then are only seen from close by.
func fine(since: int) -> void:
	_fine.append(since)
	_fine.append(_tri.size())


# The k-th of evenly strewn numbers, x and y in 0..1.
func strewn(k: int) -> Vector2:
	return Vector2(fposmod(0.5 + k * 0.7548777, 1.0), fposmod(0.5 + k * 0.5698403, 1.0))


# A way out of a dome between two heights of its unit sphere.
func outward(k: int, low: float, high: float) -> Vector3:
	var q := strewn(k)
	var up := lerpf(low, high, q.x)
	return radial(q.y * TAU) * sqrt(1.0 - up * up) + U * up


# Up along a round form at normal n, a little off it: the way leaves and shoots overlap on a bush.
func upward(n: Vector3, k: int, off: float) -> Vector3:
	return (U - n * n.y + radial(k * 2.4) * 0.38 + n * off).normalized()


# A small folded leaf or floret on a round form: it takes the form's normal, so a hundred of them light as one body.
func scale(p: Vector3, d: Vector3, w: float, n: Vector3, low: Color, high: Color, kind := BASE) -> void:
	var side := d.cross(n).normalized() * w
	var i := _p.size()
	point(p, n, low, BASE, 1.0)
	point(p + d * 0.5 - side, n, high.darkened(0.22), kind, 1.0)
	point(p + d, n, high, kind, 1.0)
	point(p + d * 0.5 + side, n, high.darkened(0.06), kind, 1.0)
	_tri.append_array(PackedInt32Array([i, i + 2, i + 1, i, i + 3, i + 2]))


# A blunt spray of florets on a thin foot, in the light of the round form it stands on; plain from afar.
func spray(p: Vector3, d: Vector3, w: float, n: Vector3, low: Color, high: Color, kind := BASE) -> void:
	var side := d.cross(n).normalized() * w
	var i := _p.size()
	point(p, n, low, BASE, 1.0)
	point(p + d * 0.36 - side, n, high.darkened(0.30), kind, 1.0)
	point(p + d * 0.36 + side, n, high.darkened(0.18), kind, 1.0)
	point(p + d * 0.84 - side * 0.66, n, high.darkened(0.08), kind, 1.0)
	point(p + d * 0.84 + side * 0.66, n, high, kind, 1.0)
	point(p + d, n, high, kind, 1.0)
	_tri.append_array(PackedInt32Array([i, i + 1, i + 2]))
	var since := _tri.size()
	_tri.append_array(PackedInt32Array([i + 1, i + 3, i + 2, i + 2, i + 3, i + 4, i + 3, i + 5, i + 4]))
	fine(since)
	_plain.append_array(PackedInt32Array([i + 1, i + 5, i + 2]))


# An open flower lying on a round form: five blunt petals of the land's own colour round a yellow eye.
func star(c: Vector3, n: Vector3, r: float, tone: float, turn: float) -> void:
	var lay := axis_basis(n)
	var i := _p.size()
	var since := _tri.size()
	point(c + n * r * 0.12, n, Color("ffc93a"), BASE, 1.0)
	for k in 5:
		var out := lay * radial(k * TAU / 5.0 + turn)
		var side := n.cross(out) * 0.46
		point(c + (out - side + n * 0.3) * r, n, Color.WHITE.darkened(tone), BLOOM, 1.0)
		point(c + (out + side + n * 0.3) * r, n, Color.WHITE.darkened(tone + 0.12), BLOOM, 1.0)
		_tri.append_array(PackedInt32Array([i, i + 1 + 2 * k, i + 2 + 2 * k]))
	fine(since)
	_plain.append_array(PackedInt32Array([i + 1, i + 5, i + 9, i + 1, i + 3, i + 6]))


# A rounded tuft, shaded from its foot to its crown.
func mound(at: Vector3, r: float, h: float, low: Color, high: Color, sides := 7, kind := BASE) -> void:
	var i := _p.size()
	for ring in 3:
		var a: float = [-0.1, 0.55, 1.08][ring]
		for k in sides:
			var d := radial((k + 0.5 * ring) * TAU / sides)
			var lump := 1.0 + 0.09 * sin(k * 2.7 + ring * 1.9 + at.x * 9.0)
			point(at + (d * r * cos(a) + U * h * sin(a)) * lump, (d * cos(a) / r + U * sin(a) / h).normalized(), low.lerp(high, maxf(sin(a), 0.0)),
				kind if ring else BASE, 1.0)
	point(at + U * h, U, high.lightened(0.08), kind, 1.0)
	for k in sides:
		var m := (k + 1) % sides
		for ring in 2:
			var a := i + ring * sides
			_tri.append_array(PackedInt32Array([a + k, a + sides + k, a + m, a + m, a + sides + k, a + sides + m]))
		_tri.append_array(PackedInt32Array([i + 2 * sides + k, i + 3 * sides, i + 2 * sides + m]))


# A narrow strip along points, one soft light over all of it.
func strand(path: PackedVector3Array, w: float, low: Color, high: Color, n: Vector3) -> void:
	var side := (path[-1] - path[0]).cross(n).normalized() * w
	var i := _p.size()
	for k in path.size():
		var t := float(k) / (path.size() - 1)
		var s := side * (0.35 + 2.6 * t * (1.0 - t))
		point(path[k] - s, n, low.lerp(high, t), BASE, 0.0)
		point(path[k] + s, n, low.lerp(high, t), BASE, 0.0)
		if k:
			var a := i + 2 * k
			_tri.append_array(PackedInt32Array([a - 2, a - 1, a + 1, a - 2, a + 1, a]))


# A folded petal; of kind BLOOM it is of the land's own colour.
func petal(p: Vector3, d: Vector3, width: float, tone: float, facing: Vector3, kind := BLOOM) -> void:
	var side := d.cross(facing).normalized() * width
	var n := side.cross(d).normalized()
	var i := _p.size()
	point(p, n, Color.WHITE.darkened(tone + 0.25), kind, 0.0)
	point(p + d * 0.55 - side, n, Color.WHITE.darkened(tone + 0.1), kind, 0.0)
	point(p + d, n, Color.WHITE.darkened(tone), kind, 0.0)
	point(p + d * 0.55 + side, n, Color.WHITE.darkened(tone), kind, 0.0)
	_tri.append_array(PackedInt32Array([i, i + 2, i + 1, i, i + 3, i + 2]))


# A bell of the land's own colour: a round shoulder, a flaring lip, dark inside; from afar a plain cone.
func bell(p: Vector3, axis: Vector3, w: float, tone: float) -> void:
	var turn := axis_basis(axis)
	var i := _p.size()
	var since := _tri.size()
	for ring in 4:       # neck, shoulder, lip, and the lip again as the rim of the mouth
		var r: float = [0.34, 0.92, 1.24, 1.24][ring] * w
		var y: float = [0.0, 0.8, 1.8, 1.8][ring] * w
		for k in 5:
			var d := turn * radial((k + 0.5 * mini(ring, 2)) * TAU / 5.0)
			point(p + d * r + axis * y, (d + axis * [-0.9, -0.2, 0.35, 0.35][ring]).normalized(),
				Color.WHITE.darkened(tone + [0.34, 0.12, 0.0, 0.3][ring]), BLOOM, 0.75)
	point(p + axis * w * 0.9, axis, Color.WHITE.darkened(0.62), BLOOM, 0.75)
	for k in 5:
		var m := (k + 1) % 5
		for ring in 2:
			var a := i + ring * 5
			_tri.append_array(PackedInt32Array([a + k, a + 5 + k, a + m, a + m, a + 5 + k, a + 5 + m]))
		_tri.append_array(PackedInt32Array([i + 15 + k, i + 20, i + 15 + m]))
		_plain.append_array(PackedInt32Array([i + k, i + 10 + (k + 4) % 5, i + m, i + m, i + 10 + (k + 4) % 5, i + 10 + k]))
	fine(since)


# A double bend keeps the blade's basal half in shadow and the tip light.
func blade(p: Vector3, dir: Vector3, h: float, r: float, w: float, tint: Color) -> void:
	var edge := U.cross(dir) * w
	var b := p + dir * r * 0.34 + U * h * 0.69
	var end := p + dir * r + U * h
	var rib := b + U * w * 0.56
	var base := tint.lerp(SHADE, 0.46)
	face(p - edge * 0.12, p, rib, b - edge, base)
	face(p, p + edge * 0.12, b + edge, rib, base.lightened(0.071))
	face(b - edge, rib, end, b.lerp(end, 0.58) - edge * 0.59, tint)
	face(rib, b + edge, b.lerp(end, 0.58) + edge * 0.59, end, tint.lightened(0.13))


func stalk(p: Vector3, end: Vector3, width: float, tint: Color) -> void:
	face(p - R * width, p + R * width, end + R * width * 0.69, end - R * width * 0.69, tint)
	face(p + F * width, p - F * width, end - F * width * 0.69, end + F * width * 0.69, tint)


func rosette(s: float, count: int) -> void:
	for k in count:
		var since := _tri.size()
		var d := radial(k * 2.4)
		blade(Vector3.ZERO, d, s * (0.35 + 0.12 * sin(k * 4.7)), s * (0.24 + 0.11 * cos(k * 2.3)), s * 0.06, SEDGE if k % 3 else TIP)
		if k >= 5:
			fine(since)


func umbel() -> void:
	rosette(0.94, 15)
	for j in 6:
		var d := radial(j * 2.4)
		var base := d * 0.079 - U * 0.04
		var p := base + d * (0.18 + 0.13 * sin(j * 4.8)) + U * (0.59 + 0.14 * sin(j * 2.2))
		var neck := base.lerp(p, 0.61) + U.cross(d) * 0.038
		stalk(base, neck, 0.012, LEAF)
		stalk(neck, p, 0.009, LEAF)
		var since := _tri.size()
		leaf(neck, d * 0.137 + U * 0.11, 0.054, SEDGE, U)
		fine(since)
		for k in 5:
			var dir := radial(k * TAU / 5 + j)
			var side := U.cross(dir) * 0.042
			var b := p + dir * 0.091 + U * 0.047
			var hue := CREAM if (k + j) % 4 else Color("ffca48")
			var lip := b + dir * 0.031 + U * 0.018
			var fold := b - dir * 0.044 - U * 0.034
			face(p, b - side, lip - side * 0.55, fold, hue.darkened(0.08))
			face(p, fold, lip + side * 0.55, b + side, hue)
			since = _tri.size()
			face(fold, lip - side * 0.55, lip + U * 0.003, lip + side * 0.55, hue.lightened(0.17))
			fine(since)
		since = _tri.size()
		lathe(p, PackedVector2Array([Vector2(0.034, 0.012), Vector2(0.002, 0.038)]), GILT, 5)
		fine(since)


func fern() -> void:
	# A shuttlecock of bowed fronds, feathered by narrow opposite pinnae: longest at a third of the way, none at the tip.
	for i in 7:
		var d := radial(i * 2.4)
		var side := U.cross(d)
		var scale := 0.83 + 0.21 * sin(i * 4.5)
		var old := -U * 0.09
		for j in range(1, 11):
			var t := float(j) / 10.0
			var p := (d * (0.85 * t) + U * (1.49 * t - 1.04 * t * t)) * scale
			var c := FROND.lerp(FROND_SUN if i % 3 == 0 else FROND_TIP, t)
			face(old - side * 0.014, old + side * 0.014, p + side * 0.013, p - side * 0.013, c)
			if j >= 2:
				var w := (0.018 + 0.2 * sin(PI * pow(t, 0.62))) * scale
				for sign_x in [-1, 1]:
					var mid: Vector3 = (p + old) * 0.5 + side * sign_x * w * 0.6 + d * 0.03
					var tip: Vector3 = p + side * sign_x * w + d * (0.03 + 0.42 * w) - U * w * 0.12
					var ridge := (tip + old) * 0.5 + U * 0.028
					face(old, mid, tip, ridge, c.darkened(0.1))
					var since := _tri.size()
					face(old, ridge, tip, p, c.lightened(0.07))
					fine(since)
			old = p


func reeds() -> void:
	for i in 16:
		var d := radial(i * 2.4)
		var since := _tri.size()
		blade(d * 0.082 - U * 0.07, d, 0.78 + 0.41 * sin(i * 2.83), 0.38 + 0.16 * cos(i * 4.83),
			0.036, JADE.lerp(SEDGE, 0.3) if i % 2 else SEDGE)
		if i > 8:
			fine(since)
	for i in 4:
		var d := radial(i * 2.4)
		var end := U * (1.08 + 0.19 * sin(i * 4.8)) + d * 0.28
		var since := _tri.size()
		stalk(d * 0.13 - U * 0.07, end + U * 0.21, 0.014, LEAF)
		lathe(end, PackedVector2Array([Vector2(0.012, -0.03), Vector2(0.041, 0.03), Vector2(0.036, 0.16), Vector2(0.004, 0.19)]), Color("74422a"), 5)
		if i > 1:
			fine(since)


func thrift() -> void:
	rosette(0.68, 13)
	for j in 8:
		var d := radial(j * 2.4)
		var p := d * (0.19 + 0.14 * cos(j * 2.8)) + U * (0.29 + 0.15 * cos(j * 1.9))
		stalk(d * 0.063 - U * 0.04, p, 0.009, JADE)
		var tint := ROSE if j % 3 else Color("ffd3ca")
		lathe(p, PackedVector2Array([Vector2(0.008, -0.022), Vector2(0.069, 0.024), Vector2(0.002, 0.072)]), tint, 6)
		var since := _tri.size()
		for k in 6:
			var dir := radial(k * 2.4 + j)
			var b := p + dir * 0.065 + U * 0.047
			var a := U.cross(dir) * 0.03
			var lip := b + dir * 0.017 + U * 0.029
			var ridge := b - dir * 0.019 + U * 0.007
			face(p, b - a, lip, ridge, tint.lightened(0.24))
			face(p, ridge, lip, b + a, tint.lightened(0.43))
		fine(since)


func shingle() -> void:
	for i in 9:
		var d := radial(i * 2.4)
		var r := 0.11 + 0.073 * sin(i * 4.37) + (0.12 if i == 0 else 0.0)
		var p := d * sqrt(float(i)) * 0.241 - U * r * 0.21
		var b := Basis(U, i * 1.81).scaled_local(Vector3(1.0, 0.71, 0.73))
		var tint := Color("7e8183").lerp(Color("ebcd9f"), 0.5 + 0.5 * sin(3.8 * i))
		var since := _tri.size()
		var from := _p.size()
		if i < 4:
			lathe(p, PackedVector2Array([Vector2(r, -r * 0.6), Vector2(r, r * 0.37), Vector2(r * 0.76, r * 0.78),
				Vector2(0.001, r)]), tint, 6, BRASS, b)
		else:
			lathe(p, PackedVector2Array([Vector2(r, -r * 0.4), Vector2(r * 0.86, r * 0.6), Vector2(0.001, r)]), tint, 5, BRASS, b)
		for v in range(from, _p.size()):      # knocked about: no two sides of a stone are alike (a point moves by its place alone)
			var q := _p[v] - p
			_p[v] = p + q * (1.0 + 0.17 * sin(q.x * 3.1 / r + i * 2.3) * cos(q.z * 2.7 / r - i) + 0.09 * sin(q.y * 5.0 / r + q.x * 4.0 / r + i))
		if i > 5:
			fine(since)


func spikes() -> void:
	rosette(1.0, 9)
	for i in 3:
		var d := radial(i * 2.4)
		var peak := d * (0.20 + 0.12 * sin(i * 3.64)) + U * (0.92 + 0.22 * cos(i * 4.3))
		stalk(-U * 0.08, peak, 0.012, LEAF)
		for j in 8:       # bells hang below, buds stand at the top
			var axis := (radial(2.4 * j + i) - U * (0.7 - 0.16 * j)).normalized()
			bell(peak * (0.52 + j * 0.063), axis, 0.053 - j * 0.0041, 0.05 * (j % 3))


# A cushion of heather: a low dome that is one mass of dusky blossom, with fine upright sprigs crowded over it, pale where
# they catch the sky.
func heath() -> void:
	mound(-U * 0.05, 0.28, 0.21, Color("333a22"), Color.WHITE.darkened(0.45), 8, BLOOM)
	for i in 110:
		var n := outward(i, 0.08, 0.98)
		var d := (U * 1.1 + n * 0.5 + radial(i * 1.7) * 0.22).normalized() * (0.10 + 0.028 * sin(i * 4.1))
		spray(Vector3(n.x * 0.275, n.y * 0.185 - 0.03, n.z * 0.275), d, 0.0125 + 0.003 * sin(i * 2.3), n, Color("5a6034"), Color.WHITE.darkened(0.30 - 0.24 * n.y + 0.1 * sin(i * 3.3)), BLOOM)


# A bush of two heads: short shoots overlapping like feathers over dark hollows, its crown a mass of golden spikes.
func gorse() -> void:
	for h in 2:
		var at: Vector3 = [Vector3(0.0, 0.02, 0.0), Vector3(0.26, -0.03, 0.18)][h]
		var size: Vector3 = [Vector3(0.28, 0.42, 0.28), Vector3(0.20, 0.27, 0.20)][h]
		mound(at, size.x, size.y, Color("1c3520"), Color("2f5a2a"), 6)
		for i in (78 if h == 0 else 34):
			var n := outward(i + 7 * h, -0.32, 0.99)
			var since := _tri.size()
			scale(at + n * size * 0.93, upward(n, i, 0.45) * (0.19 + 0.04 * sin(i * 3.1)), 0.050, n, Color("28502a"),
				Color("52893a").lerp(Color("a9cf5a"), clampf(0.2 + 0.6 * n.y + 0.25 * sin(i * 2.3), 0.0, 1.0)))
			if i % 2:
				fine(since)
		for i in (56 if h == 0 else 24):      # four spikes to a cluster, thick on the crown
			var n := outward(i / 4 + 31 * h, 0.2, 0.99)
			spray(at + n * size * 1.0 + radial(i * 2.4) * 0.04, upward(n, i, 0.9) * (0.11 + 0.02 * sin(i * 2.9)), 0.021, n,
				Color("c08a08"), Color("ffd52e") if i % 3 else Color("ffc312"))


# Silver grass: a fountain of thin leaves under tall stalks, every head a full brush nodding one way, silver at the ends.
func plume() -> void:
	for i in 10:
		var since := _tri.size()
		blade(-U * 0.05, radial(i * 2.4), 0.74 + 0.16 * sin(i * 3.7), 0.52 + 0.13 * cos(i * 2.9), 0.017, SEDGE.lerp(STRAW, 0.35 + 0.4 * sin(i * 1.9)))
		if i > 4:
			fine(since)
	for i in 5:
		var d := radial(i * 2.4 + 0.6)
		var neck := d * 0.17 + R * 0.10 + U * (0.98 + 0.17 * sin(i * 4.4))
		var sweep := (R + d * 0.45).normalized()
		stalk(d * 0.03 - U * 0.05, neck, 0.007, STRAW)
		var path := PackedVector3Array()
		for k in 5:
			var q := k / 4.0
			path.append(neck - U * 0.06 + sweep * 0.20 * q * q + U * (0.34 * q - 0.12 * q * q))
		for side in 2:
			strand(path, 0.030 - 0.008 * side, STRAW.darkened(0.06), SILVER, (sweep.cross(U) if side else U + sweep * 0.8).normalized())
		var since := _tri.size()
		for j in 6:       # loose strands along the brush
			var out := (sweep * 0.9 + radial(j * 2.4 + i) * 0.7).normalized()
			var from := path[1].lerp(path[3], j / 5.0)
			var hair := PackedVector3Array()
			for k in 4:
				var q := k / 3.0
				hair.append(from + out * (0.17 * q) + U * (0.16 * q - 0.17 * q * q))
			strand(hair, 0.013, STRAW, SILVER.lightened(0.3), (U + out * 0.5).normalized())
		fine(since)


# Cotton grass: white tufts nodding on thin stalks.
func cotton() -> void:
	for i in 6:
		var since := _tri.size()
		blade(-U * 0.05, radial(i * 2.4), 0.40 + 0.09 * sin(i * 3.1), 0.19, 0.012, SEDGE if i % 3 else STRAW)
		if i > 2:
			fine(since)
	for i in 8:
		var d := radial(i * 2.4 + 0.9)
		var end := d * (0.10 + 0.17 * sqrt(i / 8.0)) + U * (0.60 + 0.12 * sin(i * 2.6))
		stalk(d * 0.03 - U * 0.05, end, 0.006, SEDGE)
		for k in 6:
			var f := radial(k * TAU / 6.0 + i)
			var since := _tri.size()
			petal(end + U * 0.018, (f * 0.036 + d * 0.026 - U * (0.074 + 0.018 * (k % 2))), 0.024, 0.0 if k % 2 else 0.07, f, BASE)
			if k % 2:
				fine(since)


# An alpine cushion: low, tight domes of tiny leaves, half hidden under open flowers.
func cushion() -> void:
	for h in 3:
		var at: Vector3 = [Vector3(0.0, -0.04, 0.0), Vector3(0.27, -0.04, 0.11), Vector3(-0.17, -0.04, -0.24)][h]
		var r: float = [0.26, 0.16, 0.19][h]
		var size := Vector3(r, r * 0.52, r)
		mound(at, r, size.y, Color("2c4826"), Color("567a38"), 7 if h == 0 else 6)
		for i in (26 if h == 0 else 10):
			var n := outward(i + 5 * h, 0.05, 0.97)
			var since := _tri.size()
			scale(at + n * size * 0.98, upward(n, i, 0.35) * 0.085, 0.026, n, Color("3c6030"), Color("8fb556").darkened(0.12 * (i % 3)))
			fine(since)
		for i in (42 if h == 0 else 17):
			var n := outward(i + 17 * h, 0.10, 0.99)
			star(at + n * size * 1.04, n, 0.028 + 0.005 * sin(i * 3.7), 0.05 * (i % 3), i * 1.3)


# Sword leaves in a fan, three flowers with hanging falls and upright standards.
func iris() -> void:
	for i in 10:
		var d := radial(i * 2.4)
		var since := _tri.size()
		blade(d * 0.05 - U * 0.06, d, 0.68 + 0.16 * sin(i * 3.4), 0.17 + 0.08 * cos(i * 2.2), 0.026, Color("5c9a62") if i % 3 else SEDGE)
		if i > 5:
			fine(since)
	for i in 3:
		var d := radial(i * 2.1 + 0.5)
		var end := d * 0.15 + U * (0.86 + 0.11 * sin(i * 2.7))
		stalk(-U * 0.05, end, 0.010, LEAF)
		for k in 3:
			var f := radial(k * TAU / 3.0 + i)
			petal(end, f * 0.105 + U * 0.012, 0.042, 0.0, U)
			petal(end + f * 0.095 + U * 0.012, f * 0.045 - U * 0.085, 0.036, 0.12, f)
			petal(end, radial(k * TAU / 3.0 + i + 1.05) * 0.048 + U * 0.115, 0.036, 0.05, f)
		bead(end + U * 0.012, 0.016, 0.022, Color("ffd34a"))


# Toadstools under birches and beeches: red, white-spotted caps.
func toadstool() -> void:
	for i in 4:
		var s: float = [1.0, 0.66, 0.78, 0.45][i]
		var p := radial(i * 2.2) * (0.0 if i == 0 else 0.17 + 0.03 * i)
		var tilt := Basis(radial(i * 1.7), 0.16)
		lathe(p - U * 0.03, PackedVector2Array([Vector2(0.030, 0.0) * s, Vector2(0.019, 0.17 * s + 0.03)]), Color("f6ead0"), 5)
		var top := p + U * 0.165 * s
		lathe(top, PackedVector2Array([Vector2(0.022, -0.014) * s, Vector2(0.104, -0.006) * s, Vector2(0.088, 0.044) * s, Vector2(0.046, 0.071) * s, Vector2(0.002, 0.078) * s]),
			Color("d8381f"), 8, BASE, tilt)
		var since := _tri.size()
		for k in 7:
			var up := 0.35 + 0.6 * fposmod(k * 0.618, 1.0)
			var d := radial(k * 2.4 + i) * sqrt(1.0 - up * up) + U * up
			var c := top + tilt * (d * Vector3(0.098, 0.078, 0.098) * s)
			var side := axis_basis((tilt * d).normalized()) * Vector3(0.010 * s, 0.0, 0.0)
			var fore := side.cross((tilt * d).normalized())
			var out := (tilt * d).normalized() * 0.007
			face(c - side - fore + out, c + side - fore + out, c + side + fore + out, c - side + fore + out, Color("fffaf0"))
		fine(since)
