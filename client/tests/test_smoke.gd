extends RefCounted
## Build and launch checks that run with the other headless tests (docs/systems/ci.md):
## - the launch smoke's state comparison (core/smoke.gd) tells a loaded journey from a fresh one;
## - the export presets ship what the game reads at run time and carry no credentials;
## - the pins CI reads are well formed and this engine is the pinned one;
## - key resources an exported build needs are present and load (world index and chunk files, data, text, fonts,
##   every system script, the main scene).

const Smoke = preload("res://core/smoke.gd")


func run(t) -> void:
	_compare(t)
	_presets(t)
	_pins(t)
	_resources(t)


func _compare(t) -> void:
	var st := {"quests": {"apprentice": {"state": "active", "step": 0, "vars": {}}}, "flags": {"majo_seen_book": true},
		"playTime": 12.5, "player": {"x": 2220.0, "z": 50.0, "yaw": 1.234}}
	var saved := Smoke.snapshot(st)
	t.eq(Smoke.compare(saved, saved.duplicate(true)), [], "smoke: an identical journey matches its save")
	var same_live := saved.duplicate(true)
	same_live["live_pos"] = [2220.2, 50.1]
	same_live["live_yaw"] = 1.2345
	t.eq(Smoke.compare(saved, same_live), [], "smoke: she stands where the save says (within 0.5 m)")
	var later := saved.duplicate(true)
	later["playTime"] = 14.0
	t.eq(Smoke.compare(saved, later), [], "smoke: the play clock may run on after the load")
	# a fresh journey (what a failed load falls back to) must not pass for the saved one
	var fresh := Smoke.snapshot({"quests": {"apprentice": {"state": "active", "step": 0, "vars": {}}}, "flags": {},
		"playTime": 0.0, "player": {"x": 2220.0, "z": 50.0, "yaw": 0.0}})
	var problems: Array = Smoke.compare(saved, fresh)
	t.ok(problems.size() >= 3, "smoke: a fresh journey differs from the save in flags, heading and play time (%s)" % [problems])
	var moved := saved.duplicate(true)
	moved["live_pos"] = [2230.0, 50.0]
	t.eq(Smoke.compare(saved, moved).size(), 1, "smoke: a heroine 10 m away from her saved place is caught")
	var stepped := Smoke.snapshot(st)
	stepped.quests = {"apprentice": {"state": "active", "step": 1, "vars": {}}}
	t.eq(Smoke.compare(saved, stepped).size(), 1, "smoke: a different quest step is caught")
	var ints := Smoke.snapshot({"quests": {"apprentice": {"state": "active", "step": 0.0, "vars": {}}}, "flags": {"majo_seen_book": true},
		"playTime": 12.5, "player": {"x": 2220, "z": 50, "yaw": 1.234}})
	t.eq(Smoke.compare(saved, ints), [], "smoke: numbers read back from JSON (floats) compare equal to live ints")
	var env := Smoke.env()
	t.ok(str(env.get("renderer", "")).begins_with("dummy"), "smoke: a headless run reports the dummy renderer (%s)" % env.get("renderer"))
	t.eq(env.get("game_version"), G.version, "smoke: the report carries the game version")


## The cast and the big sculpts of the engine this game grew out of stay out of the download (a hundred megabytes). No
## script and no data of the running game may name one of them.
func _left_out(t, exclude: String) -> void:
	var names: Array[String] = []
	for p in exclude.split(","):
		p = p.strip_edges()
		if p.begins_with("assets/web/models/"):
			for f in DirAccess.get_files_at("res://" + p.get_base_dir()):
				if f.get_extension() == "glb" and f.match(p.get_file()):
					names.append(f.get_basename())
	t.ok(names.size() > 30 and names.has("char_akari") and not names.has("char_villager_a"), "left out: %d models" % names.size())
	var used := []
	var dirs := ["res://systems", "res://actors", "res://core", "res://ui", "res://render", "res://data", "res://scenes"]
	while not dirs.is_empty():
		var d: String = dirs.pop_back()
		for s in DirAccess.get_directories_at(d):
			dirs.append(d.path_join(s))
		for f in DirAccess.get_files_at(d):
			if f.get_extension() in ["gd", "json", "tscn", "tres"] and not f.begins_with("look_test"):
				var text := FileAccess.get_file_as_string(d.path_join(f))
				for n in names:
					if text.contains("\"" + n + "\"") or text.contains("/" + n + ".glb"):
						used.append(n + " in " + f)
	t.eq(used, [], "left out: nothing in the running game asks for one of them")


