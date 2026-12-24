extends RefCounted
## What the game itself needs to know of the meshes in the streamed chunks and parts, written down beforehand
## (data/mesh_notes.bin, tools/world/mesh_notes.gd): the crop parcels' corners, which are laid on the ground, where moss
## grows on the rocks and where the lanterns hang. To ask a mesh means to read the video memory back, and that holds the frame
## until the picture in work is done: 15 to 50 ms at every chunk with a field.
## Each mesh gets its notes as metadata: `parcel` = its surface arrays, `moss` = {surface: moss.gd scatter()},
## `lantern_spots` = {surface: lamps.gd spots()}, `spotted_from` = where the mesh stood for them. One without notes is still asked.
const FILE := "res://data/mesh_notes.bin"
const DIR := "res://assets/world/"

var _rows := {}    # scene file -> {node: notes}


func _init() -> void:
	var f := FileAccess.open_compressed(FILE, FileAccess.READ, FileAccess.COMPRESSION_ZSTD) if FileAccess.file_exists(FILE) else null
	if f:
		_rows = f.get_var()


## For a scene that was just made from its file.
func hand_out(path: String, scene: Node) -> void:
	var rows: Dictionary = _rows.get(path.trim_prefix(DIR), {})
	for at: String in rows:
		var n := scene.get_node_or_null(at)
		if n:
			for what: String in rows[at]:
				n.set_meta(what, rows[at][what])
