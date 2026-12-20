extends SceneTree
## Run once per stage. Exercise the normal title and worker shutdown, not a
## synchronous test boot. Invocation and expected stderr in docs/systems/world.md.

var progress := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := root.get_node("G")
	var stage := int(game.params.get("stop-at", 0))
	if not (game.params.has("nosave") and game.params.has("offscreen") and game.preparing_title()) \
			or stage < 1 or stage > 91:
		printerr("Needs --nosave --offscreen --title --stop-at=1..91 and a renderer")
		quit(2)
		return
	game.on("boot:progress", _stage)
	if change_scene_to_file("res://scenes/boot.tscn") != OK:
		quit(2)
		return
	for i in 3000:
		await process_frame
		if game.booted_ok:
			break
		RenderingServer.force_draw(false, 0.0)
		if roundi(progress * 100.0) >= stage:
			print("Exiting during load at ", progress, " on frame ", i)
			quit()
			return
	printerr("Missed interruption at ", stage, "%")
	quit(1)


func _stage(info: Dictionary) -> void:
	progress = float(info.get("frac", progress))
