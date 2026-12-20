extends "res://systems/story/client/cottage_joinery.gd"
## Raised twill at the hems, an indigo diamond repeat, wooden clothes
## pins and an oak-splint basket. The panels share the folds of the hem.
const HALF := 3.2
const DROP := 0.165
const LINE := 2.53
const WARP := 28
const WEFT := 18


static func string_y(x: float) -> float:
	return LINE - DROP * (1.0 - x * x / (HALF * HALF))


func poles(root: Node3D, world) -> void:
	var body := timber(root, "DryingPosts")
	var rope := PackedVector3Array()
	for i in 25:
		var x := HALF * (i / 12.0 - 1.0)
		rope.append(Vector3(x, string_y(x), 0))
	cord(rope, 0.011, Color("c6a575"))
	for s: float in [-1, 1]:
		var p := Vector3(HALF * s, 0, 0)
		var at := root.to_global(p)
		var y: float = world.height_at(at.x, at.z) - at.y
		var h := LINE + 0.18
		lathe(p, [Vector2(0.073, y-0.18), Vector2(0.072, y + 0.28), Vector2(0.050, h-0.1),
			Vector2(0.062, h-0.046), Vector2(0.045, h), Vector2(0.001, h+0.009)], PINE, 9)
		shape(body, p + U * (y + h) * 0.5, Vector3(0.136, h-y, 0.136))
		for k in 4:
			hoop(p + U * (LINE + 0.042 - 0.021*k), 0.061, 0.011, ROPE if k % 2 else LIGHT, Basis.IDENTITY, 9)
		lathe(p, [Vector2(0.085, y-0.065), Vector2(0.082, y+0.17), Vector2(0.067, y+0.18)], SLATE, 9)
		beam(p + U * (y + 0.95), p + U * (y + 0.042) + R * s * 0.42, 0.062, OAK)
		var knot := p + U * (LINE - 0.09)
		hoop(knot, 0.069, 0.024, INDIGO, Basis.IDENTITY, 9, BASE)
		cord([knot + F * 0.06, knot + Vector3(-0.02, -0.07, 0.1),
			knot + Vector3(0.082, -0.23, 0.15)], 0.018, BLUE)
	for side: float in [-1, 1]:
		for x: float in [1.01, 2.52]:
			var p := Vector3(side * x, string_y(x), 0)
			block(p, Vector3(0.038, 0.142, 0.065), LIGHT, Basis(F, 0.13*side))
			block(p + F * 0.036, Vector3(0.042, 0.021, 0.004), UMBER)


static func _seam(i: int, j: int, main: Color, second: Color) -> Color:
	var a := mini(i, WARP-1-i)
	var b := mini(j, WEFT-1-j)
	if a == 0 or b == 0:
		return second
	if a == 1 or b == 1:
		return main.lerp(Color("ffe7ae"), 0.43)
	if b == 2:
		return second if (i + 1) % 4 == 0 else main
	if b == 3:
		return second if i % 2 == 0 else main
	if b == 4 and i % 4 == 3:
		return second.lightened(0.15)
	return main


func panel(side: float) -> void:
	var main := LINEN if side < 0 else Color("def2fc")
	var second := Color("bd6b73") if side < 0 else BLUE
	var old := PackedVector3Array()
	var row := PackedVector3Array()
	old.resize(WARP+1)
	row.resize(WARP+1)
	for j in WEFT+1:
		var t := float(j) / WEFT
		for i in WARP+1:
			var u := float(i) / WARP
			var x := side * 1.765 + (u - 0.5) * 1.72
			var fold := sin(u * TAU * 3.0 + 0.37 * t) + 0.24 * cos(TAU * 7.0 * u - 1.7 * t)
			var z := (0.008 + t * 0.062) * fold + 0.042 * t
			var y := string_y(x) - (1.355 + 0.083 * side) * t + 0.016 * cos((u + t) * 5.2) * t
			row[i] = Vector3(x, y, z)
			if i and j:
				var col := _seam(i-1, j-1, main, second)
				face(old[i-1], old[i], row[i], row[i-1], col.darkened(0.043 * (1.3 + fold)), SILK, float(j-1)/WEFT, t)
		var temp := old
		old = row
		row = temp


