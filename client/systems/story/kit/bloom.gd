extends "res://systems/story/kit/posy.gd"
## What grows in chapter three's way (placed by flowers_beats.gd): the bough that hooks her hat in the wood; and in the grey
## field the red flower, too big for any flower, that holds the girl by the waist, and the shoots round their limbs: a
## flower, leaves and tendrils, nothing more.
##   Bloom.cup() → ArrayMesh          the flower round the node, +y up out of it (4 k triangles)
##   Bloom.shoot(limb) → ArrayMesh    a shoot round one limb of LIMBS, the limb's own axis along the bone's
##   Bloom.bough() → ArrayMesh        2.8 m of branch from the node up +y, four twigs, leaves
##   Bloom.vines(sag) → ArrayMesh     the wall of vines over the grey lane, 7 m along x (a way round at -x, or one below)
##   Bloom.trunk() → ArrayMesh        what it is strung on: 1 m tall round the node, scaled to its height
##   Bloom.canes(w) → ArrayMesh       thorny canes arching over a thicket `w` m wide

const SCARLET := [Color("3d0614"), Color("a3122a"), Color("d2303a")]
const WARM := [Color("4a0716"), Color("b81a2c"), Color("e4483f")]
const SHOOT := Color("4c7436")
const SHOOT_OLD := Color("5e6a34")
const BARK := Color("6b5140")
## limb: [length, radius, turns, the way it runs, phase, leaves]
const LIMBS := {"chest": [0.42, 0.155, 2.1, "y", 0.0, 9], "neck": [0.12, 0.068, 1.4, "y", 1.0, 4], "arm": [0.26, 0.053, 2.2, "x", 0.0, 6],
	"upper": [0.26, 0.066, 1.8, "x", 2.0, 6], "thigh": [0.38, 0.096, 2.0, "-y", 0.0, 8], "shin": [0.36, 0.070, 2.2, "-y", 1.4, 7]}


static func cup() -> ArrayMesh:
	return _once("bloom", func(): return new()._cup())


static func bough() -> ArrayMesh:
	return _once("bough", func(): return new()._bough())


static func shoot(limb: String) -> ArrayMesh:
	return _once("shoot_" + limb, func(): return new()._shoot(limb))


## Three rings: the outer petals spread wide with their lips rolled over, the inner ones stand up round her waist; a wreath
## of golden threads between them, five sepals and the shoots it came on below.
func _cup() -> ArrayMesh:
	for k in 5:
		var go := radial(TAU * k / 5.0 + 0.4)
		petal(go * 0.16 - U * 0.075, go, U, 0.62, 0.17, 0.12, 0.34 + 0.2 * sin(k * 2.9), [Color("33522a"), Color("55793a"), Color("7d9a4c")], k, 0.20, 0.03, 4, 5, 0.93)
	for k in 11:
		var go := radial(TAU * k / 11.0 + 0.06 * sin(k * 4.1))
		petal(go * 0.13 - U * 0.03, go, U, 1.02 + 0.07 * sin(k * 2.3), 0.275, 0.72 + 0.10 * (k % 2), -0.62 - 0.22 * sin(k * 3.7), SCARLET if k % 3 else WARM, k * 1.3, 0.30, 0.10, 8, 8, 0.80)
	for k in 9:
		var go := radial(TAU * (k + 0.5) / 9.0 + 0.08 * sin(k * 2.9))
		petal(go * 0.14 - U * 0.01, go, U, 0.80 + 0.05 * sin(k * 3.1), 0.225, 1.06 + 0.07 * (k % 2), -0.05 - 0.25 * sin(k * 1.9), WARM if k % 2 else SCARLET, 20 + k, 0.34, 0.11, 6, 7, 0.80)
	for k in 8:
		var go := radial(TAU * k / 8.0 + 0.2)
		petal(go * 0.155, go, U, 0.56 + 0.04 * sin(k * 2.1), 0.17, 1.36, 0.80 + 0.15 * sin(k * 2.7), SCARLET, 40 + k, 0.36, 0.12, 6, 6, 0.80)
	for k in 26:                                                                    # the threads
		var go := radial(2.399 * k)
		var foot := go * 0.17 + U * 0.03
		var tip := go * (0.29 + 0.05 * sin(k * 5.3)) + U * (0.34 + 0.07 * sin(k * 3.1))
		var mid := foot.lerp(tip, 0.55) + go * 0.035
		cord(PackedVector3Array([foot, mid, tip]), 0.0042, Color("e7a13a"), BASE, 3)
		bead(tip, 0.013, 0.020, Color("ffd062") if k % 3 else Color("8e4a1c"))
	shade(0, func(p: Vector3): return 0.18 + 0.82 * smoothstep(0.16, 0.62, Vector2(p.x, p.z).length() + 0.55 * maxf(p.y - 0.1, 0.0)))
	return build()


