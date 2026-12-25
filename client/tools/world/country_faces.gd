extends SceneTree
## Writes the triangles of what the client adds to the landmarks of the country (systems/world/countryside.gd: trestles, rocks,
## piles, hives) for tools/world/shells.py, which makes the solids of it. Headless, nothing is saved.
##   tools/godot.sh --headless --path . -s res://tools/world/country_faces.gd -- --nosave
## .tmp/shells/country.bin   nine floats a triangle, world metres, leaves and cloth left out
## .tmp/shells/country.json  [{key, id, kind, first, count}]
const OUT := "res://.tmp/shells/"
const Mesh_ := preload("res://systems/world/atelier_mesh.gd")
const SOFT := [Mesh_.SILK, Mesh_.LAMP, Mesh_.SPRAY, Mesh_.GREEN, Mesh_.LENS]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	var g = root.get_node("G")
	if not g.booted_ok:
		await g.booted
	var W = g.sys("world")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var bin := FileAccess.open(OUT + "country.bin", FileAccess.WRITE)
	var rows := []
	var first := 0
	for key: String in W.country.sites:
		for row: Dictionary in W.country.sites[key]:
			var kit = W.country._kit(row, W.height_at, false)
			var to: Transform3D = W.country._place(row, W.height_at)
			var faces := PackedFloat32Array()
			for i in range(0, kit._tri.size(), 3):
				if int(kit._uvs[kit._tri[i]].x) in SOFT:
					continue
				for j in 3:
					var p: Vector3 = to * kit._p[kit._tri[i + j]]
					faces.append_array(PackedFloat32Array([p.x, p.y, p.z]))
			bin.store_buffer(faces.to_byte_array())
			rows.append({"key": key, "id": row.id, "kind": row.kind, "first": first, "count": faces.size() / 9})
			first += faces.size() / 9
	bin.close()
	FileAccess.open(OUT + "country.json", FileAccess.WRITE).store_string(JSON.stringify(rows))
	print("country faces: %d places, %d triangles" % [rows.size(), first])
	quit()
