extends RefCounted
## The mixer and scale belong to the actor. The source tracks do not.

func run(t) -> void:
	await t.boot()
	var player: Actor = t.root.get_node("G").sys("player").actor
	var lib := player.tree.get_animation_library("")
	t.ok(player.tree.get_node(player.tree.root_node) == player.skeleton, "mixer root is its own skeleton")
	var mix := player.tree.tree_root.get_node("mix") as AnimationNodeBlend2
	t.ok(mix.is_path_filtered(NodePath(".:J_Bip_R_Hand")) and not mix.is_path_filtered(NodePath(".:J_Bip_C_Hips")),
		"only the upper body follows the casting layer")
	var clips := Actor.clips()
	var common: AnimationLibrary
	for path: String in ["journey/elaina_apprentice", "journey/elaina_swim_b", "journey/elaina_voile", "journey/innkeeper",
			"chars/char_town_a", "chars/char_naru", "chars/char_villager_b"]:
		var id := path.get_file()
		if not id.begins_with("char_"):
			id = "char_" + id
		var root := (load("res://assets/web/models/" + path + ".glb") as PackedScene).instantiate()
		var sk := root.find_child("Skeleton3D", true, false) as Skeleton3D
		var ap := AnimationPlayer.new()
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		root.add_child(ap)
		t.root.add_child(root)
		var group := ClipLib.attach(id, sk, ap, clips)
		if id in ClipLib.HEROINE:
			t.eq(group, lib, id + " retains corrections across outfit changes")
		elif not common:
			common = group
			t.ok(group != lib, "background characters use their own motion")
		else:
			t.eq(group, common, id + " shares tracks despite height and path differences")
		var h := ClipLib.hips_height(id) / ClipLib.LIB_HIPS
		var slot := sk.find_bone("J_Bip_C_Hips")
		var tested := 0
		var err := 0.0
		for key in ["Idle", "Walk", "Broom_Ride", "Jog_Fwd"]:
			var anim := group.get_animation(key)
			var tr := anim.find_track(NodePath(".:J_Bip_C_Hips"), Animation.TYPE_POSITION_3D)
			if tr < 0:
				continue
			ap.play(key)
			for f in [0.13, 0.39, 0.71]:
				var time: float = f * anim.length
				ap.seek(time, true)
				var ref := anim.position_track_interpolate(tr, time) * h
				err = maxf(err, sk.get_bone_pose_position(slot).distance_to(ref))
				tested += 1
		t.ok(tested >= 6 and err < 0.000002, "%s hips follow its own scale (%d poses, %.9f m)" % [id, tested, err])
		root.free()
	var partial := Skeleton3D.new()
	partial.add_bone("J_Bip_C_Hips")
	var limited := ClipLib.library_for("char_innkeeper", partial, clips)
	t.ok(common != limited and limited.get_animation("Idle").get_track_count() <= 2,
		"an incomplete import cannot reuse a full rig")
	var other := ClipLib.library_for("char_innkeeper", partial, {"test": {"clip": "Idle@trial"}})
	t.ok(other != limited and other.has_animation("Idle__trial") and not limited.has_animation("Idle__trial"),
		"tagged copies have their own layout")
	partial.free()
