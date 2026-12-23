extends RefCounted
## cond — one condition of the byways: every field of the Dictionary must hold.
##   passed "quest.step" · done "quest" · errand "er_hat" (done) · flag / not_flag · byway {id, end?, after_h?} or "id" · run {id, n: [nodes], var?: "way==wood"}
##   offer {id, s: [states of byways.offer_state]} · var "lit>=4" (also ["a>1", "b<2"]) · hour [from, to] (wraps midnight) · night · rain · dry · cover [lo, hi] · wind lo
##   front_h h (a rain front is due over the place within h game hours) · region · near {place, r, dy?} · item {id, n}
##   knows "thread" · ability "moon" · level {k: an element or an upgrade, n} · mark id · since h (game hours since the run came to this node) · any [..] · not {..}
## test(c, run) → bool; first_unmet(c, run) → the field that fails, "" when all hold (the tracker names it).

const Places := preload("res://systems/byways/places.gd")

static var _parsed: Dictionary = {}


static func test(c, run = null) -> bool:
	return first_unmet(c, run) == ""


static func first_unmet(c, run = null) -> String:
	if not (c is Dictionary):
		return ""
	for k: String in c:
		if not _one(k, c[k], run):
			return k
	return ""


static func _one(k: String, v, run) -> bool:
	match k:
		"passed":
			var Q = G.sys("quests")
			var s := str(v).split(".")
			return Q != null and s.size() == 2 and Q.passed(s[0], s[1])
		"done":
			var Q = G.sys("quests")
			return Q != null and Q.is_done(str(v))
		"errand":
			var E = G.sys("errands")
			return E != null and E.is_done(str(v))
		"flag", "not_flag":
			var sv = G.sys("save")
			return sv != null and bool(sv.flags().get(str(v), false)) == (k == "flag")
		"byway":
			var B = G.sys("byways")
			var o: Dictionary = v if v is Dictionary else {"id": v}
			if B == null or not B.is_done(str(o.id), str(o.get("end", ""))):
				return false
			return not o.has("after_h") or B.clock() - float(B.rec(str(o.id)).get("t", 0.0)) >= float(o.after_h) * 60.0
		"run":
			var B = G.sys("byways")
			var r = B.runs.get(str(v.id)) if B else null
			return r != null and (not v.has("n") or (v.n as Array).has(r.node)) and (not v.has("var") or compare(str(v["var"]), r.vars))
		"offer":
			var B = G.sys("byways")
			return B != null and (v.s as Array).has(B.offer_state(str(v.id)))
		"front_h":
			var P = G.sys("player")
			var W = G.sys("weather")
			var at: Vector3 = Places.at(v, run) if v is Dictionary else (P.pos if P else Vector3.ZERO)
			var h := float(v.h if v is Dictionary else v)
			var t: float = W._clock() if W else 0.0
			for i in 12:
				if W and W.natural_rain(at.x, at.z, t + h * 5.0 * (i + 1)) > 0.34:
					return true
			return false
		"var":
			for one in (v if v is Array else [v]):
				if run == null or not compare(str(one), run.vars):
					return false
			return true
		"hour":
			var B = G.sys("byways")
			var h: float = B.hour() if B else 12.0
			var a := float(v[0])
			var b := float(v[1])
			return (h >= a and h < b) if a <= b else (h >= a or h < b)
		"night":
			var B = G.sys("byways")
			var h: float = B.hour() if B else 12.0
			return (h < 5.5 or h >= 19.5) == bool(v)
		"rain", "dry":
			var W = G.sys("weather")
			var P = G.sys("player")
			var el = G.sys("elements")
			var wet: bool = P != null and (W != null and float(W.rain_at(P.pos)) > 0.3 or el != null and el.weather.is_spell_rain_at(P.pos.x, P.pos.z))
			return wet == (bool(v) if k == "rain" else not bool(v))
		"cover":
			var W = G.sys("weather")
			var x := float(W.state.get("cover", 0.3)) if W else 0.3
			return x >= float(v[0]) and x <= float(v[1])
		"wind":
			var W = G.sys("weather")
			return W != null and float(W.state.get("wind", 1.0)) >= float(v)
		"region":
			var P = G.sys("player")
			var wl = G.sys("wilds")
			return P != null and wl != null and str(wl.region_of(P.pos.x, P.pos.z)) == str(v)
		"near":
			var P = G.sys("player")
			var at := Places.at(v, run)
			return P != null and at != Vector3.INF and Places.flat(P.pos, at) <= float(v.get("r", 12.0)) \
				and absf(P.pos.y - at.y) <= float(v.get("dy", INF))
		"item":
			var sv = G.sys("save")
			return sv != null and int(sv.item_count(str(v.id))) >= int(v.get("n", 1))
		"knows":
			var C = G.sys("craft")
			return C != null and C.knows(str(v))
		"ability":
			var sv = G.sys("save")
			return sv != null and bool(sv.state.get("abilities", {}).get(str(v), false))
		"level":
			var sv = G.sys("save")
			if sv == null:
				return false
			var up: Dictionary = sv.state.get("upgrades", {})
			return int((up if up.has(str(v.k)) else sv.state.get("spells", {})).get(str(v.k), 0)) >= int(v.get("n", 1))
		"mark":
			var B = G.sys("byways")
			return B != null and B.mark(str(v)) != null
		"since":
			return run != null and hours_left(float(v), run) <= 0.0
		"any":
			for one in v:
				if test(one, run):
					return true
			return false
		"not":
			return not test(v, run)
	push_warning("[byways] unknown condition " + k)
	return false


## Game hours still to go until `h` of them have passed at the run's node.
static func hours_left(h: float, run) -> float:
	return h - (run.B.clock() - float(run.rec.get("nc", 0.0))) / 60.0


## "lit>=4", "way==quarry": a comparison with a run's variable (missing = 0 or "").
static func compare(expr: String, vars: Dictionary) -> bool:
	if not _parsed.has(expr):
		var m := RegEx.create_from_string("^\\s*(\\w+)\\s*(>=|<=|==|!=|>|<)\\s*(.*?)\\s*$").search(expr)
		_parsed[expr] = [m.get_string(1), m.get_string(2), m.get_string(3)] if m else ["", "", ""]
	var e: Array = _parsed[expr]
	var a = vars.get(e[0])
	if not str(e[2]).is_valid_float():
		var same := str(a if a != null else "") == str(e[2])
		return same if e[1] == "==" else (not same if e[1] == "!=" else false)
	var x := float(a) if a is float or a is int else 0.0
	var y := str(e[2]).to_float()
	match e[1]:
		">=": return x >= y - 0.0001
		"<=": return x <= y + 0.0001
		"==": return absf(x - y) < 0.0001
		"!=": return absf(x - y) >= 0.0001
		">": return x > y + 0.0001
		"<": return x < y - 0.0001
	return false


## May the expression be read at all (the loader's check)?
static func valid(expr: String) -> bool:
	compare(expr, {})
	return str(_parsed[expr][0]) != ""
