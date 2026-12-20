extends "res://systems/story/client/cottage_joinery.gd"
## Cut birch in the teaching meadow. The contact plane and the kit's
## bottle base are the same height. Roots run down into the actual slope.
const HIGH := 0.74
const FOOT := 0.479


func place(parent: Node3D, at: Vector3, ground: Callable, k: int) -> void:
	var stump := timber(parent, "Birch%d" % k)
	stump.position = at
	stump.collision_layer = 0
	var footprint := CylinderShape3D.new()
	footprint.radius = FOOT
	footprint.height = HIGH
	var solid := CollisionShape3D.new()
	solid.position.y = HIGH * 0.5
	solid.shape = footprint
	stump.add_child(solid)
	Look.grass_hold(stump, Vector3(0.69, 0.05, 0.69))
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.57, -0.24), Vector2(0.49, 0.34),
		Vector2(0.475, HIGH-0.017), Vector2(0.46, HIGH), Vector2(0.001, HIGH)]), LIGHT, 40)
	for i in 37:
		var a := (i + 1.3*k)*TAU/37.0
		var bark := PINE.lerp(UMBER, 0.28 + 0.22*sin(32.4*a))
		var d := radial(a)
		var j := radial(a+TAU/37.0)
		var p := d * (0.573+0.03*cos(a*8.0)) - U*0.24
		var q := j * (0.573+0.03*cos((a+TAU/37.0)*8.0)) - U*0.24
		var y := HIGH - 0.012 - 0.015*absf(sin(a*12.7))
		var u := d*(0.483+0.009*sin(a*8.0)) + U*y
		var v := j*(0.483+0.009*sin((a+TAU/37.0)*8.0)) + U*y
		gradient(p, q, v, u, bark.darkened(0.46), bark)
		face(u, v, j*0.452 + U*HIGH, d*0.452 + U*HIGH, bark.lightened(0.16))
		if i % 3:
			var s := p.lerp(q, 0.64)
			var t := u.lerp(v, 0.37)
			var x := d*0.004
			face(s.lerp(t, 0.44)+x, s.lerp(t, 0.44)+x+(q-p)*0.12, t+x, t+x+(u-v)*0.02, UMBER)
	var c := U * HIGH
	# Irregular end grain. Each run closes at the same angular sample.
	for r: float in [0.049, 0.092, 0.151, 0.182, 0.241, 0.322, 0.352, 0.414, 0.446]:
		var ring := PackedVector3Array()
		for i in 41:
			var a := TAU*i/40.0
			var drift := R*(FOOT-r)*0.11 + F*0.013
			ring.append(c+drift+radial(a)*(r+0.004*sin(5.0*a+k)+0.006*cos(3.0*a)))
		cord(ring, 0.004 if r < 0.41 else 0.006, PINE.lerp(LIGHT, 0.36), BASE, 4)
	for j in 9:
		var d := radial(j*TAU/9.0 + k*1.14)
		var end := d*(0.66 + 0.15*sin(3.9*j))
		end.y = float(ground.call(at.x + end.x, at.z + end.z))-at.y
		var root := d*0.421 + U*(0.39 + 0.14*cos(4.0*j))
		cord(PackedVector3Array([root, d*0.51 + U*0.152, end-U*0.071]), 0.088, OAK, BASE, 7)
		if j % 3 == 0:
			flowers(end, 0.66, k*5+j, Color("f5b0aa") if k == 0 else LINEN)
		var a := c + d*0.447 + U*0.002
		var b := c + d*(0.292 + 0.07*cos(5.0*j)) + U*0.002
		var t := U.cross(d)
		face(a+t*0.011, a-t*0.007, b-t*0.003, b, OAK)
	put(stump, "Clearing")
