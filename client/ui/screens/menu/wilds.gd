extends RefCounted
## 旅途见闻 — the fourth journal page (web `src/ui/wilds-page.js`): the stray stars and the careless witch's note,
## one entry per wild region (places found, stars, chests), the ring courses and the roadside errands.
## Source: `G.sys("wilds").journal()` (+ `G.sys("errands").journal()`) in the web shapes, else ui.model.sample["wilds"]
## ({stars, regions, rings, found, foundOf, errands}). No source → the page is empty.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const K = preload("res://ui/screens/menu/kit.gd")


## What stands for a region in the corner of its page (assets/ui/).
const SIGHTS := {"heart": "mark_grove", "moor": "mark_flower", "vale": "mark_mill", "coast": "sea_light", "crags": "mark_spire", "west": "mark_ring"}


static func tt(k: String, a := {}) -> String:
	return G.t("gameplay.wilds." + k, a)


static func te(k: String, a := {}) -> String:
	return G.t("gameplay.errands." + k, a)


static func _data(ui) -> Dictionary:
	var w = G.sys("wilds")
	if w and w.has_method("journal"):
		var d = w.journal()
		if d is Dictionary:
			var e = G.sys("errands")
			if e and e.has_method("journal") and not d.has("errands"):
				d = d.duplicate()
				d["errands"] = e.journal()
			return d
	if ui and ui.model.sample.has("wilds") and ui.model.sample.wilds is Dictionary:
		return ui.model.sample.wilds
	return {}


## [{type: stars | region | rings | errands, …}]
static func entries(ui) -> Array:
	var d := _data(ui)
	if d.is_empty():
		return []
	var out := []
	var st: Dictionary = d.get("stars", {}).duplicate()
	st["type"] = "stars"
	out.append(st)
	for r in d.get("regions", []):
		var x: Dictionary = r.duplicate()
		x["type"] = "region"
		out.append(x)
	out.append({"type": "rings", "list": d.get("rings", [])})
	var er = d.get("errands")
	if er is Dictionary:
		var x: Dictionary = er.duplicate()
		x["type"] = "errands"
		out.append(x)
	return out


static func count(ui) -> Dictionary:
	var d := _data(ui)
	return {"n": int(d.get("found", 0)), "of": int(d.get("foundOf", 0))}


static func row(r, q: Dictionary) -> void:
	match q.type:
		"stars":
			K.row_icon(r, "star", 15.0, T.EL_WASH.water)
			K.row_title(r, tt("page.stars"))
			K.row_chip(r, tt("page.starsCount", {"n": q.get("n", 0), "of": q.get("of", 0)}))
		"errands":
			K.row_icon(r, "side", 15.0, T.WINE2)
			K.row_title(r, te("page.tab"))
			K.row_chip(r, te("page.count", {"n": q.get("done", 0), "of": q.get("of", 0)}), bool(q.get("active", 0)))
		"rings":
			K.row_icon(r, "flag", 15.0, T.EL_WASH.earth)
			K.row_title(r, tt("page.rings"))
			var done := 0
			for x in q.list:
				if x.get("best") != null:
					done += 1
			K.row_chip(r, "%d/%d" % [done, q.list.size()])
		_:
			K.row_icon(r, "pin", 15.0, T.EL_WASH.wind if int(q.get("found", 0)) > 0 else T.INK3)
			K.row_title(r, str(q.get("name", "")))
			K.row_chip(r, "%d/%d" % [int(q.get("found", 0)), int(q.get("of", 0))], int(q.get("found", 0)) > 0)


static func _line(v: Control, text: String, dim := false) -> void:
	K.gap(v, 8)
	K.para(v, text, "body", 15.0, T.INK2 if dim else T.INK, 400, 0.04, 1.75)


