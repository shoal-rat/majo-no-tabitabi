extends "res://systems/story/client/cottage_joinery.gd"
## Six specimens. The same three pairs appear in the sketchbook, the
## field and the journal. Nothing in the clearing marks a correct answer.
const BUD := Color("fbebbd")
const HONEY := Color("efa548")
const CARMINE := Color("de4b41")
const BELL := Color("fffcf0")
const REED := Color("78a43f")
const JADE := Color("378654")
const MINT := Color("acd96a")
const INK := Color("486751")
const BARK := Color("915741")
const PAGE := Color("ffe9b9")
const STEM := Color("64953d")
const SAMPLES := ["garlic", "sorrel", "chick", "lily", "arum", "pimp"]
const CLUSTERS := ["chick", "pimp"]


## A creased blade with taper, lobes at the heel and a raised midrib.
## The two horns of the sorrel point back down the stem. The arum rolls
## out into rounded shoulders instead.
func _blade(p: Vector3, dir: Vector3, span: float, base: Color, form := "", bow := 0.02) -> void:
	var axis := dir.normalized()
	var across := U.cross(axis).normalized()
	var normal := axis.cross(across).normalized()
	var rim := base.lerp(MINT, 0.46)
	var last: PackedVector3Array
	var vein := PackedVector3Array()
	var cuts := 10 if form != "" else 6
	for i in cuts + 1:
		var t := float(i) / cuts
		var wave := sin(PI * t)
		var width := pow(maxf(0.0, wave), 0.74) * (1.14 - 0.32 * t)
		var tail := 0.0
		if form == "sorrel":
			width = [0.12, 0.98, 0.78, 0.62, 0.61, 0.62, 0.60, 0.51, 0.36, 0.19, 0.012][i]
			tail = [0.0, -0.29, -0.112, -0.018, 0, 0, 0, 0, 0, 0, 0][i]
		elif form == "arum":
			width = [0.08, 0.57, 0.90, 1.0, 0.99, 0.94, 0.83, 0.68, 0.49, 0.28, 0.012][i]
			tail = -0.12 * sin(TAU * clampf(t, 0.0, 0.5))
		elif form == "garlic":
			width *= smoothstep(0.0, 0.29, t)
		var center := p + dir * t + normal * (bow * wave)
		var half := span * maxf(0.009, width)
		var row := PackedVector3Array()
		for q: float in [-1, -0.38, 0, 0.38, 1]:
			var h := half * (1.0 - absf(q)) * 0.167 + 0.064 * q * half * sin(7.7 * t)
			row.append(center + across * (q * half) + normal * h + dir * (tail * absf(q)))
		vein.append(row[2] + normal * 0.0007)
		if i:
			for j in 4:
				var light := rim if j in [1, 2] else base
				var hue := light.darkened(0.092 if j >= 2 else 0.0)
				var fresh := hue.lerp(MINT, 0.25 * t)
				gradient(last[j], last[j+1], row[j+1], row[j], hue, fresh)
		if i in [3, 5, 7] and form != "":
			for hand in [0, 4]:
				var end := row[2].lerp(row[hand], 0.82) + axis * (0.157 * span)
				cord([row[2], row[2].lerp(end, 0.5) + normal * 0.0012, end], 0.00092, rim, BASE, 3)
		last = row
	cord(vein, clampf(0.029 * span, 0.0008, 0.0025), MINT, BASE, 4)


## Curled, forked or rounded corollas, never a camera-facing disc.
func _star(at: Vector3, n: int, length: float, facing: Vector3, tone: Color, split := false) -> void:
	var frame := axis_basis(facing.normalized())
	var middle := at + frame.y * length * 0.14
	for j in n:
		var axis := frame * radial(TAU * j / n + 0.44)
		var side := axis.cross(frame.y)
		var heel := at + axis * length * 0.10
		var tip := at + axis * length + frame.y * length * (0.16 + 0.10 * cos(j * 2.4))
		var joint := heel.lerp(tip, 0.62) - frame.y * length * 0.081
		var width := length * (0.29 if split else 0.36)
		for edge: float in [-1, 1]:
			var wing := side * edge * width
			var notch := joint.lerp(tip, 0.24 if split else 1.0)
			gradient(heel, heel + wing * 0.2, joint + wing, joint, tone.darkened(0.17), tone)
			face(joint, joint + wing, tip + wing * 0.71 - axis * (0.13 * length), notch, tone)
	bead(middle, length * 0.236, length * 0.13, HONEY)


