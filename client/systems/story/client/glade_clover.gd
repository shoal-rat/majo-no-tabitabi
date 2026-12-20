extends "res://systems/story/client/cottage_joinery.gd"
## Red clover on the dry side of the washing line. Each head is a
## dome of folded florets, above three veined, heart-shaped leaflets.
const STALK := Color("51824a")
const PALE := Color("c4e188")
const TIPS := [Color("ff94af"),Color("ffbad1"),Color("fff0d3"),Color("ef7f9b")]


func plant(parent: Node3D, at: Vector3) -> MeshInstance3D:
	var world = G.sys("world")
	for i in 27:
		var theta := float(i)*2.39996
		var side := radial(theta)
		var base := side*sqrt(float(i)/27.0)*0.85
		base.y = world.height_at(at.x+base.x,at.z+base.z)-at.y-0.034
		var h := 0.26+sin(float(i)*2.63)*0.052 + (0.15 if i < 10 else 0.044)
		var bud := base + side*0.095 + U*h
		var bend := base.lerp(bud,0.68) + radial(theta*3.1)*0.054
		var frame := Basis(U,theta*1.72)
		beam(base,bend,0.009,STALK)
		beam(bend,bud,0.008,STALK)
		for j in 3:
			var dir := frame*radial(float(j)*TAU/3.0)
			_leaflet(bend,dir,(i+j)%3)
		_bloom(bud,frame,0.87+0.19*sin(i*1.37),TIPS[i%4])
	var patch := put(parent,"LastClovers")
	patch.global_position = at
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Look.grass_hold(patch,Vector3(0.82,0.08,0.82))
	return patch


func _leaflet(base: Vector3, dir: Vector3, i: int) -> void:
	var span := dir*0.113 + U*(0.01+float(i)*0.019)
	var x := dir.cross(U)*0.042
	var origin := base+span*0.11
	var vein := base+span*0.63+U*0.014
	var tip := base+span
	for j: float in [-1,1]:
		var edge := vein+x*j-U*0.012
		var point := tip + x*(j*0.67)+U*0.007
		var notch := vein.lerp(tip,0.38)
		var color := LEAF if j < 0 else LEAF.lightened(0.10)
		gradient(origin,edge,point,vein,STALK,color,GREEN)
		face(vein,point,tip,notch,color,GREEN)
		var k := edge.lerp(point,0.54)
		face(vein+U*0.002,k+U*0.002,k+dir*0.008+U*0.003,vein+dir*0.01+U*0.004,PALE,GREEN)


func _bloom(bud: Vector3, frame: Basis, size: float, tint: Color) -> void:
	for i in 19:
		var k := (i+0.5)/19.0
		var d := frame*radial(i*2.39996)
		var up := 1.17*k - 0.19
		var axis := d*sqrt(1.0-up*up)+U*up
		var side := d.cross(U)*size*0.012
		var out := bud+axis*size*0.041
		var tip := out+U*0.01
		var base := bud-U*size*0.019
		var petal := out + side*0.15
		var c: Color = tint.lerp(CREAM,k*0.38)
		gradient(base,out-side,tip,petal,tint.darkened(0.42),c,SILK)
		gradient(base,petal,tip,out+side,tint.darkened(0.21),c.lightened(0.19),SILK)
