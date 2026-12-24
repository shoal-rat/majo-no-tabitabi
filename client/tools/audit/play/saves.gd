extends "res://tools/audit/play/states.gd"
## Saves that are old, odd or broken:
##   old      --from=<folder>: every *.json in it is loaded as the save (made by an earlier game)
##   odd      written in every one of her states (states.gd) and loaded again: same purse, bag, quests; she walks
##   five     five times to the title and back in one session: the same place, purse, quests; no more nodes than before
##   anew     a new journey after a finished one, against the first new journey of the session
##   parts    which parts of the systems outlive a start (a leak per load), by their scripts
##   wrong    this game's own save with one field after another of the wrong kind
##   broken   files that are no save
## After each load: no script error, she is in play, stands somewhere and walks.

const DIR := "user://sweep_saves/"
var _tables: Array = []

const WRONG := [null, "x", 7.0, true, [], [1, "a", null], {}, {"a": null, "b": [], "c": {"d": "e"}}]


func sweep() -> void:
	sv.dir = DIR
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	if picked("old"):
		await _old(str(opts.get("from", "")))
	if picked("anew"):
		await _anew()
	if picked("odd"):
		await _odd()
	if picked("five"):
		await _five()
	if picked("parts"):
		await _parts()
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
		var was = JSON.parse_string(txt)
		if not was is Dictionary or not was.has("quests"):
			continue                              # some other file of the folder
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
		if best > (1.0 if P.state in ["swim", "climb"] else 2.0):
			return
	found("%s: she does not get away from (%.1f, %.1f, %.1f) (%.1f m, state %s, mode %s, control %s)" % [name, P.pos.x, P.pos.y, P.pos.z, best, P.state, g.mode, P.control])


func _goods() -> Dictionary:
	var q := {}
	for id in sv.state.quests:
		var row: Dictionary = sv.state.quests[id]
		q[id] = "%s %d" % [row.get("state"), int(row.get("step", 0))]
	return {"bag": sv.state.inventory.duplicate(), "quests": q, "abilities": sv.state.abilities.duplicate(), "upgrades": sv.state.upgrades.duplicate(),
		"flags": sv.state.flags.duplicate()}


func _odd() -> void:
	await rich()
	C.camps_enabled = false
	for row in states():
		if row[0] == "climb" or opts.has("state") and not row[0] in str(opts.state).split(","):
			continue                     # the wall she climbs stands in the tests' arena
		await row[1].call()
		var was := _goods()
		sv.disabled = false
		if not sv.write(true):
			found("%s: not written" % row[0])
		sv.disabled = true
		keys_up()
		for i in 6:
			if ui.is_open:
				await tap("Escape", 2, 14)
		if row.size() > 2:
			row[2].call()
		if ui.talking:
			ui.cancel_dialogue()
		await until(func(): return not ui.talking and not ui.is_open and not S.busy, 9.0)
		await _load(row[0])
		var now := _goods()
		for k in was:
			for i in was[k]:
				if str(was[k][i]) != str(now[k].get(i)) and i != "journey_sun_offset":
					found("%s: %s.%s was %s, is %s" % [row[0], k, i, was[k][i], now[k].get(i)])
			for i in now[k]:
				if not was[k].has(i):
					found("%s: %s.%s = %s is new" % [row[0], k, i, now[k][i]])
		await _alive(row[0])
		print("[saves] %s: state %s at (%.0f, %.1f, %.0f)" % [row[0], P.state, P.pos.x, P.pos.y, P.pos.z])