## A shoot winds up the limb and thins out, leaves on short stalks to both sides, here and there a tendril and a red bud.
func _shoot(limb: String) -> ArrayMesh:
	var spec: Array = LIMBS[limb]
	var long: float = spec[0]
	var wide: float = spec[1]
	var way: String = spec[3]
	var on := func(k: float, out: float) -> Vector3:                                 # a place on it: k 0..1 along, `out` off the limb
		var a: float = float(spec[4]) + k * float(spec[2]) * TAU + 0.35 * sin(k * 9.0)
		var r := wide + out + 0.004 * sin(k * 17.0)
		var u := (k - 0.5) * long
		return Vector3(u, cos(a) * r, sin(a) * r) if way == "x" else Vector3(cos(a) * r, -u if way == "-y" else u, sin(a) * r)
	var steps := int(26 * float(spec[2]) / 2.0)
	for part in 4:                                                                  # thick at the foot, a thread at the tip
		var path := PackedVector3Array()
		for i in steps / 4 + 1:
			path.append(on.call(minf((part * (steps / 4) + i) / float(steps / 4 * 4), 1.0), 0.0))
		cord(path, lerpf(0.0085, 0.0035, part / 3.0), SHOOT_OLD.lerp(SHOOT, part / 3.0), BASE, 5)
	var many: int = spec[5]
	for i in many:
		var k := (i + 0.6) / (many + 0.2)
		var at: Vector3 = on.call(k, 0.0)
		var out: Vector3 = (at - on.call(k, -0.03)).normalized()
		var along: Vector3 = (on.call(minf(k + 0.02, 1.0), 0.0) - on.call(maxf(k - 0.02, 0.0), 0.0)).normalized()
		var side := along.cross(out).normalized() * (1.0 if i % 2 else -1.0)
		var size := lerpf(0.062, 0.034, k) * (1.0 + 0.16 * sin(i * 3.3))
		var foot := at + (out * 0.5 + side * 0.7) * size * 0.30
		cord(PackedVector3Array([at, foot]), 0.0022, SHOOT, BASE, 3)
		_heart(foot, (side * 0.75 + out * 0.42 + along * 0.35).normalized() * size, out, SHOOT.lerp(Color("86a650"), 0.35 + 0.3 * sin(i * 2.2)))
		if i % 3 == 1:                                                              # a tendril, rolled up at its end
			var curl := PackedVector3Array([at])
			for j in 11:
				var t := j / 10.0
				var r := 0.013 * (1.0 - 0.75 * t)
				curl.append(at + (out * 0.9 - side * 0.6) * 0.030 + (out * sin(t * 9.0) - side * cos(t * 9.0)) * r + along * 0.010 * t)
			cord(curl, 0.0012, SHOOT.lightened(0.2), BASE, 3)
		if i == many / 2:
			bud(at + (out + along * 0.4).normalized() * 0.020, (out + along * 0.4).normalized(), 0.013, Color("c4202e"))
	return build()


