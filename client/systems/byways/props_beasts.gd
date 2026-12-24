extends "res://systems/byways/props.gd"
## props_beasts — the animals of the byways that nobody else has a model of: a magpie with a blue tail, seals, a swarm of
## bees. Their skins are drawn round a line, ring by ring (loft), with smooth normals and painted markings; what moves
## (wings, a neck, a jaw) is a node of its own. All of them look along +z.

const AZURE := Color("5a9fd8")
const AZURE_DEEP := Color("35689f")
const CAP := Color("2a2633")
const DOWN := Color("e3d3cb")
const COAT := Color("8d97a8")
const COAT_PALE := Color("e6e6e2")

const BEES := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float spread = 1.0;
uniform float hurry = 1.0;
varying float part;
varying float wing;
float h(float n) { return fract(sin(n * 91.17) * 4375.5); }
void vertex() {
	float id = float(INSTANCE_ID);
	float t = TIME * hurry * (1.4 + 1.3 * h(id)) + h(id + 7.0) * 60.0;
	vec3 r = vec3(0.35 + 0.65 * h(id + 1.0), 0.30 + 0.55 * h(id + 2.0), 0.35 + 0.65 * h(id + 3.0)) * spread;
	vec3 c = vec3(sin(t + h(id + 4.0) * 6.3), sin(t * 1.37 + h(id + 5.0) * 6.3), cos(t * 0.91 + h(id + 6.0) * 6.3)) * r;
	c += 0.05 * spread * vec3(sin(t * 9.0), cos(t * 11.0), sin(t * 7.3));
	vec3 v = vec3(cos(t + h(id + 4.0) * 6.3), 0.0, -sin(t * 0.91 + h(id + 6.0) * 6.3));
	float a = atan(v.x, v.z);
	part = COLOR.a;
	wing = COLOR.b;
	vec3 p = VERTEX;
	p.y += (1.0 - part) * abs(p.x) * 1.1 * sin(TIME * 70.0 + id);
	VERTEX = c + vec3(p.x * cos(a) + p.z * sin(a), p.y, -p.x * sin(a) + p.z * cos(a));
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = mix(0.55, 1.0, part);
}"""


## A skin round a line: rings = [[centre, half width, half height, colour above, colour below], …]. `marks` (optional) turns
## a colour into the one at (ring, angle).
static func loft(k, rings: Array, n := 14, kind := 0, marks := Callable()) -> void:
	var first: int = k._p.size()
	var m := rings.size()
	for j in m:
		var r: Array = rings[j]
		var a: Array = rings[maxi(j - 1, 0)]
		var b: Array = rings[mini(j + 1, m - 1)]
		var t: Vector3 = (b[0] - a[0]).normalized()
		var x := U.cross(t)
		x = x.normalized() if x.length_squared() > 0.12 else (R - t * t.x).normalized()   # a line that goes up
		var y := t.cross(x)
		var run: float = maxf(0.001, (b[0] - a[0]).length())
		var slope: float = ((b[1] + b[2]) - (a[1] + a[2])) * 0.5 / run
		for i in n:
			var w := TAU * i / n
			var c := cos(w)
			var s := sin(w)
			var normal: Vector3 = (x * c * r[2] + y * s * r[1]).normalized()
			normal = (normal - t * slope).normalized()
			var col: Color = (r[4] as Color).lerp(r[3], smoothstep(-0.45, 0.35, s))
			if marks.is_valid():
				col = marks.call(col, j, w)
			k.point(r[0] + x * c * r[1] + y * s * r[2], normal, col, kind, 0.0)
	for j in range(1, m):
		for i in n:
			var p := first + (j - 1) * n + i
			var q := first + (j - 1) * n + (i + 1) % n
			k._tri.append_array(PackedInt32Array([p, q + n, q, p, p + n, q + n]))


# ---- the thief -------------------------------------------------------------------------------------------------------

## An azure-winged magpie, half as large again as life so that she can be made out over the roofs. Children: "WingL",
## "WingR" (hinged at the shoulder), "Folded" (the wings of a sitting bird), "Loot" (what glints in the beak).
static func magpie() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("magpie", func(k):
		var z := func(y: float, at: float) -> Vector3: return Vector3(0, y, at)
		loft(k, [
			[z.call(0.000, -0.250), 0.010, 0.008, AZURE, DOWN],
			[z.call(0.002, -0.225), 0.040, 0.034, DOWN.darkened(0.16), DOWN],
			[z.call(0.000, -0.130), 0.084, 0.076, DOWN.darkened(0.14), DOWN.lightened(0.2)],
			[z.call(0.004, -0.010), 0.106, 0.104, DOWN.darkened(0.12), DOWN.lightened(0.3)],
			[z.call(0.018, 0.090), 0.100, 0.104, DOWN.darkened(0.08), DOWN.lightened(0.35)],
			[z.call(0.050, 0.165), 0.076, 0.080, CAP, DOWN.lightened(0.5)],
			[z.call(0.080, 0.215), 0.075, 0.072, CAP, Color("f7f2ee")],
			[z.call(0.086, 0.270), 0.064, 0.060, CAP, Color("efe6e2")],
			[z.call(0.076, 0.318), 0.036, 0.034, CAP, CAP.lightened(0.1)],
			[z.call(0.068, 0.345), 0.019, 0.017, CAP.lightened(0.08), CAP],
			[z.call(0.054, 0.415), 0.003, 0.003, CAP, CAP]], 14)
		# the long tail, a fan of steps, white at the tips
		for i in 7:
			var s := (i - 3) / 3.0
			var l := 0.62 - 0.30 * absf(s)
			var u := Vector3(sin(s * 0.20), -0.05, -cos(s * 0.20)).normalized()
			var side := Vector3(0.026, 0, 0)
			var p := Vector3(s * 0.018, 0.006 - 0.004 * absf(s), -0.235)
			k.face(p - side * 0.6, p + side * 0.6, p + u * l * 0.86 + side, p + u * l * 0.86 - side, AZURE if i % 2 else AZURE_DEEP.lightened(0.18))
			k.face(p + u * l * 0.86 - side, p + u * l * 0.86 + side, p + u * l + side * 0.35, p + u * l - side * 0.35, Color("f6f8fb"))
		for s in [-1.0, 1.0]:
			k.bead(Vector3(s * 0.062, 0.096, 0.262), 0.011, 0.011, Color("0f0d14"), k.BRASS)
			for j in 3:
				k.beam(Vector3(s * 0.035, -0.105, 0.03), Vector3(s * 0.035 + (j - 1) * 0.018, -0.165, 0.075), 0.007, CAP)
			k.beam(Vector3(s * 0.032, -0.085, 0.0), Vector3(s * 0.035, -0.140, 0.03), 0.010, CAP), 260.0))
	for s in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "WingL" if s > 0.0 else "WingR"
		hinge.position = Vector3(s * 0.070, 0.055, 0.045)
		hinge.add_child(node("magpie_wing_%d" % int(s), func(k): _wing(k, s), 260.0))
		n.add_child(hinge)
	var folded := node("magpie_folded", func(k):
		for s in [-1.0, 1.0]:
			loft(k, [
				[Vector3(s * 0.078, 0.052, 0.085), 0.012, 0.030, AZURE_DEEP, AZURE_DEEP],
				[Vector3(s * 0.097, 0.040, 0.020), 0.017, 0.062, AZURE, AZURE_DEEP],
				[Vector3(s * 0.092, 0.024, -0.090), 0.016, 0.058, AZURE, CAP],
				[Vector3(s * 0.062, 0.016, -0.200), 0.012, 0.036, AZURE, CAP],
				[Vector3(s * 0.034, 0.012, -0.290), 0.005, 0.010, CAP, CAP]], 10), 260.0)
	folded.name = "Folded"
	folded.visible = false
	n.add_child(folded)
	var loot := ember(0.030, 0.055, Color("#fff3c8"), 1.6)
	loot.name = "Loot"
	loot.position = Vector3(0, 0.030, 0.418)
	loot.visibility_range_end = 260.0
	n.add_child(loot)
	return n


## A wing laid out to the side: an arm of short blue feathers, a hand of long dark ones.
static func _wing(k, s: float) -> void:
	for i in 9:
		var t := i / 8.0
		var root := Vector3(s * (0.02 + 0.30 * t), 0.012 * sin(t * PI), 0.045 - 0.05 * t * t)
		var out := Vector3(s * (0.10 + 0.62 * t * t), -0.01, -1.0 + 0.62 * t * t).normalized()
		var l := 0.20 + 0.12 * sin(t * PI * 0.85)
		var w := Vector3(s * 0.030, 0, 0.012 * t)
		var col := AZURE if i < 5 else AZURE_DEEP.lerp(CAP, (i - 5) * 0.20)
		k.face(root - w, root + w, root + out * l + w * 0.7, root + out * l - w * 0.7, col)
		k.face(root + out * l - w * 0.7, root + out * l + w * 0.7, root + out * (l + 0.035) + w * 0.2, root + out * (l + 0.035) - w * 0.2, col.lightened(0.25 if i > 4 else 0.0))
	loft(k, [
		[Vector3(0, 0.0, 0.03), 0.022, 0.020, AZURE_DEEP, DOWN],
		[Vector3(s * 0.12, 0.012, 0.055), 0.020, 0.016, AZURE_DEEP, DOWN],
		[Vector3(s * 0.24, 0.012, 0.045), 0.015, 0.012, AZURE_DEEP, CAP],
		[Vector3(s * 0.34, 0.004, 0.015), 0.004, 0.004, CAP, CAP]], 8)


## The bird at work: beat (radians of the wing stroke), or sitting with its wings folded.
static func set_bird(n: Node3D, beat: float, sits := false) -> void:
	n.get_node("Folded").visible = sits
	for w in ["WingL", "WingR"]:
		var wing: Node3D = n.get_node(w)
		wing.visible = not sits
		wing.rotation.z = beat * (1.0 if w == "WingL" else -1.0)
		wing.rotation.x = 0.22 * cos(beat)


## Five chicks to a nest of twigs behind a chimney; each with a thimble before it (cups: 5 → thimbles, 0 → none,
## -5 → walnut shells).
static func nest(cups = 5) -> Node3D:
	var n := Node3D.new()
	n.add_child(node("nest", func(k):
		k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.40, 0.07), Vector2(0.44, 0.17), Vector2(0.42, 0.235), Vector2(0.36, 0.245), Vector2(0.29, 0.17), Vector2(0.20, 0.10), Vector2(0.004, 0.08)]), Color("8a6c4e"), 22)
		for i in 92:
			var a := i * 2.399
			var h := 0.02 + 0.235 * fmod(i * 0.377, 1.0)
			var r := 0.40 + 0.055 * sin(PI * h / 0.26) + 0.012 * sin(i * 2.9)
			var p := Vector3(sin(a) * r, h, cos(a) * r)
			var d := Vector3(cos(a + 0.32 * sin(i * 1.7)), 0.20 * sin(i * 2.3), -sin(a + 0.32 * sin(i * 1.7)))
			var l := 0.12 + 0.07 * fmod(i * 0.53, 1.0)
			k.beam(p - d * l, p + d * l, 0.010 + 0.007 * fmod(i * 0.61, 1.0), Color("6d523c").lerp(Color("c2a57c"), fmod(i * 0.43, 1.0)))
		# a shoelace, half a tape measure, a parking ticket from the town hall
		k.cord(PackedVector3Array([Vector3(0.18, 0.25, 0.37), Vector3(0.30, 0.22, 0.34), Vector3(0.40, 0.13, 0.24), Vector3(0.47, 0.03, 0.20), Vector3(0.53, 0.006, 0.28)]), 0.007, Color("c86f77"), k.BASE, 5)
		for i in 7:
			var x := -0.46 + 0.012 * sin(i * 1.3)
			k.face(Vector3(x - 0.004 * i, 0.235 - 0.034 * i, 0.05), Vector3(x - 0.004 * i, 0.235 - 0.034 * i, 0.085), Vector3(x - 0.004 * (i + 1), 0.201 - 0.034 * i, 0.085), Vector3(x - 0.004 * (i + 1), 0.201 - 0.034 * i, 0.05), Color("f0d27a") if i % 2 else Color("fff3cf"))
		k.face(Vector3(-0.20, 0.10, -0.46), Vector3(-0.04, 0.12, -0.475), Vector3(-0.05, 0.25, -0.44), Vector3(-0.21, 0.23, -0.43), PAPER), 80.0))
	n.add_child(node("nestlings", func(k):
		for i in 5:
			var a := TAU * i / 5.0 + 0.3
			var c := Vector3(sin(a) * 0.185, 0.185, cos(a) * 0.185)
			var out := Vector3(sin(a), 0, cos(a))
			var fluff := DOWN.lightened(0.10 * (i % 2))
			loft(k, [
				[c - U * 0.10, 0.05, 0.05, fluff.darkened(0.20), fluff],
				[c - U * 0.04, 0.095, 0.095, fluff.darkened(0.14), fluff],
				[c + U * 0.05, 0.088, 0.088, fluff.darkened(0.22), fluff],
				[c + U * 0.10 + out * 0.012, 0.070, 0.070, CAP.lightened(0.12), fluff],
				[c + U * 0.155 + out * 0.022, 0.068, 0.068, CAP, CAP.lightened(0.25)],
				[c + U * 0.205 + out * 0.026, 0.040, 0.040, CAP, CAP],
				[c + U * 0.225 + out * 0.026, 0.003, 0.003, CAP, CAP]], 12)
			for s in [-1.0, 1.0]:
				var x: Vector3 = U.cross(out) * s
				k.bead(c + U * 0.168 + out * 0.072 + x * 0.040, 0.016, 0.018, Color("0f0d14"), k.BRASS)
				k.bead(c + U * 0.175 + out * 0.087 + x * 0.040, 0.005, 0.005, Color("fffdf6"))
			# always hungry
			var up := (out * 0.8 + U * 0.55).normalized()
			k.lathe(c + U * 0.140 + out * 0.075, PackedVector2Array([Vector2(0.024, 0.0), Vector2(0.036, 0.040), Vector2(0.030, 0.043), Vector2(0.004, 0.012)]), Color("f2a24a"), 8, k.BASE, k.axis_basis(up))
			k.lathe(c + U * 0.140 + out * 0.075 + up * 0.026, PackedVector2Array([Vector2(0.028, 0.010), Vector2(0.004, 0.0)]), Color("c2453f"), 8, k.BASE, k.axis_basis(up)), 60.0))
	if int(cups) != 0:
		n.add_child(cups_ring(int(cups)))
	return n


## What the chicks drink from, on the rim.
static func cups_ring(kind := 5) -> Node3D:
	var c := node("nest_cups_%d" % kind, func(k):
		for i in 5:
			var a := TAU * i / 5.0 + 0.3
			var p := Vector3(sin(a) * 0.385, 0.240, cos(a) * 0.385)
			if kind > 0:
				_thimble(k, p, 0.9)
			else:
				_shell(k, p, i), 60.0)
	c.name = "Cups"
	return c


## Half a walnut shell, open side up, a little water in it when `wet`.
static func _shell(k, p: Vector3, i: int, wet := true) -> void:
	k.lathe(p, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.036, 0.010), Vector2(0.054, 0.034), Vector2(0.056, 0.050), Vector2(0.048, 0.050)]), Color("a9784a").darkened(0.06 * (i % 3)), 12)
	k.lathe(p, PackedVector2Array([Vector2(0.048, 0.050), Vector2(0.040, 0.026), Vector2(0.004, 0.016)]), Color("e2c090"), 12)
	if wet:
		k.lathe(p, PackedVector2Array([Vector2(0.044, 0.038), Vector2(0.004, 0.0385)]), Color("a9d3ec"), 12, k.BRASS)
	for j in 5:
		var a := j * TAU / 5.0 + i
		k.cord(PackedVector3Array([p + Vector3(sin(a) * 0.012, 0.002, cos(a) * 0.012), p + Vector3(sin(a + 0.4) * 0.046, 0.018, cos(a + 0.4) * 0.046), p + Vector3(sin(a + 0.6) * 0.057, 0.044, cos(a + 0.6) * 0.057)]), 0.003, Color("7f5736"), k.BASE, 4)


static func _thimble(k, p: Vector3, s: float) -> void:
	k.lathe(p, PackedVector2Array([Vector2(0.004, 0.004) * s, Vector2(0.030, 0.0) * s, Vector2(0.040, 0.062) * s, Vector2(0.044, 0.066) * s, Vector2(0.036, 0.066) * s, Vector2(0.026, 0.02) * s, Vector2(0.004, 0.018) * s]), Color("dfe6ee"), 12, k.BRASS)
	k.hoop(p + U * 0.050 * s, 0.040 * s, 0.003 * s, k.GILT, Basis.IDENTITY, 12)


## A blue feather lying on the slates.
static func blue_feather() -> Node3D:
	return node("blue_feather", func(k):
		for s in [-1.0, 1.0]:
			for i in 6:
				var t := i / 6.0
				var w0 := 0.050 * sin(PI * minf(1.0, t + 0.12))
				var w1 := 0.050 * sin(PI * minf(1.0, t + 0.28))
				var y0 := 0.02 + 0.03 * t * t
				var y1 := 0.02 + 0.03 * (t + 0.166) * (t + 0.166)
				k.face(Vector3(0, y0, t * 0.42), Vector3(s * w0, y0 + 0.006, t * 0.42 - 0.02), Vector3(s * w1, y1 + 0.006, t * 0.42 + 0.05), Vector3(0, y1, t * 0.42 + 0.07),
					AZURE if s > 0.0 else AZURE_DEEP.lightened(0.12))
		k.cord(PackedVector3Array([Vector3(0, 0.018, -0.07), Vector3(0, 0.024, 0.15), Vector3(0, 0.055, 0.44)]), 0.004, Color("f2f4f7"), k.BASE, 4), 90.0, false)


## Walnut shells somebody has left lying.
static func walnut() -> Node3D:
	return node("walnut", func(k):
		for j in 3:
			_shell(k, Vector3(0.09 * sin(j * 2.2), 0.0, 0.08 * cos(j * 2.2)), j, false), 60.0)


# ---- the choir -------------------------------------------------------------------------------------------------------

## A grey seal on a rock, propped on its flippers. "Neck" (pivot at the shoulders) lifts to sing, "Neck/Jaw" opens.
static func seal(tone = 0) -> Node3D:
	var n := Node3D.new()
	var coat: Color = [COAT, Color("6f7482"), Color("a99a88"), Color("7d8ea6"), Color("b9b6b0")][int(tone) % 5]
	var spots := func(col: Color, j: int, w: float) -> Color:
		var f := sin(j * 5.3 + w * 3.0 + int(tone) * 1.7) * sin(j * 2.1 - w * 5.0)
		return col.darkened(0.30) if f > 0.52 and sin(w) > -0.2 else col
	var c := func(y: float, z: float) -> Vector3: return Vector3(0, y, z)
	n.add_child(node("seal_%d" % int(tone), func(k):
		loft(k, [
			[c.call(0.10, -0.96), 0.03, 0.02, coat, coat],
			[c.call(0.11, -0.88), 0.085, 0.060, coat, COAT_PALE],
			[c.call(0.15, -0.70), 0.150, 0.120, coat, COAT_PALE],
			[c.call(0.20, -0.45), 0.230, 0.185, coat, COAT_PALE],
			[c.call(0.26, -0.15), 0.305, 0.245, coat, COAT_PALE],
			[c.call(0.30, 0.12), 0.325, 0.275, coat, COAT_PALE],
			[c.call(0.35, 0.33), 0.285, 0.265, coat, COAT_PALE],
			[c.call(0.42, 0.48), 0.180, 0.180, coat, COAT_PALE],
			[c.call(0.46, 0.55), 0.020, 0.020, coat, COAT_PALE]], 18, 0, spots)
		for s in [-1.0, 1.0]:
			# fore flipper, a paddle pressed on the stone; hind flippers side by side
			loft(k, [
				[Vector3(s * 0.24, 0.20, 0.22), 0.070, 0.050, coat.darkened(0.1), coat.darkened(0.1)],
				[Vector3(s * 0.36, 0.08, 0.26), 0.090, 0.030, coat.darkened(0.18), coat.darkened(0.1)],
				[Vector3(s * 0.50, 0.03, 0.31), 0.075, 0.018, coat.darkened(0.25), coat.darkened(0.2)],
				[Vector3(s * 0.60, 0.025, 0.35), 0.010, 0.008, coat.darkened(0.3), coat.darkened(0.3)]], 10)
			loft(k, [
				[Vector3(s * 0.03, 0.10, -0.90), 0.045, 0.030, coat.darkened(0.1), coat.darkened(0.1)],
				[Vector3(s * 0.09, 0.09, -1.06), 0.085, 0.018, coat.darkened(0.2), coat.darkened(0.2)],
				[Vector3(s * 0.15, 0.10, -1.20), 0.070, 0.010, coat.darkened(0.3), coat.darkened(0.3)],
				[Vector3(s * 0.17, 0.11, -1.26), 0.008, 0.005, coat.darkened(0.3), coat.darkened(0.3)]], 10), 150.0))
	var neck := Node3D.new()
	neck.name = "Neck"
	neck.position = Vector3(0, 0.36, 0.34)
	neck.add_child(node("seal_head_%d" % int(tone), func(k):
		loft(k, [
			[c.call(-0.06, -0.10), 0.200, 0.180, coat, COAT_PALE],
			[c.call(0.03, 0.02), 0.225, 0.215, coat, COAT_PALE],
			[c.call(0.15, 0.10), 0.190, 0.195, coat, COAT_PALE],
			[c.call(0.27, 0.16), 0.155, 0.165, coat, COAT_PALE],
			[c.call(0.38, 0.23), 0.150, 0.145, coat, COAT_PALE],
			[c.call(0.43, 0.33), 0.140, 0.125, coat, COAT_PALE],
			[c.call(0.42, 0.42), 0.105, 0.090, coat.lightened(0.08), COAT_PALE],
			[c.call(0.405, 0.49), 0.076, 0.062, coat.lightened(0.2), COAT_PALE],
			[c.call(0.402, 0.53), 0.030, 0.028, CAP, COAT_PALE],
			[c.call(0.402, 0.542), 0.004, 0.004, CAP, CAP]], 16, 0, spots)
		for s in [-1.0, 1.0]:
			k.bead(Vector3(s * 0.098, 0.475, 0.385), 0.030, 0.030, Color("120f18"), k.BRASS)
			k.bead(Vector3(s * 0.106, 0.490, 0.402), 0.007, 0.007, Color("fffdf6"))
			for j in 4:
				var w := Vector3(s * 0.052, 0.388 - 0.010 * j, 0.492)
				k.beam(w, w + Vector3(s * (0.13 - 0.012 * j), 0.022 - 0.024 * j, 0.03), 0.0035, Color("f3f1ea")), 150.0))
	var jaw := Node3D.new()
	jaw.name = "Jaw"
	jaw.position = Vector3(0, 0.355, 0.36)
	jaw.add_child(node("seal_jaw_%d" % int(tone), func(k):
		loft(k, [
			[Vector3(0, 0.002, -0.02), 0.070, 0.030, Color("8d4650"), COAT_PALE],
			[Vector3(0, 0.000, 0.06), 0.066, 0.026, Color("a8545e"), COAT_PALE],
			[Vector3(0, 0.004, 0.12), 0.040, 0.018, Color("8d4650"), COAT_PALE],
			[Vector3(0, 0.008, 0.145), 0.006, 0.005, coat, coat]], 10), 90.0))
	neck.add_child(jaw)
	n.add_child(neck)
	return n


## 0 resting, 1 in full voice: the head goes up and the jaw drops.
static func set_seal(n: Node3D, voice: float) -> void:
	var neck: Node3D = n.get_node("Neck")
	neck.rotation.x = -0.52 * voice
	neck.get_node("Jaw").rotation.x = 0.62 * voice


# ---- the bees --------------------------------------------------------------------------------------------------------

## A swarm in the air: n bees going round one another within `r` metres. set_swarm() drives it on.
static func swarm(o = {}) -> Node3D:
	var mi := MultiMeshInstance3D.new()
	mi.name = "Swarm"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _bee()
	mm.instance_count = int(o.get("n", 90))
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	mi.multimesh = mm
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = BEES
	m.shader = sh
	m.set_shader_parameter("spread", float(o.get("r", 1.0)))
	m.set_shader_parameter("hurry", float(o.get("hurry", 1.0)))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3.ONE * -3.0, Vector3.ONE * 6.0)
	mi.visibility_range_end = 120.0
	return mi


static func set_swarm(n: Node3D, spread: float, hurry: float) -> void:
	var m: ShaderMaterial = (n as MultiMeshInstance3D).material_override
	m.set_shader_parameter("spread", spread)
	m.set_shader_parameter("hurry", hurry)


## One bee, 3 cm of it: vertex alpha 0 = wing.
static func _bee() -> ArrayMesh:
	if _meshes.has("bee"):
		return _meshes["bee"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := func(at: Vector3, s: Vector3, col: Color):
		for f in [[0, 1, 1, 1], [0, 1, 1, -1], [1, 0, 1, 1], [1, 0, 1, -1], [1, 1, 0, 1], [1, 1, 0, -1]]:
			var ax := Vector3(1 - f[0], 1 - f[1], 1 - f[2])
			var u := Vector3(0, 1, 0) if ax.x > 0.0 else Vector3(1, 0, 0)
			var v := Vector3(0, 0, 1) if ax.z < 0.5 else Vector3(0, 1, 0)
			var q: Array = []
			for w in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				q.append(at + (ax * f[3] + u * w[0] + v * w[1]) * s * 0.5)
			for i in [0, 1, 2, 0, 2, 3]:
				st.set_color(col)
				st.add_vertex(q[i])
	box.call(Vector3(0, 0, 0.016), Vector3(0.022, 0.022, 0.018), Color(0.16, 0.10, 0.07, 1.0))
	box.call(Vector3(0, 0, 0.002), Vector3(0.028, 0.026, 0.012), Color(0.95, 0.66, 0.12, 1.0))
	box.call(Vector3(0, 0, -0.010), Vector3(0.027, 0.025, 0.010), Color(0.17, 0.11, 0.07, 1.0))
	box.call(Vector3(0, 0, -0.021), Vector3(0.020, 0.019, 0.011), Color(0.95, 0.66, 0.12, 1.0))
	for s in [-1.0, 1.0]:
		var a := Vector3(s * 0.008, 0.013, 0.006)
		for i in [a, a + Vector3(s * 0.034, 0.010, 0.010), a + Vector3(s * 0.030, 0.010, -0.018)]:
			st.set_color(Color(0.92, 0.95, 1.0, 0.0))
			st.add_vertex(i)
	_meshes["bee"] = st.commit()
	return _meshes["bee"]
