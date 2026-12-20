extends RefCounted
## Everything the story's data names resolves (chapters one to three, the web's and the client layer's):
## portraits and speaker names of every dialogue line, the cast's models, the dialogue's `do` hooks and gestures, the
## place of every step, the client places and weather cues, the story's sound ids and the layer's scene scripts.

const Layer = preload("res://systems/story/layer.gd")
const Dialogue = preload("res://systems/story/dialogue.gd")
const Companions = preload("res://systems/story/kit/companions.gd")
const QUESTS := ["apprentice", "mages", "flowers"]
## the story code that names sounds (sfx("id") / music("id"))
const SOURCES := ["res://systems/story/", "res://systems/cast/", "res://systems/quests/", "res://ui/screens/newspaper.gd"]

var t
var g


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	var S = g.sys("story")
	var Q = g.sys("quests")
	if S == null or Q == null:
		t.fail("story systems missing")
		return
	Layer.force["story_sample"] = true
	Q.rebuild()
	if S.get("layer") and S.layer.has_method("module"):
		S.layer.module("")   # build the chapter modules: each registers its own `do` / `if` hooks (e3:…)
	_dialogue(S)
	_cast()
	_places(S, Q)
	_sounds()
	Layer.force.erase("story_sample")
	Q.rebuild()


## Every story.dlg.* script: speakers with a portrait and a name, hooks that exist, gestures the actors can play.
func _dialogue(S) -> void:
	var ui = g.sys("ui")
	var C = g.sys("cast")
	var P = g.sys("player")
	var scripts := 0
	var no_portrait := {}
	var no_name := {}
	var no_hook := {}
	var no_act := {}
	for k in _locale_keys():
		if not k.begins_with("story.dlg."):
			continue
		var lines = g.raw(k)
		if not (lines is Array):
			continue
		scripts += 1
		for ln in lines:
			if not (ln is Dictionary):
				continue
			var who := str(ln.get("who", ""))
			if who != "" and who != "narrator":
				if ui.portrait_of(who) == "":
					no_portrait[who] = k
				var other = C.name_of(who) if C else null
				if other == null and g.t("story.name." + who) == "story.name." + who:
					no_name[who] = k
			var dos: Array = []
			for d in [ln.get("do")] + (ln.get("choices", []) as Array).map(func(c): return c.get("do") if c is Dictionary else null):
				if d is String:
					dos.append(d)
				elif d is Array:
					dos.append_array(d)
			for d in dos:
				var id := str(d).split(":")[0]
				if not S.dialogue.hooks.has(id):
					no_hook[id] = k
			var act = ln.get("act")
			if act != null and not Dialogue.ACT_EXPR.has(str(act)) and not (P and P.actor and P.actor.has(str(act))):
				no_act[str(act)] = k
	t.ok(scripts >= 60, "story dialogue scripts found (%d)" % scripts)
	t.ok(no_portrait.is_empty(), "every speaker has a portrait %s" % [no_portrait])
	t.ok(no_name.is_empty(), "every speaker has a name %s" % [no_name])
	t.ok(no_hook.is_empty(), "every `do` of the dialogue is a registered hook %s" % [no_hook])
	t.ok(no_act.is_empty(), "every gesture is a clip or an expression %s" % [no_act])


func _locale_keys() -> Array:
	var out: Array = []
	var loc = g.get("locale") if "locale" in g else null
	if loc is Dictionary:
		return loc.keys()
	for path in ["res://data/gen/locales/zh_CN.json", "res://data/locales_client.json"]:
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			for k in d:
				if not out.has(k):
					out.append(k)
	return out


## The cast's models (web journey-cast + data/story/cast.json) are on disk.
func _cast() -> void:
	var C = g.sys("cast")
	if C == null:
		t.fail("cast missing")
		return
	var missing := []
	for id in C.by_id:
		var n = C.by_id[id]
		if not ResourceLoader.exists(n.path):
			missing.append("%s → %s" % [id, n.path])
	t.ok(C.by_id.size() >= 20, "the cast roster is filled (%d)" % C.by_id.size())
	t.ok(missing.is_empty(), "every cast model exists %s" % [missing])
	var speakers := {}
	for k in _locale_keys():
		if k.begins_with("story.dlg."):
			var lines = g.raw(k)
			if lines is Array:
				for ln in lines:
					if ln is Dictionary:
						speakers[str(ln.get("who", ""))] = true
	var off_cast := []
	for who in speakers:
		if who in ["", "narrator", "elaina", "exam"]:
			continue
		if not C.by_id.has(who):
			off_cast.append(who)
	t.ok(off_cast.is_empty(), "every speaker is in the cast %s" % [off_cast])