func _bough() -> ArrayMesh:
	var spine := func(y: float) -> Vector3: return Vector3(0.05 * sin(y * 1.7), y, 0.035 * sin(y * 2.3 + 1.0))
	var limb := func(at: Callable, long: float, r0: float, r1: float, n: int) -> void:
		for j in n:                                                                  # tapering, a knot here and there
			var a: Vector3 = at.call(long * j / n)
			var b: Vector3 = at.call(long * (j + 1) / n)
			var d := (b - a).normalized()
			var wide := lerpf(r0, r1, float(j) / n) * (1.0 + 0.10 * sin(j * 2.7))
			turn(a, PackedVector2Array([Vector2(wide, -0.004), Vector2(lerpf(r0, r1, (j + 1.0) / n), a.distance_to(b) + 0.004)]), [BARK.darkened(0.06 * (j % 2)), BARK], 7, axis_basis(d))
	limb.call(spine, 2.8, 0.055, 0.012, 9)
	var leaves := func(from: Vector3, d: Vector3, size: float, k: int) -> void:
		_heart(from, d * size, (U + F * 0.8).normalized(), Color("4d7d38").lerp(Color("7ea848"), 0.5 + 0.5 * sin(k * 2.3)))
	var n := 0
	for t: Array in [[0.9, 0.9, 0.7], [1.6, -1.1, 0.55], [2.2, 0.7, 0.45], [2.6, -0.5, 0.3]]:
		var foot: Vector3 = spine.call(t[0])
		var way := Basis(F, t[1]) * Basis(R, 0.25 * sin(n * 2.0)) * U
		limb.call(func(y: float) -> Vector3: return foot + way * y + U * 0.10 * y * y, t[2], 0.018, 0.006, 4)
		for k in 6:
			var u: float = float(t[2]) * (0.30 + 0.14 * k)
			var side := way.cross(F).normalized() * (1.0 if k % 2 else -1.0)
			leaves.call(foot + way * u + U * 0.10 * u * u, (side * 0.8 + way * 0.6 + F * 0.25 * sin(n * 1.7)).normalized(), 0.13 + 0.03 * sin(n * 3.1), n)
			n += 1
	for k in 9:
		var side := R.rotated(U, 2.4 * k)
		leaves.call(spine.call(1.15 + k * 0.19), (side + U * 0.5).normalized(), 0.14 + 0.03 * sin(n * 2.3), n)
		n += 1
	return build()


static func vines(sag: bool) -> ArrayMesh:
	return _once("vines_%s" % sag, func(): return new()._vines(sag))


static func trunk() -> ArrayMesh:
	return _once("trunk", func(): return new()._trunk())


static func canes(w: float) -> ArrayMesh:
	return _once("canes_%.1f" % w, func(): return new()._canes(w))


## A stem of uneven thickness along `path`, `wide` thick at its foot and `thin` at its tip.
func _stem(path: PackedVector3Array, wide: float, thin: float, tone: Color, k: int, sides := 7) -> void:
	var rows := []
	var cols := []
	var last := path.size() - 1
	var x := axis_basis((path[1] - path[0]).normalized()).x
	for j in last + 1:
		var way := (path[mini(j + 1, last)] - path[maxi(j - 1, 0)]).normalized()
		x = x.slide(way).normalized()
		var z := x.cross(way)
		var r := lerpf(wide, thin, float(j) / last) * (1.0 + 0.24 * sin(j * 1.9 + k * 1.3) + 0.12 * sin(j * 4.1 + k))
		var row := PackedVector3Array()
		var tones := PackedColorArray()
		for i in sides + 1:
			var a := -TAU * i / sides
			row.append(path[j] + (x * cos(a) + z * sin(a)) * r)
			tones.append(tone.darkened(0.16 * absf(sin(i * 2.0 + j * 0.35))))
		rows.append(row)
		cols.append(tones)
	sheet(rows, cols, BASE, true)


