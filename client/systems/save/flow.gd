extends Node
## The boot flow (web core/boot.js "title -> start"), run by the save system:
##   1. the title comes up as soon as ui is built, while the world still streams in (its continue / new wait for
##      G.booted, a pick made early is carried out then);
##   2. continue → the save is loaded (sanitised), new → a fresh state (the title asked before overwriting);
##   3. every system's `start(loaded)` runs in systems.json order (the web's s.start(G) after load / reset);
##   4. G.mode = "play", "game:start" {loaded}.
## Command line: `--continue` (straight into the save), `--autostart` (a new journey, nothing written), `--title` (show
## the title even in a headless / off-screen run), `--import-save=<web save .json>` (import, then continue).
## Off-screen captures (--offscreen) and --play start a new journey on their own unless --title / --continue is given.
## Plain headless runs (the test runner) start nothing: a test calls start_journey() itself. --ui-gallery never starts one.

signal journey_started(loaded: bool)

var S   # the save system
var choice := ""
var running := false


func _init(save_system) -> void:
	S = save_system
	name = "flow"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ui():
	var ui = G.sys("ui")
	return ui if ui and ui.get("root") != null else null


func begin() -> void:
	if running:
		return
	running = true
	if G.params.has("ui-gallery"):
		return   # the gallery stages its own screens and modes
	if G.params.has("import-save"):
		if S.import_web(str(G.params["import-save"])):
			G.params["continue"] = "1"
	var headless := DisplayServer.get_name() == "headless"
	var pick := ""
	if G.params.has("continue") and S.exists():
		pick = "continue"
	elif G.params.has("autostart") or G.params.has("play") or (G.params.has("offscreen") and not G.params.has("title")):
		pick = "new"
	elif headless and not G.params.has("title"):
		return   # the test runner drives the flow itself
	else:
		# the title needs ui; it is built in the first systems (systems.json order), but may come after us
		for i in 600:
			if _ui() != null or (G.booted_ok and not G.has_sys("ui")):
				break
			await get_tree().process_frame
		var ui = _ui()
		if ui and ui.has_method("show_title"):
			if G.mode == "boot":
				G.mode = "title"
			var info: Dictionary = S.save_info()
			var ready = true if G.booted_ok else G.booted
			pick = await ui.show_title({"has_save": not info.is_empty(), "save_info": info, "ready": ready})
		else:
			pick = "continue" if S.exists() else "new"
	if not G.booted_ok:
		await G.booted
	await start_journey(pick)


## Load or reset, start every system, play. Tests call it directly with "new" / "continue".
func start_journey(pick: String) -> void:
	choice = pick
	var loaded := false
	if pick == "continue":
		loaded = S.load_save()
	if not loaded:
		S.reset()
	S.loaded = loaded
	S.started = false
	S.start(loaded)
	for n in G.get_children():
		if n == S or not n.has_method("start") or not G.has_sys(str(n.name)):
			continue
		# the lifecycle hook is start() or start(loaded); a start with more arguments is an API of its own
		# (quests.start(id, opts)), not a hook
		var argc := n.get_method_argument_count("start")
		if argc == 1:
			await n.start(loaded)
		elif argc == 0:
			await n.start()
	S.started = true
	G.mode = "play"
	G.emit("game:start", {"loaded": loaded})
	if loaded and S.older:
		S._say("client.save.older", 7.0)
	journey_started.emit(loaded)