func _presets(t) -> void:
	var cf := ConfigFile.new()
	if not t.ok(cf.load("res://export_presets.cfg") == OK, "export_presets.cfg loads"):
		return
	var by_name := {}
	for s in cf.get_sections():
		if s.begins_with("preset.") and not s.ends_with(".options"):
			by_name[str(cf.get_value(s, "name", ""))] = s
	t.ok(by_name.has("macOS") and by_name.has("Windows Desktop"), "presets: macOS and Windows Desktop (%s)" % [by_name.keys()])
	for n in by_name:
		var s: String = by_name[n]
		var inc := str(cf.get_value(s, "include_filter", ""))
		var exc := str(cf.get_value(s, "exclude_filter", ""))
		t.ok(inc.contains("*.json") and inc.contains("*.bin"), "presets %s: the JSON and binary files read at run time ship" % n)
		t.ok(exc.contains("tests/*") and exc.contains("tools/*"), "presets %s: tests and tools stay out" % n)
		t.ok(str(cf.get_value(s, "export_path", "")).begins_with("builds/"), "presets %s: exports go to builds/ (gitignored)" % n)
		t.eq(exc, str(cf.get_value(by_name["macOS"], "exclude_filter", "")), "presets %s: the same files stay out everywhere (one world, one pack)" % n)
		t.ok(not bool(cf.get_value(s, "encrypt_pck", false)), "presets %s: no pack encryption (no key needed)" % n)
		# credentials never live in the committed file (Godot keeps them in .godot/export_credentials.cfg)
		for k in cf.get_section_keys(s + ".options"):
			var low := k.to_lower()
			if low.contains("password") or low.contains("certificate_file") or low.contains("api_key") or low.contains("apple_id") \
					or low.ends_with("identity") or low.contains("team_id") or low.contains("provisioning"):
				t.eq(str(cf.get_value(s + ".options", k, "")), "", "presets %s: %s is empty" % [n, k])
	_left_out(t, str(cf.get_value(by_name["macOS"], "exclude_filter", "")))
	if by_name.has("macOS"):
		var o: String = by_name["macOS"] + ".options"
		t.eq(cf.get_value(o, "codesign/codesign", -1), 1, "presets macOS: built-in ad-hoc signing")
		t.eq(cf.get_value(o, "notarization/notarization", -1), 0, "presets macOS: no notarization (no Apple account)")
		t.eq(cf.get_value(o, "binary_format/architecture", ""), "universal", "presets macOS: universal (arm64 + x86_64)")
	if by_name.has("Windows Desktop"):
		var o: String = by_name["Windows Desktop"] + ".options"
		t.eq(cf.get_value(o, "binary_format/architecture", ""), "x86_64", "presets Windows: x86_64")
		t.eq(cf.get_value(o, "codesign/enable", true), false, "presets Windows: no code signing (no certificate)")
		t.eq(cf.get_value(o, "texture_format/s3tc_bptc", false), true, "presets Windows: desktop texture formats")
	# the run-time file kinds under assets/world that are not imported resources must be in the include filter
	var kinds := {}
	_kinds("res://assets/world", kinds)
	for k in ["import", "glb", "png", "jpg", "webp"]:
		kinds.erase(k)
	t.ok(kinds.keys().all(func(k): return k in ["json", "bin"]), "presets: every raw file kind under assets/world ships (%s)" % [kinds.keys()])


func _kinds(path: String, out: Dictionary) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for f in d.get_files():
		out[f.get_extension().to_lower()] = true
	for sub in d.get_directories():
		_kinds(path.path_join(sub), out)


