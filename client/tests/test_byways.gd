extends RefCounted
## byways, the engine and what it reads (docs/systems/byways.md; the plays with real hands: test_byways_play_*.gd):
##   data      every quest is let in, every text key, person, thing, item and mark it names exists
##   sites     its places: on dry ground or a deck, nobody stands in a wall, no pass of the windbells in the way
##   things    every piece of every lasting change is built, in every variant, and has a body one can see
##   walks     each quest from its offer over every link to every end, by direct events: state, marks, reward, rumours
##   nodes     each node saved and loaded: the same objectives with the same progress; set aside and taken up; given up
##   leaves    nothing is left of a quest that is over: nodes, hotspots, things on the thread's list, winds
##   follow    the tracker, the pins, the map and the journal speak of the followed one; quests.tracked_id() never moves
##   offers    three at a time, the hour they wait for, quiet beside the main story, an old journey without the field
## Saves are disabled; the state is restored at the end.

const Loader := preload("res://systems/byways/loader.gd")
const Cond := preload("res://systems/byways/cond.gd")
const Effects := preload("res://systems/byways/effects.gd")
const Places := preload("res://systems/byways/places.gd")
const Play := preload("res://tests/byways/play.gd")
const FILE_TIMEOUT := 1200.0

var t
var g
var H
var B
var P
var W
var sv


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	B = g.sys("byways")
	P = g.sys("player")
	W = g.sys("world")
	sv = g.sys("save")
	t.ok(B != null and P != null and W != null and sv != null, "the systems are there")
	if B == null or P == null or W == null or sv == null:
		return
	_data()
	H = Play.new(t)
	await H.begin()
	await _sites()
	await _things()
	await _walks()
	await _nodes()
	await _follow()
	await _offers()
	await H.finish()


# ---- the data --------------------------------------------------------------------------------------------------------

func _data() -> void:
	var got := Loader.load_all()
	t.eq(got.problems, [], "no quest is left out")
	t.eq(got.order.size(), B.quests.size(), "the system knows them all")
	t.ok(got.order.size() >= 8, "eight quests at least")
	var miss := {}
	var need := func(k: String):
		if not g.has_text(k):
			miss[k] = true
	var folk: Dictionary = g.data("byways/people")
	var marks: Dictionary = g.data("byways/marks")
	var items: Dictionary = g.data("byways/goods").get("items", {})
	for id in got.quests:
		var q: Dictionary = got.quests[id]
		t.ok(folk.has(str(q.giver)), "%s: its giver is somebody" % id)
		for k in ["title", "desc", "place", "said", "rumour"]:
			need.call("byways.%s.%s" % [id, k])
		for k in ["_on", "_aside", "_later"]:
			need.call("byways.dlg." + id + k)
		need.call("byways.dlg." + str(q.offer.get("dlg", id + "_offer")))
		for e in q.ends:
			need.call("byways.%s.end.%s" % [id, e])
			need.call("byways.%s.keep.%s" % [id, e])
			for next in q.ends[e].get("unlock", []):
				t.ok(got.quests.has(next), "%s/%s unlocks a quest that exists (%s)" % [id, e, next])
		for n in q.nodes:
			var rows: Array = Loader.objectives(q.nodes[n])
			for r in rows:
				for row in ([r, r["else"]] if r.has("else") else [r]):
					if row.has("as"):
						need.call("byways.%s.o.%s.%s" % [id, n, row["as"]])
			if not rows.all(func(r): return r.has("as")):
				need.call("byways.%s.n.%s" % [id, n])
		_names(q, need, folk, marks)
	for who in folk:
		need.call("byways.name." + who)
		_names(folk[who], need, folk, marks)
	_names(marks, need, folk, marks)
	for m in g.data("byways/mail"):
		need.call("byways.dlg.mail_" + str(m.id))
	for i in items:
		need.call("gameplay.item.%s.name" % i)
		need.call("gameplay.item.%s.desc" % i)
	t.eq(miss.keys(), [], "every text exists")


