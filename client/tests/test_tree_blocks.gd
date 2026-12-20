extends RefCounted

const TreeBlocks := preload("res://systems/world/tree_blocks.gd")


func run(t) -> void:
	var raw := PackedFloat32Array()
	for i in 676:
		var x := float((i * 13 + i / 26) % 26) * 9.0 - 57.0
		var z := float((i + i / 26) % 26) * 9.0 - 171.0
		raw.append_array([1.0, 0, 0, x, 0, 1.0, 0, i * 0.1, 0, 0, 1.0, z, 0.7, 0.2, 0.3, 1, i, 0.3, 0, 1])
	t.ok(TreeBlocks.split(raw.slice(0, 50 * 20)).is_empty(), "a light group stays together")
	var groups := TreeBlocks.split(raw)
	var total := 0
	var valid := true
	var found := 0
	var marks := {}
	for group in groups:
		var ids: PackedInt32Array = group[1]
		var data: PackedFloat32Array = group[0]
		var node := MultiMeshInstance3D.new()
		node.multimesh = MultiMesh.new()
		node.multimesh.instance_count = ids.size()
		TreeBlocks.tag(node, ids, 676)
		for j in ids.size():
			var i := ids[j]
			valid = valid and not marks.has(i) and TreeBlocks.slot(node, 676, i) == j
			valid = valid and TreeBlocks.slot(node, 540, i) == -1
			valid = valid and raw.slice(i * 20, i * 20 + 20) == data.slice(j * 20, j * 20 + 20)
			marks[i] = true
		if TreeBlocks.slot(node, 676, 481) >= 0:
			found += 1
		total += ids.size()
		node.free()
	t.ok(groups.size() >= 4 and groups.size() <= 16, "bounded subdivision of a dense stream block")
	t.eq(total, 676, "all trees kept")
	t.eq(found, 1, "one sector per saved tree index")
	t.ok(valid, "transforms and both colour streams follow their stable tree IDs")

	const Canopy := preload("res://systems/world/canopy.gd")
	var near := MultiMeshInstance3D.new()
	var shell := MultiMeshInstance3D.new()
	var batch := Canopy.Casters.new(shell, raw.slice(0, 20))
	batch.detail.append(near)
	var foot := Vector2(raw[3], raw[11])
	t.eq(batch.maximum, foot, "shadow handoff uses the tree foot in the original stream")
	batch.follow(foot, 170.0, true)
	t.ok(not shell.visible and near.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "near tree keeps leaf shadows")
	batch.follow(foot + Vector2(32, 0), 170.0, false)
	t.ok(shell.visible and near.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "mixed batch lets each tree choose")
	batch.follow(foot + Vector2(50, 0), 170.0, false)
	t.ok(shell.visible and near.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "late cascade uses the crown only")
	batch.follow(foot + Vector2(220, 0), 170.0, false)
	t.ok(not shell.visible, "beyond the padded shadow reach, no caster")
	batch.follow(foot, 170.0, false)
	t.ok(not shell.visible and near.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "approach restores leaf shadows")
	near.free()
	shell.free()

	await t.boot()
	var g = t.root.get_node("G")
	var w = g.sys("world")
	var p := Vector3(-1510, 29, 196)
	w.settle(p)
	var culled := 0
	var shadows := 0
	var inside := 0
	var far := 0
	var matched := 0
	var paired := true
	var child: MultiMeshInstance3D
	for key in w._instances:
		var holder = w._instances[key]
		if not holder is Node3D:
			continue
		var proxies := {}
		for c in holder.get_children():
			if c.has_meta("canopy_proto"):
				proxies[c.multimesh] = true
		for pair in holder.get_meta("grove_casters", []):
			matched += 1
			paired = paired and proxies.has(pair.volume.multimesh) and not pair.detail.is_empty() \
				and pair.volume.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			for source in pair.detail:
				paired = paired and source.material_override.get_shader_parameter("mv_paired_caster") == true
		for c in holder.get_children():
			if not c is MultiMeshInstance3D:
				continue
			if c.has_meta("canopy_proto"):
				far += 1
				if c.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					shadows += 1
				continue
			if c.has_meta("tree_ids"):
				inside += 1
			if c.has_meta("proto") and String(c.name) != w._block_id(c):
				culled += 1
				if w._cast_kind(w._block_id(c)) == 1 and not child:
					child = c
	t.ok(matched > 10 and paired, "single shared transform stream for standing, felled and restored crowns (%d)" % matched)
	t.ok(inside > 3 and culled > 4, "real forest contains split blocks and renamed siblings")
	t.ok(shadows == 0, "including renamed distant crowns, no proxy casts a second shadow")
	if child:
		var holder := child.get_parent()
		var old = holder.get_meta("cast", true)
		holder.set_meta("cast", false)
		w._cast_block(child)
		t.eq(child.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "the second tree part obeys the gate")
		holder.set_meta("cast", old)
		w._cast_block(child)
	else:
		t.fail("missing real split tree part")
	print("  forest sectors %d, far %d, renamed parts %d" % [inside, far, culled])
