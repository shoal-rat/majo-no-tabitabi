extends "res://systems/story/client/cottage_joinery.gd"
## A turned post, verdigris roof, folded brass seams and the same six
## honey panes seen from the last meadow. Local Y=2.42 m is the light.
const JADE := Color("32787b")
const PATINA := Color("7dc3ae")
const AMBER := Color("ffd075")
const INK := Color("332e40")
const MIDDLE := U * 2.42
const Glimmer := preload("res://systems/story/client/night_glimmer.gdshader")


func make(parent: Node3D) -> MeshInstance3D:
	lathe(Vector3.ZERO, [Vector2(0.184,-0.052),Vector2(0.18,0.082),Vector2(0.132,0.143),
		Vector2(0.118,0.496),Vector2(0.071,0.582),Vector2(0.048,1.882),
		Vector2(0.08,1.981),Vector2(0.064,2.067),Vector2(0.157,2.175)], OAK, 12)
	for v in [Vector2(0.174,0.081), Vector2(0.119,0.444),Vector2(0.090,0.558),
			Vector2(0.06,1.9), Vector2(0.079,1.979),Vector2(0.077,2.093)]:
		hoop(U*v.y, v.x, 0.014, GILT)
	lathe(MIDDLE, [Vector2(0.107,-0.291), Vector2(0.204,-0.216),
		Vector2(0.213,-0.182), Vector2(0.021,-0.177)], JADE, 12, BRASS)
	lathe(MIDDLE, [Vector2(0.178,-0.181),Vector2(0.213,0.153)], AMBER, 6, LAMP)
	lathe(MIDDLE, [Vector2(0.001,0.134), Vector2(0.296,0.135), Vector2(0.304,0.158),
		Vector2(0.232,0.193), Vector2(0.118,0.305), Vector2(0.062,0.39), Vector2(0.002,0.398)], JADE, 6, BRASS)
	for i in 6:
		var a := i*TAU/6.0
		var d := radial(a)
		var base := MIDDLE + d*0.18 - U*0.184
		var top := MIDDLE + d*0.217 + U*0.151
		beam(base, top, 0.019, INK, BRASS)
		beam(top, MIDDLE + radial(a + TAU/6.0)*0.217 + U*0.15, 0.031, GILT, BRASS)
		cord([MIDDLE + d*0.306 + U*0.16, MIDDLE + d*0.234 + U*0.194,
			MIDDLE + d*0.119 + U*0.307,MIDDLE + d*0.063 + U*0.391],0.009,PATINA,BRASS)
		var mid := MIDDLE + radial(a+PI/6.0)*0.174
		var side := radial(a+PI/6.0+PI/2.0)*0.04
		var tip := U*0.073
		for sign_x in [-1.0,1.0]:
			beam(mid+side*sign_x,mid+tip,0.009,INK)
			beam(mid+side*sign_x,mid-tip,0.009,INK)
		bead(mid,0.016,0.024,UMBER,BRASS)
		var tassel := MIDDLE + d*0.294 + U*0.136
		beam(tassel, tassel-U*0.087, 0.008, GILT)
		bead(tassel-U*0.091, 0.018, 0.034, AMBER, BRASS)
	hoop(MIDDLE - U*0.199, 0.206, 0.012, GILT)
	bead(MIDDLE + U*0.407, 0.073, 0.066, GILT, BRASS)
	hoop(MIDDLE + U*0.534, 0.076, 0.011, GILT, Basis(R,PI / 2.0), 20)
	put(parent, "Waylight")
	Look.grass_hold(parent,Vector3(0.198,0.01,0.198))
	return halo(parent,MIDDLE,1.0, Color("ffba69"),0.0,true)


static func halo(root: Node3D, at: Vector3, radius: float, tint: Color, phase: float, window := false) -> MeshInstance3D:
	var glow := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * radius * 2.0
	var mat := ShaderMaterial.new()
	mat.shader = Glimmer
	mat.set_shader_parameter("tint",tint)
	mat.set_shader_parameter("phase",phase)
	mat.set_shader_parameter("window_light",window)
	glow.mesh = quad
	glow.material_override = mat
	glow.extra_cull_margin = radius * 1.6
	glow.position = at
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glow)
	return glow
