extends "res://systems/world/atelier_mesh.gd"
## Miniatures for the clearing. Each rigid part is a single indexed mesh.
## The two wings share their geometry and hinge at the thorax.
const INK := preload("res://systems/story/client/clearing_craft.gdshader")
const GLACIER := Color("2186bd")
const MILK := Color("f6fffe")
const SKY := Color("86e5ff")


func piece(parent: Node3D, label: String, mat: ShaderMaterial = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = build()
	if not mat:
		mat = ShaderMaterial.new()
		mat.shader = INK
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func butterfly(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "IceButterfly"
	parent.add_child(root)
	var mat := ShaderMaterial.new()
	mat.shader = INK
	var feather = get_script().new()
	feather.wing()
	var first: MeshInstance3D = feather.piece(root,"Port",mat)
	var other := MeshInstance3D.new()
	other.name = "Starboard"
	other.mesh = first.mesh
	other.material_override = mat
	other.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	other.scale = Vector3(-1,1,1)
	root.add_child(other)
	for k in 6:
		bead(F*(0.031-0.011*k),0.008-0.0007*k,0.008,GLACIER.lerp(SKY,0.12*k),LENS)
	for side: int in [-1,1]:
		var tip := Vector3(side*0.025,0.015,0.062)
		cord([F*0.03, Vector3(side*0.006,0.011,0.048), tip],0.0014,GLACIER)
		bead(tip,0.0026,0.003,MILK,LAMP)
	piece(root,"Rime",mat)
	root.visible = false
	return root


func wing() -> void:
	# Two folded fans. The inner panes shade toward the frost at the
	# scallops, with a second, paler edge to catch a grazing view.
	const OUTLINE := [
		[Vector2(12,21),Vector2(39,53),Vector2(80,73),Vector2(119,85),Vector2(108,55),
		Vector2(114,44),Vector2(100,29),Vector2(101,18),Vector2(90,5),Vector2(84,-9),Vector2(68,-19)],
		[Vector2(71,-10),Vector2(91,-24),Vector2(82,-37),Vector2(81,-50),Vector2(65,-58),
		Vector2(56,-74),Vector2(53,-62),Vector2(37,-60),Vector2(19,-40),Vector2(9,-21)]
	]
	for fan in 2:
		var shape: Array = OUTLINE[fan]
		var root := Vector3(0,0.003,0.01-0.029*fan)
		var prev := Vector3.ZERO
		for i in shape.size():
			var v: Vector2 = shape[i]
			var edge := Vector3(v.x, 11*sin(v.y*0.013)+2.6*(i%2)-3*fan,v.y)*0.001
			var rim := root.lerp(edge,0.88)
			if i:
				var p := root.lerp(prev,0.88)
				var u := root.lerp(prev,0.53)+U*0.006
				var w := root.lerp(edge,0.53)+U*0.006
				gradient(root.lerp(prev,0.04),root.lerp(edge,0.04),w,u,GLACIER,SKY,LENS)
				gradient(u,w,rim,p,SKY.lerp(GLACIER,0.28*(i%2)),MILK,LENS)
				gradient(prev,edge,rim,p,GLACIER,Color("65d9ee"),LENS)
				cord([prev,edge],0.00135,Color("23527d"))
				if i%2 == 0:
					cord([root,u,p],0.00115,MILK)
					bead((p+rim)*0.5+U*0.001,0.003,0.003,MILK,LAMP)
			prev = edge


func wreath(parent: Node3D) -> MeshInstance3D:
	# Braided grass, seed heads, daisies and the uneven lengths of the ties.
	for strand in 3:
		var path := PackedVector3Array()
		for j in 85:
			var a := TAU*j/84
			var weave := 12.0*a + TAU*strand/3
			path.append(radial(a)*(0.137+0.006*cos(weave))+U*(0.009*sin(weave)+0.004*cos(3*a)))
		cord(path,0.006,[MOSS,LIME,Color("90a44d")][strand])
	for i in 32:
		var a := i*TAU/32
		var d := radial(a)
		var along := radial(a+PI/2)
		var p := d*0.139 + U*(0.003*cos(a*3.0))
		var up := 0.036 if i%2 == 0 else -0.028
		leaf(p,along*(0.045+0.011*sin(i*1.73))+d*0.014+U*up,0.015,LIME if i%3 else LEAF,d)
		leaf(p,along*0.034+d*0.027-U*up*0.49,0.011,Color("64aa68"),d)
		if i%4 == 0 or i in [3,11,15,27]:
			var r := 0.023 if i%4 == 0 else 0.014
			var c := p+d*0.017+U*(0.005 if i%4 == 0 else -0.006)
			var col := MILK if i%4 == 0 else Color("fde27a")
			var facing := (d+U*0.28).normalized()
			for j in 8:
				var t := j*PI/4
				leaf(c,(along*cos(t)+facing.cross(along)*sin(t)+facing*0.19)*r,0.27*r,col,facing)
			bead(c+facing*0.006,r*0.42,r*0.39,GILT,BRASS)
		elif i%4 == 2:
			var end := p + along*0.036+U*0.054+d*0.015
			cord([p,end],0.0018,LEAF)
			for j in 5:
				leaf(end.lerp(p,j*0.079),U*0.013+along*(-0.009+0.019*(j%2)),0.004,Color("ffe994"),d)
	var part := piece(parent,"MeadowCrown")
	part.visible = false
	return part


func ember(parent: Node3D) -> MeshInstance3D:
	# A folded tongue with a bright core. Its visible edge is the mesh
	# silhouette. Each spiral rises at a slightly different speed.
	var pale := Color("ffffaf")
	var saffron := Color("ff9c27")
	var rose := Color("e8392c")
	bead(U*0.019,0.072,0.091,pale,LAMP)
	for i in 9:
		var phase := i*TAU/9
		var span := 0.119+0.061*sin(i*4.44)
		var last_a := Vector3.ZERO
		var last_b := Vector3.ZERO
		for j in 10:
			var t := j/9.0
			var width := 0.027*(1.0-0.97*t*t)
			var dir := phase+t*1.42
			var p := radial(dir)*(0.048+0.037*sin(PI*t)-t*t*0.036)+U*(t*(span+0.067)-0.055)
			var side := radial(dir+PI/2)*width
			var a := p-side
			var b := p+side
			if j:
				gradient(last_a,last_b,b,a,saffron.lerp(rose,(j-1)/9.0),saffron.lerp(rose,t),SPRAY)
			last_a = a
			last_b = b
		var q := radial(phase)*0.096+U*(span*0.9)
		bead(q,0.005,0.014,saffron,LAMP)
	var f := piece(parent,"FireSeed")
	f.visible = false
	return f
