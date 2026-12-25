extends RefCounted
## Poses are local to the owning chunk. The eastern walls use the same
## widths, centres and bearings as the nine buildEastTown shells.
const Shop := preload("res://systems/world/shop.gd")
const EAST := [
	[-20, -20, 8.4, 9.3, 0], [-30, -6, 7.7, 8.8, PI / 2],
	[-29, 14, 9, 7.8, 0], [-9, 25, 8.6, 8.9, PI], [8, 26, 7.6, 8.2, PI],
	[23, 15, 8.1, 7.9, -1.57], [24, -2, 8.3, 9.1, -1.57],
	[15, -20, 7.5, 8.1, 0], [-2, -26, 9.0, 7.4, 0]
]
const REACH := {"low": 46.0, "med": 76.0}        # m; low casts no shadow of it either
var _kits := {}
var _groups := {}


func _add(kind: int, wall: Transform3D, x: float, y: float, z := 0.0) -> void:
	if not _groups.has(kind):
		_groups[kind] = []
	_groups[kind].append(wall.translated_local(Vector3(x, y, z)))


func _span(a: Vector3, b: Vector3) -> void:
	var x := (b - a) / 14.0
	var z := x.cross(Vector3.UP).normalized()
	_add(Shop.GARLAND, Transform3D(Basis(x, Vector3.UP, z), (a + b) * 0.5), 0, 0)


func _east() -> void:
	var centre := Vector3(44, 19, -80)
	for i in EAST.size():
		var h: Array = EAST[i]
		var front := Transform3D(Basis(Vector3.UP, h[4]), centre + Vector3(h[0], 0, h[1]))
		var half_w: float = h[2] * 0.5
		var half_d: float = h[3] * 0.5
		var wall := front.translated_local(Vector3(0, 0, half_d))
		_add(Shop.LATTICE, wall, (-1 if i % 2 == 0 else 1) * (half_w - 0.46), 0)
		_add(Shop.PORCH, wall, 0.92, 3.15)
		if i % 3 != 2:
			_add(Shop.SIGN_RED if i % 2 else Shop.SIGN, wall, -1.13, 3.69)
		if i in [0, 3, 5, 8]:
			_add(Shop.ROOF, wall, 2.34, 3.14)
		if i in [0, 2, 3, 6, 8]:
			_add(Shop.BOWER, wall, 2.17, 0)
		for side in [-1.0, 1.0]:
			var lateral := front * Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3(side * half_w, 0, 0))
			if i % 3 == 1 or side > 0:
				_add(Shop.BOWER, lateral, 0.14, 0)
				_add(Shop.LATTICE, lateral, -half_d + 0.69, 0)
			if side < 0:
				_add(Shop.BASKET, lateral, 0, 3.72)
			if i % 2 == 0:
				_add(Shop.WISTERIA, lateral, 0, 4.52)
	# Overhead only. Ends penetrate the wall by 8 cm. Clear the home
	# cutaway and the arrival path from the book to the open square.
	_span(centre + Vector3(-15.88, 5.38, -17), centre + Vector3(-6.42, 5.38, -23.1))
	_span(centre + Vector3(2.42, 5.55, -24), centre + Vector3(11.33, 5.55, -18))
	_span(centre + Vector3(-22.5, 5.2, -15.43), centre + Vector3(-25.68, 5.2, -8))
	_span(centre + Vector3(17.58, 5.1, -16.02), centre + Vector3(20.8, 5.1, -6.07))


func _streets(panes: Array, floor_y: float) -> void:
	var last := Vector3.INF
	for a in panes:
		var p := Vector3(a[0], a[1], a[2])
		# Some windows have a second, inward surface 2 cm behind.
		if p.distance_squared_to(last) < 0.018:
			continue
		last = p
		var h := p.y - floor_y
		if h < 1.42 or h > 10.4 or a[4] < 0.86:
			continue
		var f := Transform3D(Basis(Vector3.UP, a[3]), p)
		var seed := fposmod(sin(p.x * 8.1 + p.z * 5.2) * 417.0, 1.0)
		if h < 2.5:
			if seed < 0.17:
				_add(Shop.PORCH, f, 0.98, 3.28 - h)
			elif seed < 0.31:
				_add(Shop.SIGN_RED if seed < 0.25 else Shop.SIGN, f, -0.98, 3.82 - h)
			elif seed < 0.54:
				_add(Shop.BOWER, f, 0, -h)
			elif seed < 0.69:
				_add(Shop.BASKET, f, 0.94, 3.78 - h)
		elif h > 4.25 and seed < 0.27:
			_add(Shop.SHUTTER, f, 0, 0)
		elif h > 4.1 and seed < 0.52:
			_add(Shop.WISTERIA, f, 0, -0.69)


