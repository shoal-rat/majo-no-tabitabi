extends RefCounted
## A folded flight feather lit on one side and cool on the other.
## Both the feather and boot fit a single instanced surface. +Z leads.
const MeshBook := preload("res://systems/world/atelier_mesh.gd")
const INK := Color("#23416c")
const TIDE := Color("#4aa4c9")
const MILK := Color("#fffcdd")
const SUN := Color("#ffc957")


static func wing() -> ArrayMesh:
	var m := MeshBook.new()
	for side in [-1.0,1.0]:
		var root := Vector3(0,0,0.27)
		var mid := Vector3(side*0.14,0.038,0.008)
		var tip := Vector3(side*0.36,0.15,-0.23)
		var below := Vector3(side*0.163,0.012,-0.17)
		var tail := Vector3(side*0.046,-0.056,-0.08)
		# Three folds change colour as the bird turns in the wind.
		m.gradient(root,mid,tip,root.lerp(tip,0.46),MILK,Color("#98efff"),1)
		m.gradient(mid,below,tip,tip.lerp(mid,0.3),TIDE,INK,1)
		m.gradient(root,tail,below,mid,SUN,TIDE,1)
		var ridge := Vector3(side*0.074,0.027,0.052)
		m.gradient(root,root.lerp(mid,0.75),ridge,Vector3(0,0.036,-0.02),MILK,SUN,1)
		# A split tail is readable at grazing angles and from directly above.
		m.gradient(tail,below,Vector3(side*0.245,0.011,-0.34),Vector3(side*0.118,-0.05,-0.185),
			Color("#b0faff"),INK,1)
		var core := Vector3(0,0.002,0.1)
		var crossbar := Vector3(0.055*side,0.002,-0.02)
		for y in [-1.0,1.0]:
			var end := Vector3(0,0.002+0.15*y,-0.046)
			m.gradient(core,crossbar,Vector3(0,0.002,-0.17),end,MILK,SUN,2)
	return m.build()


static func print_mesh() -> ArrayMesh:
	var m := MeshBook.new()
	# Toe and heel, bevel, instep, and the light catching the edge of
	# the impression. Mirror only the local shape for the other foot.
	_sole(m,[[0.134,0.027,0.004],[0.116,0.049,0.002],[0.045,0.058,0.0],
			[-0.012,0.050,-0.002],[-0.035,0.034,-0.007]])
	_sole(m,[[-0.057,0.035,-0.004],[-0.068,0.045,-0.003],
			[-0.117,0.044,0.0],[-0.139,0.028,0.0]])
	return m.build()


static func _sole(m, profile: Array) -> void:
	var shadow := Color("#392f42")
	var sand := Color("#8c684e")
	var rim := Color("#f1cf94")
	for i in range(1,profile.size()):
		var p: Array = profile[i-1]
		var q: Array = profile[i]
		var a := Vector3(p[2]-p[1],0,p[0])
		var b := Vector3(p[2]+p[1],0,p[0])
		var c := Vector3(q[2]+q[1],0,q[0])
		var d := Vector3(q[2]-q[1],0,q[0])
		m.gradient(a,b,c,d,shadow,sand)
		var glint := Vector3(0.012,0.006,0)
		m.face(b,b+glint,c+glint,c,rim)
		m.face(a,a-glint,d-glint,d,shadow)
