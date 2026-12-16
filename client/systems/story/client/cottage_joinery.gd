extends "res://systems/world/atelier_mesh.gd"
## Furniture for the cottage. One indexed surface per moving piece, one
## rigid body with compound boxes per stationary piece. All dimensions in m.
const PINE := Color("bd7450")
const LIGHT := Color("efbd82")
const UMBER := Color("5e3b39")
const BLUE := Color("396b93")
const NAVY := Color("274265")
const INDIGO := Color("475187")
const LINEN := Color("fff7df")


func put(parent: Node3D, title: String, mat: Material = null) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = title
	piece.mesh = build()
	piece.material_override = mat if mat else G.sys("world").details.material()
	parent.add_child(piece)
	return piece


static func timber(root: Node3D, title: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	body.set_meta("climb", false)
	root.add_child(body)
	return body


static func shape(body: StaticBody3D, p: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var s := CollisionShape3D.new()
	s.shape = box
	s.position = p
	s.rotation = rot
	body.add_child(s)


## A slat built from a bevelled section, with a lighter planed edge and
## short end grain. Origin at the centre, long axis X.
func slat(p: Vector3, size: Vector3, tint: Color, frame := Basis.IDENTITY) -> void:
	var cut := size * 0.5
	var e := minf(0.012, minf(cut.y, cut.z) * 0.4)
	var h := cut.y
	var b := cut.z
	var end := frame.x * cut.x
	var section := PackedVector2Array([Vector2(-h, -b), Vector2(h-e, -b), Vector2(h, -b+e), Vector2(h, b-e),
		Vector2(h-e, b), Vector2(-h, b)])
	for j in section.size():
		var a := p + frame.y * section[j].x + frame.z * section[j].y
		var k := (j + 1) % section.size()
		var z := p + frame.y * section[k].x + frame.z * section[k].y
		var tone := tint.lightened(0.23) if j in [1, 3] else tint.darkened(0.18 if j == 5 else 0.0)
		face(a - end, z - end, z + end, a + end, tone)
	for s: float in [-1, 1]:
		var c := p + end * s
		var a := frame.y * (h - e)
		var d := frame.z * b * s
		face(c - a - d, c + a - d, c + a + d, c - a + d, tint.darkened(0.14))
