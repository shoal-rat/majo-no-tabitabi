extends RefCounted
## Thickets and hanging boughs across the stories' ways, in the leaves of the streamed woods (systems/world/tree_kit.gd,
## grove.gd): as light as any hedge, shaded and stirred like the crowns above them.
##   Thicket.clumps(parent, species, places, shadow) → Node3D     places: Transform3D each, in the parent's frame

const TreeKit := preload("res://systems/world/tree_kit.gd")

static var _parts := {}         # species → [[mesh, material], …]


static func clumps(parent: Node3D, species: String, places: Array, shadow := true) -> Node3D:
	var W = G.sys("world")
	if W == null or places.is_empty() or not TreeKit.has(species):
		return null
	if not _parts.has(species):
		_parts[species] = W.grove.body("flora_" + species) + [[TreeKit.mesh(species, "shade"), TreeKit.shade(species, false, 3, W._look_cls)]]
	var root := Node3D.new()
	root.name = species
	parent.add_child(root)
	var foot := root.global_position
	var parts: Array = _parts[species]
	for i in parts.size():
		var last := i == parts.size() - 1
		if parts[i][0] == null or (last and not shadow):
			continue
		var bed := MultiMesh.new()
		bed.transform_format = MultiMesh.TRANSFORM_3D
		bed.use_colors = true
		bed.use_custom_data = true
		bed.mesh = parts[i][0]
		bed.instance_count = places.size()
		for k in places.size():
			var leaf := TreeKit.leaf(species, foot.x + k * 3.7, foot.z, Vector3(0.20, 0.38, 0.10))
			bed.set_instance_transform(k, places[k])
			bed.set_instance_color(k, Color(leaf.x, leaf.y, leaf.z, 0.0))
			bed.set_instance_custom_data(k, Color(1.0, 1.0, 1.0, 0.0))
		var view := MultiMeshInstance3D.new()
		view.multimesh = bed
		view.material_override = parts[i][1]
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if last else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(view)
	return root