func _five() -> void:
	await rich()
	await stand()
	sv.disabled = false
	sv.write(true)
	var goods := _goods()
	var at: Vector3 = P.pos
	var first := {}
	for i in 5:
		await by_title(DIR)
		await wait(4.0)
		var n := {"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
			"objects": Performance.get_monitor(Performance.OBJECT_COUNT), "resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			"MB": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0}
		print("[saves] load %d: %s" % [i + 1, n])
		var kept := _kept()
		if i == 0:
			first = n
		elif i == 1:
			first["kept"] = kept
		elif i == 4:
			for k in kept:                 # (a cache is full after the second start)
				if kept[k] > int(first.kept.get(k, 0)) + 5:
					found("five loads: the cache %s grows, %d → %d" % [k, first.kept.get(k, 0), kept[k]])
			for k in n:
				if n[k] > first[k] * 1.05 + 60 if k != "MB" else n[k] > first[k] + 6.0:
					found("five loads: %s %d → %d" % [k, first[k], n[k]])
		if P.pos.distance_to(at) > 1.5:
			found("load %d: she stood at %s, is at %s" % [i + 1, at, P.pos])
		if i == 0:
			goods = _goods()               # the first load gives a finished journey its arts
		elif str(_goods()) != str(goods):
			found("load %d: goods %s → %s" % [i + 1, goods, _goods()])
		sv.disabled = false
		sv.write(true)
	await _alive("five")


## How many entries every table holds that outlives a journey (static var), by "<script>:<name>".
func _kept() -> Dictionary:
	if _tables.is_empty():
		var re := RegEx.create_from_string("(?m)^static var (\\w+)")
		var todo := ["res://core", "res://systems", "res://actors", "res://ui"]
		while not todo.is_empty():
			var dir: String = todo.pop_back()
			for d in DirAccess.get_directories_at(dir):
				todo.append(dir.path_join(d))
			for f in DirAccess.get_files_at(dir):
				if f.ends_with(".gd"):
					for m in re.search_all(FileAccess.get_file_as_string(dir.path_join(f))):
						_tables.append([dir.path_join(f), m.get_string(1)])
	var out := {}
	for t in _tables:
		if not ResourceLoader.has_cached(t[0]):
			continue
		var v = load(t[0]).get(t[1])
		if v is Dictionary or v is Array:
			out["%s:%s" % [t[0].trim_prefix("res://"), t[1]]] = v.size()
	return out


## What of the systems is still there after they have been thrown away by a start: parts that hold each other, by their scripts.
func _parts() -> void:
	await rich()
	await _race()
	await _byway()
	await stand()
	sv.disabled = false
	sv.write(true)
	var had: Array = _held()
	print("[saves] parts: %d" % had.size())
	await by_title(DIR)
	await wait(2.0)
	var left := {}
	for r in had:
		if r[0].get_ref() != null:
			left[r[1]] = int(left.get(r[1], 0)) + 1
	var rows: Array = left.keys()
	rows.sort_custom(func(x, y): return left[x] > left[y])
	for k in rows:
		print("[saves] outlives a start: %4d × %s" % [left[k], k])


func _holds(v) -> bool:
	return typeof(v) in [TYPE_ARRAY, TYPE_DICTIONARY] or typeof(v) == TYPE_OBJECT and is_instance_valid(v)


func _held() -> Array:
	var seen := {}
	var out := []
	var todo: Array = []
	todo.append_array(g.get_children())      # an array of its own: get_children() takes nothing but nodes
	while not todo.is_empty():
		var o = todo.pop_back()
		if o is Array:
			for v in o:
				if _holds(v):
					todo.append(v)
			continue
		if o is Dictionary:
			todo.append(o.keys())
			todo.append(o.values())
			continue
		if o is Resource or seen.has(o.get_instance_id()):
			continue
		seen[o.get_instance_id()] = true
		var scr = o.get_script()
		if o is RefCounted:
			out.append([weakref(o), "%s %s" % [o.get_class(), scr.resource_path if scr else ""]])
		if scr:
			for p in o.get_property_list():
				if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
					var v = o.get(p.name)
					if _holds(v):
						todo.append(v)
		if o is Node:
			todo.append_array(o.get_children())
	return out


## What a journey that begins has round it.
func _begins() -> Dictionary:
	var B = g.sys("byways")
	return {"state": JSON.stringify(sv.state.duplicate(true)), "flooded": W.flooded, "foes": C.enemies.size(), "runs": B.runs.keys(), "race": g.sys("trials").rings.running(),
		"trial": C.trials.active, "hp": P.hp, "max_hp": P.max_hp, "mana": P.max_mana, "spell": ui.model.selected_id(), "outfit": P.outfit, "where": P.pos.snapped(Vector3.ONE * 0.5),
		"broom": P.can_broom() if P.has_method("can_broom") else null, "crossing": g.sys("winds").sky.kind, "season": S.layer.kit.time.season, "tracker": ui.model.tracker() if ui.model.has_method("tracker") else null,
		"gauge": sv.state.get("gauge"), "hour": snappedf(g.sys("sky").hour(), 0.1)}


func _anew() -> void:
	await sv.flow.start_journey("new")
	await frames(150)   # the slow clocks (stamps, regions) have all ticked
	var first := _begins()
	await rich()
	await _race()
	await _byway()
	P.take_damage(20.0)
	await sv.flow.start_journey("new")
	await frames(150)
	var again := _begins()
	for k in first:
		if str(first[k]) != str(again[k]):
			if k == "state":
				var a: Dictionary = JSON.parse_string(first[k])
				var b: Dictionary = JSON.parse_string(again[k])
				for f in b:
					if JSON.stringify(_happened(a.get(f))) != JSON.stringify(_happened(b[f])) and f != "playTime":
						found("new after finished: state.%s %s → %s" % [f, JSON.stringify(a.get(f)).left(160), JSON.stringify(b[f]).left(160)])
			else:
				found("new after finished: %s %s → %s" % [k, first[k], again[k]])
	await _alive("anew")


## Only what has happened: rows are made when she first comes near, and a clock runs on.
func _happened(v):
	if not v is Dictionary:
		return v
	var out := {}
	for k in v:
		var w = _happened(v[k])
		if w and k != "clock":
			out[k] = w
	return out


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
