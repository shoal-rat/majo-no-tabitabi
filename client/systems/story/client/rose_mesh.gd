extends "res://systems/world/atelier_mesh.gd"
## Three wind roses in the trial yard. One mould for the fixed cap,
## folded vanes, fins, hinged brass tips and trailing glass beads.
## Front is +Z. Local UV.x identifies moving plates in the vertex shader.
const NAVY := Color("162755")
const LACQUER := Color("046c80")
const FOAM := Color("84ffdd")
const HONEY := Color("ffbf43")
const FROST := Color("fffbcb")
const SHELL := 1
const FRAME := 2
const FOIL := 3
const BLADE := 4
const BEAD := 5


func _petal(d: Vector3, crosswise: Vector3) -> void:
	var a := d*0.112
	var b := d*0.33 + crosswise*0.162
	var c := d*0.653
	var e := d*0.33 - crosswise*0.162
	# A dark enamel bed separates the gold even against white clouds.
	face(a, b*1.14, c*1.09, e*1.14, NAVY, SHELL)
	var shelf := F*0.037
	face(a+shelf, b+shelf, c+shelf, e+shelf, HONEY, SHELL)
	var high := d*0.317+F*0.149
	var low := d*0.164+F*0.118
	for signum: int in [-1,1]:
		var shoulder := d*0.336 + crosswise*(0.128*signum) + F*0.054
		var point := d*0.59+F*0.062
		gradient(low,high,point,shoulder,FROST if signum==1 else HONEY,
				HONEY if signum==1 else Color("e77720"), SHELL)
		beam(high, shoulder, 0.012, FROST, SHELL)
	# Curved leaf in the gap between adjacent points. The back is
	# closed, with glass above, a vein and a gilt edge catching light.
	var left := Vector3.ZERO
	var right := Vector3.ZERO
	var rib := Vector3.ZERO
	for j in 9:
		var t := float(j)/8
		var dir := d.rotated(F,0.27+t*0.54)
		var side := F.cross(dir)
		var spine := dir*(0.176+0.402*t) + F*(0.026*sin(PI*t)-0.07)
		var w := sin(t*PI)*0.114+0.002
		var l := spine-side*w
		var r := spine+side*w
		var mid := spine+F*w*0.74
		if j:
			gradient(left, l, mid, rib, NAVY, LACQUER, BLADE)
			gradient(rib, mid, r, right, FOAM, LACQUER, BLADE)
			beam(left,l,0.023,HONEY,BLADE)
			beam(right,r,0.014,FOAM,BLADE)
		left = l
		right = r
		rib = mid
	bead(rib,0.026,0.032,FROST,BLADE)


func rosette() -> ArrayMesh:
	var plate := Basis(R, PI/2)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0,-0.12),Vector2(.205,-.05),
			Vector2(.22,.112),Vector2(.167,.185),Vector2(0,.201)]),NAVY,20,FRAME,plate)
	hoop(F*0.153,0.174,0.027,HONEY,plate,24,FRAME)
	lathe(F*0.18,PackedVector2Array([Vector2(.15,0),Vector2(.132,.044),Vector2(.062,.092),
			Vector2(.001,.098)]),LACQUER,10,FRAME,plate)
	var face_z := F*0.289
	face(face_z+U*0.118, face_z+R*0.031, face_z-U*0.118, face_z-R*0.031,FROST,FOIL)
	face(face_z+F*.002+U*.034, face_z+F*.002+R*.092, face_z+F*.002-U*.034, face_z+F*.002-R*.092,FOAM,FOIL)
	for i in 5:
		var d := U.rotated(F,i*TAU/5.0)
		_petal(d,F.cross(d))
		# Five fine, disconnected brass arcs take the wind.
		var path := PackedVector3Array()
		for j in 12:
			var p := d.rotated(F,0.19+float(j)*0.059)
			path.append(p*(0.724+0.006*j)-F*0.052)
		cord(path,0.019,HONEY,BEAD)
		bead(path[0],0.032,0.038,FROST,BEAD)
		var stem := d*0.856
		var side := F.cross(d)
		face(stem+d*0.099,stem+side*0.045,stem-d*0.099,stem-side*0.045,FROST,BEAD)
	return build()


## A bright traveling note. Three filaments wind around its head.
func thread() -> ArrayMesh:
	for j in 3:
		for i in 23:
			var t := float(i)/22
			var a := t*4.32+j*TAU/3.0
			var across := U.rotated(F,a)
			var p := F*t*2.35+across*(0.02+t*0.23)
			var w := 0.049*(1.0-t)+0.001
			var n := _p.size()
			point(p-across*w,F,FOAM,j,t)
			point(p+across*w,F,FROST,j,t)
			if i:
				_tri.append_array([n-2,n,n+1,n-2,n+1,n-1])
	for i in 4:
		var v := R.rotated(F,PI*0.25*i)
		face(F*(-0.15),v*.148,F*.286,v.rotated(F,PI/2)*.103,HONEY if i%2 else FROST,FRAME)
	return build()
