extends Node
## G — the one global of the client (autoload). It mirrors the web edition's `G`: every system registers here, and
## cross-system calls go through it (`G.sys("audio").play_sfx(...)` or the typed shortcuts below), never through
## scene-tree paths. See docs/ARCHITECTURE.md.

signal booted
signal mode_changed(mode: String)
## Once per frame the game runs, ahead of every system. Unlike SceneTree.process_frame it stands still in a pause, so a
## story loop that counts time or moves something waits on this one: `await G.frame`.
signal frame

const SYSTEMS_MANIFEST := "res://systems.json"
const LOCALE := "zh_CN"
## Client-only text (new keys, desktop wording), merged over the converted web text (data/gen/locales/).
const CLIENT_TEXT := "res://data/locales_client.json"
## Per-chapter client text, merged after CLIENT_TEXT: data/locales_client/<file>.json (e.g. story_ep1.json).
const CLIENT_TEXT_DIR := "res://data/locales_client"

var version: String = ""
## User args after `--` on the command line: `-- --key=value --flag` → {key: "value", flag: "1"}. Tests and captures use them.
var params: Dictionary = {}
## boot | title | play | talk | menu | cutscene | ending
## "menu" pauses the tree: the interface, sound, input and saving run on (PROCESS_MODE_ALWAYS), the world stands still.
var mode: String = "boot":
	set(v):
		if v == mode:
			return
		mode = v
		if is_inside_tree():
			get_tree().paused = v == "menu"
		if v == "menu":
			Engine.time_scale = 1.0   # a hit-stop or slow beat it cut into must not slow the pages
		mode_changed.emit(v)
## The active quality tier (a row of data/quality.json): name, render scale, shadow size, view distance, flora density …
var quality: Dictionary = {}
## Scene roots, set by the boot scene before systems start.
var world_root: Node3D
var ui_root: CanvasLayer
var camera: Camera3D

var _systems: Dictionary = {}          # name -> Node
var _order: Array[String] = []
var _data_cache: Dictionary = {}
var _text: Dictionary = {}
var _raw_cache: Dictionary = {}        # key -> subtree rebuilt from the flat keys (G.raw of a group)
var _listeners: Dictionary = {}        # event name -> Array[Callable]
var booted_ok := false


