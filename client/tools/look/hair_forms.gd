extends SceneTree
## The figures a style is combed over, for tools/look/gen-hair.mjs: every rig's meshes after actors/rest_fit.gd (heads,
## hats, collars and coats as the game shows them) as .tmp/hair_forms/<rig>.json and .bin.
## tools/godot.sh --headless --path . -s res://tools/look/hair_forms.gd -- --nosave
const RIGS := ["elaina", "elaina_apprentice", "elaina_voile", "fran", "saya", "elaina_father", "elaina_mother", "innkeeper", "exam_witch"]


func _init() -> void:
	var out := "res://.tmp/hair_forms/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var fit = load("res://actors/rest_fit.gd")
	for rig: String in RIGS:
		var root := (load("res://assets/web/models/journey/%s.glb" % rig) as PackedScene).instantiate()
		fit.apply(root, "char_" + rig)
		var data := FileAccess.open(out + rig + ".bin", FileAccess.WRITE)
		var parts := []
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count() if mi.mesh else 0:
				var a := mi.mesh.surface_get_arrays(i)
				var m := mi.get_active_material(i)
				var row := {"name": str(mi.name), "mat": m.resource_name if m else ""}
				for field in [["pos", Mesh.ARRAY_VERTEX], ["idx", Mesh.ARRAY_INDEX]]:
					var raw: PackedByteArray = a[field[1]].to_byte_array()
					row[field[0]] = [data.get_position(), raw.size()]
					data.store_buffer(raw)
				parts.append(row)
		var index := FileAccess.open(out + rig + ".json", FileAccess.WRITE)
		index.store_string(JSON.stringify({"parts": parts}))
		root.free()
		print("form of ", rig)
	quit()