## Every script, prompt, text, person and mark named anywhere under o.
func _names(o, need: Callable, folk: Dictionary, marks: Dictionary) -> void:
	if o is Array:
		for v in o:
			_names(v, need, folk, marks)
		return
	if not (o is Dictionary):
		return
	for k in o:
		var v = o[k]
		match str(k):
			"dlg":
				for s in ([v] if v is String else v.keys().filter(func(x): return x != "by").map(func(x): return v[x])):
					need.call("byways.dlg." + str(s))
			"prompt", "press":
				if v is String:
					need.call("byways.prompt." + v)
			"npc", "who":
				var id := str(v.get("id", "") if v is Dictionary else v)
				if id.begins_with("bw_"):
					t.ok(folk.has(id), "somebody called %s" % id)
			"world":
				t.ok(marks.has(str(v.id if v is Dictionary else v)), "a mark called %s" % str(v))
			_:
				if v is String and v.begins_with("byways."):
					need.call(v)
				else:
					_names(v, need, folk, marks)


# ---- the places ------------------------------------------------------------------------------------------------------

func _sites() -> void:
	var bells = g.sys("windbells")
	var folk: Dictionary = g.data("byways/people")
	var seen := {}
	B.marks.reset()
	B.marks.held = true            # the bare land, before the byways put anything on it
	for id in B.order:
		var q: Dictionary = B.quests[id]
		var list: Array = []       # [place, what, a person stands here]
		for who in folk:
			if who == str(q.giver) or JSON.stringify(q.nodes).contains(who):
				for s in folk[who].spots:
					list.append([s.at, who, true])
		_refs(q.nodes, id, list)
		var home: Vector3 = B.people.home_of(str(q.giver))
		list.sort_custom(func(a, b): return Places.flat(Places.at(a[0]), home) < Places.flat(Places.at(b[0]), home))
		var last := Vector3.INF
		for row in list:
			var key := JSON.stringify(row[0]) + str(row[2])
			if seen.has(key):
				continue
			seen[key] = true
			var at: Vector3 = Places.at(row[0])
			t.ok(at.is_finite(), "%s: %s is somewhere (%s)" % [id, row[1], row[0]])
			if not at.is_finite():
				continue
			if last == Vector3.INF or Places.flat(last, at) > 50.0:
				last = at
				P.teleport(at + Vector3(0, 30, 0), true)
				W.settle(at)
				await t.physics_frame
				await t.physics_frame
			var free: bool = row[0].get("abs", false) or row[0].get("water", false) or float(row[0].get("y", 0.0)) > 1.0
			var h: float = W.height_at(at.x, at.z)
			if not free:
				t.ok(W.water_level_at(at.x, at.z) < h + 0.15, "%s: %s is on dry land (%s)" % [id, row[1], at.snapped(Vector3.ONE)])
			if bells and not JSON.stringify(q.offer).contains("wind_ok"):
				t.ok(bells.locked_at(at) < 0 or id == "fog_post", "%s: %s lies in no closed pass of the wind (%s)" % [id, row[1], at.snapped(Vector3.ONE)])
			if row[2]:
				_room_for_her(at, "%s: %s has room at %s" % [id, row[1], at.snapped(Vector3.ONE)])
			elif not free:
				var top := _top(at, h)
				t.ok(top < 0.75, "%s: nothing stands on %s (%s, %.1f m high)" % [id, row[1], at.snapped(Vector3.ONE), top])
	B.marks.wake()


## Every place named in the rows of o.
func _refs(o, name: String, out: Array) -> void:
	if o is Array:
		for v in o:
			_refs(v, name, out)
	elif o is Dictionary:
		if o.has("p") or o.has("lm") or o.has("way"):
			out.append([o, name, false])
			return
		for k in o:
			if not k in ["near", "rain", "cue", "when", "only", "area", "pen", "cloud_at", "gusts"]:
				_refs(o[k], name if str(k).is_valid_int() else str(k), out)


## How far what stands on the ground at p reaches above it.
func _top(p: Vector3, h: float) -> float:
	var space: PhysicsDirectSpaceState3D = W.root.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, h + 2.4, p.z), Vector3(p.x, h - 1.0, p.z), 1))
	return hit.position.y - h if not hit.is_empty() else 0.0


