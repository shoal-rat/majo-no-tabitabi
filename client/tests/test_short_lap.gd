extends RefCounted
## The flower girl sits in the grass on her heels and Saya on a bed, in a short skirt of one cut. It lies over the lap and is tucked in
## round the shins, or spread round her on the grass (actors/bench_cloth.gd): her legs are side by side, and from no side does a line of
## sight end on a thigh. Under it she wears tights (actors/garment_fit.gd): whatever she does, no skin shows below the belt. Measured on
## the drawn pose, without a picture.
const Route := preload("res://tests/story/route.gd")
const Hems := preload("res://tests/test_hems.gd")
const LEG := Vector2(0.56, 0.84)       # height in the bind pose: from above the knee to under the hip
const FAR := 2.4
var _look := Hems.new()


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to("flowers", "woods")
	await r.f(6)
	var cast = r.g.sys("cast")
	var n = cast.get_npc("flowerGirl")
	await r.place(r.S.anchor("flowerGirl") + Vector3(0.0, 0.0, 2.4))
	await r.wait(1.5)
	r.ok(n.actor != null and n.actor.current == "sit_ground", "she sits in the grass")
	r.ok(n.folds and n.folds._pieces.size() == 4 and n.folds._amount.y > 0.98, "her skirt is spread round her, the jacket's tails and the belt on it")
	_tights(r, n)
	if n.actor and n.folds:
		await _legs(r, n, true)
		n.actor.play("idle")
		await r.wait(0.6)
		r.ok(n.folds._amount.is_zero_approx(), "it hangs again when she stands")
		n.actor.play("sit")
		await r.wait(1.2)
		r.ok(n.actor.current == "sit" and n.folds._amount.x > 0.98, "the same cloth on a seat")
		await _legs(r, n, false)
	_look.parts.clear()
	_look.marks.clear()
	_look = null
	r.inp.sim_release_all()


func _tights(r, n) -> void:
	var body: ArrayMesh = n.actor.skeleton.get_node("akari_body").mesh
	var low := INF
	for p in (body.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		low = minf(low, p.y)
	var high := -INF
	for p in (body.surface_get_arrays(1)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		high = maxf(high, p.y)
	r.ok(low > 1.0 and high > 0.93, "tights up to the belt: her skin begins at %.2f m, the knit ends at %.2f m" % [low, high])


func _legs(r, n, ground: bool) -> void:
	_look.P = {"actor": n.actor}
	_look._bind()
	var marks := []
	for k in _look.parts.size():
		var part: Dictionary = _look.parts[k]
		var name := str(part.mi.name)
		if name != "akari_body" and not name.contains("leather") and not name.contains("stocking"):
			continue
		var per: int = (part.b as PackedInt32Array).size() / (part.v as PackedVector3Array).size()
		for i in range(0, part.v.size(), 2):
			var y: float = part.v[i].y
			if y < LEG.x or y > LEG.y or absf(part.v[i].x) > 0.2:
				continue
			for c in per:
				if part.w[i * per + c] > 0.5 and _look.sk.get_bone_name(part.binds[part.b[i * per + c]][0]).contains("UpperLeg"):
					marks.append([k, i])
	await r.f(3)
	_look.sk.skeleton_updated.disconnect(_look._snap)
	var faces := PackedVector3Array()
	for part in _look.parts:
		_look._skin(part)
		for i in (part.i as PackedInt32Array):
			faces.append(part.p[i])
	var low := INF
	for p: Vector3 in faces:
		low = minf(low, p.y)
	var knee: Vector3 = _look.gp[_look.sk.find_bone("J_Bip_L_LowerLeg")].origin - _look.gp[_look.sk.find_bone("J_Bip_R_LowerLeg")].origin
	r.ok(knee.length() < 0.17, "her knees are side by side (%.0f cm)" % (100.0 * knee.length()))
	var at: Vector3 = _look.gp[_look.sk.find_bone("J_Bip_C_Hips")].origin
	var under := low if ground else at.y - 0.10        # the grass, the seat
	var tm := TriangleMesh.new()
	tm.create_from_faces(faces)
	var seen := 0
	var all := 0
	var spots := {}
	for turn in 18:
		for pitch: float in [0.02, 0.22, 0.45, 0.80, 1.15]:
			var yaw := TAU * turn / 18.0
			var eye := at + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * FAR
			for mark in marks:
				var p: Vector3 = _look.parts[mark[0]].p[mark[1]]
				all += 1
				var way := (eye - p).normalized()
				if p.y > under and tm.intersect_segment(p + way * 0.004, eye).is_empty():
					seen += 1
					var spot := "%s %.2f %s" % [_look.parts[mark[0]].mi.name, snappedf(_look.parts[mark[0]].v[mark[1]].y, 0.04), "left" if _look.parts[mark[0]].v[mark[1]].x > 0.0 else "right"]
					spots[spot] = spots.get(spot, 0) + 1
					var from := "from %d°" % (turn * 20)
					spots[from] = spots.get(from, 0) + 1
	if seen > all * 0.003:
		print("[lap] ", spots)
	r.ok(marks.size() > 60, "%d points of the legs under the cloth" % marks.size())
	r.ok(seen <= all * 0.003, "%s: nobody looks under it (%.2f %% of the lines of sight)" % ["on the ground" if ground else "on a seat", 100.0 * seen / maxi(all, 1)])
