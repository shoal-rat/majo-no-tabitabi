extends RefCounted
## Little day geckos. The local +Z axis points to the nose and the pads
## touch the XZ plane. One surface for the animal and the moth it watches.
const Shape := preload("res://systems/world/atelier_mesh.gd")
const Paint := preload("res://systems/story/client/day_gecko.gdshader")
const DARK := Color("144658")
const SEA := Color("29bbaa")
const LIME := Color("aad84d")
const WARM := Color("ffbf43")
const CREAM := Color("fff3ac")
const INK := Color("251b38")
const ROSE := Color("d94c30")
const MOTH := 4
# z, spine x, height, half width, radius in the other axis (mm).
const BODY := [
	[-224,63,8,1,1], [-217,44,10,5,4], [-204,26,12,8,7],
	[-187,16,15,11,10], [-161,18,16,14,12], [-135,20,18,16,14],
	[-106,11,20,18,15], [-85,4,22,22,16], [-64,0,24,28,19],
	[-49,0,25,32,21], [-22,0,26,36,23], [7,0,28,37,24],
	[29,0,29,34,25], [56,0,31,32,24], [72,0,33,26,22],
	[87,0,35,28,22], [103,0,36,39,26], [121,0,35,38,25],
	[141,0,32,29,20], [155,0,32,15,13], [158,0,32,1,1]]
const SIDES := 16


static func _at(j: int, n: int, extra := 0.0) -> Vector3:
	var seg: Array = BODY[j]
	var a := TAU * n / SIDES
	return Vector3(seg[1] + sin(a) * (seg[3] + extra), seg[2] + cos(a) * (seg[4] + extra), seg[0]) * 0.001


static func _shade(j: int, i: int) -> Color:
	var band := mini(i, SIDES - 1 - i)
	if j < 6:
		return [WARM, DARK, CREAM, SEA, DARK, LIME][j]
	if band > 4:
		return CREAM.darkened(0.11 if band > 5 else 0.0)
	if band == 4:
		return DARK
	if band == 3:
		return WARM if j > 14 else CREAM
	if band == 2:
		return SEA
	if band == 0 and j in [8, 11, 13]:
		return ROSE
	if j == 16 and band == 1:
		return WARM
	return LIME if j < 14 else LIME.lerp(WARM, 0.28)


static func _foot(a: Shape, side: float, front: float) -> void:
	var shoulder := Vector3(0.021 * side, 0.029, 0.053 * front)
	var elbow := Vector3(0.062 * side, 0.017, 0.037 * front)
	var pad := Vector3(0.082 * side, 0.007, 0.075 * front)
	a.cord(PackedVector3Array([shoulder, shoulder.lerp(elbow, 0.67), elbow, pad]), 0.0105, SEA, 0, 7)
	a.bead(elbow + Vector3.UP * 0.003, 0.0113, 0.0108, LIME)
	a.bead(pad, 0.0117, 0.007, WARM)
	for j in 5:
		var angle := (j - 2) * 0.432 + 0.51
		var d := Vector3(side * sin(angle), 0.0, front * cos(angle))
		var toe := pad + d * (0.034 - 0.004 * absf(j - 2)) - Vector3.UP * 0.003
		a.cord(PackedVector3Array([pad, toe]), 0.0026, WARM, 0, 4)
		a.bead(toe, 0.0042, 0.0031, CREAM)


static func _wing(a: Shape, s: float) -> void:
	# Two cream-edged leaves on each side. The hinge stays at the
	# thorax while each outer cell follows its own folded trajectory.
	var c := Vector3.ZERO
	var tip := Vector3(0.064 * s, 0, -0.024)
	var lo := Vector3(0.027 * s, 0, -0.031)
	var hi := Vector3(0.041 * s, 0, 0.009)
	a.face(c, lo, tip, hi, Color("fff5c3"), MOTH)
	a.face(c, hi, Vector3(0.038 * s, 0, 0.038), Vector3(0.01 * s, 0, 0.028), WARM, MOTH)
	a.face(c, lo * 0.77, tip * 0.78, hi * 0.73, WARM, MOTH, 1.0, 1.0)


static func animal() -> ArrayMesh:
	var a := Shape.new()
	for j in BODY.size() - 1:
		for i in SIDES:
			a.face(_at(j, i), _at(j + 1, i), _at(j + 1, i + 1), _at(j, i + 1), _shade(j, i))
	for side in [-1.0, 1.0]:
		_foot(a, side, -1.0)
		_foot(a, side, 1.0)
		var eye := Vector3(side * 0.031, 0.049, 0.119)
		a.bead(eye, 0.016, 0.015, DARK)
		a.bead(eye + Vector3(side * 0.003, 0.004, 0.002), 0.014, 0.013, WARM)
		a.bead(eye + Vector3(side * 0.006, 0.008, 0.006), 0.0094, 0.0096, INK)
		a.bead(eye + Vector3(side * 0.008, 0.014, 0.009), 0.0037, 0.004, Color.WHITE)
		a.bead(Vector3(side * 0.013,0.044,0.148), 0.0026, 0.002, DARK)
		for j in [8, 10, 12, 14]:
			a.bead(_at(j, 2 * side, 1.0), 0.0058, 0.0053, CREAM)
		a.cord(PackedVector3Array([Vector3(side * 0.033, 0.029, 0.127), Vector3(side * 0.023, 0.028, 0.148),
			Vector3(0, 0.027, 0.157)]), 0.0017, DARK, 0, 4)
		_wing(a, side)
	var mesh := a.build()
	var m := ShaderMaterial.new()
	m.shader = Paint
	mesh.surface_set_material(0, m)
	return mesh


