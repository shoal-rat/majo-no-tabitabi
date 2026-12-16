@tool
extends EditorPlugin
## Process only the designated GLBs. Opting into global scene customization
## would deserialize every other PackedScene, including entire city tiles.
var _writer: EditorExportPlugin


func _enter_tree() -> void:
	_writer = FittedScenes.new()
	add_export_plugin(_writer)


func _exit_tree() -> void:
	if _writer:
		remove_export_plugin(_writer)
		_writer = null


class FittedScenes extends EditorExportPlugin:
	const Fit := preload("res://actors/rest_fit.gd")
	const SOURCE := "res://assets/web/models/journey/"

	var _step := ""

	func _get_name() -> String:
		return "FittedScenes"

	func _export_file(path: String, type: String, _features: PackedStringArray) -> void:
		if path.begins_with("res://addons/actor_export/"):
			skip()
			return
		if type != "PackedScene" or not path.begins_with(SOURCE):
			return
		var tag := path.get_file().get_basename()
		if not Fit.RIGS.has(tag) or path != SOURCE + tag + ".glb":
			return
		var bytes := _fit(path, "char_" + tag)
		if bytes.is_empty():
			push_warning("Using live character fit for " + tag + " at " + _step)
			return
		add_file("res://.godot/exported/actor-" + tag + ".scn", bytes, true)
		print("[tailor] ", tag, " ", bytes.size(), " bytes")

	func _fit(path: String, id: String) -> PackedByteArray:
		_step = "load"
		var source := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if not source:
			return PackedByteArray()
		_step = "instantiate"
		var m := source.instantiate() as Node3D
		if not m:
			return PackedByteArray()
		Fit.apply(m, id)
		# Unnamed subresources receive random IDs on each save. That would
		# invalidate the shared Web / desktop update plan for identical inputs.
		var i := 0
		for part: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			if part.mesh and part.mesh.resource_path.is_empty():
				part.mesh.resource_scene_unique_id = "FittedMesh_%d" % i
				# The cast fitter also creates local copies of the dyed
				# materials. Give these stable IDs just like the mesh.
				for surface in part.mesh.get_surface_count():
					var mat := part.mesh.surface_get_material(surface)
					if mat and mat.resource_path.is_empty():
						mat.resource_scene_unique_id = "FittedMaterial_%d_%d" % [i, surface]
			i += 1
		var cooked := PackedScene.new()
		cooked.resource_scene_unique_id = "FittedScene"
		_step = "recipe"
		var ok: bool = m.get_meta(Fit.STAMP, "") == id
		if ok:
			_step = "pack scene"
			ok = cooked.pack(m) == OK
		m.free()
		if not ok:
			return PackedByteArray()
		_step = "temporary file"
		# Editor safe-save writes a .tmp and renames on close. Reserve the
		# final .scn with a read handle so ResourceSaver sees the real suffix.
		var temp := FileAccess.create_temp(FileAccess.READ, "actor_fit_", "scn")
		if not temp:
			return PackedByteArray()
		var dest := temp.get_path_absolute()
		temp.close()
		var err := ResourceSaver.save(cooked, dest, ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_OMIT_EDITOR_PROPERTIES)
		if err != OK:
			_step = "save " + error_string(err)
			return PackedByteArray()
		_step = "read"
		return FileAccess.get_file_as_bytes(dest)
