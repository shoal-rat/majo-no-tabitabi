extends RefCounted
## Thin adapter between the exported game and its host. All gameplay stays in the normal systems.
## The stock Godot template also works, using user:// when the custom host is absent.

var host
var _callback
var _save: Node


func _init(save: Node) -> void:
	_save = save
	host = JavaScriptBridge.get_interface("window").MajoWeb
	if host != null:
		# The host takes the first click in the actual browser gesture, before
		# Godot buffers the event. Wait for pointerlockchange to confirm it.
		G.params["nolock"] = "1"
		if host.trackpadMac == true:
			G.params["web-mac"] = "1"
		G.on("settings:changed", _trackpad_settings)
		_callback = JavaScriptBridge.create_callback(_event)
		host.connectGame(_callback)
		G.on("boot:progress", _world_progress)
		G.mode_changed.connect(_mode)
		G.booted.connect(_ready, CONNECT_ONE_SHOT)


func _world_progress(info: Dictionary) -> void:
	if host and host.worldStep != null:
		host.worldStep(info.frac, info.text)


func _ready() -> void:
	G.off("boot:progress", _world_progress)
	await RenderingServer.frame_post_draw
	if is_instance_valid(_save):
		var sky = G.sys("sky")
		if sky and sky.view:
			sky.view.size_changed.connect(_report_size.bind(sky.view))
			_report_size(sky.view)
		_trackpad_settings(_save.settings)
		host.ready(G.mode, str(G.quality.name))


func _trackpad_settings(settings) -> void:
	if not settings is Dictionary or not settings.has("trackpadMode"):
		return
	var pad = preload("res://systems/input/trackpad.gd")
	host.trackpadEnabled = pad.available(settings.trackpadMode, host.trackpadMac == true, host.coarse == true)


func _report_size(view: SubViewport) -> void:
	host.sceneWidth = view.size.x
	host.sceneHeight = view.size.y


func _mode(mode: String) -> void:
	host.mode(mode)
	var input = G.sys("input")
	if input:
		input.sim_release_all()
		if mode != "play":
			input.release_pointer()


func _event(args: Array) -> void:
	if not is_instance_valid(_save) or args.is_empty():
		return
	if args[0] == "resize" and args.size() == 3:
		G.quality.web_extent = Vector2i(int(args[1]), int(args[2]))
		var sky = G.sys("sky")
		if sky and sky.view:
			sky.call_deferred("_resize_view")
		return
	var i = G.sys("input")
	if not i:
		return
	match args[0]:
		"handFocus":
			i.hand.focused = args.size() == 2 and args[1] == true
			if i.hand.enabled and not i.hand.focused:
				i.hand.suspend(i)
		"hidden":
			i.sim_release_all()
			i.release_pointer()
			if _save.started and not _save.disabled and G.mode in ["play", "menu"]:
				_save.write(true)
		"trackpad":
			if args.size() != 6 or not i.trackpad.enabled:
				return
			var viewport: Viewport = i.get_viewport()
			var at := Vector2(float(args[1]), float(args[2])) * viewport.get_visible_rect().size
			if not at.is_finite():
				return
			if float(args[5]) > 0.0:
				var mag := InputEventMagnifyGesture.new()
				mag.position = at
				mag.factor = float(args[5])
				viewport.push_input(mag, true)
			else:
				var pan := InputEventPanGesture.new()
				pan.position = at
				pan.delta = Vector2(float(args[3]), float(args[4])) / i.trackpad.POINTS
				viewport.push_input(pan, true)
		"locked":
			i.pointer_denied = false
			i.locked = G.mode == "play"
		"unlocked", "denied":
			if args[0] == "denied":
				i.pointer_denied = true
			if i.locked:
				i.release_pointer()
				G.emit("input:lockLost")
		"wheel":
			var ui = G.sys("ui")
			if ui and args.size() == 3 and G.mode == "play":
				var wheel = ui.scr("wheel")
				if wheel and wheel.open:
					wheel.vx = float(args[1])
					wheel.vy = float(args[2])
		"move", "look":
			if G.mode == "play" and args.size() == 3:
				if args[0] == "move":
					i.sim_move(float(args[1]), float(args[2]))
				else:
					i.sim_look(float(args[1]), float(args[2]))
		"down", "up":
			if args.size() == 2 and i.DEFAULT_BINDINGS.has(str(args[1])):
				var action := str(args[1])
				# Menus and the wheel consume the player's bound key codes in the
				# UI frame. Movement and spells consume actions on the physics tick.
				var ui = G.sys("ui")
				if ui and action in ["map", "pause", "wheel", "cancel", "confirm", "journal", "spellbook"]:
					var codes: Array = ui.input.bindings(action)
					if not codes.is_empty():
						var code: String = codes[0]
						if args[0] == "down":
							ui.input.press(code)
							ui.input.held[code] = true
						else:
							ui.input.held.erase(code)
					return
				if args[0] == "down":
					i.sim_down(action)
				else:
					i.sim_up(str(args[1]))


func storage() -> bool:
	return host != null and _save.dir == "user://" and host.storage


## The same quality rows drive geometry, streaming and materials on both platforms.
## Compatibility does not implement Forward+ post effects or temporal upscaling.
func configure(settings: Dictionary, stored: bool) -> void:
	var tiers: Dictionary = G.data("quality", {})
	var requested := str(settings.get("quality", "")) if stored else "low"
	if not tiers.has(requested):
		requested = "low"
	var tier := str(G.params.get("quality", requested))
	if not tiers.has(tier):
		tier = "low"
	settings.quality = tier
	var q: Dictionary = tiers[tier].duplicate(true)
	q.name = tier
	for key in ["fsr", "taa", "fxaa", "ssao", "ssil", "sdfgi", "volumetric_fog"]:
		q[key] = false
	# The sky view owns the scene budget. Keep one scaler and a native HUD.
	q.web_touch = host != null and host.coarse == true
	if q.web_touch and tier == "low":
		preload("res://systems/save/handheld.gd").compact(q)
	if host and host.bufferWidth != null:
		q.web_extent = Vector2i(int(host.bufferWidth), int(host.bufferHeight))
	q.render_scale = 1.0
	q.msaa = mini(int(q.msaa), 2)
	q.water_mirror = 0.0
	G.quality = q
