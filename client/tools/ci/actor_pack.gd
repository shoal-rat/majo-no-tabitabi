extends SceneTree
## External probe. Compare the [rig] lines with and without --main-pack.
## This script should not be included inside the shipping pack.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--nosave"):
		quit(2)
		return
	var ok := _inspect(args.has("--packed"))
	quit(0 if ok else 1)


func _inspect(packed: bool) -> bool:
	var actor = load("res://actors/actor.gd")
	var rest = load("res://actors/rest_fit.gd")
	var light = load("res://systems/look/actor_light.gd")
	var props = load("res://actors/clearance.gd")
	var pose = load("res://actors/actor_pose.gd")
	var cells: int = pose.ENV_NB * pose.ENV_NS
	for tier in ["high", "low"]:
		root.get_node("G").quality = {"name": tier}
		for tag in rest.RIGS:
			var id: String = "char_" + tag
			var path := "res://assets/web/models/journey/%s.glb" % tag
			var source := load(path) as PackedScene
			if not source:
				return false
			var m := source.instantiate() as Node3D
			var ok: bool = (m.get_meta(rest.STAMP, "") == id) == packed
			actor.fit_rest_mesh(m, id)
			var sk := m.find_child("Skeleton3D", true, false) as Skeleton3D
			var parts := m.find_children("*", "MeshInstance3D", true, false)
			ok = ok and not light.find(id, parts, tier == "high").is_empty()
			ok = ok and not props.find(id, sk, parts, cells).is_empty()
			var digest := _geometry(m)
			m.free()
			if not ok:
				push_error("Invalid preparation or layout: " + id + " " + tier)
				return false
			var live = actor.create(id, path)
			if not live:
				return false
			print("[rig] ", tier, " ", tag, " ", digest, " ", _geometry(live))
			live.free()
	light.clear()
	return true


static func _geometry(model: Node) -> String:
	var hash_state := HashingContext.new()
	hash_state.start(HashingContext.HASH_SHA256)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := part.mesh as ArrayMesh
		if not mesh:
			continue
		var bind := []
		if part.skin:
			for i in part.skin.get_bind_count():
				bind.append([part.skin.get_bind_name(i), part.skin.get_bind_bone(i), part.skin.get_bind_pose(i)])
		hash_state.update(var_to_bytes([part.name, part.transform, part.skeleton, bind, mesh.resource_name]))
		for i in mesh.get_blend_shape_count():
			hash_state.update(var_to_bytes([mesh.get_blend_shape_name(i), part.get_blend_shape_value(i)]))
		for i in mesh.get_surface_count():
			var mat := part.get_active_material(i)
			var info := []
			if mat:
				info = [mat.resource_name, mat.get_class()]
			if mat is StandardMaterial3D:
				info.append([mat.albedo_color, mat.roughness, mat.metallic, mat.cull_mode, mat.transparency,
					mat.albedo_texture.resource_path if mat.albedo_texture else ""])
			elif mat is ShaderMaterial:
				info.append([mat.shader.resource_path if mat.shader else "", mat.get_shader_parameter("has_ao"),
					mat.get_shader_parameter("ao_first")])
			hash_state.update(var_to_bytes([info, mesh.surface_get_name(i), mesh.surface_get_arrays(i),
				mesh.surface_get_blend_shape_arrays(i)]))
	return hash_state.finish().hex_encode()
