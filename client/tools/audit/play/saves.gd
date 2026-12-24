extends "res://tools/audit/play/lab.gd"
## Saves that are old, odd or broken. --from=<folder> : every *.json in it is loaded as the save (made by an earlier game);
## then this game's own save with every field in turn replaced by something of the wrong kind; then files that are no save.
## After each load: no script error, play, she stands somewhere and walks, the quest is at the step the file names, and a
## save written straight away says the same as the one that was loaded.

const DIR := "user://sweep_saves/"
const WRONG := [null, "x", 7.0, true, [], [1, "a", null], {}, {"a": null, "b": [], "c": {"d": "e"}}]


func sweep() -> void:
	sv.dir = DIR
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	if picked("old"):
		await _old(str(opts.get("from", "")))
	if picked("wrong"):
		await _wrong()
	if picked("broken"):
		await _broken()
	sv.disabled = true
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR))


func _file(txt: String) -> void:
	var f := FileAccess.open(sv.save_path(), FileAccess.WRITE)
	f.store_string(txt)
	f.close()


func _load(name: String) -> bool:
	keys_up()
	if ui.talking:
		ui.cancel_dialogue()
	g.mode = "play"
	await sv.flow.start_journey("continue")
	await frames(20)
	var errs := faults.take()
	for e in errs:
		found("%s: %s" % [name, e])
	return errs.is_empty()


func _old(from: String) -> void:
	for f in DirAccess.get_files_at(from):
		if not f.ends_with(".json") or (opts.has("file") and not str(opts.file) in f):
			continue
		var name := f.get_basename()
		var txt := FileAccess.get_file_as_string(from.path_join(f))
		var was: Dictionary = JSON.parse_string(txt)
		_file(txt)
		await _load(name)
		if not sv.loaded:
			found("%s: not loaded" % name)
			continue
		for q in was.get("quests", {}):
			var a: Dictionary = was.quests[q]
			var b: Dictionary = sv.state.quests.get(q, {})
			if a.get("state") != b.get("state") or (a.get("state") == "active" and str(a.get("sid", "")) != str(b.get("sid", ""))):
				found("%s: quest %s was %s/%s, is %s/%s" % [name, q, a.get("state"), a.get("sid"), b.get("state"), b.get("sid")])
		for k in ["inventory", "upgrades", "abilities", "flags"]:
			for i in was.get(k, {}):
				if was[k][i] != sv.state[k].get(i) and not (k == "flags" and sv.state[k].get(i) == true):
					found("%s: %s.%s was %s, is %s" % [name, k, i, was[k][i], sv.state[k].get(i)])
		await _alive(name)
		print("[saves] %s: %s, state %s at (%.0f, %.1f, %.0f)" % [name, g.mode, P.state, P.pos.x, P.pos.y, P.pos.z])


## She is somewhere, in play or in a scene that ends, and walks.
func _alive(name: String) -> void:
	var t0: float = ui.real_time
	var ok: bool = await until(func():
		if ui.talking and int(ui.real_time * 6.0) % 2 == 0:
			ui.input.press("Enter")
		return g.mode == "play" and P.control and not S.busy and not ui.talking and not cam.cinematic_active, 60.0)
	if not ok:
		found("%s: no control after %.0f s (mode %s, control %s, busy %s, talking %s, cine %s)" % [name, ui.real_time - t0, g.mode, P.control, S.busy, ui.talking, cam.cinematic_active])
		return
	if not P.pos.is_finite() or P.pos.y < W.height_at(P.pos.x, P.pos.z) - 1.0 and P.state != "swim":
		found("%s: she is at %s, the land at %.1f" % [name, P.pos, W.height_at(P.pos.x, P.pos.z)])
	var best := 0.0
	for turn in 4:
		var a: Vector3 = P.pos
		cam.set_behind(P.yaw + turn * PI / 2)
		cam.snap()
		key("KeyW", true)
		await ticks(45)
		key("KeyW", false)
		await ticks(6)
		best = maxf(best, Vector2(P.pos.x - a.x, P.pos.z - a.z).length())
		if best > 2.0:
			return
	found("%s: she does not get away from (%.1f, %.1f, %.1f) (%.1f m, state %s, mode %s, control %s)" % [name, P.pos.x, P.pos.y, P.pos.z, best, P.state, g.mode, P.control])


## This game's own save, well filled, with one field after another of the wrong kind.
func _wrong() -> void:
	await rich()
	var good: Dictionary = {}
	sv.disabled = false
	sv.write(true)
	good = JSON.parse_string(FileAccess.get_file_as_string(sv.save_path()))
	var n := 0
	var paths := []
	for k in good:
		paths.append([k])
		if good[k] is Dictionary and not k in ["inventory", "flags", "discovered", "collected"]:
			for k2 in good[k]:
				paths.append([k, k2])
	print("[saves] %d fields of the wrong kind" % paths.size())
	var part := int(opts.get("part", "0"))
	var parts := int(opts.get("parts", "1"))
	for i in paths.size():
		if i % parts != part:
			continue
		var p: Array = paths[i]
		for w in WRONG:
			var st: Dictionary = good.duplicate(true)
			var at: Dictionary = st if p.size() == 1 else st[p[0]]
			if typeof(at[p.back()]) == typeof(w) and not (w is Dictionary or w is Array):
				continue
			at[p.back()] = w
			_file(JSON.stringify(st))
			n += 1
			var name := "%s = %s" % [".".join(p.map(func(x): return str(x))), JSON.stringify(w)]
			await _load(name)
			if not (await until(func(): return g.mode == "play" and P.control, 6.0)):
				found("%s: no control (mode %s, control %s, busy %s)" % [name, g.mode, P.control, S.busy])
				ui.cancel_dialogue()
				S.busy = false
				P.set_control(true)
			# the pages read the same fields
			for tab in ["map", "journal", "spells", "items", "wardrobe"]:
				ui.open_menu(tab)
				await frames(2)
			ui.close_menu()
			await frames(2)
			sv.write(true)
			for e in faults.take():
				found("%s, in play: %s" % [name, e])
	print("[saves] %d loads" % n)


## No save at all: the title must offer a new journey and that must run.
func _broken() -> void:
	await rich()
	sv.disabled = false
	sv.write(true)
	var good := FileAccess.get_file_as_string(sv.save_path())
	for row in [["empty", ""], ["blank", "  \n"], ["half", good.substr(0, good.length() / 2)], ["cut by one", good.substr(0, good.length() - 1)],
			["a list", "[1,2,3]"], ["a word", "\"hello\""], ["null", "null"], ["zeros", char(1).repeat(64)], ["no fields", "{}"], ["twice", good + good]]:
		_file(row[1])
		var info: Dictionary = sv.save_info()
		await sv.flow.start_journey("continue" if not info.is_empty() else "new")
		await frames(10)
		for e in faults.take():
			found("%s: %s" % [row[0], e])
		print("[saves] %s: title offers %s, loaded %s, dust %s" % [row[0], "continue" if not info.is_empty() else "only a new journey", sv.loaded, sv.item_count("stardust")])
		sv.disabled = false
