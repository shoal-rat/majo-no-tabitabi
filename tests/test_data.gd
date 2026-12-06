extends RefCounted
## The converted web data (tools/convert-data.mjs → data/gen/): every table loads through G.data with the converter's
## counts (data/gen/index.json), known values survived the trip, and known strings resolve through G.t / G.raw.


func run(t) -> void:
	var g = t.root.get_node_or_null("G")
	if g == null or not g.booted_ok:
		await t.boot()
		g = t.root.get_node("G")
	var index: Dictionary = g.data("index", {})
	t.ok(not index.is_empty(), "data/gen/index.json present (run: node tools/convert-data.mjs)")
	if index.is_empty():
		return
	_tables(t, g, index)
	_values(t, g)
	_text(t, g, index)


## Every table the converter listed loads, and each top-level key holds as many entries as the summary says.
func _tables(t, g, index: Dictionary) -> void:
	var tables: Dictionary = index.get("tables", {})
	t.eq(tables.size(), int(index["counts"]["tables"]), "index lists every table")
	t.eq(index["counts"]["failed"], 0.0, "no web module failed to convert")
	var keys_total := 0
	for name: String in tables:
		var d = g.data(name)
		if not (d is Dictionary):
			t.fail("G.data(%s) is a Dictionary" % name)
			continue
		var bad: Array[String] = []
		var want: Dictionary = tables[name]["keys"]
		for k: String in want:
			keys_total += 1
			if not d.has(k):
				bad.append(k + " missing")
				continue
			# quests: the summary counts each episode's steps
			var got := _count(d[k]["steps"]) if name == "quests" else _count(d[k])
			if got != int(want[k]):
				bad.append("%s %d≠%d" % [k, got, int(want[k])])
		t.ok(bad.is_empty(), "table %s matches the summary %s" % [name, str(bad)])
	t.ok(keys_total > 700, "summary covers >700 top-level keys (%d at web 2.0.1)" % keys_total)


static func _count(v) -> int:
	if v is Array:
		return v.size()
	if v is Dictionary:
		return v.size()
	return 1


## A few facts of web 2.0.1 that the client must see unchanged.
func _values(t, g) -> void:
	var q: Dictionary = g.data("quests", {})
	t.eq(q.get("apprentice", {}).get("steps", []).size(), 11, "episode 1 has 11 steps")
	# web 079f11a retold episode two in 30 steps and added episode three (round 4; was 14 steps, no flowers)
	t.eq(q.get("mages", {}).get("steps", []).size(), 30, "episode 2 has 30 steps")
	t.eq(q["mages"]["steps"][0]["id"], "lake", "episode 2 starts at the lake")
	t.eq(q.get("flowers", {}).get("steps", []).size(), 15, "episode 3 has 15 steps")
	t.eq(q["flowers"]["steps"][0]["id"] if q.has("flowers") else "", "woods", "episode 3 starts at the edge of the woods")
	t.ok(str(q["apprentice"]["steps"][5].get("check", {}).get("$fn", "")).contains("evaded"), "step logic kept as JS source")
	var w: Dictionary = g.data("wilds", {})
	t.eq(w["PUZZLES"].size(), 17, "17 landmark puzzles")
	t.eq(w["STARS"].size() + w["PEAK_STARS"].size(), 48, "48 stray stars")
	t.eq(w["PAGE_SITES"].size(), 6, "6 page trials")
	t.eq(w["RINGS"].size(), 3, "3 ring courses")
	t.eq(g.data("errands")["ERRANDS"].size(), 5, "5 errands")
	t.eq(g.data("outfits")["OUTFITS"].size(), 4, "4 outfits")
	t.eq(g.data("elements.catalog")["COMBOS"].size(), 29, "29 element combos")
	t.eq(g.data("spells.book")["BOOK"]["fire"]["small"]["cost"], 12.0, "fire small form costs 12 mana")
	var home: Dictionary = g.data("journey-map")["JOURNEY_ANCHORS"]["home"]
	t.ok(home.has("x") and home.has("z"), "story anchor 'home' has a position")
	var spar: Dictionary = g.data("story.fran-spar")["MODES"]["story"]
	t.ok(float(spar["phaseAt"][0]) > 1e300, "Infinity survives as 1e308")
	t.eq(g.data("core.save")["defaultSettings"]["look"], "soft", "the soft look is the default")


## Text: flat keys, placeholders, arrays and groups, the client file merged over the web text.
func _text(t, g, index: Dictionary) -> void:
	var gen: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/gen/locales/zh_CN.json"))
	t.eq(gen.size(), int(index["locales"]["zh_CN"]["keys"]), "zh_CN key count matches the summary")
	t.eq(g.t("ui.title.new"), "踏上旅途", "ui.title.new")
	t.eq(g.t("core.element.fire"), "火", "core.element.fire")
	t.eq(g.t("ui.title.saveInfo", {"place": "甲", "time": "乙"}), "甲　乙", "placeholders filled")
	var book = g.raw("story.dlg.main.book")
	t.ok(book is Array and book.size() == 3 and book[0]["who"] == "narrator", "dialogue script is an array of lines")
	var fonts = g.raw("core.meta.fonts")
	t.ok(fonts is Array and fonts.size() == 4, "core.meta.fonts lists 4 faces")
	t.eq(g.raw("core.meta.lettering"), {}, "an empty group stays {}")
	var credits = g.raw("ui.credits")
	t.ok(credits is Dictionary and credits.get("contributorLines", []).has("jhyz"), "G.raw of a group rebuilds it (ui.credits)")
	t.ok(str(credits.get("aiLines", [])).contains("Claude Opus 5.5"), "credits keep the AI lines")
	t.eq(g.t("client.title.edition"), "客户端版", "data/locales_client.json merged over the web text")
