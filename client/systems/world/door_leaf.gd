extends "res://systems/world/atelier_mesh.gd"
## Fronts authored as part of a solid street wall. The silhouette stays
## at distance, while the applied mouldings and hardware drop by block.
const PAINT := 18
const ROOM := 10
const RECESS := Color("4c3740")
const COATS := [Color("438690"), Color("ae6150"), Color("79587c"),
	Color("537f6b"), Color("a46543"), Color("436d95")]
const HEAD := 2.30
const TURN := Basis(R, F, -U)


func _pane(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	gradient(a, b, c, d, Color("b4d3df"), Color("506788"), ROOM)


func silhouette(arch: bool) -> ArrayMesh:
	# On the light facades the boxed stonework covers the whole opening.
	# The face of that stone is 0.10 m beyond the recessed wooden panel.
	var top := HEAD if arch else 1.88
	block(Vector3(0, (top + 0.157) * 0.5, 0.081), Vector3(1.107, top - 0.157, 0.06), Color.WHITE, Basis.IDENTITY, PAINT)
	var origin := Vector3(0, top, 0.109)
	if arch:
		for i in 6:
			var a := PI * i / 6
			var b := PI * (i + 1) / 6
			var left := origin + Vector3(cos(b) * 0.55, sin(b) * 0.32, 0)
			var right := origin + Vector3(cos(a) * 0.55, sin(a) * 0.32, 0)
			var start := _p.size()
			point(origin, F, Color("b4d3df"), ROOM, 0.0)
			for edge in [right, left]:
				var t: float = (edge.y - top) / 0.32
				point(edge, F, Color("b4d3df").lerp(Color("506788"), t), ROOM, 0.0)
			_tri.append_array(PackedInt32Array([start, start + 2, start + 1]))
	else:
		_pane(origin - R * 0.55, origin + R * 0.55, origin + Vector3(0.55, 0.42, 0), origin + Vector3(-0.55, 0.42, 0))
	block(Vector3(0, top - 0.029, 0.118), Vector3(1.105, 0.058, 0.058), RECESS)
	return build()


func _mould(c: Vector3, w: float, h: float) -> void:
	var x := R * (w * 0.5)
	var y := U * (h * 0.5)
	var ix := x - R * 0.032
	var iy := y - U * 0.032
	var p := c + F * 0.019
	var shade := Color("708290")
	var gold := Color("ffe5ae")
	gradient(c - x + y, p - ix + iy, p + ix + iy, c + x + y, gold, Color.WHITE, PAINT)
	face(c + x + y, p + ix + iy, p + ix - iy, c + x - y, Color("a6958d"), PAINT)
	face(c + x - y, p + ix - iy, p - ix - iy, c - x - y, shade, PAINT)
	face(c - x - y, p - ix - iy, p - ix + iy, c - x + y, Color("ddded5"), PAINT)
	gradient(p - ix - iy, p + ix - iy, p + ix + iy, p - ix + iy, Color("a1b4b9"), Color("e6eada"), PAINT)
	# A routed lip and the compass rose in the upper pair of panels.
	var dx := R * (ix.x - 0.019)
	var dy := U * (iy.y - 0.019)
	var center := p + F * 0.0033
	for sign_x in [-1, 1]:
		var start: Vector3 = (dx + dy) * sign_x
		var corner: Vector3 = (dx - dy) * sign_x
		face(center + start, center + start * 0.967, center + corner * 0.967, center + corner, GILT, BRASS)
		face(center + corner, center + corner * 0.967, center - start * 0.967, center - start, GILT, BRASS)
	if h <= 0.5:
		return
	for i in 4:
		var side := Basis(F, i * PI * 0.5)
		var apex := center + side.y * (0.105 if i % 2 else minf(0.26, h * 0.28))
		var wing := center + (side.x + side.y) * 0.026
		face(center + F * 0.007, wing, apex, center + (side.y - side.x) * 0.026, GILT if i % 2 else gold, BRASS)


func _frame(arch: bool, top: float) -> void:
	var hub := Vector3(0, top, 0.122)
	if arch:
		for i in 6:
			var a := PI * i / 6
			var b := PI * (i + 1) / 6
			var p := hub + Vector3(cos(a) * 0.55, sin(a) * 0.32, 0)
			var q := hub + Vector3(cos(b) * 0.55, sin(b) * 0.32, 0)
			beam(p, q, 0.053, RECESS)
			if i > 0:
				beam(hub, p, 0.022, OAK)
	else:
		block(hub + U * 0.399, Vector3(1.103, 0.05, 0.056), RECESS)
		for i in 5:
			var a := hub + R * ((i - 2) * 0.21)
			var b := a + Vector3(0, 0.392, 0)
			beam(a - R * 0.105, b + R * 0.105, 0.018, OAK)
			beam(a + R * 0.105, b - R * 0.105, 0.018, OAK)
	lathe(hub, PackedVector2Array([Vector2(0.067, 0), Vector2(0.06, 0.035),
		Vector2(0, 0.051)]), GILT, 10, BRASS, TURN)


func _ironwork(top: float) -> void:
	var mail := Vector3(0.0, 1.048, 0.133)
	block(mail, Vector3(0.385, 0.104, 0.031), GILT, Basis.IDENTITY, BRASS)
	block(mail + F * 0.016, Vector3(0.31, 0.052, 0.007), RECESS)
	block(mail + Vector3(0, 0.012, 0.024), Vector3(0.316, 0.05, 0.01), GILT, Basis(R, 0.24), BRASS)
	var p := Vector3(0.412, 1.31, 0.139)
	block(p, Vector3(0.074, 0.208, 0.021), IRON)
	lathe(p, PackedVector2Array([Vector2(0.045, 0.01), Vector2(0.017, 0.025),
		Vector2(0.04, 0.048), Vector2(0.03, 0.064), Vector2(0.0, 0.071)]), GILT, 8, BRASS, TURN)
	var boss := Vector3(0, (top + 1.14) * 0.5 + 0.086, 0.139)
	block(boss, Vector3(0.103, 0.103, 0.02), IRON, Basis(F, PI * 0.25))
	lathe(boss, PackedVector2Array([Vector2(0.044, 0), Vector2(0.041, 0.036),
		Vector2(0.0, 0.051)]), GILT, 8, BRASS, TURN)
	hoop(boss - U * 0.088 + F * 0.025, 0.09, 0.012, GILT, TURN, 14)


func relief(arch: bool) -> ArrayMesh:
	var top := HEAD if arch else 1.88
	for s in [-1, 1]:
		var p := Vector3(s * 0.233, 0.69, 0.113)
		_mould(p, 0.405, 0.48)
		_mould(Vector3(p.x, (top + 1.04) * 0.5, p.z), 0.405, top - 1.28)
		block(Vector3(0.519 * s, 1.308, 0.13), Vector3(0.064, 2.01, 0.068), RECESS)
		for y in [0.518, top - 0.247]:
			var at := Vector3(s * 0.46, y, 0.135)
			block(at, Vector3(0.124, 0.053, 0.018), IRON)
			block(at + F * 0.008, Vector3(0.028, 0.028, 0.019), GILT, Basis(F, PI * 0.25), BRASS)
	block(Vector3(0, 0.379, 0.122), Vector3(0.976, 0.04, 0.031), GILT, Basis.IDENTITY, BRASS)
	_frame(arch, top)
	_ironwork(top)
	return build()


static func _place(group: Node3D, layer: String, mesh: ArrayMesh, entries: Array, material: Material, reach: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	# Provide an identity colour explicitly. Otherwise Compatibility can
	# consume a custom-only tint as black for every vertex in the batch.
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = entries.size()
	for i in entries.size():
		var a: Array = entries[i]
		mm.set_instance_transform(i, Transform3D(Basis(U, a[3]), Vector3(a[0], a[1], a[2])))
		var seat := roundi(a[0] * 100.0) * 31 + roundi(a[2] * 100.0)
		var index := posmod(hash(seat), COATS.size())
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, COATS[index].srgb_to_linear())
	var view := MultiMeshInstance3D.new()
	view.multimesh = mm
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = reach + 0.5 * mm.get_aabb().size.length()
	view.visibility_range_end_margin = 2.0
	view.name = layer
	group.add_child(view)


func attach(group: Node3D, rows: Array, material: Material, cache: Array[ArrayMesh]) -> void:
	if cache.is_empty():
		for arch in [false, true]:
			cache.append(get_script().new().silhouette(arch))
			cache.append(get_script().new().relief(arch))
	var faces := [[], []]
	var fittings := {}
	for row in rows:
		var shape := int(bool(row[4]))
		faces[shape].append(row)
		var bin := Vector3i(floori(row[0] / 32.0), shape, floori(row[2] / 32.0))
		if not fittings.has(bin):
			fittings[bin] = []
		fittings[bin].append(row)
	for i in 2:
		if faces[i]:
			_place(group, "Arches" if i else "Transoms", cache[i * 2], faces[i], material, 100.0)
	var near := 20.0 if G.quality.get("name") == "low" else 41.0
	for key in fittings:
		_place(group, "Brass_%s_%s_%s" % [key.x, key.y, key.z], cache[key.y * 2 + 1], fittings[key], material, near)