## A dry imprint where the damp plank pressed the grass down. Put the
## darker litter beneath the *whole* little runway, not under each foot
## every frame. Loose leaves at the rim break up the contact edge.
static func hollow(parent: Node3D, at: Vector3, frame: Basis) -> MeshInstance3D:
	var a := Shape.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 10927
	var d := Vector3.ZERO
	var pts := PackedVector3Array()
	var leaves := [Color("c99a54"), Color("dba858"), Color("ce8949"), Color("ece08c"), Color("8c613f")]
	const N := 47
	for j in N:
		var x := TAU * j / N
		var f := 0.5 + 0.5 * sin(x)
		var point := Vector3(0.24 + 0.74 * sin(x), 0.0, cos(x) * (0.32 + 0.45 * f))
		point.z += 0.065 * sin(3.0 * x)
		pts.append(point * rng.randf_range(0.79, 1.08))
	for j in N:
		var v := pts[j]
		var w := pts[(j + 1) % N]
		var edge := Shape.U * 0.011
		var inside := Color("665039")
		var rim := Color("628942").lerp(Color("9a853d"), rng.randf_range(0.05, 0.67))
		var v1 := v * 0.55 + edge * 0.9
		var w1 := w * 0.55 + edge * 0.9
		var v2 := v + edge * 0.46
		var w2 := w + edge * 0.46
		a.face(d + edge, v1, (v1 + w1) * 0.5, w1, inside)
		a.gradient(v2, w2, w1, v1, rim, inside)
		a.gradient(v * 1.25 - edge, w * 1.25 - edge, w2, v2, Color("579b3f"), rim)
		# Tufts bent outwards from under the board, roots still in the soil.
		for k in 6:
			var out := v.lerp(w, rng.randf()).normalized()
			var base := v.lerp(w, rng.randf()) * rng.randf_range(0.80, 1.29)
			var tip := out * rng.randf_range(0.035, 0.14) + Shape.U * rng.randf_range(0.026, 0.087)
			a.leaf(base, tip, rng.randf_range(0.006,0.015), Color("638f31").lerp(Color("abbf47"), rng.randf()), -out)
			if k == 1 and j % 3 == 2:
				a.bead(base, 0.031, 0.017, Color("8b8161"))
		for i in 1 + (j % 4):
			var dir := a.radial(rng.randf_range(-PI, PI))
			var density := 0.81 + 0.32 * sin(j * 0.78)
			var scatter := v * rng.randf_range(density * 0.77, density * 1.39) + edge
			var width := rng.randf_range(0.013, 0.044)
			if absf(scatter.z) < 0.26 and absf(scatter.x) < 0.5:
				continue
			a.leaf(scatter, dir * width * 3.2 + edge, width, leaves[rng.randi_range(0, 4)], Shape.U)
			if i == 0:
				a.beam(scatter, scatter - dir * width, 0.0045, Color("88532f"))
		for i in 3:
			var p := v * rng.randf_range(0.07, 0.85) + edge
			a.beam(p, p + a.radial(j + i * 0.4) * rng.randf_range(0.036,0.12), 0.0041,
				Color("a97441") if i == 2 else Color("54422e"))
	var node := MeshInstance3D.new()
	node.mesh = a.build()
	node.material_override = Look.toon(Color.WHITE, {"vertex_color": true})
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	node.transform = Transform3D(frame, at)
	return node


## A fraying golden knot loops twice around the *movable* plank. Keep it
## under the rigid body, never on a stationary copy of the object.
static func lash(part: CraftPart) -> MeshInstance3D:
	var a := Shape.new()
	var y: float = part.half.y + 0.005
	var x: float = part.half.x + 0.005
	for z in [-0.38, -0.305]:
		a.cord(PackedVector3Array([Vector3(-x,-y,z), Vector3(-x,y,z), Vector3(x,y,z), Vector3(x,-y,z),
			Vector3(-x,-y,z)]), 0.014, DARK, 0, 7)
		a.cord(PackedVector3Array([Vector3(-x,y + 0.012,z), Vector3(x,y + 0.012,z)]), 0.009, CREAM)
	for s in [-1, 1]:
		var root := Vector3(0, y + 0.025, -0.345)
		var path := PackedVector3Array()
		for j in 15:
			var u := TAU * j / 14
			path.append(root + Vector3(s * 0.069 * (1.0 - cos(u)), 0.046 * (1.0 - cos(u)) + 0.012 * sin(u), 0.052 * sin(u)))
		a.cord(path, 0.012, WARM)
		a.cord(PackedVector3Array([root, root + Vector3(s * 0.065, 0.013, 0.112),
			root + Vector3(s * 0.053, 0, 0.187)]), 0.011, WARM)
		a.bead(root + Vector3(s * 0.053, 0, 0.187), 0.019, 0.018, CREAM)
	a.bead(Vector3(0,y + 0.037,-0.345), 0.04, 0.035, SEA)
	var decor := MeshInstance3D.new()
	decor.mesh = a.build()
	decor.material_override = Look.toon(Color.WHITE, {"vertex_color": true})
	part.add_child(decor)
	return decor