func _room_for_her(p: Vector3, what: String) -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.28
	shape.height = 1.3
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = shape
	ask.collision_mask = 1
	ask.transform = Transform3D(Basis(), p + Vector3(0, 1.05, 0))
	var hits: Array = W.root.get_world_3d().direct_space_state.intersect_shape(ask, 4).filter(func(x): return not str(x.collider.name).contains("errain"))
	t.ok(hits.is_empty(), "%s %s" % [what, hits.map(func(x): return str(x.collider.name))])


# ---- what stays ------------------------------------------------------------------------------------------------------

func _things() -> void:
	await _fresh()
	for id in B.marks.defs:
		var row: Dictionary = B.marks.defs[id]
		if row.get("pieces", []).is_empty():
			continue             # read by another mark (the song the mills play)
		var ways := {}
		for piece in row.get("pieces", []):
			ways[str(piece.get("v", ""))] = true
			for v in piece.get("spots", {}) if piece.get("spots") is Dictionary else {}:
				ways[str(v)] = true
		var at: Vector3 = Places.at(row.at)
		P.teleport(at + Vector3(2, 0.5, 2), true)
		W.settle(at)
		await H.R.f(2)
		for v in ways:
			B.bstate().marks[id] = {"n": 6, "t": 0.0, "v": v}
			B.marks._clear(id)
			var before: int = _built()
			B.marks._build(id)
			var pieces: Array = B.marks.live.get(id, [])
			t.ok(pieces.size() > 0, "%s %s: built" % [id, v])
			await H.R.f(3)
			for p in pieces:
				if p.d.k == "prop":
					t.ok(p._node != null and p._node.global_basis.get_scale().length() > 0.3 and _span(p._node) > 0.08, "%s %s: its %s can be seen" % [id, v, p.d.get("fn", p.d.get("file", ""))])
			B.marks.drop(id)
			t.ok(_built() <= before, "%s %s: gone again" % [id, v])


## The longest side of everything that is drawn under n.
func _span(n: Node3D) -> float:
	var s := 0.0
	for m in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
		if m.mesh:
			s = maxf(s, (m.global_transform * m.get_aabb()).get_longest_axis_size())
	return s


# ---- by direct events ------------------------------------------------------------------------------------------------

## [from, to, how, conditions] for every link of a quest; an offer's ways in come from "".
func _links(q: Dictionary) -> Array:
	var out: Array = []
	var starts: Dictionary = q.offer.get("starts", {})
	for how in (starts if not starts.is_empty() else {"yes": q.offer.start}):
		out.append(["", str(starts.get(how, q.offer.start)), str(how), []])
	for n in q.nodes:
		for x in q.nodes[n].get("next", []):
			var c = x.get("if", [])
			out.append([str(n), str(x.to), "next", c if c is Array else [c]])
		for k in ["fail", "timeout"]:
			if q.nodes[n].get(k) is Dictionary:
				out.append([str(n), str(q.nodes[n][k].to), k, []])
	return out


## The shortest chain of links that begins with the offer and ends at `goal` (a node, or "end:x").
func _way(links: Array, from: String, goal: String) -> Array:
	var queue: Array = [[from, []]]
	var seen := {from: true}
	while queue.size():
		var row: Array = queue.pop_front()
		if row[0] == goal:
			return row[1]
		for l in links:
			if l[0] == row[0] and not seen.has(l[1]):
				seen[l[1]] = true
				queue.append([l[1], row[1] + [l]])
	return []