## Six stems as thick as a wrist wind across the lane and round each other, thinner ones hang from them and roll up at
## their ends, leaves on all of them. sag: high over the middle (she walks under); else a way round by the trunk at -x,
## with one stem over it.
func _vines(sag: bool) -> ArrayMesh:
	var x0 := -3.5 if sag else -2.0
	var end := 3.86
	var high := func(x: float, r: int) -> float:
		var t := clampf((x - x0) / (3.5 - x0), 0.0, 1.0)
		var stray := 0.34 * sin(x * 1.7 + r * 2.1) + 0.14 * sin(x * 4.1 + r * 1.3)
		var y := 0.35 + r * 0.45 - 0.25 * sin(t * PI) + stray
		if sag:
			y = lerpf(y, 2.16 + r * 0.17 + 0.28 * stray, smoothstep(2.0, 1.35, absf(x)))
		return maxf(y, 0.06)
	var deep := func(x: float, r: int) -> float: return 0.15 * sin(x * 2.3 + r * 1.7) + 0.05 * sin(x * 5.9 + r)
	var tones := [Color("5d5546"), Color("5a6249"), Color("665c48")]
	for r in 6:
		var path := PackedVector3Array()
		var from := -end if sag else x0 - 0.05 * r
		for j in 27:
			var x := lerpf(from, end, j / 26.0)
			path.append(Vector3(x, high.call(x, r), deep.call(x, r)))
		if r % 2:
			path.reverse()
		_stem(path, 0.060 - 0.004 * r, 0.030, tones[r % 3], r, 6)
	if not sag:                                                                      # where the way round is: up from the ground, over to the trunk
		var up := PackedVector3Array()
		for j in 19:
			var k := j / 18.0
			var over := smoothstep(0.52, 1.0, k)
			up.append(Vector3(-2.0 - 1.9 * over + 0.12 * sin(k * 9.0), 3.05 * smoothstep(0.0, 0.62, k) - 0.1 + 0.25 * over, 0.10 * sin(k * 7.0)))
		_stem(up, 0.075, 0.034, tones[0], 9)
	var n := 0
	for r in 6:
		for i in 11:
			var x := lerpf(x0, 3.6, (i + 0.5 + 0.35 * sin(n * 2.7)) / 11.0)
			var face := F * (1.0 if n % 2 else -1.0)
			var at := Vector3(x, high.call(x, r), deep.call(x, r)) + face * 0.05
			var way := (face * 0.35 + R * 0.7 * sin(n * 1.9) - U * (0.45 + 0.35 * sin(n * 3.1))).normalized()
			_heart(at, way * (0.15 + 0.045 * sin(n * 2.3)), face, Color("5c7a50").lerp(Color("8aa06a"), 0.5 + 0.5 * sin(n * 1.7)) if n % 7 else Color("8d7d4e"))
			n += 1
	for j in 14:                                                                    # what hangs from them
		var x := lerpf(x0 + 0.1, 3.4, (j + 0.5) / 14.0)
		var top: float = high.call(x, 5 if j % 3 else 4)
		var low := minf(0.3 + fmod(j * 0.37, 0.8), top - 0.25)
		if sag and absf(x) < 1.5:
			low = maxf(2.02, top - 0.45)
		var side := 1.0 if j % 2 else -1.0
		var path := PackedVector3Array()
		for i in 5:
			var k := i / 4.0
			path.append(Vector3(x + 0.07 * sin(k * 5.0 + j), lerpf(top, low, k), deep.call(x, 5) + side * 0.07 * k))
		var tip: Vector3 = path[4]
		for i in range(1, 7):                                                       # rolled up at its end
			var a := i * 1.05
			var c := 0.055 * (1.0 - i * 0.11)
			path.append(tip + Vector3(side * (0.055 - cos(a) * c), -sin(a) * c, 0.0))
		_stem(path, 0.017, 0.006, Color("6f7f52"), j, 4)
		for i in 2:
			var at: Vector3 = path[1 + i * 2]
			_heart(at, (R * side * (1.0 if i % 2 else -1.0) - U * 0.6 + F * 0.4 * side).normalized() * (0.115 - 0.018 * i), F * side, Color("6d8a58").lerp(Color("93a870"), 0.5 + 0.5 * sin(j + i)))
	return build()


