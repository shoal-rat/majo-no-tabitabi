extends "res://systems/story/client/cottage_breakfast.gd"
## Winter stool, scorched board and the shallow lintel just outside the
## doorway. Measurements keep the cup and the falling ice on their marks.
const GLASS_ICE := Color("acddf1")
const RUSSET := Color("ab4f2c")
const PLANK_TONE := Color("bf8059")
const SEASONED := Color("6c433d")


func stool() -> void:
	var profile := PackedVector2Array([Vector2(0.001,0.419),Vector2(0.166,0.419),Vector2(0.18,0.428),
		Vector2(0.18,0.47),Vector2(0.17,0.48),Vector2(0.001,0.48)])
	lathe(Vector3.ZERO,profile,PINE,24)
	hoop(U*0.473,0.172,0.0045,LIGHT,Basis.IDENTITY,24,BASE)
	hoop(U*0.429,0.179,0.0045,UMBER,Basis.IDENTITY,24,BASE)
	for i in 3:
		var b := radial(i*TAU/3.0)*0.154
		var t := b*0.63 + U*0.43
		var along := axis_basis((t-b).normalized())
		lathe(b,[Vector2(0.024,0),Vector2(0.022,0.08),Vector2(0.031,0.117),Vector2(0.031,0.151),
			Vector2(0.022,0.163),Vector2(0.018,0.286),Vector2(0.034,0.342),Vector2(0.025,0.374),
			Vector2(0.027,0.435)],SEASONED,9,BASE,along)
		hoop(b+along.y*0.124,0.031,0.0039,GILT,along,10)
		beam(U*0.141,b+along.y*0.141,0.024,PLANK_TONE)
	cup(U*0.48,1.0)


func burn_mark() -> void:
	var ang := Basis(U,-0.241)
	for i in 2:
		var at := ang*F*(i-0.5)*0.195
		slat(at+U*0.024,Vector3(0.762-i*0.063,0.053,0.192),OAK if i else PINE,ang)
		for j: float in [-1,1]:
			bead(at + ang*R*j*0.269 + U*0.05,0.009,0.005,IRON,BRASS)
		for n in 3:
			var start := at + U*0.051 + ang*F*(n-1)*0.056
			beam(start - ang*R*(0.29-0.064*n),start + ang*R*(0.08+0.09*n),0.0021,SEASONED)
	lathe(U*0.054,[Vector2(0.095,-0.004),Vector2(0.06,0.001),Vector2(0.001,0.002)],Color("442f35"),11)
	lathe(U*0.056,[Vector2(0.046,0.0),Vector2(0.044,0.021),Vector2(0.012,0.03),Vector2(0.001,0.031)],
		Color("302337"),8)


func spark() -> void:
	lathe(U*0.056,[Vector2(0.049,0.0),Vector2(0.041,0.021),Vector2(0.006,0.039),Vector2(0.001,0.041)],
		Color("ff5927"),9,LAMP)
	for i in 5:
		var p := U*0.072 + radial(i*2.35)*0.023
		beam(p,p+U*(0.023+0.011*cos(i))+R*0.017,0.011,GILT,LAMP)
		bead(U*0.056+radial(i*2.41)*0.069,0.009,0.004,RUSSET,LAMP)


## A narrow hood over the timber rail catches water from the wall.
func lintel() -> void:
	slat(Vector3(0,0.088,-0.19),Vector3(3.21,0.11,0.674),SEASONED,Basis(R,0.14))
	slat(Vector3(0,0.015,0.084),Vector3(3.246,0.081,0.072),OAK)
	slat(Vector3(0,-0.015,0.116),Vector3(3.244,0.031,0.021),LIGHT)
	for s: float in [-1,1]:
		var p := R*s*1.436
		beam(p + Vector3(0,-0.41,-0.487),p + Vector3(0,0.02,0.035),0.082,OAK)
		block(p + Vector3(0,0.036,0.119),Vector3(0.12,0.12,0.02),NAVY)
		bead(p + Vector3(0,0.036,0.136),0.022,0.023,GILT,BRASS)
	for i in 21:
		slat(Vector3(-1.51+i*0.151,0.154,-0.18),Vector3(0.146,0.033,0.651),BLUE.lerp(INDIGO,sin(i*3.47)*0.29),Basis(R,0.14))


func chip() -> void:
	block(Vector3.ZERO,Vector3(0.038,0.032,0.031),GLASS_ICE,Basis(F,0.47)*Basis(U,0.39),BRASS)
	block(Vector3(0.003,0.011,0.006),Vector3(0.026,0.014,0.019),CREAM,Basis(F,0.47),BRASS)