func _walks() -> void:
	var count := 0
	for id in B.order:
		var q: Dictionary = B.quests[id]
		var links := _links(q)
		var todo := {}
		for i in links.size():
			todo[i] = true
		var ends := {}
		await _fresh()
		var before := _count()
		while todo.size():
			var i: int = todo.keys()[0]
			var l: Array = links[i]
			var way: Array = (_way(links, "", l[0]) if l[0] != "" else []) + [l]
			if not str(l[1]).begins_with("end:"):
				var rest := []
				for e in q.ends:
					var w := _way(links, l[1], "end:" + str(e))
					if w.size() and (rest.is_empty() or w.size() < rest.size() or not ends.has(e) and ends.has(str(rest[-1][1]).substr(4))):
						rest = w
				t.ok(rest.size() > 0, "%s: %s leads on to an end" % [id, l[1]])
				way += rest
			for step in way:
				todo.erase(links.find(step))
			todo.erase(i)
			await _fresh()
			if not await _drive(id, way):
				return
			ends[str(way[-1][1]).substr(4)] = true
			count += 1
		t.eq(ends.size(), q.ends.size(), "%s: every end was reached" % id)
		await _fresh()
		_same(before, _count(), id)
	t.ok(count >= 20, "%d walks" % count)


## A journey without byways, the same place, the same hour.
func _fresh() -> void:
	sv.state["byways"] = {}
	B._queue.clear()
	B.start()
	await H.R.f(2)


func _drive(id: String, way: Array) -> bool:
	var q: Dictionary = B.quests[id]
	var dust: int = sv.item_count("stardust")
	var log := PackedStringArray()
	for l in way:
		log.append(str(l[1]))
	var trail := "%s: %s" % [id, " > ".join(log)]
	if not B.accept(id, way[0][2]):
		t.fail(trail + ": not taken up")
		return false
	for l in way.slice(1):
		var run = B.runs.get(id)
		if run == null or run.node != l[0]:
			t.fail("%s: at %s instead of %s" % [trail, run.node if run else "nothing", l[0]])
			return false
		if run.waiting != "":
			run.waiting = ""
			run._begin(false)
		match str(l[2]):
			"next":
				if not _bend(run, l):
					t.fail("%s: no way to make %s true" % [trail, l])
					return false
				for o in run.objs.duplicate():
					if not run.closed and run.node == l[0] and (not run.def.has("any") or l[3].is_empty() or l[3].any(func(c): return Cond.compare(str(c), {"way": str(o.d.get("as", o.index))})) or not str(l[3]).contains("way")):
						run.settle(o)
			"fail":
				run.fail()
			"timeout":
				run.rec["nt"] = 1.0e9
				run.tick(0.1, false)
		B._queue.clear()
	var end := str(way[-1][1]).substr(4)
	t.ok(not B.runs.has(id) and B.is_done(id, end), trail)
	var row: Dictionary = q.ends[end]
	for e in row.get("effects", []):
		if e.has("world"):
			t.ok(B.marks.rec(str(e.world.id if e.world is Dictionary else e.world)) != null, trail + ": its mark is in the world")
	for next in row.get("unlock", []):
		t.ok(B.bstate().rumours.has(next) or not B.rec(next).is_empty(), trail + ": word of " + next)
	t.eq(sv.item_count("stardust") - dust, int(row.get("reward", {}).get("dust", 0)), trail + ": paid")
	for i in row.get("reward", {}).get("items", {}):
		t.ok(sv.item_count(i) > 0, trail + ": " + i + " in her bag")
	if row.has("rest"):
		await H.R.until(func(): return not B.marks.held, 12.0)
	return true


## Give the run's variables values that make this link the one it takes (its own conditions hold, those before it do not).
func _bend(run, l: Array) -> bool:
	var names := {}
	for n in run.def.get("next", []):
		var c = n.get("if", [])
		for e in (c if c is Array else [c]):
			for op in [">=", "<=", "==", "!=", ">", "<"]:
				if str(e).contains(op):
					var v := str(e).get_slice(op, 1)
					var list: Array = names.get_or_add(str(e).get_slice(op, 0), [])
					list.append_array([v.to_float(), v.to_float() - 1.0, v.to_float() + 1.0] if v.is_valid_float() else [v, "-"])
					break
	var keys := names.keys()
	keys.erase("way")
	var tries := 1
	for k in keys:
		tries *= names[k].size()
	for i in tries:
		var n := i
		for k in keys:
			run.vars[k] = names[k][n % names[k].size()]
			n /= names[k].size()
		var vars: Dictionary = run.vars.duplicate()
		for c in l[3]:
			if str(c).begins_with("way=="):
				vars["way"] = str(c).substr(5)
				if not run.def.has("any"):
					run.vars["way"] = vars.way       # said in a talk; the run itself notes the row of an `any`
		for x in run.def.next:
			var c = x.get("if", [])
			if (c if c is Array else [c]).all(func(e): return Cond.compare(str(e), vars)):
				if str(x.to) == l[1]:
					return true
				break
	return false