## A trunk with its roots spread at the foot, the bark in ridges; as tall as the node is scaled.
func _trunk() -> ArrayMesh:
	var rows := []
	var cols := []
	for j in 11:
		var y: float = [0.0, 0.025, 0.055, 0.10, 0.17, 0.27, 0.40, 0.55, 0.70, 0.86, 1.0][j]
		var wide: float = [0.60, 0.46, 0.35, 0.285, 0.245, 0.225, 0.21, 0.195, 0.18, 0.165, 0.15][j]
		var root := maxf(0.0, 1.0 - y / 0.11)
		var row := PackedVector3Array()
		var tones := PackedColorArray()
		for i in 25:
			var a := -TAU * (i % 24) / 24.0
			var ridge := 1.0 if i % 2 else -1.0
			var r := wide * (1.0 + 0.30 * root * cos(5.0 * a + 0.7) + 0.05 * ridge + 0.05 * sin(3.0 * a + j * 0.9))
			row.append(Vector3(cos(a) * r + 0.05 * sin(y * 7.0), y - 0.5, sin(a) * r + 0.04 * sin(y * 5.0 + 1.0)))
			var tone := Color("7a6753") if i % 2 else Color("4a3b34")
			tones.append(tone.lerp(Color("5f6b3c"), 0.55 * root * float(i % 3 == 0)).darkened(0.12 * (0.5 + 0.5 * sin(j * 2.3 + i))))
		rows.append(row)
		cols.append(tones)
	sheet(rows, cols, BASE, true)
	return build()


func _canes(w: float) -> ArrayMesh:
	var many := int(w / 1.5)
	for k in many:
		var u := ((k + 0.5) / many - 0.5) * (w - 1.6)
		var dir := 1.0 if k % 2 else -1.0
		var top := 2.0 + 0.5 * sin(k * 2.7) + 0.35
		var z := 0.9 * sin(k * 3.7)
		var path := PackedVector3Array()
		for j in 11:
			var s := j / 10.0
			path.append(Vector3(u + dir * 1.9 * s, top * sin(PI * 0.88 * s) - 0.1, z + 0.7 * s * cos(k * 1.9) + 0.05 * sin(s * 11.0 + k)))
		_stem(path, 0.030, 0.010, Color("5a3a44") if k % 3 else Color("6b4b3c"), k, 5)
		for j in range(2, 10):
			var way := (path[j] - path[j - 1]).normalized()
			var out := way.cross(F.rotated(way, j * 2.1 + k)).normalized()
			turn(path[j] + out * 0.014, PackedVector2Array([Vector2(0.011, 0.0), Vector2(0.001, 0.055)]), Color("8c5a50"), 4, axis_basis((out + way * 0.4).normalized()))
			if j % 2:
				continue
			_heart(path[j], (out.cross(way) * (1.0 if j % 4 else -1.0) + U * 0.35 + way * 0.3).normalized() * (0.17 - 0.008 * j), U, Color("3f6d34").lerp(Color("74a146"), 0.5 + 0.5 * sin(j * 1.9 + k)))
	return build()


## A heart-shaped leaf from its stalk along d, face up toward `facing`.
func _heart(c: Vector3, d: Vector3, facing: Vector3, col: Color) -> void:
	var side := d.cross(facing).normalized()
	var n := side.cross(d).normalized()
	var long := d.length()
	var rows := []
	var cols := []
	for j in 5:
		var t: float = [-0.16, 0.10, 0.42, 0.74, 1.0][j]
		var w: float = long * [0.27, 0.46, 0.40, 0.19, 0.0][j]
		var at := c + d * maxf(t, 0.0) - n * long * 0.22 * t * t
		var lobe := d * (t if t < 0.0 else 0.0)
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 5:
			var s := i * 0.5 - 1.0
			row.append(at + side * w * s + n * w * 0.30 * absf(s) + lobe * absf(s))
			tone.append((col.lightened(0.20) if i == 2 else col.darkened(0.14 * (1.0 - absf(s)))).darkened(0.22 * (1.0 - t)))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