func _woodland(kind: String) -> void:
	var garlic := kind == "garlic"
	for j in (7 if garlic else 5):
		var out := radial(2.42 * j + (0.37 if garlic else 0.02))
		var root := U * 0.023 + out * 0.035
		var start := root + out * 0.036 + U * 0.085
		cord([root - U * 0.054, start], 0.007, REED)
		var d := out * (0.208 + 0.042 * cos(4.0 * j)) + U * (0.179 + sin(3.57 * j) * 0.065)
		_blade(start, d, 0.066 if garlic else 0.088, JADE if garlic else Color("367959"), kind, 0.042)
	if garlic:
		for j in 2:
			var at := Vector3(-0.094 + 0.177 * j, 0.455 - j * 0.095, 0.021 - j * 0.073)
			cord([Vector3.ZERO, U * 0.22 + at * 0.21, at], 0.0058, REED)
			for k in 13:
				var n := (radial(2.4 * k) * sqrt(k / 13.0) + U * (1.02 - 0.087 * k)).normalized()
				var floret := at + n * 0.071
				cord([at, floret], 0.0019, MINT, BASE, 3)
				_star(floret, 6, 0.029, n, BELL)
	else:
		for j in 2:
			var spine := PackedVector3Array([Vector3(-0.04, -0.03, 0), U * 0.267])
			for i in 6:
				var t := i * 0.20
				var curl := 0.046 + t * t * 0.193
				var p := Vector3((1.0 if j else -1.0) * curl, 0.303 + 0.165 * sin(1.93 * t) - j * 0.031, 0.116 - 0.232 * j)
				spine.append(p)
				var at := p + Vector3((1 if j else -1) * 0.044, -0.032, 0.025 * sin(4.4 * i))
				cord([p, p.lerp(at, 0.57) + U * 0.021, at], 0.0024, REED)
				lathe(at, [Vector2(0.023, -0.039), Vector2(0.017, -0.035), Vector2(0.022, -0.022),
					Vector2(0.019, -0.009), Vector2(0.008, 0.0), Vector2(0.001, 0.0)], BELL, 10)
				for k in 6:
					bead(at + radial(TAU * k / 6) * 0.018 - U * 0.039, 0.0055, 0.004, BUD)
			cord(spine, 0.0046, REED)


func _blades(kind: String) -> void:
	var dart := kind == "sorrel"
	for j in 7:
		var dir := radial(0.13 + 2.4 * j)
		var start := dir * 0.079 + U * (0.164 + 0.044 * sin(2.93 * j))
		var end := dir * (0.182 + 0.064 * cos(1.71 * j)) + U * (0.091 + 0.092 * sin(2.21 * j))
		if j == 6:
			start = U * 0.221
			end = dir * 0.187 + U * 0.232
		else:
			start.y *= 0.79
			end.y *= 0.78
		cord([U * -0.03, 0.38 * start, start], 0.006, Color("c16e42") if dart else Color("7ea44b"))
		var hue := Color("7aaa40") if dart else Color("317c59")
		var width := 0.089 if dart else 0.126
		_blade(start, end, width * (1.14 if j == 6 else 0.84), hue.darkened(0.042 * (j % 4)), kind, 0.021)


func _creeper(kind: String) -> void:
	var star := kind == "chick"
	for j in 7:
		var dir := radial(2.39 * j)
		var side := U.cross(dir)
		var tip := dir * (0.25 + 0.037 * cos(4.67 * j)) + U * (0.205 + 0.056 * sin(2.37 * j))
		var mid := tip * 0.62 - U * 0.048
		cord([-U * 0.017, mid, tip], 0.005, REED)
		for s: float in [-1, 1]:
			_blade(mid, side * (0.086 * s) + U * 0.084, 0.038, JADE, "", 0.01)
			_blade(tip.lerp(mid, 0.34), side * (0.061 * s) + dir * 0.025 + U * 0.023, 0.034, JADE, "", 0.012)
		_star(tip, 5, 0.061 if star else 0.057, U + dir * 0.54, BELL if star else CARMINE, star)
		if star:
			for n in 8:
				var p := mid.lerp(tip, 0.31 + n * 0.071) + side * 0.004
				cord([p, p + U * 0.003 + side * 0.007], 0.00073, BUD, BASE, 3)


