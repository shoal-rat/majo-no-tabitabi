extends "res://tools/audit/play/lab.gd"
## Every row of the settings, changed on the page with the arrow keys: the row says the new value, the game does it at once,
## and after a start from the written file it does it still. Then the tiers of the picture, one start each.

const DIR := "user://sweep_settings/"


func sweep() -> void:
	sv.dir = DIR
	g.params["save"] = "1"             # a start reads the settings from the sweep's own folder (a headless run reads none)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	await rich()
	await stand()
	if picked("rows"):
		await _rows()
	if picked("keys"):
		await _keys()
	if picked("tiers"):
		await _tiers()
	sv.disabled = true
	sv.erase()
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + f))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR))


func _bus(name: String) -> float:
	var i := AudioServer.get_bus_index(name)
	return 0.0 if AudioServer.is_bus_mute(i) else db_to_linear(AudioServer.get_bus_volume_db(i))


## What the game does just now, one number or word per row.
func _does() -> Dictionary:
	var last := -1.0
	for i in 40:                       # a jingle holds the music down for a while: wait until its level stands
		if is_equal_approx(last, _bus("Music")):
			break
		last = _bus("Music")
		await frames(20)
	return {"master": _bus("Master"), "music": _bus("Music"), "sfx": _bus("Sfx"), "sens": await _turn(true), "invertY": await _turn(false), "quality": g.quality.name,
		"look": g.sys("sky").look_name, "shake": cam._motion, "cinematic": _breath(), "hints": _hint(), "sprintMode": await _sprint(),
		"trackpadMode": I.trackpad.enabled, "trackpadSwipe": I.trackpad.swipe_enabled, "trackpadReverse": I.trackpad.get("reverse"), "trackpadThreshold": I.trackpad.get("threshold"),
		"trackpadAim": I.trackpad.get("aim")}


## How far the view turns for a hundred points of the mouse, sideways or upwards.
func _turn(sideways: bool) -> float:
	cam.set_behind(0.0)
	cam.snap()
	await ticks(2)
	var a: Vector3 = -g.camera.global_basis.z
	I.sim_look(100.0 if sideways else 0.0, 0.0 if sideways else 40.0)
	await ticks(2)
	I.sim_look(0.0, 0.0)
	await ticks(40)
	var b: Vector3 = -g.camera.global_basis.z
	return snappedf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) if sideways else asin(b.y) - asin(a.y), 0.01)


func _breath() -> bool:
	Engine.time_scale = 1.0
	C._stopped = false
	var is_: bool = C.guardians.dodge_beat(true)
	C.guardians._end_slow()
	Engine.time_scale = 1.0
	return is_


func _hint() -> bool:
	return sv.setting("hints", true)


## Does she still run when the key is let go?
func _sprint() -> bool:
	await stand()
	key("KeyW", true)
	await tap("ShiftLeft", 4, 40)
	var v := Vector2(P.vel.x, P.vel.z).length()
	key("KeyW", false)
	await tap("ShiftLeft", 4, 4)
	keys_up()
	await ticks(20)
	return v > 5.5


func _page():
	await tap("Escape", 2, 20)
	var m = ui.screens.menu
	if not ui.is_open:
		found("the menu does not open")
		return null
	m.select("settings")
	await frames(12)
	return ui.root.find_children("*", "Control", true, false).filter(func(n): return n.get_script() and n.get_script().resource_path.ends_with("settings_view.gd") and n.is_visible_in_tree()).back()


func _shut() -> void:
	for i in 8:
		if not ui.is_open:
			break
		await tap("Escape", 2, 14)