func attach(parent: Node3D, key: String, panes: Array, material: Material) -> void:
	if G.quality.get("compact_world", false):
		return
	if key == "18_10":
		_east()
	else:
		_streets(panes, 50.0 if key == "5_11" else 30.0)
	_flush(parent, material)


func shell(parent: Node3D, id: String, material: Material) -> void:
	if G.quality.get("compact_world", false):
		return
	if id in ["shell_14", "shell_19"]:           # the street fronts of the two inns
		var front := parent.transform.affine_inverse() * Transform3D(Basis.IDENTITY, Vector3(-2119, 30, -504.26) if id == "shell_14" else Vector3(-1266, 50, 469.74))
		for side in [-1.0, 1.0]:
			_add(Shop.PORCH, front, 2.66 * side, 3.66, 0.08)
		_flush(parent, material)
	if not id in ["shell_4", "shell_9"]:
		return
	var cabin := id == "shell_9"
	var centre := Vector3(2055, 24, -26.58) if cabin else Vector3(2220, 19, 56.42)
	var wall := parent.transform.affine_inverse() * Transform3D(Basis.IDENTITY, centre)
	for sign_x in [-1.0, 1.0]:
		_add(Shop.LATTICE, wall, 6.83 * sign_x, 0)
		_add(Shop.WISTERIA, wall, 4.58 * sign_x, 5.16 if cabin else 4.93)
		_add(Shop.PORCH, wall, 2.46 * sign_x, 3.10)
		if cabin:
			_add(Shop.BASKET, wall, 3.1 * sign_x, 4.47)
		else:
			_add(Shop.BOWER, wall, 4.61 * sign_x, 0)
	_flush(parent, material)


# Boxes against the wall used to enclose the lens when looking upwards.
# Give their solid bases the same lifetime and transforms as the mesh.
# Buds and vines remain soft. Both sills are below her normal step height.
static func _bases(batch: MultiMeshInstance3D, kind: int, placements: Array) -> void:
	var shape: Shape3D
	var centre: Vector3
	if kind == Shop.BOWER:
		var box := BoxShape3D.new()
		box.size = Shop.PLANTER_SIZE
		shape = box
		centre = Shop.PLANTER_CENTRE
	elif kind == Shop.LATTICE:
		var pot := CylinderShape3D.new()
		pot.radius = 0.24 * Shop.POT_SCALE
		pot.height = 0.4 * Shop.POT_SCALE
		shape = pot
		centre = Shop.POT_CENTRE + Vector3.UP * pot.height * 0.5
	else:
		return
	var body := StaticBody3D.new()
	body.name = "PlanterBases"
	body.collision_mask = 0
	# Read CPU placements, never render-server instance transforms (also
	# unavailable with the headless renderer).
	for xf: Transform3D in placements:
		var bit := CollisionShape3D.new()
		bit.shape = shape
		bit.transform = xf.translated_local(centre)
		body.add_child(bit)
	batch.add_child(body)


func _flush(parent: Node3D, material: Material) -> void:
	for k in _groups:
		if not _kits.has(k):
			_kits[k] = Shop.new().make(k)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _kits[k]
		mm.instance_count = _groups[k].size()
		var lights := PackedVector3Array()
		for i in mm.instance_count:
			var xf: Transform3D = _groups[k][i]
			mm.set_instance_transform(i, xf)
			if k == Shop.PORCH:
				lights.append(xf * Vector3(0, -0.56, 0.69))
			elif k == Shop.GARLAND:
				for j in range(-1, 2):
					lights.append(xf * Vector3(3.5 * j, -1.684 + 0.2875 * j * j, 0))
		var batch := MultiMeshInstance3D.new()
		batch.name = "Street_%d" % k
		batch.multimesh = mm
		batch.material_override = material
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k in [Shop.ROOF, Shop.SHUTTER, Shop.GARLAND] and G.quality.get("name") != "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not lights.is_empty():
			var sizes := PackedFloat32Array()
			sizes.resize(lights.size())
			sizes.fill(1.36 if k == Shop.PORCH else 1.12)
			batch.set_meta("lanterns", lights)
			batch.set_meta("lamp_sizes", sizes)
		batch.extra_cull_margin = 0.38
		batch.visibility_range_end = float(REACH.get(G.quality.get("name"), 112.0)) + mm.get_aabb().size.length() * 0.5
		batch.visibility_range_end_margin = 16.0
		batch.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		_bases(batch, k, _groups[k])
		parent.add_child(batch)
	_groups.clear()