## The low twisted ties are made of the same ribbon as the bookmark.
## They identify a study patch from above without giving away the pair.
func specimen(kind: String, on: Node3D) -> void:
	match kind:
		"garlic", "lily": _woodland(kind)
		"sorrel", "arum": _blades(kind)
		_: _creeper(kind)
	for i in 10:
		var p := radial(2.38 * i) * (0.26 + 0.086 * sin(4.46 * i))
		bead(p, 0.021 + 0.011 * cos(i * 5.32), 0.023, Color("ad9266") if i % 2 else Color("dfc695"))
	var stake := Vector3(-0.324, 0, -0.16)
	var top := stake + Vector3(0.037, 0.393, 0)
	beam(stake - U * 0.06, top, 0.024, BARK)
	bead(top, 0.017, 0.009, GILT)
	var a := top - U * 0.032
	hoop(a, 0.017, 0.0062, RED)
	var b := a - U * 0.026 + Vector3(-0.085, 0, 0.019)
	face(a, b, b + Vector3(-0.018, -0.039, 0), a - U * 0.022, RED, SILK)
	face(a, a - F * 0.079, a - F * 0.069 - U * 0.041, a - U * 0.026, RED, SILK)
	put(on, "WildLeaves").visibility_range_end = 36.0
	Look.grass_hold(on, Vector3(0.601, 0.05, 0.555))


func _sample(leaf_id: int, p: Vector3) -> void:
	var a := p + Vector3(-0.027, 0, 0.036)
	var mid := p + Vector3(0, 0, 0.004)
	var end := p + Vector3(0.026, 0, -0.042)
	cord([a, mid, end], 0.0016, INK, BASE, 4)
	match leaf_id:
		0, 3:
			for hand: float in [-1, 1]:
				_blade(mid.lerp(a, 0.45), Vector3(0.052 * hand, 0.0007, -0.041), 0.012, INK, "", 0.0008)
			for i in 5:
				if leaf_id == 0:
					var ray := end + radial(i * TAU / 5.0) * 0.014
					bead(ray, 0.011, 0.001, INK)
					_star(ray + U * 0.002, 5, 0.011, U, BELL)
				else:
					var bell := end + Vector3(0.024, 0.001, i * 0.012)
					bead(bell, 0.0081, 0.001, INK)
					bead(bell + U * 0.001, 0.0058, 0.002, BELL)
		1, 4:
			_blade(mid.lerp(a, 0.23) + U * 0.002, Vector3(0.043, 0, -0.057), 0.029, JADE,
				"sorrel" if leaf_id == 1 else "arum", 0.001)
		_:
			for i in 3:
				_blade(mid, Vector3(-0.044 + 0.047 * i, 0, (0.023 if i else -0.023)), 0.012, JADE, "", 0.001)
			bead(mid.lerp(end, 0.67) + U * 0.002, 0.024, 0.0012, INK)
			_star(mid.lerp(end, 0.67) + U * 0.004, 5, 0.023, U, BELL if leaf_id == 2 else CARMINE, leaf_id == 2)