func loose(at: Vector3, world) -> void:
	var rows := PackedVector3Array()
	var prev := PackedVector3Array()
	rows.resize(WARP+1)
	prev.resize(WARP+1)
	for j in WEFT+1:
		var t := float(j) / WEFT
		for i in WARP+1:
			var u := float(i) / WARP
			var crease := 0.5 + 0.5 * sin(u * TAU * 3.4 + t * 2.0)
			var turn := smoothstep(0.61, 1.0, u) * smoothstep(0.39, 1.0, t)
			var v := Vector2((u - 0.5) * 1.41 + 0.031 * cos(8.1*t), (0.5-t) * 1.02 + 0.035 * sin(7.5*u))
			v += Vector2(-0.255, 0.136) * turn
			v = v.rotated(-0.32)
			var h: float = world.height_at(at.x + v.x, at.z + v.y) - at.y
			rows[i] = Vector3(v.x, h + 0.048 + 0.095*crease + 0.138*turn + 0.012*sin(t*19.0), v.y)
			if i and j:
				var col := _seam(i-1, j-1, LINEN, INDIGO)
				face(prev[i-1], prev[i], rows[i], rows[i-1], col.darkened(0.117 * (1.0-crease)), SILK,
					smoothstep(0.70, 1.0, t-1.0/WEFT), smoothstep(0.70, 1.0, t))
		var temp := prev
		prev = rows
		rows = temp


static func _oval(theta: float, y: float, offset: float) -> Vector3:
	var d := Vector3(cos(theta), 0, sin(theta))
	var k := 1.0 + 0.54 * y
	return d * Vector3(0.345, 0, 0.26) * k + d * offset + U * y


func hamper() -> void:
	# The thin horizontal reeds wind over and under the uprights.
	for j in 9:
		var a := j * 0.039
		var b := a + 0.041
		for i in 36:
			var start := TAU * i / 36.0
			var end := TAU * (i + 1) / 36.0
			var side := 0.007 if (j+i)%2 == 1 else -0.007
			var col := Color("cf8847") if (i + j) % 2 else Color("ecb461")
			gradient(_oval(start, a, side), _oval(start, b, side), _oval(end, b, -side), _oval(end, a, -side), col, col.darkened(0.21))
	for i in 18:
		var end := i * TAU / 18.0
		beam(_oval(end, 0, 0), _oval(end, 0.35, 0), 0.016, Color("985732"))
	for j in [0.016, 0.284, 0.344]:
		var edge := PackedVector3Array()
		for i in 29:
			edge.append(_oval(TAU * i / 28.0, j, 0.008))
		cord(edge, 0.019 if j > 0.3 else 0.012, PINE if j < 0.3 else Color("f6c885"))
	for s: float in [-1, 1]:
		var arc := PackedVector3Array()
		for i in 13:
			var t := PI * i / 12.0
			arc.append(Vector3(s * 0.388, 0.31 + sin(t) * 0.185, 0.11*cos(t)))
		cord(arc, 0.024, OAK)
		bead(Vector3(0.417*s, 0.292, 0), 0.029, 0.032, GILT, BRASS)
	# Three rolls, the cuff of the unmatched stocking and two buttons.
	for j in 3:
		var c: Color = [Color("c67881"), Color("a4c7dc"), LINEN][j]
		var at := Vector3(0.003*j, 0.346+0.083*j, 0.013*j)
		var frame := Basis(U, 0.20 - j * 0.24)
		slat(at, Vector3(0.664-j*0.063, 0.094, 0.416-j*0.032), c, frame)
		for s: float in [-1, 1]:
			var p := at + frame.x * (0.283-0.032*j) * s
			block(p, Vector3(0.016, 0.096, 0.42-j*0.032), BLUE if j != 0 else LINEN, frame)
	var ankle := Vector3(0.136, 0.386, 0.24)
	cord([ankle+Vector3(-0.05, 0.023, -0.123), ankle, ankle+Vector3(0.017, -0.035, 0.079), ankle+Vector3(0.034, -0.146, 0.091),
		ankle+Vector3(0.082, -0.175, 0.094)], 0.046, NAVY, BASE, 7)
	bead(ankle+Vector3(0.088, -0.176, 0.094), 0.043, 0.046, Color("d9edea"))
	for x in [-0.09, 0.02]:
		bead(Vector3(x, 0.566, -0.02), 0.019, 0.007, Color("ce8060"))


