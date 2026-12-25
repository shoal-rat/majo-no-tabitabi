extends RefCounted
## Compare the cooked measurements with a fresh scan including cloth skinning.
const Cache := preload("res://actors/clearance.gd")
const CELLS := ActorPose.ENV_NB * ActorPose.ENV_NS


func run(t) -> void:
	await t.boot()
	for path: String in ["journey/elaina", "journey/elaina_apprentice", "journey/elaina_swim_a",
			"journey/elaina_swim_b", "journey/elaina_voile", "journey/fran", "journey/saya", "journey/innkeeper", "chars/char_villager_c"]:
		var id := path.get_file()
		if not id.begins_with("char_"):
			id = "char_" + id
		var m := (load("res://assets/web/models/" + path + ".glb") as PackedScene).instantiate() as Node3D
		var a := Actor.new()
		a.asset_id = id
		Actor.fit_rest_mesh(m, id)
		if id == "char_saya":
			_boot_lining(t, m)
		var sk := m.find_child("Skeleton3D", true, false) as Skeleton3D
		var meshes := m.find_children("*", "MeshInstance3D", true, false)
		var row := Cache.find(id, sk, meshes, CELLS)
		t.ok(not row.is_empty(), id + " matches known body and costume")
		if row.is_empty():
			m.free()
			a.free()
			continue
		t.ok(Cache.find(id, sk, meshes, CELLS + 1).is_empty(), id + " incompatible grid rejected")
		var hp := sk.find_bone("J_Bip_C_Hips")
		var bind := sk.get_bone_rest(hp)
		sk.set_bone_rest(hp, bind.translated(Vector3.UP * 0.01))
		t.ok(Cache.find(id, sk, meshes, CELLS).is_empty(), id + " edited rest pose falls back")
		sk.set_bone_rest(hp, bind)
		a._build(m)
		var panels := PackedStringArray()
		for mi in a._cloth_mis:
			panels.append(str(mi.name))
		t.eq(panels, row.panels, id + " cloth panels selected")
		t.eq(a.pose.hat, a._hat_brim(), id + " brim radius and height")
		a._hand_envelope()
		t.ok(row.reach == a.pose.body_env and row.rest == a.pose.body_rest, id + " all hand distances")
		t.ok(row.arm == a.pose.arm_r and is_equal_approx(row.cuff, a.pose.cuff_r), id + " sleeves and cuff")
		a.free()
	t.eq(Cache._patterns.size(), 20, "all rigs covered")
	t.eq(Cache._patterns.get("char_elaina_apprentice", {}).size(), 2, "separate Low sleeve cut")

func _boot_lining(t, m: Node) -> void:
	var body := m.find_child("akari_body", true, false) as MeshInstance3D
	var knit: PackedVector3Array = body.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	var toe := -INF
	var heel := INF
	var top := -INF
	for p: Vector3 in knit:
		if p.y < 0.108:
			toe = maxf(toe, p.z)
			heel = minf(heel, p.z)
		top = maxf(top, p.y)
	t.ok(toe > 0.0 and toe < 0.06 and heel > -0.05, "knit stays tucked into the boot at the toe and heel")
	t.ok(top > 0.930 and top < 0.960, "the knit goes up as tights, under the belt")
