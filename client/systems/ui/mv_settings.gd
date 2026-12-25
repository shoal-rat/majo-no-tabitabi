extends RefCounted
## The player's settings as the UI reads and writes them (web `G.settings` + `G.save.writeSettings()`).
## The save system (round 2) owns persistence: when `G.sys("save")` has `setting(k, d)` / `set_setting(k, v)` /
## `write_settings()`, every read and write goes there. Until then the values live here in memory (nothing is written to
## disk, so tests and captures never touch a player's files). Every change emits `settings:changed` (web name).

## web defaultSettings() + the desktop rows (display mode, vsync)
const Trackpad = preload("res://systems/input/trackpad.gd")
const Updates = preload("res://ui/desktop_update.gd")
const DEFAULTS := {
	"master": 0.8, "music": 0.6, "sfx": 0.85, "sens": 1.0, "invertY": false, "quality": "high", "shake": true, "hints": true,
	"lang": "zh-CN", "look": "soft", "cinematic": true, "keys": {}, "sprintMode": "hold",
	"display": "window", "vsync": true, "adaptive": true, "cap60": true, "vibration": true,
}

var _mem: Dictionary = {}
var _g: Node


func _init(g: Node = null) -> void:
	_g = g
	_mem = DEFAULTS.duplicate(true)
	_mem.merge(Trackpad.DEFAULTS)


func _save():
	return _g.sys("save") if _g and _g.has_method("sys") else null


func get_value(k: String, fallback = null):
	if k == "desktopUpdates":
		return Updates.enabled()
	var s = _save()
	if s and s.has_method("setting"):
		var v = s.setting(k, DEFAULTS.get(k, fallback))
		return v if v != null else DEFAULTS.get(k, fallback)
	return _mem.get(k, DEFAULTS.get(k, fallback))


func set_value(k: String, v) -> void:
	if k == "desktopUpdates":
		Updates.set_enabled(bool(v))
		return
	var s = _save()
	if s and s.has_method("set_setting"):
		s.set_setting(k, v)
		if s.has_method("write_settings"):
			s.write_settings()
	else:
		_mem[k] = v
	if _g and _g.has_method("emit"):
		_g.emit("settings:changed", all())


## A snapshot of every setting.
func all() -> Dictionary:
	var out := {}
	for k in DEFAULTS:
		out[k] = get_value(k)
	for k in Trackpad.DEFAULTS:
		out[k] = get_value(k, Trackpad.DEFAULTS[k])
	if preload("res://systems/save/handheld.gd").enabled():
		for k in ["touchSize", "touchAlpha", "touchSens", "android60", "androidAdaptive"]:
			out[k] = get_value(k)
	return out


## Frames a second under the cap: 60 where the screen divides by it (a cooler machine on 120 Hz), else the screen's own
## rate or a whole part of it, so that every frame stays on the screen equally long.
static func steady_rate(hertz: float) -> int:
	if hertz < 1.0:
		return 60
	return roundi(hertz / maxf(1.0, floorf(hertz / 60.0 + 0.02)))


## Apply the desktop rows that live in the engine (window mode, vsync). Audio, quality and look belong to their systems,
## which read `settings:changed`.
func apply_window() -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("web") or preload("res://systems/save/handheld.gd").enabled():
		return
	var w := Engine.get_main_loop().root as Window
	match str(get_value("display", "window")):
		"fullscreen":
			w.mode = Window.MODE_FULLSCREEN
		"borderless":
			w.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		_:
			if w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
				w.mode = Window.MODE_WINDOWED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if get_value("vsync", true) else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = steady_rate(DisplayServer.screen_get_refresh_rate(w.current_screen)) if get_value("cap60", true) else 0