static func detail(flow: Control, q: Dictionary) -> void:
	var v := K.det_flow(flow)
	match q.type:
		"stars":
			K.ghost(flow, "star", true, T.EL_WASH.water)
			K.kick(v, [tt("page.stars")])
			K.big(v, tt("page.starsCount", {"n": q.get("n", 0), "of": q.get("of", 0)}))
			K.txt(v, tt("page.starsSub", {"step": q.get("step", 0)}))
			var n := int(q.get("n", 0))
			var of := int(q.get("of", 0))
			_line(v, tt("page.starsAll") if n >= of else tt("page.starsNext", {"next": mini(of, int(q.get("next", 0)))}), true)
			K.ink_rule(v)
			K.obh(v, tt("page.noteHead"))
			var lines: Array = q.get("lines", [])
			if lines.is_empty():
				_line(v, tt("page.noteNone"), true)
			for l in lines:
				_line(v, str(l))
		"errands":
			K.writing(flow)
			K.kick(v, [te("page.tab")])
			K.big(v, te("page.tab"))
			K.txt(v, te("page.sub"))
			_line(v, te("page.here", {"n": q.get("done", 0), "m": q.get("active", 0)}), true)
			for r in q.get("list", []):
				K.gap(v, 12)
				var known := bool(r.get("known", false))
				U.label(v, str(r.get("title", "")), "display", 16.0, T.INK if known else K.PENCIL, 600, 0.06, false, 1.4)
				if not known:
					continue
				var stk := "done" if r.get("state") == "done" else ("active" if r.get("state") == "active" else "open")
				U.label(v, te("page." + stk) + " · " + te("page.where", {"place": r.get("place", "")}), "body", 13.0, T.INK2, 400, 0.0, false, 1.6)
				K.para(v, str(r.get("objective", r.get("desc", ""))), "body", 14.0, T.INK, 400, 0.0, 1.6)
			K.ink_rule(v)
			K.obh(v, te("page.keepHead"))
			var keeps: Array = q.get("keeps", [])
			if keeps.is_empty():
				_line(v, te("page.keepNone"), true)
			for x in keeps:
				_line(v, str(x.get("name", "")))
				_line(v, str(x.get("text", "")), true)
		"rings":
			K.vignette(flow, "sea_wind", 190.0)
			K.kick(v, [tt("page.rings")])
			K.big(v, tt("page.rings"))
			K.txt(v, tt("page.ringsSub"))
			for r in q.list:
				K.gap(v, 12)
				U.label(v, str(r.get("name", "")), "display", 16.0, T.INK, 600, 0.06, false, 1.4)
				U.label(v, tt("page.ringFrom", {"from": r.get("from", ""), "len": r.get("len", 0)}), "body", 13.0, T.INK2, 400, 0.0, false, 1.5)
				var best = r.get("best")
				U.label(v, str(r.word) if r.has("word") else tt("page.ringBest", {"t": "%.1f" % float(best), "medal": tt("medal." + str(r.get("medal", "none") if r.get("medal") else "none"))})
					if best != null else tt("page.ringNone"), "body", 13.0, T.INK2, 400, 0.0, false, 1.5)
				var m: Array = r.get("medals", [0, 0, 0])
				if m.size() == 3:
					U.label(v, tt("page.ringMedals", {"g": m[0], "s": m[1], "b": m[2]}), "body", 13.0, T.INK2, 400, 0.0, false, 1.5)
		_:
			K.vignette(flow, SIGHTS.get(q.get("id", ""), "mark_hill"), 150.0)
			K.kick(v, [tt("page.tab")])
			K.big(v, str(q.get("name", "")))
			K.txt(v, str(q.get("desc", "")))
			# .stat: 600 15u/1.4 display ink .06em, gap 6u 14u, margin-top 10u
			K.gap(v, 10)
			var s := HFlowContainer.new()
			s.mouse_filter = Control.MOUSE_FILTER_IGNORE
			s.add_theme_constant_override("h_separation", 14)
			s.add_theme_constant_override("v_separation", 6)
			v.add_child(s)
			var stat := func(text): U.label(s, text, "display", 15.0, T.INK, 600, 0.06, false, 1.4)
			stat.call(tt("page.found", {"n": q.get("found", 0), "of": q.get("of", 0)}))
			stat.call(tt("page.starsIn", {"n": q.get("stars", 0), "of": q.get("starsOf", 0)}))
			if int(q.get("chestsOf", 0)) > 0:
				stat.call(tt("page.chests", {"n": q.get("chests", 0), "of": q.get("chestsOf", 0)}))
			K.ink_rule(v)
			K.obh(v, tt("page.places"))
			var places: Array = q.get("places", [])
			if places.is_empty():
				_line(v, tt("page.placesNone"), true)
				return
			K.gap(v, 8 - 8)
			var p := HFlowContainer.new()
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p.add_theme_constant_override("h_separation", 12)
			p.add_theme_constant_override("v_separation", 4)
			v.add_child(p)
			for x in places:
				var large: bool = x.get("scale", "") == "large"
				U.label(p, str(x.get("name", "")), "display" if large else "body", 14.0, T.INK, 600 if large else 400, 0.0, false, 1.6)


## A believable sample in the shape of the wilds system's journal() (gallery): text from the locale, numbers made up.
static func sample() -> Dictionary:
	var lms: Array = G.data("landmarks", {}).get("LANDMARKS", [])
	var names := []
	for l in lms:
		var id := str(l.get("id", ""))
		if G.has_text("gameplay.wilds.lm." + id):
			names.append({"id": id, "name": G.t("gameplay.wilds.lm." + id), "scale": str(l.get("scale", ""))})
	var regions := []
	var ids := ["heart", "moor", "vale", "coast", "crags", "west"]
	var found := [4, 3, 2, 0, 1, 0]
	var k := 0
	for i in ids.size():
		var places := []
		for j in found[i]:
			if k < names.size():
				places.append(names[k])
				k += 1
		regions.append({"id": ids[i], "name": tt("region." + ids[i]), "desc": tt("regionDesc." + ids[i]), "found": places.size(),
			"of": 6, "stars": [3, 2, 1, 0, 1, 0][i], "starsOf": 4, "chests": [1, 0, 0, 0, 0, 0][i], "chestsOf": [2, 1, 1, 1, 0, 1][i], "places": places})
	var lines := []
	for i in [1, 2]:
		if G.has_text("gameplay.wilds.note.%d" % i):
			lines.append(tt("note.%d" % i))
	var rings := []
	for id in ["rc_heart", "rc_vale", "rc_coast"]:
		if G.has_text("gameplay.wilds.ring." + id):
			rings.append({"id": id, "name": tt("ring." + id), "from": tt("region.heart"), "len": 1400, "best": 52.4 if id == "rc_heart" else null,
				"medal": "silver" if id == "rc_heart" else null, "medals": [45, 55, 70]})
	var found_n := 0
	for r in regions:
		found_n += r.found
	return {
		"stars": {"n": 9, "of": 24, "lines": lines, "step": 4, "next": 12},
		"regions": regions, "rings": rings, "found": found_n, "foundOf": 36,
		"errands": {"done": 1, "of": 5, "active": 1,
			"list": [
				{"title": te("title.er_hat"), "known": true, "state": "active", "place": te("name.otto"), "objective": te("steps.er_hat.chase")},
				{"title": te("title.er_letter"), "known": true, "state": "done", "place": te("name.marta"), "objective": te("done.er_letter")},
				{"title": te("page.unknown"), "known": false},
			],
			"keeps": [{"name": te("keep.recipe.name"), "text": te("keep.recipe.text")}]},
	}