# ---- every node ------------------------------------------------------------------------------------------------------

## What the save keeps of the one quest under way, as a file would hold it (a number is a number there, 3 or 3.0).
func _shape() -> Array:
	var run = B.runs.values()[0]
	return [run.id, run.node, run.waiting, JSON.parse_string(JSON.stringify(run.objs.map(func(o): return [str(o.d.k), o.over, o.st]))), JSON.parse_string(JSON.stringify(run.vars))]


func _nodes() -> void:
	for id in B.order:
		for n in B.quests[id].nodes:
			await _fresh()
			var before := _count()
			B.accept(id)
			var run = B.runs[id]
			run.enter(str(n))
			for i in 6:
				B._process(1.0 / 60.0)
			run.rec["o"].get("0", {})["mine"] = 3
			var shape := _shape()
			var tracked = g.sys("quests").tracked_id()
			var stored = JSON.parse_string(JSON.stringify(sv.state.byways))
			sv.state["byways"] = stored
			B.start()
			var again := _shape() if B.runs.size() else []
			t.ok(again.size() == 5 and again[1] == shape[1] and again[3].size() == shape[3].size() and JSON.stringify(again[3]) == JSON.stringify(shape[3]),
				"%s/%s: loaded where it was saved (%s, was %s)" % [id, n, again, shape])
			B.put_aside(id)
			t.ok(B.runs.is_empty() and str(B.rec(id).s) == "aside", "%s/%s: set aside" % [id, n])
			t.ok(B.take_up(id) and B.runs[id].node == str(n), "%s/%s: taken up again" % [id, n])
			t.eq(g.sys("quests").tracked_id(), tracked, "%s/%s: the main quest is still the tracked one" % [id, n])
			B.leave(id)
			t.ok(B.runs.is_empty() and str(B.rec(id).s) == "lapsed" and B.bstate().marks.is_empty(), "%s/%s: given up, its marks taken back" % [id, n])
			await _fresh()
			_same(before, _count(), "%s/%s" % [id, n])


## What the byways hold on to while no mark stands: nodes, hotspots, things on the thread's list, winds.
func _count() -> Dictionary:
	var C = g.sys("craft")
	var el = g.sys("elements")
	B.marks.reset()
	return {"nodes": _built(), "hotspots": g.sys("interact").list.size(), "things": C.parts.size() if C and C.get("parts") is Array else 0,
		"winds": el.winds.filter(func(w): return not w.get("dead", false)).size() if el and el.get("winds") is Array else 0}


## The nodes under the byways' root without the people (they load while she is near, whoever has asked for what).
func _built() -> int:
	var k := _all(B.root)
	for n in B.people.npcs.list:
		if n.holder and is_instance_valid(n.holder) and not n.holder.is_queued_for_deletion():
			k -= 1 + _all(n.holder)
	return k


func _all(n: Node) -> int:
	var k := 0
	for c in n.get_children():
		if not c.is_queued_for_deletion():
			k += 1 + _all(c)
	return k


func _same(a: Dictionary, b: Dictionary, what: String) -> void:
	for k in a:
		t.ok(b[k] <= a[k], "%s: nothing left behind (%s: %d, before %d)" % [what, k, b[k], a[k]])


# ---- following -------------------------------------------------------------------------------------------------------

