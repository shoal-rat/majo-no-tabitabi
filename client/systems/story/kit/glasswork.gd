extends "res://systems/world/atelier_mesh.gd"
## Blown glass. One indexed surface, including the stopper, gilt bands and
## tied scarf. The broad foot follows the edge used by the rocking solver.
const GLAZE := 25
const SCARF := 26
const FIRED := Color("ffe6a4")


func mount(parent: Node3D, size: Vector3, enamel: Color, sash: String) -> void:
	var round_belly := sash == "scarlet"
	var band := Color("ed3246") if round_belly else Color("1853d1")
	var shape := PackedVector2Array([Vector2(0.001, 0), Vector2(0.086, 0), Vector2(0.086, 0.016)])
	if round_belly:
		shape.append_array(PackedVector2Array([Vector2(0.074, 0.037), Vector2(0.085, 0.090),
			Vector2(0.086, 0.134), Vector2(0.080, 0.185), Vector2(0.062, 0.221), Vector2(0.034, 0.245)]))
	else:
		shape.append_array(PackedVector2Array([Vector2(0.082, 0.030), Vector2(0.061, 0.052),
			Vector2(0.062, 0.130), Vector2(0.086, 0.215), Vector2(0.078, 0.232), Vector2(0.034, 0.260)]))
	shape.append_array(PackedVector2Array([Vector2(0.028, 0.273), Vector2(0.029, 0.336),
		Vector2(0.041, 0.340), Vector2(0.041, 0.362), Vector2(0.003, 0.362)]))
	lathe(Vector3.ZERO, shape, enamel, 28 if round_belly else 12, GLAZE)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.024, 0.359), Vector2(0.026, 0.395),
		Vector2(0.021, 0.40), Vector2(0.001, 0.40)]), Color("b76b42"), 13)
	for h in [0.014, 0.342, 0.361]:
		hoop(U * h, 0.086 if h < 0.1 else 0.041, 0.0035, FIRED, Basis.IDENTITY, 24)
	hoop(U * 0.386, 0.026, 0.002, DARK, Basis.IDENTITY, 16, BASE)
	# A painted ring on the round carafe, two on the fluted amphora.
	if round_belly:
		hoop(U * 0.117, 0.086, 0.003, CREAM, Basis.IDENTITY, 32, BASE)
	else:
		for h in [0.198, 0.212]:
			hoop(U * h, 0.085 if h > 0.2 else 0.081, 0.003, CREAM, Basis.IDENTITY, 12, BASE)
	for i in 8:
		var d := radial(i * PI / 4.0)
		var t := U.cross(d)
		var p := d * (0.086 if round_belly else 0.070) + U * 0.149
		face(p - t*0.0105, p + U*0.023, p + t*0.0105, p - U*0.022, FIRED, BRASS)
	var knot := U * 0.301
	lathe(knot, PackedVector2Array([Vector2(0.032, -0.022), Vector2(0.036, -0.014),
		Vector2(0.033, 0.018), Vector2(0.029, 0.021)]), band, 16)
	var out := radial(-1.92 if round_belly else 1.94)
	var across := U.cross(out)
	knot += out * 0.034
	for side: int in [-1, 1]:
		var x := across * side
		var a := knot
		var b := knot - U * 0.018
		for j in range(1, 13):
			var f := j / 12.0
			var dir := U * (0.026 + 0.017 * sin(PI*f)) + out * 0.011
			var c := knot + x * 0.075 * sin(PI*f) + out * 0.028 * sin(TAU*f)
			c += U * (0.036 * sin(PI*f) - 0.032 * f)
			face(a, b, c - dir, c, band if f < 0.6 else band.darkened(0.16), SCARF)
			a = c
			b = c - dir
		# The painted hem and the silk move together. Leave room for
		# the belly below the knot, even on the inside of a bend.
		a = knot - x * 0.009
		b = knot + x * 0.012
		for j in range(1, 9):
			var f := j / 8.0
			var c := knot + x*(0.141*f + 0.018*sin(f*PI)) + out*(0.070*sin(f*2.7) + 0.048*f)
			c -= U * ((0.205 + 0.032*side)*f*f + 0.022*f)
			var hem := (x*(0.034*f + 0.018) + U*(0.028-0.017*f))
			var v := 0.010 * (j-1)
			face(a, b, c+hem*0.5, c-hem*0.5, CREAM if j == 7 else band, SCARF, v, v+0.010)
			a = c - hem*0.5
			b = c + hem*0.5
	bead(knot + out*0.01, 0.023, 0.025, band)
	bead(knot + out*0.031, 0.010, 0.012, FIRED, BRASS)
	var piece := MeshInstance3D.new()
	piece.name = "Carafe"
	piece.mesh = build()
	piece.scale = size / Vector3(0.172, 0.40, 0.172)
	piece.material_override = G.sys("world").details.material()
	parent.add_child(piece)