func _pins(t) -> void:
	var web := FileAccess.get_file_as_string("res://tools/ci/web.lock")
	var m := RegEx.create_from_string("(?m)^sha=([0-9a-f]{40})$").search(web)
	t.ok(m != null, "pins: tools/ci/web.lock names a full web commit")
	var gl := FileAccess.get_file_as_string("res://tools/ci/godot.lock")
	var vm := RegEx.create_from_string("(?m)^version=(\\S+)$").search(gl)
	var v := Engine.get_version_info()
	var have := "%d.%d.%d" % [v.major, v.minor, v.patch]
	t.ok(vm != null and vm.get_string(1) == have, "pins: the tests run on the pinned Godot (%s, lock %s)" % [have, vm.get_string(1) if vm else "?"])
	for k in ["linux_editor_sha512", "templates_sha512"]:
		var km := RegEx.create_from_string("(?m)^%s=([0-9a-f]{128})$" % k).search(gl)
		t.ok(km != null, "pins: godot.lock carries %s" % k)


func _resources(t) -> void:
	t.ok(ResourceLoader.exists(str(ProjectSettings.get_setting("application/run/main_scene"))), "resources: the main scene")
	var manifest = JSON.parse_string(FileAccess.get_file_as_string("res://systems.json"))
	var missing := []
	for row in manifest if manifest is Array else []:
		if not ResourceLoader.exists(str(row.get("script", ""))):
			missing.append(row.get("name"))
	t.ok(manifest is Array and manifest.size() > 20 and missing.is_empty(), "resources: every system script (%s missing)" % [missing])
	# the baked world: indexes parse and every chunk / instance / collider file they list is there
	for idx in ["world.json", "chunks.json", "instances.json", "colliders.json", "anchors.json", "water.json", "materials.json", "parts.json", "protos.json"]:
		var p: String = "res://assets/world/" + idx
		t.ok(FileAccess.file_exists(p) and JSON.parse_string(FileAccess.get_file_as_string(p)) != null, "resources: world %s" % idx)
	var lost := []
	var n := 0
	for pair in [["chunks.json", ""], ["instances.json", "instances/"], ["colliders.json", "colliders/"]]:
		var v = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/" + pair[0]))
		for row in v.get("chunks", []) if v is Dictionary else []:
			if not (row is Dictionary) or not row.has("file"):
				continue
			n += 1
			var f: String = "res://assets/world/" + pair[1] + str(row.file)
			if not (ResourceLoader.exists(f) or FileAccess.file_exists(f)):
				lost.append(f)
	t.ok(n > 100 and lost.is_empty(), "resources: %d world chunk files listed, all present (%s)" % [n, lost.slice(0, 5)])
	var terrain = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/world.json"))
	var hf := "res://assets/world/" + str(terrain.get("terrain", {}).get("file", "terrain/height_f32.bin")) if terrain is Dictionary else ""
	t.ok(FileAccess.file_exists(hf) and FileAccess.get_file_as_bytes(hf).size() > 1024, "resources: the terrain height field (%s)" % hf)
	# data and text
	var index = JSON.parse_string(FileAccess.get_file_as_string("res://data/gen/index.json"))
	t.ok(index is Dictionary and not index.is_empty(), "resources: data/gen/index.json")
	t.ok(G.has_text("ui.title.new") and G.has_text("ui.title.continue"), "resources: the zh-CN text (title keys)")
	t.ok(G.data("quests") != null, "resources: the quest definitions")
	# fonts and a heroine model load as resources
	var fonts := 0
	var d := DirAccess.open("res://assets/web/fonts/zh-CN")
	for f in d.get_files() if d else PackedStringArray():
		if f.ends_with(".ttf") or f.ends_with(".woff2"):
			fonts += 1 if load("res://assets/web/fonts/zh-CN/" + f) is FontFile else 0
	t.ok(fonts >= 4, "resources: the zh-CN fonts load (%d)" % fonts)
	var hero := "res://assets/web/models/journey/elaina.glb"   # the travelling outfit (systems/player/wardrobe.gd)
	t.ok(ResourceLoader.exists(hero) and load(hero) is PackedScene, "resources: the heroine's model loads (%s)" % hero)
