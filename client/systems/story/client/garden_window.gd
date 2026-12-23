extends RefCounted
## The book window fronts the baked house, in the middle of its rear wall
## between the house's own two windows. Keep all visible surfaces in front
## of the plaster, and leave the seat clear.
const Art := preload("res://systems/world/atelier_mesh.gd")
const SILL := Vector3(0.062, 1.038, 0.372)
const NOTICE := Vector3(-1.04, 1.48, 0.224)
const SCORCH := Vector3(0.753, 1.48, 0.265)
const FACE := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
const OCHRE := Color("bd7441")
const WALNUT := Color("63332e")
const VERMILION := Color("a13d34")
const INK := Color("42354a")


## A window on the rear facade. Its books are on the garden side.
## Track a visible corner while the house hides the target. No checkpoint,
## progress bit or detour is required when coming from the garden itself.
static func approach(p: Vector3, sill: Vector3) -> Vector3:
	var center := sill + Vector3(0.0, 0.0, 8.25)
	var d := p - center
	if d.z < -8.46 or d.y > 4.0 or absf(d.x) > 34.0 or d.z > 34.0:
		return Vector3.INF
	if absf(d.x) < 7.98 and d.z < 8.1:
		return center + Vector3(0, 0, 10.85)
	var side := 1.0 if d.x > 0 else -1.0
	if d.z >= 8.1 and absf(d.x) < 8.91:
		return center + Vector3(side * 11.6, 0, 10.66)
	return center + Vector3(side * 10.6, 0, -11.0)


static func _stand(parent: Node3D, art: Art, title: String) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = title
	mesh.mesh = art.build()
	mesh.material_override = G.sys("world").details.material()
	parent.add_child(mesh)
	return mesh


