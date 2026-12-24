extends RefCounted
## addenda — 补记: what has come to the land since a journal was last open. A journey begun before all this was there gets one
## page of her own notes, once, in a quiet moment after the first load (onboarding.gd): seven short entries, each with the
## place of its kind that is nearest to her now. The page stays the first one under 手记 → 见闻 (ui/screens/menu/addenda.gd).
##   flags.addenda    0 or absent: an older journal, not shown yet · 1: shown · -1: begun with all of it there, no page

const QUIET := 4.0             # s of quiet play before the page opens
const IDS: Array[String] = ["lands", "ridge", "column", "fire", "knot", "board", "camp"]
const RIDGE := "long_edge"     # the longest slope the breeze runs into

var _t := 0.0


static func flag() -> int:
	var sv = G.sys("save")
	return int(sv.flags().get("addenda", 0)) if sv else -1


## A journey that begins now knows nothing else.
static func begun() -> void:
	G.sys("save").set_flag("addenda", -1)


## Has this journal the page? From the day she has left home: before that there is nowhere to go.
static func has() -> bool:
	var O = G.sys("onboarding")
	return O != null and flag() >= 0 and O.left()


## Still to be shown: her other notes let it go first.
static func due() -> bool:
	return flag() == 0 and has()


## quiet: nothing else wants her just now. Opens the page once.
func tick(dt: float, quiet: bool) -> void:
	if not due():
		return
	_t = _t + dt if quiet else 0.0
	if _t < QUIET:
		return
	_t = 0.0
	var ui = G.sys("ui")
	if ui == null:
		return
	ui.open_menu("journal")
	if ui.menu_open:
		G.sys("save").set_flag("addenda", 1)
		ui.scr("menu").panes.journal.open_addenda()


## Where the nearest of its kind is: {at: Vector2, name: String} or {} when there is none left for her.
static func nearest(id: String) -> Dictionary:
	var P = G.sys("player")
	var rows: Array = _places(id)
	var best := {}
	var d := INF
	for r: Dictionary in rows:
		var e: float = r.at.distance_squared_to(Vector2(P.pos.x, P.pos.z))
		if e < d:
			d = e
			best = r
	return best


static func _places(id: String) -> Array:
	var out := []
	var R = G.sys("regions")
	match id:
		"lands":
			for row in R.rows if R else []:
				if not R.state(str(row.id)).get("seen", false):
					out.append(_region(row))
		"ridge":
			for row in R.sites if R else []:
				if str(row.id) == RIDGE:
					out.append(_region(row))
		"column":
			var W = G.sys("winds")
			for s in W.spots if W else []:
				out.append({"at": Vector2(s.at.x, s.at.z), "name": ""})
		"fire":
			for row in R.sites if R else []:
				if str(row.get("script", "")) == "fireside":
					out.append({"at": Vector2(row.centre[0], row.centre[1]), "name": ""})
		"knot":
			var K = G.sys("knots")
			for k in K.data.get("knots", {}) if K else {}:
				for f: String in K.data.knots[k].from:
					if not K.has(k) and f.begins_with("region:") and R:
						for row in R.rows:
							if str(row.id) == f.trim_prefix("region:"):
								out.append(_region(row))
		"board":
			var people: Dictionary = G.data("byways/people", {})
			for b: Array in [["board_home", "hometown"], ["board_inn", "bellcrown"]]:
				if people.has(b[0]):
					var p: Array = people[b[0]].board.p
					out.append({"at": Vector2(p[0], p[1]), "name": G.t("world.place." + b[1])})
		"camp":
			var C = G.sys("combat")
			for c in C.goals.list() if C else []:
				if not c.quiet:
					out.append({"at": Vector2(c.x, c.z), "name": ""})
	return out


static func _region(row: Dictionary) -> Dictionary:
	return {"at": Vector2(row.centre[0], row.centre[1]), "name": G.t("regions.name." + str(row.id))}


## The entry's words with its place in them: {title, short, text, where, at (Vector2 or null)}
static func entry(id: String) -> Dictionary:
	var k := "addenda.%s." % id
	var n := nearest(id)
	var gone: bool = n.is_empty() and G.has_text(k + "all")
	return {"title": G.t(k + "title"), "short": G.t(k + "short"), "at": n.get("at"), "where": _where(n),
		"text": G.t(k + ("all" if gone else "text"), {"place": str(n.get("name", ""))})}


static func _where(n: Dictionary) -> String:
	if n.is_empty():
		return ""
	var P = G.sys("player")
	var v: Vector2 = n.at - Vector2(P.pos.x, P.pos.z)
	var d := v.length()
	if d < 60.0:
		return G.t("addenda.here")
	var step := 50.0 if d < 1000.0 else 100.0
	return G.t("addenda.near" if str(n.name) == "" else "addenda.at", {"place": n.name, "n": int(roundf(d / step) * step),
		"dir": G.t("addenda.dir.%d" % posmod(roundi(atan2(v.x, -v.y) / (PI / 4.0)), 8))})
