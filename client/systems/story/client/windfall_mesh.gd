extends "res://systems/story/client/cottage_joinery.gd"
## A birch blown down beside the cottage. The sawn ends, lenticels, knots
## and north-facing bracket fungi share one surface with the trunk.
const BARK := Color("ceb58c")
const SCAR := Color("5f423b")
const SAP := Color("ffd288")
const CHARCOAL := Color("302435")
const PITH := Vector3(0, 0.422, 0)


func _radius(x: float) -> float:
	return 0.432 - 0.012 * x + 0.006 * cos(3.0 * x)


func _bark(x: float, a: float, lift := 0.0) -> Vector3:
	var d := Vector3(0, cos(a), sin(a))
	return PITH + R * x + d * (_radius(x) + lift + 0.006 * sin(a * 5.0))


func log_mesh(root: Node3D, twigs: Array) -> void:
	const N := 22
	for i in N:
		var a := TAU * i / N
		var b := TAU * (i + 1) / N
		var color := BARK.lightened(0.08 + 0.065 * sin(i * 42.0))
		color = color.lerp(UMBER, maxf(0.0, -cos(a)) * 0.49)
		for j in 8:
			var x := 0.8 * j - 3.2
			face(_bark(x,a), _bark(x,b), _bark(x+0.8,b), _bark(x+0.8,a), color)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5729
	for i in 118:
		var x := rng.randf_range(-3.04, 3.04)
		var a := rng.randf_range(-2.2, 2.2)
		var w := rng.randf_range(0.09, 0.43)
		var k := rng.randf_range(0.008, 0.049)
		# Split long scars into narrow curved bands so the edges sit
		# on the cylindrical bark even on the end facing the footpath.
		var q := SCAR if i % 4 else CREAM
		var n := ceili(w / 0.16)
		for j in n:
			var h := a + w * j / n
			var e := a + w * (j + 1) / n
			var u := x + k * j / n
			var v := x + k * (j + 1) / n
			face(_bark(u,h,0.005), _bark(v,e,0.005), _bark(v+k,e,0.005), _bark(u+k*1.6,h,0.005), q)
	for side: float in [-1, 1]:
		var at := PITH + R * (side * 3.2)
		var r := _radius(side * 3.2)
		var frame := Basis(F, -side * PI / 2.0)
		lathe(at, [Vector2(r+0.012,-0.05), Vector2(r+0.008,0.01), Vector2(r-0.034,0.04)], OAK, N, BASE, frame)
		lathe(at, [Vector2(r-0.034,0.04),Vector2(r-0.052,0.052),Vector2(0.001,0.052)], SAP, N, BASE, frame)
		for i in 5:
			var shift := U * (0.008 * (5 - i))
			hoop(at + R * side * 0.053 + shift, r * (0.113 + i * 0.163), 0.006, PINE, frame, 17, BASE)
		for a: float in [0.28, 2.71, 4.12]:
			var p := at + R * side * 0.057
			var d := Vector3(0,cos(a),sin(a))
			cord([p + d * (r-0.03), p + d * 0.71 * r, p + d.rotated(R,0.13) * 0.47 * r], 0.009, SCAR)
	for i in 9:
		var x := -2.94 + 0.64 * i + rng.randf_range(-0.15,0.15)
		var side := 1.0 if i % 3 == 2 else -1.0
		var at := _bark(x, side * rng.randf_range(1.03,1.77))
		for j in 3:
			var p := at + Vector3(0.09*j, -0.061*j, side*0.025)
			var r := rng.randf_range(0.086, 0.155)
			lathe(p, [Vector2(0.002,-0.05), Vector2(r,-0.014), Vector2(r,0)], CREAM, 9)
			lathe(p, [Vector2(r,0), Vector2(r*0.81,0.022), Vector2(0.001,0.036)], PINE, 9)
		for j in 7:
			var p := _bark(x + (j-3)*0.073, side * rng.randf_range(0.31,0.96))
			bead(p, rng.randf_range(0.056,0.113),0.068,MOSS.lerp(LEAF,rng.randf()))
			leaf(p, Vector3(rng.randf_range(-0.15,0.15),0.16,side*0.12),0.047,LIME)
	for b in twigs:
		var p: Vector3 = b.start
		var frame: Basis = Basis.from_euler(b.rest)
		lathe(p, [Vector2(0.18,-0.11),Vector2(0.126,0.113),Vector2(0.092,0.244)], OAK, 10, BASE, frame)
		lathe(p, [Vector2(0.092,0.244),Vector2(0.074,0.25),Vector2(0.001,0.25)], SAP, 10, BASE, frame)
	put(root, "Birch")