## Narrow leaf-shaped gusts curl under the basket as it crosses the yard.
## The whole skein turns as one, with gaps the width of the handles.
func eddies() -> void:
	for j in 3:
		var pale := Color("ffedac") if j == 1 else Color("adfff1")
		var last_a := Vector3.ZERO
		var last_b := Vector3.ZERO
		for i in 18:
			var u := i / 17.0
			var angle := TAU * (j / 3.0 + u * 0.229)
			var radial := Vector3(cos(angle), 0, sin(angle))
			var c := radial * (0.25 + 0.31 * u) + U * (0.26 * u - 0.082 + 0.031 * j)
			var w := sin(u * PI) * (0.014 if j == 1 else 0.023)
			var a := c + (U - radial) * w
			var b := c - (U - radial) * w
			if i:
				face(last_a, last_b, b, a, pale, LAMP)
			last_a = a
			last_b = b
		bead(last_a + U * 0.068, 0.019, 0.034, pale, LAMP)


func shelter(root: Node3D) -> void:
	var support := timber(root, "ShelfAndCanopy")
	for s: float in [-1, 1]:
		for z in [-0.302, 0.302]:
			var at := Vector3(s * 0.436, 0.331, z)
			block(at, Vector3(0.074, 0.682, 0.073), OAK)
			block(at+U*0.14, Vector3(0.087, 0.044, 0.087), LIGHT)
		var here := Vector3(0.707 * s, 0, -0.702)
		beam(here+U*1.52, here+U*2.68, 0.085, OAK)
		beam(here+U*2.08, here+Vector3(0, 2.35, 1.192), 0.057, PINE)
		beam(here+U*2.68, here+Vector3(0, 2.28, 1.452), 0.078, OAK)
		# The follow lens can pass below the canvas and catch the diagonal.
		shape(support, here+U*2.10, Vector3(0.09,1.16,0.09))
		shape(support, here+Vector3(0,2.215,0.596), Vector3(0.064,0.064,1.223), Vector3(-0.223,0,0))
	slat(U * 0.162, Vector3(0.94, 0.051, 0.645), PINE)
	slat(U * 0.622, Vector3(0.996, 0.074, 0.68), OAK)
	slat(U * 0.694, Vector3(1.094, 0.08, 0.814), LIGHT)
	block(U*0.62+F*0.348, Vector3(0.993, 0.024, 0.016), GILT)
	for i in 3:
		var x := 0.219 * (i - 1)
		slat(Vector3(x, 0.212, 0.1), Vector3(0.184, 0.042, 0.43), INDIGO if i == 1 else RED)
	# Canvas bays with a bowed valance and stitched gold piping.
	for i in 7:
		var c := LINEN if i%2 else BLUE
		var x := (i - 3.5) * 0.252
		var join := Vector3(x, 2.76, -0.795)
		var lip := Vector3(x, 2.276, 0.803)
		var w := R * 0.252
		gradient(join, join+w, lip+w, lip, c.darkened(0.125), c)
		var a := lip
		for k in 5:
			var f := 0.2 * (k+1)
			var b := lip + w*f - U*(0.106*sin(PI*f))
			face(lip+w*(f-0.2), lip+w*f, b-U*0.117, a-U*0.117, c)
			face(a-U*0.117, b-U*0.117, b-U*0.142, a-U*0.142, GILT)
			face(a-U*0.142, b-U*0.142, b-U*0.165, a-U*0.165, c)
			a = b
	slat(Vector3(0, 2.247, 0.791), Vector3(1.798, 0.065, 0.058), UMBER)
	shape(support, Vector3(0, 0.36, 0), Vector3(1.06, 0.735, 0.799))
	shape(support, Vector3(0, 2.153, 0.796), Vector3(1.776, 0.227, 0.056))
	shape(support, Vector3(0, 2.502, 0.016), Vector3(1.771, 0.108, 1.691), Vector3(0.294, 0, 0))