## Every step of the three chapters has a place; npc steps name a cast member; the layer's places and cues resolve;
## scene scripts named by layer steps exist.
func _places(S, Q) -> void:
	var C = g.sys("cast")
	var bad := []
	var no_npc := []
	var no_scene := []
	var no_text := []
	for q in QUESTS:
		for st in Q.defs[q].steps:
			var p: Vector3 = S.target(st)
			if not (is_finite(p.x) and is_finite(p.z)):
				bad.append("%s.%s" % [q, st.id])
			for npc in Companions.npcs(st):   # a K4 step may name several (a race's leaders)
				if C and not C.by_id.has(npc):
					no_npc.append("%s.%s:%s" % [q, st.id, npc])
			var sc := str(st.get("scene", ""))
			if sc != "":
				var path := sc if sc.begins_with("res://") else Layer.CLIENT_DIR + sc + ".gd"
				if not ResourceLoader.exists(path):
					no_scene.append(path)
			var key := "story.quests.%s.steps.%s" % [q, st.id]
			if g.t(key) == key:
				no_text.append(key)
	t.ok(bad.is_empty(), "every step has a place %s" % [bad])
	t.ok(no_npc.is_empty(), "every step's npc is in the cast %s" % [no_npc])
	t.ok(no_scene.is_empty(), "every scene script exists %s" % [no_scene])
	t.ok(no_text.is_empty(), "every step has objective text %s" % [no_text])
	var places = g.data("story/places")
	for id in (places if places is Dictionary else {}):
		if id == "note":
			continue
		var a: Vector3 = S.anchor(id)
		t.ok(is_finite(a.x) and is_finite(a.y) and is_finite(a.z), "client place %s resolves (%s)" % [id, a])
	var cues = g.data("story/cues")
	var cue_bad := []
	for id in (cues if cues is Dictionary else {}):
		if id == "note":
			continue
		var c: Array = S.layer.weather_cue(id)
		if c.size() != 4 or not (is_finite(float(c[1])) and is_finite(float(c[2]))):
			cue_bad.append(id)
	t.ok(cue_bad.is_empty(), "every story weather cue resolves %s" % [cue_bad])
	var jm = g.data("journey-map")
	for k in ["CROWN", "FLOWER_SEA"]:
		t.ok(jm is Dictionary and jm.get(k) is Dictionary and jm[k].has("x") and jm[k].has("z"), "the map knows %s" % k)
	# the journey's places on the map (the deep wood, the flower sea, the crown town …) have their names
	var unnamed := []
	var poi = jm.get("JOURNEY_POI", {}) if jm is Dictionary else {}
	for id in poi:
		if g.t("world.place." + str(id)) == "world.place." + str(id) or not (poi[id].has("x") and poi[id].has("z")):
			unnamed.append(id)
	t.ok(poi.size() >= 18 and unnamed.is_empty(), "every journey place has a name and a spot (%d) %s" % [poi.size(), unnamed])


## Sound ids named in the story's code are in the sound bank.
func _sounds() -> void:
	var A = g.sys("audio")
	if A == null:
		t.fail("audio missing")
		return
	var re := RegEx.new()
	re.compile("(?:sfx|_sfx)\\(\"([a-z0-9_]+)\"")
	var unknown := {}
	var seen := 0
	for f in _gd_files():
		var src := FileAccess.get_file_as_string(f)
		for m in re.search_all(src):
			seen += 1
			var id := m.get_string(1)
			if not A.has(id):
				unknown[id] = f
	# The winter lesson uses the whole element palette, including wrong attempts.
	for element in preload("res://systems/spells/book.gd").ELEMENT_ORDER:
		var id := "cast_" + str(element)
		if not A.has(id):
			unknown[id] = "winter_lesson"
	t.ok(seen > 0, "story code names sounds (%d)" % seen)
	t.ok(unknown.is_empty(), "every story sound is in the bank %s" % [unknown])


func _gd_files() -> Array:
	var out: Array = []
	for root in SOURCES:
		if root.ends_with(".gd"):
			if FileAccess.file_exists(root):
				out.append(root)
			continue
		var stack := [root]
		while not stack.is_empty():
			var dir: String = stack.pop_back()
			var da := DirAccess.open(dir)
			if da == null:
				continue
			for f in da.get_files():
				if f.ends_with(".gd"):
					out.append(dir.path_join(f))
			for d in da.get_directories():
				stack.append(dir.path_join(d))
	return out
