extends RefCounted
## Check the pieces underneath the visible seams as well as the raised polish.
## test_clip samples the skinned result after the flight and hand modifiers.
const Fit := preload("res://actors/garment_fit.gd")


func run(t) -> void:
	await t.boot()
	var low: bool = t.root.get_node("G").quality.get("name") == "low"
	for outfit in Wardrobe.OUTFITS:
		var actor := Actor.create(outfit.asset, "res://assets/web/models/" + outfit.file)
		var sk := actor.skeleton
		if outfit.id in ["apprentice", "elaina"]:
			_lace(t, sk.get_node("traveller_skirt").mesh, outfit.id)
			_heel(t, sk.get_node("elaina_ankle").mesh, outfit.id)
		if outfit.id == "elaina":
			_lining(t, sk)
		elif outfit.id == "swim_a":
			_shirt(t, actor, low)
		elif outfit.id == "swim_b":
			for panel in ["akari_swim_neckline", "akari_swim_waist"]:
				_flounces(t, sk.get_node(panel).mesh, panel)
		actor.free()


func _lace(t, mesh: Mesh, label: String) -> void:
	var shell := mesh.surface_get_arrays(1)
	var lace := mesh.surface_get_arrays(2)
	var outer := Fit._chart(shell, 8)
	var inner := Fit._chart(lace, 4)
	t.eq(outer.back().size(), 129, label + " pleats")
	t.eq(inner.front().size(), 193, label + " lace")
	var clearance := INF
	var p: PackedVector3Array = shell[Mesh.ARRAY_VERTEX]
	var q: PackedVector3Array = lace[Mesh.ARRAY_VERTEX]
	for j in 193:
		var k := int(j * 2.0 / 3)
		var f := (j * 2 % 3) / 3.0
		var point := p[outer[7][k]].lerp(p[outer[7][mini(k + 1, 128)]], f)
		var radial := Vector3(point.x, 0, point.z).normalized()
		clearance = minf(clearance, (point - q[inner[1][j]]).dot(radial))
	print("[tailor] ", label, " hem allowance mm ", clearance * 1000)
	t.ok(clearance > 0.0058, label + " gathered inner frill stays inside the pleat at each anchor")


func _heel(t, mesh: Mesh, label: String) -> void:
	var a := mesh.surface_get_arrays(0)
	var both := {}
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size():
		if v[i].y > 0.11 and v[i].y < 0.14 and v[i].z < -0.07 and a[Mesh.ARRAY_WEIGHTS][4 * i + 1] > 0.1:
			both[signf(v[i].x)] = true
	t.eq(both.size(), 2, label + " both heels have a blended return above the sole")


func _lining(t, sk: Skeleton3D) -> void:
	var outer: Mesh = sk.get_node("elaina_overcoat").mesh
	var inner: Mesh = sk.get_node("elaina_turnback").mesh
	var a := outer.surface_get_arrays(0)
	var b := inner.surface_get_arrays(0)
	var rows := Fit._chart(a, 8)
	var facing := Fit._chart(b, 8)
	var mismatched := 0
	for r in rows.size():
		for j in rows[r].size():
			for k in 4:
				var x: int = 4 * rows[r][j] + k
				var y: int = 4 * facing[r][j] + k
				if a[Mesh.ARRAY_BONES][x] != b[Mesh.ARRAY_BONES][y] or a[Mesh.ARRAY_WEIGHTS][x] != b[Mesh.ARRAY_WEIGHTS][y]:
					mismatched += 1
	print("[tailor] different facing weights ", mismatched)
	t.eq(mismatched, 0, "shell and lining stay on the same pair of chain segments")


func _shirt(t, actor: Actor, low: bool) -> void:
	t.eq(actor._seat_panels.size(), 2 if low else 3, "shirt, skirt and visible raised edges registered exactly once")
	actor.seated_fold(0.35)
	for panel in actor._seat_panels:
		var value := panel.get_blend_shape_value(1)
		t.ok(value > 0 and value < 1 and is_equal_approx(value, actor._seat_panels[0].get_blend_shape_value(1)),
				"shirt and applied ornaments blend together during mount")
		t.eq(panel.get_blend_shape_value(0), 0.0, "the imported side saddle key is independent")
		var biggest := 0.0
		var clean := true
		for s in panel.mesh.get_surface_count():
			var base: PackedVector3Array = panel.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var key: Array = panel.mesh.surface_get_blend_shape_arrays(s)[1]
			var moved: PackedVector3Array = key[Mesh.ARRAY_VERTEX]
			for i in base.size():
				var delta := moved[i].distance_to(base[i])
				biggest = maxf(biggest, delta)
				var n: Vector3 = key[Mesh.ARRAY_NORMAL][i]
				clean = clean and n.is_normalized() and moved[i].is_finite()
				if panel.name == &"akari_beach_shirt" and (s < 4 or base[i].x >= 0.0):
					var shift := moved[i] - base[i]
					if s == 2 and base[i].x > -0.235:
						clean = clean and shift.x <= 0.0 and delta < 0.0181
					elif s >= 4 and base[i].y < 0.96 and base[i].x > 0.09 and base[i].z < 0.03:
						clean = clean and shift.x >= 0.0 and delta < 0.0361
					else:
						clean = clean and delta < 0.0001
					clean = clean and absf(shift.y) + absf(shift.z) < 0.0001
				elif base[i].y > 1.15:
					clean = clean and delta < 0.0001
		var limit := 0.085 if panel.name == &"akari_beach_shirt" else 0.21
		t.ok(clean and biggest > 0.05 and biggest < limit, "tucked cloth with no cuff or pin drift")
	actor.seated_fold(0.0)
	for panel in actor._seat_panels:
		t.eq(panel.get_blend_shape_value(1), 0.0, "dismount releases the tuck")


func _flounces(t, mesh: Mesh, label: String) -> void:
	var a := mesh.surface_get_arrays(0)
	var b := mesh.surface_get_arrays(1)
	var inner := Fit._chart(a, 6)
	var outer := Fit._chart(b, 6)
	var gap := INF
	var locked := true
	for r in inner.size():
		for j in inner[r].size():
			var x: int = inner[r][j]
			var y: int = outer[r][j]
			var p: Vector3 = a[Mesh.ARRAY_VERTEX][x]
			var q: Vector3 = b[Mesh.ARRAY_VERTEX][y]
			var radial := Vector3(p.x, 0, p.z).normalized()
			gap = minf(gap, (q - p).dot(radial + Vector3.UP * 0.38))
			if r < 2:
				for k in 4:
					for field in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
						locked = locked and a[field][x * 4 + k] == b[field][y * 4 + k]
	print("[tailor] ", label, " minimum projected allowance mm ", gap * 1000)
	t.ok(gap > 0.0033 and locked, label + " two separate flounces sewn together at the top")