func book(root: Node3D) -> void:
	# A leather case and an open copper-bound folio. The three
	# pressed leaves face their three counterparts across the spine.
	block(U * 0.061, Vector3(0.536, 0.18, 0.427), BARK, Basis(U, -0.095))
	block(U * 0.132, Vector3(0.55, 0.037, 0.449), OAK, Basis(U, -0.095))
	block(U * 0.163, Vector3(0.632, 0.019, 0.443), TEAL)
	for s: float in [-1, 1]:
		var p := U * 0.184 + R * (0.154 * s)
		block(p, Vector3(0.295, 0.026, 0.415), PAGE)
		for j in 3:
			block(p - U * (0.01 - 0.007 * j), Vector3(0.296, 0.0012, 0.416), ROPE)
		block(p + U * 0.014, Vector3(0.288, 0.004, 0.412), CREAM)
		for edge: float in [-1, 1]:
			var q := p + Vector3(0.145 * s, -0.007, edge * 0.204)
			block(q, Vector3(0.037, 0.008, 0.036), GILT)
			beam(p + Vector3(0.13, 0.017, edge * 0.191), p + Vector3(-0.13, 0.017, edge * 0.191), 0.002, ROPE)
		for j in 3:
			var c := p + Vector3(-0.036, 0.019, (j - 1) * 0.122)
			_sample(j if s < 0 else j + 3, c)
			if s > 0:
				for diagonal: float in [-1, 1]:
					block(c + Vector3(0.109, 0.003, 0.041), Vector3(0.037, 0.002, 0.0043), RED, Basis(U, diagonal * 0.78))
			for k in 4:
				var start := c + Vector3(0.089, 0, -0.029 + k * 0.017)
				beam(start, start + R * (0.057 + 0.016 * sin(7.1 * k + j)), 0.0029, RED if k == 0 else INK)
	for j in 7:
		hoop(U * 0.19 + F * ((j - 3) * 0.058), 0.016, 0.0027, GILT, Basis(R, PI * 0.5), 10)
	var tab := Vector3(0.109, 0.199, 0.209)
	block(tab - F * 0.045 + U * 0.003, Vector3(0.024, 0.003, 0.11), RED)
	beam(tab + F * 0.007, tab + Vector3(0.014, -0.154, 0.041), 0.016, RED)
	bead(tab + Vector3(0.014, -0.154, 0.041), 0.017, 0.018, GILT)
	# A dipped quill marks the reading spot above the long grass.
	var jar := Vector3(0.35, 0.05, 0.059)
	lathe(jar, [Vector2(0.061, -0.086), Vector2(0.084, 0.048), Vector2(0.049, 0.08),
		Vector2(0.044, 0.117), Vector2(0.049, 0.125), Vector2(0.025, 0.125)], TEAL, 14)
	hoop(jar + U * 0.119, 0.044, 0.004, GILT)
	var nib := jar + U * 0.111
	var tip := nib + Vector3(0.124, 0.558, -0.085)
	var side := Vector3(0.94, -0.2, 0.35)
	cord([nib, nib.lerp(tip, 0.45) + F * 0.032, tip], 0.004, GILT)
	for i in 15:
		var t := 0.26 + 0.045 * i
		var pen := nib.lerp(tip, t) + F * (0.023 * (1.0 - t))
		var reach := sin((t - 0.19) * 3.86)
		for s: float in [-1, 1]:
			var wing := side * (0.069 * s * reach) + U * (0.057 * reach)
			gradient(pen, nib.lerp(tip, t + 0.051) + F * (0.023 * (0.95 - t)), pen + wing + U * 0.035, pen + wing, BUD, BELL)
	put(root, "Pressings")
	Look.grass_hold(root, Vector3(0.691, 0.05, 0.61))


## Keep the subject in the top two thirds, leaving the choice stack
## unobstructed. A portrait window takes a step back before cropping.
static func detail(subject: Node3D, kind := "") -> Dictionary:
	if not is_instance_valid(subject):
		return {}
	var lens = G.sys("camera")
	if not lens or not lens.cam:
		return {}
	var size: Vector2 = lens.cam.get_viewport().get_visible_rect().size
	var wide := size.x / maxf(1.0, size.y)
	var book_shot := kind == ""
	var scale := clampf((1.27 if book_shot else 1.18) / maxf(0.2, wide), 1.0, 3.1)
	var close := kind in CLUSTERS
	var point := subject.global_position
	var shoots := kind in ["garlic", "lily"]
	var direct := (-1.18 if kind in ["sorrel", "arum"] else 0.04)
	var angles := [0.0, -0.21, 0.27] if book_shot else [direct, -0.92, 1.94, 2.71, 0.45]
	for yaw: float in angles:
		var forward := Basis(U, yaw)
		var rise := 0.781 if book_shot else (0.837 if close else 0.684)
		var offset := 0.381 if book_shot else (0.688 if close else 0.945)
		var focus := point + U * (0.197 if book_shot else (0.165 if close else (0.287 if shoots else 0.245)))
		var eye := focus + forward * Vector3(0, rise, offset) * scale
		var aim := focus + forward * (Vector3(0, -offset, rise).normalized() * ((0.078 if shoots else 0.105) * scale))
		if not lens.dialogue_blocked(focus, eye):
			return {"eye": eye, "aim": aim, "object_only": true, "fov": 41.0 if book_shot or shoots else 39.0}
	return {}