## The dark strokes sit on the two shaved sides of the same swelling.
## Keep the skin between them, thinner than a branch fork. A gentle
## change in ink width lets the hand-drawn cross survive a distant view.
func _mark() -> void:
	var p := U * 0.6
	const PALE := Color("ffedbc")
	var frame := Basis.from_scale(Vector3(1,1,0.54))
	var rim := PackedVector2Array([Vector2(0.074,-0.32), Vector2(0.191,-0.17), Vector2(0.22,0.105), Vector2(0.107,0.27)])
	lathe(p,rim,OAK,10,BASE,frame)
	for side: float in [-1,1]:
		var start := _p.size()
		var z := F * side * 0.125
		point(p + z, F*side, PALE, BASE, 0.0)
		for j in 12:
			var a := TAU * j / 12
			var r := R * (side * 0.214 * cos(a)) + U * (0.283 * sin(a))
			point(p + z + r, F*side, PALE, BASE, 0.0)
			_tri.append_array(PackedInt32Array([start, start+1+(j+1)%12, start+1+j]))
		for j in 12:
			var a := TAU * j / 12
			var r := R * (side * 0.214 * cos(a)) + U * (0.283 * sin(a))
			var next := a + TAU / 12
			var s := R * (side * 0.214 * cos(next)) + U * (0.283 * sin(next))
			var inset := F * side * 0.053
			face(p+z+r, p+inset+r*0.91, p+inset+s*0.91, p+z+s, PINE)
		for k: float in [-1,1]:
			var x := R * side * 0.033
			var d := R * (side * k * 0.119) + U * 0.173
			var q := p + z + F * side * (0.006 + k * 0.002)
			face(q-d-x,q-d+x*1.4,q+d+x*0.84,q+d-x*1.26,CHARCOAL)
	hoop(p - U * 0.314,0.095,0.018,RED,Basis.IDENTITY,10,BASE)


func twig(node: Node3D, i: int, marked: bool) -> void:
	var turn := 1.0 if i % 2 == 0 else -1.0
	var length := 1.28 + 0.114 * (i % 3)
	var shade := OAK.lerp(SCAR, float(i % 4) * 0.16)
	lathe(U*0.238, [Vector2(0.001,0),Vector2(0.087,0),Vector2(0.072,0.49),Vector2(0.055,0.74)], shade, 8)
	var tip := Vector3(turn * 0.105,length,sin(i*1.1)*0.12)
	cord([U*0.90, U*1.07, tip],0.044,shade, BASE, 7)
	for j in 3:
		var s := turn * (1.0 if j%2 else -1.0)
		var base := U * (0.904+0.13*j) if j < 2 else tip
		var elbow := base + Vector3(s*(0.154-0.016*j),0.126,0.038*turn)
		var end := elbow + Vector3(s*0.081,0.165-0.04*j,0.054*sin(i))
		cord([base, elbow, end], 0.021, shade)
		cord([elbow,elbow+Vector3(s*0.11,0.022,0.043)],0.014,shade)
		for k in (3 if marked else 5):
			var a := i*0.83 + k*2.39
			var d := Vector3(cos(a)*0.163,0.144-k*0.028,sin(a)*0.142)
			leaf(end-(end-elbow)*float(k)*0.21,d,0.057,LIME.lerp(LEAF,k*0.22),F+U*0.6)
	if marked:
		_mark()
	put(node, "Charcoal" if marked else "Sapling")
