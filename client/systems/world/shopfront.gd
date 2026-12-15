extends RefCounted
## The glass, projecting awning and street goods of one shop share a
## coordinate frame. The origin is at pavement height under the glass.
## Keep the shop entrance and the passage beneath an arcade clear.
const BAKER := 0
const HERBS := 1
const BROOM := 2
const BOOKS := 3
const TAILOR := 4
const FLOWERS := 5


static func _box(body: StaticBody3D, base: Transform3D, at: Vector3, size: Vector3, pitch := 0.0) -> void:
	var owner := body.create_shape_owner(body)
	var shape := BoxShape3D.new()
	shape.size = size
	body.shape_owner_set_transform(owner, base * Transform3D(Basis(Vector3.RIGHT, pitch), at))
	body.shape_owner_add_shape(owner, shape)


static func _goods(body: StaticBody3D, base: Transform3D, w: float, kind: int) -> void:
	var x := -w * 0.5 + 0.3
	match kind:
		BAKER:
			_box(body, base, Vector3(x + 0.20, 0.337, 0.365), Vector3(0.90, 0.675, 0.458))
		HERBS, FLOWERS:
			_box(body, base, Vector3(x + 0.45, 0.301, 0.365), Vector3(1.22, 0.603, 0.431))
		TAILOR:
			_box(body, base, Vector3(x + 0.10, 0.788, 0.365), Vector3(0.372, 1.577, 0.372))
			_box(body, base, Vector3(x + 0.70, 0.261, 0.38), Vector3(0.79, 0.523, 0.26))
		# The broom shafts stay against the window. The book cart has
		# its own contact at the wheel axles, extracted from the books.


func attach(parent: Node3D, rows: Array) -> void:
	var body := StaticBody3D.new()
	body.name = "ShopFronts"
	body.collision_mask = 0
	body.set_meta("climb", false)
	for row in rows:
		var base := Transform3D(Basis(Vector3.UP, row[3]), Vector3(row[0], row[1], row[2]))
		var w: float = row[4]
		var full: bool = row[6]
		_box(body, base, Vector3(0, 1.416, 0.07), Vector3(w + 0.202, 2.833, 0.341))
		# The short fall in the canvas and its rolled, hanging tail.
		# No thin wall across the lane below the roof.
		_box(body, base, Vector3(0, 3.062, 0.56), Vector3(w + 0.70, 0.119, 1.384), atan2(0.55, 1.25))
		if full:
			_box(body, base, Vector3(0, 2.749, 1.166), Vector3(w + 0.694, 0.21, 0.068))
			_goods(body, base, w, int(row[5]))
	parent.add_child(body)
