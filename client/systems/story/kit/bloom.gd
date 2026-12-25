extends "res://systems/story/kit/posy.gd"
## What grows in chapter three's way (placed by flowers_beats.gd): the bough that hooks her hat in the wood; and in the grey
## field the red flower, too big for any flower, that holds the girl by the waist, and the shoots round their limbs: a
## flower, leaves and tendrils, nothing more.
##   Bloom.cup() → ArrayMesh          the flower round the node, +y up out of it (4 k triangles)
##   Bloom.shoot(limb) → ArrayMesh    a shoot round one limb of LIMBS, the limb's own axis along the bone's
##   Bloom.bough() → ArrayMesh        2.8 m of branch from the node up +y, four twigs, leaves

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
