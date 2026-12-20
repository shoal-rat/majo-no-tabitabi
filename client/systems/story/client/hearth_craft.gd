extends "res://systems/story/client/cottage_joinery.gd"
## The first breakfast the pupil prepares. Dimensions are local to the
## fire ring and the table, so a change of ground height cannot float
## the kettle. Each rigid piece is a single indexed surface.
const COPPER := Color("bd6038")
const SOOT := Color("332733")
const HONEY := Color("ffd97a")
const JADE := Color("428662")
const HERB := Color("9abb42")
const STAND := 0.466
const LIP := Vector3(0, 0.212, 0.255)
const GRIP := Vector3(0.0, 0.338, 0.0)


func hearth() -> void:
	var earth := Color("82716b")
	lathe(Vector3.ZERO, [Vector2(0.27,-0.05), Vector2(0.321,0.076), Vector2(0.313,0.108),
		Vector2(0.293,0.137), Vector2(0.197,0.151), Vector2(0.001,0.151)], earth, 16)
	lathe(Vector3.ZERO, [Vector2(0.22,0.142), Vector2(0.198,0.158), Vector2(0.001,0.164)], SOOT, 16)
	# Separately dressed voussoirs leave an iron binding visible in the joints.
	for j in 11:
		var a := TAU*j/11.0
		var b := a + TAU/11.0 - 0.027
		var h := 0.273 + 0.014*sin(j*11.7)
		var tint := earth.lerp(STONE, 0.39 + 0.18*sin(j*33.1))
		var x := radial(a)
		var z := radial(b)
		var foot := U*(0.078 + 0.011*cos(j*19.0))
		var rim := U*(h-0.032)
		var l := x*0.326 + U*h
		var r := z*0.326 + U*h
		gradient(x*0.298 + foot,z*0.298 + foot,z*0.35 + rim,x*0.35 + rim,earth,tint)
		face(x*0.35 + rim,z*0.35 + rim,r,l,tint.lightened(0.12))
		gradient(l,r,z*0.235 + U*h,x*0.235 + U*h,tint.lightened(0.18),earth)
		gradient(z*0.235 + U*h,x*0.235 + U*h,x*0.20 + U*0.14,z*0.20 + U*0.14,earth,SOOT)
		for dir: Vector3 in [x, z]:
			face(dir*0.21 + foot,dir*0.298 + foot,dir*0.346 + rim,dir*0.226 + U*h,earth)
	hoop(U*0.16,0.324,0.012,IRON,Basis.IDENTITY,32,BASE)
	for i in 6:
		var frame := Basis(U, i*1.17)*Basis(R, 0.25*(-1 if i%2 else 1))
		var p := U*(0.214 + i*0.014) + radial(i*1.17)*0.065
		slat(p,Vector3(0.296,0.044,0.059),UMBER if i%2 else SOOT,frame)
		for j in 3:
			var c := p + frame*Vector3(0.048-j*0.029,0.023,0.013*cos(j*3.1))
			block(c,Vector3(0.03,0.003,0.005),SOOT,frame)


func trivet() -> void:
	# Three feet rest inside the pit. Each iron arm meets the underside
	# of the kettle at STAND. The stone rim is deliberately uneven.
	for j in 3:
		var d := radial(j*TAU/3.0 + 0.36)
		var outer := d*0.186
		var top := U*(STAND-0.012)
		cord([outer + U*0.15, d*0.177 + U*0.35, d*0.149 + top, d*0.069 + top],0.012,IRON,BASE,7)
		bead(d*0.167 + U*0.382,0.016,0.015,GILT,BRASS)
	hoop(U*0.38,0.168,0.008,IRON,Basis.IDENTITY,22,BASE)


func pot_body() -> void:
	lathe(Vector3.ZERO, [Vector2(0.001,0), Vector2(0.112,0), Vector2(0.141,0.037), Vector2(0.146,0.072)],SOOT,24)
	lathe(Vector3.ZERO, [Vector2(0.146,0.072), Vector2(0.14,0.126), Vector2(0.117,0.168),
		Vector2(0.086,0.18),Vector2(0.082,0.19),Vector2(0.075,0.19),Vector2(0.075,0.167)],COPPER,24,BRASS)
	hoop(U*0.072,0.145,0.003,ROPE,Basis.IDENTITY,24)
	hoop(U*0.185,0.085,0.005,GILT,Basis.IDENTITY,24)
	lathe(U*0.166,[Vector2(0.076,0),Vector2(0.001,0)],SOOT,24)
	# Raised seams and a repeating chased wheat motif.
	for i in 12:
		var d := radial(TAU*i/12.0)
		var across := d.cross(U)
		var p := d*0.145 + U*0.09
		for s: float in [-1,1]:
			var q := p + across*s*0.012 + U*0.016 - d*0.0017
			var side := across*0.004
			face(p,p.lerp(q,0.5)-side,q,p.lerp(q,0.5)+side,GILT,BRASS)
	var neck: Array[Vector3] = [Vector3(0,0.085,0.118),Vector3(0,0.104,0.181),Vector3(0,0.168,0.219),LIP]
	var widths: Array[float] = [0.049,0.033,0.018,0.024]
	var b := axis_basis((LIP-neck[2]).normalized())
	for j in range(1,neck.size()):
		var t := axis_basis((neck[j]-neck[j-1]).normalized())
		var last := axis_basis((neck[j-1]-neck[j-2]).normalized()) if j > 1 else t
		for i in 12:
			var a := radial(i*TAU/12.0)
			var z := radial((i+1)*TAU/12.0)
			face(neck[j-1]+last*a*widths[j-1],neck[j-1]+last*z*widths[j-1],
				neck[j]+t*z*widths[j],neck[j]+t*a*widths[j],COPPER,BRASS)
	hoop(LIP,0.024,0.003,GILT,b,12)
	lathe(LIP,[Vector2(0.022,0),Vector2(0.018,-0.01),Vector2(0.001,-0.023)],SOOT,12,BASE,b)
	for s: float in [-1,1]:
		var d := R*s
		var pin := d*0.135 + U*0.133
		bead(pin,0.019,0.02,GILT,BRASS)
		cord([pin, d*0.151 + U*0.204,d*0.133 + U*0.274,
			d*0.098 + U*0.321,d*0.067 + GRIP],0.009,IRON,BASE,8)
		bead(GRIP+d*0.071,0.016,0.018,GILT,BRASS)
	lathe(GRIP,[Vector2(0.012,-0.071),Vector2(0.017,-0.043), Vector2(0.017,0.043),
		Vector2(0.012,0.071)],UMBER,10,BASE,axis_basis(R))