func _ready() -> void:
	process_priority = -1000
	version = str(ProjectSettings.get_setting("application/config/version", "0"))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			params[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_text = _load_json("res://data/gen/locales/%s.json" % LOCALE, {})
	var own: Dictionary = _load_json(CLIENT_TEXT, {})
	for k in own:
		_text[k] = own[k]
	# per-chapter story text (data/locales_client/<file>.json, name order), so each chapter owns its own file
	if DirAccess.dir_exists_absolute(CLIENT_TEXT_DIR):
		var parts := Array(DirAccess.get_files_at(CLIENT_TEXT_DIR))
		parts.sort()
		var seen := {}
		for f in parts:
			if not str(f).ends_with(".json"):
				continue
			var part: Dictionary = _load_json(CLIENT_TEXT_DIR + "/" + str(f), {})
			for k in part:
				if own.has(k) or seen.has(k):
					push_warning("[i18n] %s redefines %s" % [f, k])
				seen[k] = true
				_text[k] = part[k]
	if params.has("offscreen"):
		_go_offscreen()
	if params.has("take") and ResourceLoader.exists("res://tools/trailer/rig.gd"):
		# a trailer take (tools/trailer/take.sh): the rig plays a shot file at a fixed step and records its frames
		add_child(load("res://tools/trailer/rig.gd").new())
	if params.has("smoke"):
		# launch smoke of an exported build (core/smoke.gd, docs/systems/ci.md): the title flow with saving on, into a
		# scratch folder only
		params["title"] = "1"
		params["save"] = "1"
		if not params.has("save-dir"):
			params["save-dir"] = "user://smoke"
		add_child(load("res://core/smoke.gd").new())


func _process(_dt: float) -> void:
	frame.emit()


## Capture runs (`-- --offscreen [--size=1920x1080]`, used by tools/shot.sh): the game renders at the full size into the
## root viewport (content scale "viewport"), while the OS window is 1×1 px, borderless, unfocusable and parked off the
## screen. Captures read the viewport texture, so nothing shows up or takes focus on the maintainer's desktop.
func _go_offscreen() -> void:
	var sz := Vector2i(1920, 1080)
	var p := str(params.get("size", "")).split("x")
	if p.size() == 2 and int(p[0]) > 0 and int(p[1]) > 0:
		sz = Vector2i(int(p[0]), int(p[1]))
	var w := get_tree().root
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	w.content_scale_size = sz
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_size(Vector2i(1, 1))
	DisplayServer.window_set_position(Vector2i(-30000, -30000))
	# a 1x1 off-screen window counts as hidden, and the root viewport then stops redrawing after the first frames
	# (captures came back as the same early picture): keep it rendering
	RenderingServer.viewport_set_update_mode(w.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)


## Interactive launches can paint while loading. Keep headless tests, probes,
## replays and the save shortcuts on their deterministic synchronous route.
func preparing_title() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	for key in ["autostart", "play", "continue", "import-save", "ui-gallery"]:
		if params.has(key):
			return false
	return not params.has("offscreen") or params.has("title")


## Called once by scenes/boot.gd with the main scene's roots. Starts every system in systems.json order.
func start(world: Node3D, ui: CanvasLayer) -> void:
	world_root = world
	ui_root = ui
	ui.process_mode = Node.PROCESS_MODE_ALWAYS   # pages open and close over the paused world
	quality = _pick_quality()
	# An earlier system may yield while its title is already interactive.
	# Keep every later system discoverable, but don't tick it before setup.
	var pending := {}
	var paced := preparing_title()
	var checkpoint := Time.get_ticks_msec()
	var manifest: Array = _load_json(SYSTEMS_MANIFEST, [])
	for row in manifest:
		var name: String = row.get("name", "")
		var path: String = row.get("script", "")
		if name == "" or path == "" or row.get("off", false):
			continue
		if not ResourceLoader.exists(path):
			push_error("[G] system %s: no script at %s" % [name, path])
			continue
		var node: Node = load(path).new()
		node.name = name
		add_child(node)
		_systems[name] = node
		_order.append(name)
		pending[name] = node.process_mode
		node.process_mode = Node.PROCESS_MODE_DISABLED
		if paced and Time.get_ticks_msec() - checkpoint > 40:
			emit("boot:progress", {"frac": 0.02 + 0.05 * _order.size() / manifest.size(), "text": t("core.boot.assets")})
			await get_tree().process_frame
			checkpoint = Time.get_ticks_msec()
	for name in _order:
		var s: Node = _systems[name]
		s.process_mode = pending[name]
		if s.has_method("setup"):
			await s.setup()   # a system may await inside setup (asset loads); plain functions return at once
	booted_ok = true
	booted.emit()


## Save the journey and go back to the title (web: menu quit → reload to the title). Every system is freed and the main
## scene reloads, so `start()` builds them all fresh and the save system's boot flow shows the title again.
## Listeners registered with `G.on` are dropped with their systems.
func restart() -> void:
	var s = sys("save")
	if s and s.has_method("write") and bool(s.get("started")):
		s.write(true)
	emit("game:restart", null)
	for n in _order:
		var node: Node = _systems.get(n)
		if node and is_instance_valid(node):
			remove_child(node)
			node.queue_free()
	_systems.clear()
	_order.clear()
	_listeners.clear()
	booted_ok = false
	mode = "boot"
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().reload_current_scene()


## A system by name, or null when it is absent (callers must cope: `var a = G.sys("audio"); if a: a.play(...)`).
func sys(name: String) -> Node:
	return _systems.get(name)


func has_sys(name: String) -> bool:
	return _systems.has(name)


# ---- events: a small pub/sub, same names as the web edition's G.events (docs/ARCHITECTURE.md lists them) ----

func on(event: String, fn: Callable) -> void:
	if not _listeners.has(event):
		_listeners[event] = []
	_listeners[event].append(fn)


func off(event: String, fn: Callable) -> void:
	if _listeners.has(event):
		_listeners[event].erase(fn)


func emit(event: String, payload = null) -> void:
	for fn in _listeners.get(event, []).duplicate():
		if fn.is_valid():
			fn.call(payload)


# ---- data and text ----

## Parsed JSON: data/<name>.json (client-only) or data/gen/<name>.json (converted from the web edition), cached.
func data(name: String, fallback = null):
	if not _data_cache.has(name):
		# hand-written client data (data/<name>.json) wins over data converted from the web edition (data/gen/)
		var own := "res://data/%s.json" % name
		_data_cache[name] = _load_json(own if FileAccess.file_exists(own) else "res://data/gen/%s.json" % name, fallback)
	return _data_cache[name]


## Translated text by key ("ui.title.start"), with {placeholders} filled from args. A missing key returns the key.
func t(key: String, args: Dictionary = {}) -> String:
	var v = _text.get(key)
	if v == null:
		push_warning("[i18n] missing key " + key)
		return key
	var s := str(v)
	for k in args:
		s = s.replace("{" + str(k) + "}", str(args[k]))
	return s


## Raw value of a text key (arrays, dictionaries), or null. The text is stored flat ("ui.credits.aiLines"), like the
## web's i18n; a key that names a group ("ui.credits") returns that group rebuilt as a Dictionary, as the web raw() does.
func raw(key: String):
	if _text.has(key):
		return _text[key]
	if _raw_cache.has(key):
		return _raw_cache[key]
	var pre := key + "."
	var out := {}
	for k: String in _text:
		if not k.begins_with(pre):
			continue
		var parts := k.substr(pre.length()).split(".")
		var d: Dictionary = out
		for i in parts.size() - 1:
			if not (d.get(parts[i]) is Dictionary):
				d[parts[i]] = {}
			d = d[parts[i]]
		d[parts[parts.size() - 1]] = _text[k]
	var v = null if out.is_empty() else out
	_raw_cache[key] = v
	return v


func has_text(key: String) -> bool:
	return _text.has(key)


func _pick_quality() -> Dictionary:
	var tiers: Dictionary = data("quality", {})
	var want: String = params.get("quality", "")
	if want == "" and has_sys("save"):
		want = str(sys("save").setting("quality", ""))
	if want == "" or not tiers.has(want):
		want = "high"
	var q: Dictionary = tiers.get(want, {}).duplicate()
	q["name"] = want
	return q


static func _load_json(path: String, fallback):
	if not FileAccess.file_exists(path):
		return fallback
	var txt := FileAccess.get_file_as_string(path)
	var v = JSON.parse_string(txt)
	return fallback if v == null else v
