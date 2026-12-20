extends "res://systems/story/client/cottage_joinery.gd"
## Closed drifts built out of rings, and tilted prisms with a chipped
## lower face. No stacks of intersecting white cards or transparent cones.
const POWDER := Color("fbfcff")
const BLUE_SHADE := Color("91b5dc")


## Local origin on the base, broad axis Z. Wind packs one edge of each
## overhang. The same profile at a softer exponent settles on the lawn.
func drift(p: Vector3, half: Vector2, height: float, phase: float, squared := false) -> void:
	var n := 52 if squared else 28
	var rows := [Vector2(0.86, -0.024), Vector2(0.97, 0.06), Vector2(1.0, 0.38),
		Vector2(0.963, 0.71), Vector2(0.836, 0.9), Vector2(0.63, 0.965), Vector2(0.34, 1.0), Vector2(0.02, 1.0)]
	var power := 0.37 if squared else 0.86
	for k in rows.size():
		var ring: Vector2 = rows[k]
		for i in n:
			var a := (i + 0.5) * TAU / n
			var x := signf(sin(a))*pow(absf(sin(a)), power)
			var z := signf(cos(a))*pow(absf(cos(a)), power)
			var wave := sin(6*a + phase)*0.051 + cos(3*a - phase)*0.079 + sin(9*a + phase)*0.042
			var r := ring.x*(1.0 + wave*(0.14 if squared else 0.68))
			var h := ring.y*(1.0+wave*ring.x)
			if squared:
				h += maxf(x,0)*r*(0.28 + 0.15*cos(a*3+phase))
				h += ring.y * ring.x * (0.18*sin(a*3 + phase) + 0.08*cos(4.0*z+phase))
			var d := Vector3(half.x*r*x, height*h, half.y*r*z)
			if k == 0:
				d.y = -0.009
			var edge := Vector3(sin(a)/half.x, 0, cos(a)/half.y).normalized()
			if squared:
				edge = Vector3(sin(a)*absf(sin(a))/half.x, 0, cos(a)*absf(cos(a))/half.y).normalized()
			var normal := edge.lerp(U, smoothstep(0.2, 0.96, ring.y)).normalized()
			if squared:
				# A long rippled lip on the outer edge, little ridges on top.
				d.x += maxf(x,0)*r*r*(0.061 + 0.043*sin(12.0*z+phase) - 0.059*cos(4.0*z+phase))
				normal = (normal + Vector3(0.13*sin(z*7.0 + phase), 0.0, 0.18*sin(2.4*a+phase))*r).normalized()
			var tone := BLUE_SHADE.lerp(POWDER, smoothstep(0.03,1.05,h))
			tone = tone.lerp(Color("80a8da"), clampf(-wave + 0.052*sin(z*8.0+phase),0.0,0.28))
			point(p + d, normal, tone, BASE, 0.0)
	var base := _p.size() - n*rows.size()
	for k in rows.size()-1:
		for i in n:
			var a := base + k*n + i
			var b := base + k*n + (i+1)%n
			_tri.append_array(PackedInt32Array([a,a+n,b+n, a,b+n,b]))
	for k in [0,1]:
		var begin: int = base if k == 0 else base + n*(rows.size()-1)
		var center := _p.size()
		point(p + U * (-0.009 if k == 0 else height), -U if k == 0 else U, BLUE_SHADE if k == 0 else POWDER, BASE, 0)
		for i in n:
			var a: int = begin + i
			var b: int = begin + (i+1)%n
			if k == 0:
				_tri.append_array(PackedInt32Array([center,a,b]))
			else:
				_tri.append_array(PackedInt32Array([center,b,a]))


func frost(p: Vector3, radius: float, length: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var profile := [Vector2(1.63,-0.032),Vector2(1.46,0.051),Vector2(0.98,0.15),
		Vector2(0.82,0.29),Vector2(0.81,0.33),Vector2(0.62,0.52),Vector2(0.34,0.8),Vector2(0.047,1.0)]
	var n := 9
	var delta := radial(rng.randf()*TAU)*rng.randf_range(0.28,0.72)*radius
	var shades := [Color("81bdeb"),Color("e8ffff"),Color("b1edf7"), Color("699aca"),
		Color("83daf4"),Color("e6ffff"),Color("bfe2ff"),Color("f4ffff"),Color("62afda")]
	var prev := PackedVector3Array()
	var phase := rng.randf()*TAU
	for j in profile.size():
		var row: Vector2 = profile[j]
		var ring := PackedVector3Array()
		for i in n:
			var a := phase + TAU*i/n + 0.31*row.y
			var q := radial(a) * radius*row.x*rng.randf_range(0.85,1.16)
			ring.append(p - U*(row.y*length) + q + delta*row.y*row.y)
		if j == 0:
			# The break is exposed when the icicle leaves the beam.
			var lid := _p.size()
			point(p - U*row.y*length,U,BLUE_SHADE,BRASS,0.0)
			for q in ring:
				point(q,U,POWDER,BRASS,0.0)
			for i in n:
				_tri.append_array(PackedInt32Array([lid,lid+1+(i+1)%n,lid+1+i]))
		if j > 0:
			for i in n:
				var k := (i+1)%n
				var tint: Color = shades[i]
				face(prev[i],ring[i],ring[k],prev[k],tint.lightened(0.29 if j in [1,4,7] else 0.0),BRASS)
		prev = ring
	bead(p + delta - U * length, radius*0.135, radius*0.176, POWDER, BRASS)