func cap() -> void:
	lathe(Vector3.ZERO,[Vector2(0.085,0),Vector2(0.088,0.008),Vector2(0.064,0.023),
		Vector2(0.027,0.029),Vector2(0.001,0.03)],COPPER,24,BRASS)
	hoop(U*0.008,0.086,0.004,HONEY,Basis.IDENTITY,24)
	lathe(Vector3.ZERO,[Vector2(0.023,0.029),Vector2(0.011,0.039),Vector2(0.021,0.052),
		Vector2(0.016,0.059),Vector2(0.001,0.063)],IRON,12)
	hoop(U*0.05,0.02,0.003,GILT)


func greens(seed_value: int) -> void:
	# Radial basal leaves, branching flower stems, white rays and gold
	# centres. Lower and upper sets share their shapes with the salad.
	var turn := seed_value*2.39
	for i in 12:
		var d := radial(turn + 2.4*i)
		var c := JADE.lerp(HERB,0.42+0.38*sin(i*1.65))
		var v := d*(0.317-0.017*i) + U*(0.108+0.026*i)
		leaf(U*0.026, v, 0.091-0.003*i,c,U)
		beam(U*0.003,U*0.026 + v*0.67,0.006,c.lightened(0.13),GREEN)
	for j in 4:
		var d := radial(turn+TAU*j/4.0)
		var t := U.cross(d)
		var p := d*(0.116+0.025*j) + U*(0.806-j*0.075+0.035*sin(turn))
		var q := d*0.05 + U*(p.y*0.48)
		cord([-U*0.041,q,p],0.007,JADE,BASE,5)
		for k in 4:
			var side := t if k%2 else -t
			var axis := (side+0.56*d).normalized()
			leaf(q.lerp(p,0.124*k),axis*0.104+U*0.097,0.051,HERB if k%2 else JADE,U)
		flower_head(p,0.059,(d*0.45+U).normalized())
		var off := p+t*0.071-U*0.097
		cord([q.lerp(p,0.38),off],0.004,JADE)
		flower_head(off,0.041,(t+U).normalized())


func flower_head(p: Vector3, w: float, normal: Vector3) -> void:
	var b := axis_basis(normal)
	for k in 9:
		var ray := b*radial(k*TAU/9.0)
		leaf(p, (ray+normal*0.31)*w, w*0.255, LINEN if k%3 else Color("fff7af"),normal)
	bead(p+normal*(w*0.12), w*0.31, w*0.22, HONEY)


func plate() -> void:
	var c := Vector3(0.005,0.801,-0.01)
	lathe(c,[Vector2(0.097,0), Vector2(0.146,0.023),Vector2(0.194,0.062),
		Vector2(0.19,0.073),Vector2(0.119,0.031),Vector2(0.001,0.021)],LINEN,24)
	hoop(c+U*0.067,0.192,0.004,INDIGO,Basis.IDENTITY,24,BASE)
	hoop(c+U*0.073,0.189,0.002,HONEY,Basis.IDENTITY,24)
	for i in 26:
		var d := radial(i*2.4)
		var f := i*0.031
		var p := c + U*(0.025+f*0.084)
		var v := d*(0.177-f*0.124) + U*(0.061+0.029*sin(i*4.34))
		leaf(p,v,0.057,HERB.lerp(JADE,0.55+0.43*cos(i*2.33)),U)
		if i in [3,11,16]:
			flower_head(p+v*0.93,0.032,U)
		if i%3 == 0:
			bead(p+v*0.73,0.006,0.005,WATER,BRASS)


func curls() -> void:
	# Two fine twisting ribbons. The vertex shader drifts each tuft away
	# from the fixed lip. UVs follow the arc rather than a screen quad.
	for i in 2:
		var start := _p.size()
		for k in 19:
			var t := k/18.0
			var across := radial(4.0*t+1.53*i)
			var p := U*t*0.43 + Vector3(0.007*i,0,0.102*t)
			for j in 2:
				var s := 2.0*j - 1.0
				var x := p+across*s*(0.012+0.058*t)
				point(x, F, CREAM, j, t)
				if k and j:
					var end := start+2*k
					_tri.append_array(PackedInt32Array([end-2,end-1,end+1,end-2,end+1,end]))
