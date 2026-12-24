extends RefCounted
## Field walls and rail fences of the baked country, as something she can bump into: one static body of boxes per chunk, on
## a physics layer only her own feet and rays know (player.gd set_state). She hops over them (player.gd _low_ahead); the
## broom, spells, foes, herds and the camera pass as before, so nothing that finds its own way gets stuck at one.

const LAYER := 8
## The solid's height before the piece's own scale, m: a hand under what is drawn, so that a hop clears it.
const TALL := {"flora_drywall": 0.98, "flora_fence": 0.94}
const THIN := 0.08             # half thickness at least, m


## Any thread. rows: world.pieces(): [[kind, its box, floats, floats a row]] -> [[Transform3D, half extents]]
static func boxes(rows: Array) -> Array:
	var out := []
	for r in rows:
		var lo := Vector3(r[1].min[0], r[1].min[1], r[1].min[2])
		var hi := Vector3(r[1].max[0], r[1].max[1], r[1].max[2])
		var tall: float = TALL[r[0]]
		var b: PackedFloat32Array = r[2]
		for o in range(0, b.size(), int(r[3])):
			var x := Vector3(b[o], b[o + 4], b[o + 8])
			var y := Vector3(b[o + 1], b[o + 5], b[o + 9])
			var z := Vector3(b[o + 2], b[o + 6], b[o + 10])
			var mid := Vector3(b[o + 3], b[o + 7], b[o + 11]) + x * (lo.x + hi.x) * 0.5 + y * tall * 0.5 + z * (lo.z + hi.z) * 0.5
			var half := Vector3((hi.x - lo.x) * 0.5 * x.length(), tall * 0.5 * y.length(), maxf(THIN, (hi.z - lo.z) * 0.5 * z.length()))
			out.append([Transform3D(Basis(x, y, z).orthonormalized(), mid), half])
	return out


static func body(list: Array, space: RID) -> RID:
	var id := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(id, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(id, LAYER)
	PhysicsServer3D.body_set_collision_mask(id, 0)
	for q in list:
		var shape := PhysicsServer3D.box_shape_create()
		PhysicsServer3D.shape_set_data(shape, q[1])
		PhysicsServer3D.body_add_shape(id, shape, q[0])
	PhysicsServer3D.body_set_space(id, space)
	return id