func _follow() -> void:
	await _fresh()
	var Q = g.sys("quests")
	var ui = g.sys("ui")
	var main = Q.tracked_id()
	t.eq(B.pinned(), "", "nothing is followed at first")
	B.accept("mill_song")
	t.eq(B.pinned(), "mill_song", "what she takes up is followed")
	t.eq(Q.tracked_id(), main, "the main quest is still the tracked one")
	Q._sync_ui(1.0)
	t.eq(str(B.tracker().title), B.title("mill_song"), "the tracker has its title")
	t.ok(str(B.tracker().text) != "" and not str(B.tracker().text).begins_with("byways."), "… and what to do")
	t.ok(B.pins().size() > 0, "pins for the ear's three places")
	B.accept("more_sheep")
	var rows: Array = B.journal()
	t.eq(rows.size(), 2, "both are in the journal")
	for r in rows:
		t.ok(r.objectives.size() > 0 and str(r.said) != "" and str(r.giver) != "" and str(r.place) != "" and not str(r.said).begins_with("byways."), "%s: who asked, in what words, what is left" % r.id)
	B.follow("mill_song")
	t.eq(B.followed().id, "mill_song", "another one can be followed")
	B.follow("main")
	t.eq(B.followed(), null, "… or the main story")
	B.follow("mill_song")
	B.put_aside("mill_song")
	t.eq(B.pinned(), "", "what is set aside is no longer followed")
	var marks: Array = B.markers()
	t.ok(marks.all(func(m): return m.has("x") and m.has("z")), "map marks have a place")
	t.ok(marks.any(func(m): return m.has("area") or str(m.label) == B.title("more_sheep")), "the flock is on the map")
	B.bstate().rumours["fog_post"] = [-560.0, -295.0, 90.0]
	t.ok(B.markers().any(func(m): return float(m.get("area", 0.0)) == 90.0), "a rumour is a circle, not a pin")
	if ui and ui.has_method("open_menu"):
		ui.open_menu("journal")
		await H.R.f(4)
		var page = ui.screens.menu.panes.get("journal")
		t.ok(page != null and page.data.any(func(q): return str(q.get("byway", "")) == "more_sheep"), "the journal page lists it")
		ui.open_menu("map")
		await H.R.f(4)
		var map = ui.screens.menu.panes.get("map")
		t.ok(map != null and map.marks.any(func(m): return m.area == 90.0), "the map draws the circle")
		ui.close_menu()
		await H.R.f(30)


# ---- offers ----------------------------------------------------------------------------------------------------------

func _offers() -> void:
	await _fresh()
	await H.set_hour(12.0)
	B.bstate().list["loose_pages"] = {"s": "done", "end": "whole", "n": "taste", "t": 0.0, "runs": 1, "vars": {}}
	B._survey_offers()
	t.eq(B.offer_state("lantern_load"), "soon", "the lanterns wait for the evening")
	await H.set_hour(17.0)
	B._survey_offers()
	t.eq(B.offer_state("lantern_load"), "open", "… and are asked for then")
	await H.set_hour(10.0)
	B.bstate().list.erase("loose_pages")
	for id in ["loose_pages", "mill_song", "more_sheep"]:
		t.ok(B.accept(id), id + " taken up")
	t.eq(B.runs.size(), B.MAX_ACTIVE, "three at a time")
	B.put_aside("mill_song")
	t.ok(B.accept("walking_stones"), "a fourth when one is set aside")
	t.ok(not B.take_up("mill_song"), "the one aside has to wait")
	# an older journey has no such field, and a journey from a later version may know a quest this one does not
	sv.state.erase("byways")
	B.start()
	t.ok(B.runs.is_empty() and B.bstate().list.is_empty() and B.pinned() == "", "an old journey begins without byways")
	sv.state["byways"] = {"v": 1, "pinned": "no_such", "list": {"no_such": {"s": "active", "n": "x"}, "mill_song": {"s": "active", "n": "gone"}}, "marks": {"no_mark": {"n": 1}}}
	B.start()
	await H.R.f(4)
	t.ok(not B.runs.has("no_such"), "a quest nobody knows is left alone")
	t.ok(not B.runs.has("mill_song") or B.quests.mill_song.nodes.has(B.runs.mill_song.node), "a node that is gone starts the quest over")