static func _solid(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var s := CollisionShape3D.new()
	s.shape = shape
	s.position = pos
	body.add_child(s)


static func build(root: Node3D) -> void:
	var a := Art.new()
	# Ashlar and timber. A bullnose sill over two triangular corbels.
	a.block(Vector3(0, 0.894, 0.224), Vector3(1.69, 0.10, 0.51), Color("966444"))
	a.block(Vector3(0, 0.959, 0.253), Vector3(1.79, 0.046, 0.564), WALNUT)
	a.block(Vector3(0, 0.999, 0.252), Vector3(1.73, 0.035, 0.558), Color("dea36b"))
	a.block(Vector3(0, 0.961, 0.537), Vector3(1.72, 0.009, 0.007), Art.GILT, Basis.IDENTITY, Art.BRASS)
	a.block(Vector3(0, 1.529, 0.101), Vector3(1.58, 1.105, 0.19), Color("373448"))
	for i in 4:
		var x := (i - 1.5) * 0.342
		for j in 3:
			var p := Vector3(x, 1.184 + j * 0.328, 0.202)
			var col := Color("774753").lerp(Color("264064"), j * 0.47)
			a.block(p, Vector3(0.316, 0.316, 0.012), col)
			var stripe := p + Vector3(-0.02, 0.02, 0.007)
			a.face(stripe + Vector3(-0.115, 0.124, 0), stripe + Vector3(0.015, 0.124, 0),
				stripe + Vector3(-0.09, -0.035, 0), stripe + Vector3(-0.117, -0.04, 0), col.lightened(0.083))
	for i in 3:
		a.block(Vector3((i - 1) * 0.342, 1.524, 0.22), Vector3(0.034, 1.016, 0.048), OCHRE)
	for j in 2:
		a.block(Vector3(0, 1.349 + j * 0.328, 0.228), Vector3(1.43, 0.026, 0.045), Art.OAK)
	a.block(Vector3(0, 2.048, 0.13), Vector3(1.70, 0.095, 0.28), WALNUT)
	a.block(Vector3(0, 2.098, 0.129), Vector3(1.83, 0.044, 0.35), OCHRE)
	for s in [-1, 1]:
		var side := float(s)
		a.block(Vector3(side * 0.748, 1.528, 0.119), Vector3(0.129, 1.05, 0.29), Art.OAK)
		a.block(Vector3(side * 0.70, 1.528, 0.269), Vector3(0.021, 1.05, 0.026), OCHRE)
		a.beam(Vector3(side * 0.676, 0.49, 0.083), Vector3(side * 0.676, 0.879, 0.433), 0.08, WALNUT)
		a.block(Vector3(side * 0.676, 0.667, 0.082), Vector3(0.093, 0.442, 0.11), Art.OAK)
		_shutter(a, side)
		_lace(a, side)
	_letter(a)
	_books(a)
	_lamp(a)
	_bench(a)
	_stand(root, a, "LamplitWindow")
	var light := OmniLight3D.new()
	light.light_color = Color("ffd597")
	light.light_energy = 0.94
	light.omni_range = 3.65
	light.position = Vector3(0.504, 1.244, 0.556)
	light.distance_fade_enabled = true
	light.distance_fade_begin = 20.0
	light.distance_fade_length = 9.0
	root.add_child(light)
	var body := StaticBody3D.new()
	body.collision_mask = 0
	root.add_child(body)
	_solid(body, Vector3(1.78, 0.38, 0.548), Vector3(0, 1.025, 0.262))
	_solid(body, Vector3(2.94, 1.116, 0.305), Vector3(0, 1.545, 0.143))
	_solid(body, Vector3(1.66, 0.488, 0.384), Vector3(0, 0.244, 1.25))


static func _shutter(a: Art, s: float) -> void:
	var basis := Basis(Vector3.UP, -s * 0.125)
	var c := Vector3(1.137 * s, 1.529, 0.146)
	a.block(c, Vector3(0.64, 1.04, 0.058), WALNUT, basis)
	for j in 12:
		var p := c + basis * Vector3(0, (j - 5.5) * 0.07, 0.055)
		var col := VERMILION.lightened(0.047 * (j % 3))
		a.block(p, Vector3(0.539, 0.077, 0.023), col, basis * Basis(Vector3.RIGHT, -0.31))
	for side in [-1, 1]:
		a.block(c + basis * Vector3(0.286 * side, 0, 0.05), Vector3(0.068, 1.06, 0.061), Art.RED, basis)
		a.block(c + basis * Vector3(0, 0.474 * side, 0.05), Vector3(0.52, 0.092, 0.066), Art.RED, basis)
		var hinge := c + basis * Vector3(-s * 0.196, 0.474 * side, 0.093)
		a.block(hinge, Vector3(0.326, 0.046, 0.014), Art.IRON, basis)
		for p in [-1, 1]:
			a.bead(hinge + basis * Vector3(0.114 * p, 0, 0.01), 0.011, 0.011, Art.GILT, Art.BRASS)


static func _lace(a: Art, s: float) -> void:
	var prev: PackedVector3Array
	for j in 11:
		var t := float(j) / 10.0
		var r := Vector3((0.42 + t * 0.26) * s, 2.00, 0.253 + cos(t * TAU * 3) * 0.021)
		var u := Vector3((0.63 + 0.046 * t) * s, 1.51, 0.26 + cos(t * TAU * 3) * 0.009)
		var l := Vector3((0.53 + 0.13 * t) * s, 1.18 + sin(t * TAU * 3) * 0.021, r.z)
		var row := PackedVector3Array([r, r.lerp(u, 0.52) + Vector3(s * 0.04, 0, 0.052),
			u, u.lerp(l, 0.85), l])
		if j > 0:
			for k in range(1, row.size()):
				var color := Art.GILT if k == 4 else Color("ffedce").lerp(Color("c49585"), absf(sin(t * TAU * 1.5)) * 0.67)
				a.face(prev[k - 1], row[k - 1], row[k], prev[k], color)
		prev = row
	a.beam(Vector3(s * 0.605, 1.515, 0.285), Vector3(s * 0.71, 1.49, 0.268), 0.023, Art.RED)
	a.bead(Vector3(s * 0.614, 1.493, 0.297), 0.016, 0.016, Art.GILT, Art.BRASS)

static func _letter(a: Art) -> void:
	var basis := Basis(Vector3.UP, 0.125) * Basis(Vector3.BACK, -0.07)
	a.block(NOTICE, Vector3(0.255, 0.342, 0.009), Art.CREAM, basis)
	for sign_ in [-1, 1]:
		var pen := Vector3(0.11 * sign_, 0, 0.006)
		a.block(NOTICE + basis * pen, Vector3(0.003, 0.315, 0.002), OCHRE, basis)
	for j in 8:
		var length := 0.109 if j == 0 else 0.16 - (j * 7 % 4) * 0.014
		var pen := Vector3(0 if j == 0 else length * 0.5 - 0.082, 0.096 - j * 0.019, 0.006)
		a.block(NOTICE + basis * pen, Vector3(length, 0.010 if j == 0 else 0.003, 0.003), INK, basis)
	a.bead(NOTICE + basis * Vector3(0, 0.14, 0.008), 0.01, 0.01, Art.GILT, Art.BRASS)
	a.bead(NOTICE + basis * Vector3(0.057, -0.096, 0.009), 0.031, 0.031, VERMILION)
	for i in 9:
		var d := Vector3(cos(0.83 * i) * 0.029, sin(1.9 * i) * 0.084, 0.002)
		var burn := Color("47272d").lerp(Color("281f2c"), sin(i * 2.4) * 0.4 + 0.5)
		a.block(SCORCH + d, Vector3(0.018, 0.068 + i * 0.019, 0.003 + i * 0.0007), burn, Basis(Vector3.BACK, 0.088))


static func _books(a: Art) -> void:
	var covers := [Color("984036"), Color("245975"), Color("366158"), Color("b97632"), Color("664373")]
	var widths := [0.061, 0.070, 0.079, 0.069, 0.074]
	var left := -0.576
	for i in 5:
		var h := 0.261 + float((i * 3) % 5) * 0.012
		var w: float = widths[i]
		var y := 1.018 + h * 0.5
		var c := Vector3(left + w * 0.5, y, 0.368 + cos(2.1 * i) * 0.008)
		left += w + 0.009
		a.block(c, Vector3(w, h - 0.014, 0.167), Color("e1b880"))
		var col: Color = covers[i]
		for s in [-1, 1]:
			a.block(c + Vector3(w * s * 0.48, 0, 0), Vector3(0.007, h, 0.182), col)
		var spine := c + Vector3(0, 0, 0.089)
		a.block(spine, Vector3(w, h, 0.009), col)
		for edge in [0.356, 0.398, -0.377, -0.329, 0.18]:
			a.block(spine + Vector3(0, edge * h, 0.006), Vector3(w, 0.005, 0.004), Art.GILT, Basis.IDENTITY, Art.BRASS)
		a.block(spine + Vector3(0, 0, 0.008), Vector3(0.023, 0.023, 0.004), Art.CREAM, Basis(Vector3.BACK, PI / 4))
		for j in i + 1:
			var at := spine + Vector3((j - i * 0.5) * 0.009, -0.056, 0.006)
			a.block(at, Vector3(0.004, 0.02, 0.004), Art.GILT)
		if i == 1: # Stitches holding the second book together.
			for j in 8:
				a.beam(spine + Vector3(w * 0.52, 0.115 - j * 0.032, 0.008),
					spine + Vector3(w * 0.37, 0.11 - j * 0.032, 0.008), 0.002, Art.CREAM)
		if i == 2: # A pressed leaf still sticks out above the binding.
			var stem := c + Vector3(0, h * 0.5, 0.05)
			a.beam(stem, stem + Vector3(-0.02, 0.055, 0), 0.003, WALNUT)
			for j in 5:
				var p := stem + Vector3(-0.012, 0.037, 0.003)
				var d := Vector3.UP.rotated(Vector3.BACK, 0.67 * (j - 2) + 0.38)
				var side := d.cross(Vector3.BACK) * 0.009
				a.face(p, p + 0.017 * d + side, p + (0.043 - 0.006 * absf(j - 2)) * d,
					p + 0.017 * d - side, Color("d24e2d"))


static func _lamp(a: Art) -> void:
	var p := Vector3(0.508, 1.018, 0.382)
	a.lathe(p, PackedVector2Array([Vector2(0, 0), Vector2(0.096, 0), Vector2(0.084, 0.021),
		Vector2(0.053, 0.038), Vector2(0.083, 0.068), Vector2(0.068, 0.087), Vector2(0, 0.092)]),
		Color("865932"), 12, Art.BRASS)
	a.lathe(p, PackedVector2Array([Vector2(0.058, 0.08), Vector2(0.071, 0.132), Vector2(0.061, 0.21),
		Vector2(0.043, 0.238), Vector2(0.042, 0.283)]), Color("ffc779"), 12, Art.LAMP)
	a.lathe(p, PackedVector2Array([Vector2(0.0, 0.264), Vector2(0.082, 0.27), Vector2(0.066, 0.289),
		Vector2(0.04, 0.311), Vector2(0.027, 0.337), Vector2(0, 0.345)]), Art.SLATE, 12, Art.BRASS)
	for j in 5:
		var d := a.radial(TAU * j / 5 + 0.6)
		a.beam(p + 0.071 * d + 0.063 * Vector3.UP, p + 0.074 * d + 0.277 * Vector3.UP, 0.009, Art.IRON)
	a.hoop(p + Vector3.UP * 0.264, 0.075, 0.008, Art.GILT)
	a.hoop(p + Vector3.UP * 0.067, 0.082, 0.007, Art.GILT)
	a.hoop(p + Vector3.UP * 0.369, 0.042, 0.006, OCHRE, FACE)


static func _bench(a: Art) -> void:
	for j in 3:
		a.block(Vector3(0, 0.461, 1.25 + 0.13 * (j - 1)), Vector3(1.66, 0.052, 0.127), OCHRE.lightened(j * 0.065))
	a.block(Vector3(0, 0.182, 1.25), Vector3(1.367, 0.041, 0.043), WALNUT)
	for z in [-1, 1]:
		var rail := Vector3(0, 0.387, 1.25 + 0.112 * z)
		a.block(rail, Vector3(1.40, 0.094, 0.037), Art.OAK)
		for x in [-1, 1]:
			a.beam(rail + Vector3(0.61 * x, 0.067, 0), rail + Vector3(0.688 * x, -0.385, 0.019 * z), 0.063, WALNUT)
			a.beam(rail + Vector3(0.457 * x, -0.022, 0), rail + Vector3(0.645 * x, -0.231, 0), 0.028, OCHRE)
			a.bead(rail + Vector3(0.61 * x, 0, 0.027 * z), 0.017, 0.017, Art.GILT, Art.BRASS)
	for x in [-1, 1]:
		a.block(Vector3(x * 0.65, 0.174, 1.25), Vector3(0.041, 0.061, 0.262), Art.OAK)

## Manuscript in real space. The lines here are small gilt bands and
## lamp marks. The legible text has a separate, resolution-aware layout.
static func page(parent: Node3D) -> MeshInstance3D:
	var a := Art.new()
	var ivory := Color("efce8d")
	for i in 12:
		var y := (i - 6) * 0.024
		var lo := Vector3(0, y, _lift(y))
		var hi := Vector3(0, y + 0.024, _lift(y + 0.024))
		var d := Vector3.RIGHT * 0.117
		a.face(lo - d, lo + d, hi + d, hi - d, ivory, Art.LAMP)
		for s in [-1, 1]:
			var edge := d * 0.903 * float(s) + Vector3.BACK * 0.001
			var w := Vector3.RIGHT * 0.002
			a.face(lo + edge - w, lo + edge + w, hi + edge + w, hi + edge - w, OCHRE)
	# Broken washes, a winding dotted road and the seal drawn with raised
	# pigment. The illustration follows the same bend as the paper.
	for j in 8:
		var y := -0.084 + j * 0.0141
		var x := -0.082
		for k in 6:
			var width := 0.006 + ((5 * k + j * 7) % 8) * 0.004
			var end := minf(0.081 if j >= 3 else 0.024, x + width)
			a.block(Vector3((x + end) * 0.5, y, _lift(y) + 0.002),
				Vector3(end - x, 0.0025, 0.001), INK)
			x = end + 0.003
			if x > (0.079 if j >= 3 else 0.022):
				break
	var seal := Vector3(0.062, -0.082, _lift(-0.082) + 0.003)
	a.block(seal, Vector3(0.033, 0.033, 0.002), VERMILION)
	for i in 3:
		var at := seal + Vector3((i - 1) * 0.007, 0, 0.002)
		a.block(at, Vector3(0.002, 0.020, 0.002), Art.CREAM)
	for ridge in 2:
		var height := 0.059 if ridge == 0 else 0.047
		var ink := Color("60778a") if ridge == 0 else Color("273757")
		var depth := 0.0022 + ridge * 0.0021
		var last := _stroke(-0.087, height, depth)
		for j in 18:
			var x := (j + 1) * 0.0097 - 0.087
			var next := _stroke(x, maxf(0.036, height + 0.017 * sin(j * 0.75) + 0.015 * sin(j * 1.235 + ridge)), depth)
			a.face(_stroke(last.x, 0.035, depth), _stroke(next.x, 0.035, depth), next, last, ink)
			last = next
	for i in 7:
		var x := sin(i * 2.67) * 0.034
		var y := 0.039 + i * 0.0085
		a.block(_stroke(x, y, 0.007), Vector3(0.008, 0.008, 0.002), OCHRE, Basis(Vector3.BACK, PI / 4))
		a.block(_stroke(x, y, 0.009), Vector3(0.004, 0.004, 0.002), Art.CREAM, Basis(Vector3.BACK, PI / 4), Art.LAMP)
	a.beam(Vector3(0.062, -0.077, 0.014), Vector3(0.072, -0.169, 0.012), 0.013, Art.RED, Art.BASE, 0.002)
	var mesh := _stand(parent, a, "BorrowedLight")
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh


static func guide(leaf: Node3D) -> MeshInstance3D:
	var a := Art.new()
	for i in 8:
		var b := Basis(Vector3.BACK, TAU * i / 8.0)
		var c := b * Vector3(0.242 + (i % 3) * 0.059, 0, 0.033)
		var h := Vector3.UP * (0.023 + (i % 3) * 0.012)
		var r := Vector3.RIGHT * 0.013
		a.face(c + h, c + r, c - h, c - r, Color("ffd66b"), Art.LAMP)
		a.face(c + r * 2.4, c + h * 0.16, c - r * 2.4, c - h * 0.16, Art.CREAM, Art.LAMP)
	var lights := _stand(leaf, a, "ReadingLights")
	lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lights.visible = false
	return lights


static func _stroke(x: float, y: float, depth: float) -> Vector3:
	return Vector3(x, y, _lift(y) + depth)


static func _lift(y: float) -> float:
	return 0.009 * cos(y * 21.0) + 0.005 * sin(y * 33.0)


static func close_up(root: Node3D, subject: String) -> Dictionary:
	var aim := Vector3(0, 1.268, 0.347)
	var eye := Vector3(0.062, 1.438, 1.375)
	var fov := 40.0
	match subject:
		"page":
			# The illuminated sheet is to the left of the reading copy.
			aim = SILL + Vector3(0.152, -0.052, 0.012)
			eye = SILL + Vector3(0.09, 0.543, 0.383)
			fov = 43.0
		"shelf":
			aim = Vector3(-0.31, 1.169, 0.422)
			eye = Vector3(-0.06, 1.309, 1.011)
			fov = 39.0
		"scorch":
			aim = SCORCH + Vector3.DOWN * 0.046
			eye = SCORCH + Vector3(-0.21, 0.081, 0.753)
		"notice":
			aim = NOTICE + Vector3.DOWN * 0.055
			eye = NOTICE + Vector3(0.189, 0.074, 0.822)
		"volumes":
			# The menu appears on the left. Leave the books in view on the right.
			aim = Vector3(-0.61, 1.136, 0.434)
			eye = Vector3(-0.5, 1.424, 1.492)
	return {"eye": root.to_global(eye), "aim": root.to_global(aim), "fov": fov}