func _rows() -> void:
	sv.settings_disk = true
	sv.write_settings()
	var was: Dictionary = await _does()
	var v = await _page()
	if v == null:
		return
	var set_ := {}
	for i in v.defs.size():
		var d: Dictionary = v.defs[i]
		if d.type in ["key", "action"] or str(d.k).begins_with("_") or d.k == "display":
			continue
		v.set_sel(i)
		await frames(2)
		var old = v._val(d.k)
		await tap("ArrowLeft", 2, 4)
		if str(v._val(d.k)) == str(old):
			await tap("ArrowRight", 2, 4)
		var new = v._val(d.k)
		if str(new) == str(old):
			found("%s: the arrows do not change it (%s)" % [d.k, old])
			continue
		for j in 3:                        # sliders: further away from what it was
			if d.type == "slider":
				await tap("ArrowLeft", 2, 3)
			elif d.k == "trackpadMode" and v._val(d.k) != "off":   # on a Mac "auto" is on already
				await tap("ArrowRight", 2, 3)
		set_[d.k] = v._val(d.k)
	await _shut()
	print("[settings] set: ", set_)
	var now: Dictionary = await _does()
	for k in set_:
		if was.has(k) and k != "quality" and str(was[k]) == str(now[k]):
			found("%s set to %s: nothing changes (%s)" % [k, set_[k], now[k]])
	print("[settings] was: ", was)
	print("[settings] now: ", now)
	sv.disabled = false
	sv.write(true)
	await by_title(DIR)
	for k in set_:
		if str(sv.setting(k)) != str(set_[k]):
			found("%s: %s after a start, was set to %s" % [k, sv.setting(k), set_[k]])
	await stand()
	var then: Dictionary = await _does()
	print("[settings] then: ", then)
	for k in set_:
		if now.has(k) and k != "quality" and str(then[k]) != str(now[k]) and not (then[k] is float and absf(then[k] - now[k]) < 0.01):
			found("%s: after a start %s, before it %s" % [k, then[k], now[k]])
	if set_.has("quality") and then.quality != set_.quality:
		found("quality: a start gives %s, set was %s" % [then.quality, set_.quality])


## Every key given to another action and back to the first ones: two actions never share one, the new key works, the old one does not.
func _keys() -> void:
	var v = await _page()
	if v == null:
		return
	var free := ["KeyU", "KeyO", "KeyL", "KeyK", "KeyN", "KeyV", "KeyY", "KeyH", "Digit9", "Digit0", "Minus", "Equal", "BracketLeft", "BracketRight", "Semicolon", "Quote",
		"Comma", "Period", "Slash", "Backquote", "KeyI", "KeyP", "F2", "F3", "F4", "F5"]
	var n := 0
	for i in v.defs.size():
		var d: Dictionary = v.defs[i]
		if d.type != "key":
			continue
		v.set_sel(i)
		await frames(2)
		await tap("Enter", 2, 30)
		if v.capturing == null:
			found("%s: Enter does not ask for a key" % d.k)
			continue
		var code: String = free[n % free.size()]
		n += 1
		await tap(code, 3, 30)
		if not ui.input.bindings(d.k).has(code):
			found("%s: %s is not taken (%s)" % [d.k, code, ui.input.bindings(d.k)])
		if not InputMap.has_action(d.k):
			found("%s: no such action" % d.k)
		elif not InputMap.event_is_action(MvInput.code_to_event(code), d.k):
			found("%s: %s does nothing in play" % [d.k, code])
	var seen := {}
	for i in v.defs.size():
		if v.defs[i].type == "key":
			for c in ui.input.bindings(v.defs[i].k):
				if seen.has(c):
					found("%s is both %s and %s" % [c, seen[c], v.defs[i].k])
				seen[c] = v.defs[i].k
	for i in v.defs.size():
		if v.defs[i].k == "_reset":
			v.set_sel(i)
			await frames(2)
			await tap("Enter", 2, 20)
	if not (sv.setting("keys", {}) as Dictionary).is_empty():
		found("the keys are not as they were: %s" % sv.setting("keys"))
	await _shut()
	await stand()
	var a: Vector3 = P.pos
	key("KeyW", true)
	await ticks(50)
	key("KeyW", false)
	if P.pos.distance_to(a) < 3.0:
		found("after the reset KeyW does not walk")


func _tiers() -> void:
	sv.settings_disk = true
	for q in ["low", "med", "high"]:
		sv.set_setting("quality", q)
		sv.write_settings()
		sv.disabled = false
		sv.write(true)
		await by_title(DIR)
		if g.quality.name != q:
			found("tier %s: it is %s" % [q, g.quality.name])
		for spot in [MEADOW, Vector3(-2147, 0, -470), Vector3(2446, 0.6, -277), Vector3(900, 0, 400), Vector3(-1200, 0, 300)]:
			await stand(spot)
			await ticks(60)
		for e in faults.take():
			found("tier %s: %s" % [q, e])
		print("[settings] tier %s: %d nodes" % [q, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
