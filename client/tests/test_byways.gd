extends RefCounted
## byways, the engine and what it reads (docs/systems/byways.md; the plays with real hands: test_byways_play_*.gd):
##   data      every quest is let in, every text key, person, thing, item, sound, burst and mark it names exists
##   sites     its places: on dry ground or a deck, nobody stands in a wall, no pass of the windbells in the way
##   things    every piece of every lasting change is built, in every variant, and has a body one can see
##   walks     each quest from its offer over every link to every end, by direct events: state, marks, reward, rumours
##   nodes     each node saved and loaded: the same objectives with the same progress; set aside and taken up; given up
##   leaves    nothing is left of a quest that is over: nodes, hotspots, things on the thread's list, winds
##   follow    the tracker, the pins, the map and the journal speak of the followed one; quests.tracked_id() never moves
##   page      the journal with real keys: the list, Enter to follow, X to set aside and take up again
##   rules     the level of an element, a failure that costs hours, a tune that belongs to a node
##   offers    three at a time, the hour they wait for, quiet beside the main story, an old journey without the field
##   work      the two boards: a slip a day for each job, its ways in turn, forty, ten, and never more than sixty a day
##   bent      over a pot, a lamp, a mirror, a line: whoever is hit, falls or is carried off has her hands and the camera back
##   sun       the story's afternoon before its lake: it stands still, goes on for a byway, and is back by the lake
## Saves are disabled; the state is restored at the end.

const Loader := preload("res://systems/byways/loader.gd")
const Cond := preload("res://systems/byways/cond.gd")
const Effects := preload("res://systems/byways/effects.gd")
const Places := preload("res://systems/byways/places.gd")
const Play := preload("res://tests/byways/play.gd")
const Lens := preload("res://systems/byways/lens.gd")
const Race := preload("res://systems/byways/objectives/race.gd")
const Recipes := preload("res://systems/fx/recipes.gd")
const MvInput := preload("res://systems/ui/mv_input.gd")
const FILE_TIMEOUT := 1200.0
const ALL := [0, 1, 2, 3, 4]    # the passes of the wind (systems/windbells/windbells.gd)

var t
var g
var H
var B
var P
var W
var sv
var _sounds := {}
var _bursts := {}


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
	await _page()
	await _rules()
	await _offers()
	await _bent()
	await _work()
	await _sun()
	await _roofs()
	await H.finish()


# ---- the data --------------------------------------------------------------------------------------------------------

func _data() -> void:
	var got := Loader.load_all()
	t.eq(got.problems, [], "no quest is left out")
	t.eq(got.order.size(), B.quests.size(), "the system knows them all")
	t.eq(got.order.filter(func(id): return not got.quests[id].has("job")).size(), 19, "nineteen quests")
	t.eq(got.order.filter(func(id): return got.quests[id].has("job")).size(), 5, "… and the work on two boards")
	var miss := {}
	var need := func(k: String):
		if not g.has_text(k):
			miss[k] = true
	var folk: Dictionary = g.data("byways/people")
	var marks: Dictionary = g.data("byways/marks")
	var items: Dictionary = g.data("byways/goods").get("items", {})
	for id in got.quests:
		var q: Dictionary = got.quests[id]
		for k in ["title", "desc", "place", "said"]:
			need.call("byways.%s.%s" % [id, k])
		if q.has("job"):
			t.ok(marks.has(str(q.job.board)), "%s: its board stands somewhere" % id)
			need.call("byways.name." + str(q.job.board))
			for w in q.job.ways:
				need.call("byways.%s.paper.%s" % [id, w])
				t.ok(q.offer.get("starts", {}).has(w) or q.offer.has("start"), "%s: the slip %s leads somewhere" % [id, w])
		else:
			t.ok(folk.has(str(q.giver)), "%s: its giver is somebody" % id)
			need.call("byways.%s.rumour" % id)
			for k in ["_on", "_aside", "_later"]:
				need.call("byways.dlg." + id + k)
			need.call("byways.dlg." + str(q.offer.get("dlg", id + "_offer")))
		for e in q.ends:
			need.call("byways.%s.end.%s" % [id, e])
			if not q.has("job"):
				var pay: Dictionary = q.ends[e].get("reward", {})
				need.call("byways.%s.keep.%s" % [id, e])
				t.ok(int(pay.get("dust", 0)) in range(35, 71) and pay.get("items", {}).size() == 1, "%s/%s pays 35 to 70 stardust and one kind of thing (%s)" % [id, e, pay])
				t.ok(JSON.stringify(q).contains('"world"'), "%s leaves something behind" % id)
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
		if not folk[who].get("guest", false):
			need.call("byways.name." + who)
		_names(folk[who], need, folk, marks)
	_names(marks, need, folk, marks)
	for m in g.data("byways/mail"):
		need.call("byways.dlg.mail_" + str(m.id))
	for i in items:
		need.call("gameplay.item.%s.name" % i)
		need.call("gameplay.item.%s.desc" % i)
	t.eq(miss.keys(), [], "every text exists")
	# what the scripts themselves let be heard and seen
	var call := RegEx.create_from_string("\\b(sfx|burst)\\(\"(\\w+)\"")
	for dir in ["", "objectives/", "marks/"]:
		for f in DirAccess.get_files_at("res://systems/byways/" + dir):
			if f.ends_with(".gd"):
				for m in call.search_all(FileAccess.get_file_as_string("res://systems/byways/" + dir + f)):
					(_sounds if m.get_string(1) == "sfx" else _bursts)[m.get_string(2)] = f
	t.eq(_sounds.keys().filter(func(k): return not g.sys("audio").has(k)), [], "every sound exists")
	t.eq(_bursts.keys().filter(func(k): return not Recipes.BURSTS.has(k)), [], "every burst exists")


## Every script, prompt, text, person, sound, burst and mark named anywhere under o.
func _names(o, need: Callable, folk: Dictionary, marks: Dictionary) -> void:
	if o is String and o.begins_with("byways."):
		need.call(o)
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
			"sfx", "burst":
				if not str(v.get("id", "") if v is Dictionary else v).is_empty():
					(_sounds if str(k) == "sfx" else _bursts)[str(v.id if v is Dictionary else v)] = "data"
			"world":
				t.ok(marks.has(str(v.id if v is Dictionary else v)), "a mark called %s" % str(v))
			_:
				_names(v, need, folk, marks)


# ---- the places ------------------------------------------------------------------------------------------------------

func _sites() -> void:
	var folk: Dictionary = g.data("byways/people")
	var seen := {}
	var rest: Array = B.marks.defs.keys()
	B.marks.reset()
	B.marks.held = true            # the bare land, before the byways put anything on it
	for id in B.order:
		var q: Dictionary = B.quests[id]
		var list: Array = []       # [place, what, a person stands here]
		for who in folk:
			if who == str(q.giver) or JSON.stringify(q.nodes).contains(who):
				for s in folk[who].get("spots", []):
					list.append([s.at, who, true])
		_refs(q.nodes, id, list)
		for m in B.marks.defs:
			if m in [str(q.get("mark", ""))] or JSON.stringify(q).contains('"%s"' % m) or JSON.stringify(B.marks.defs[m].get("when", {})).contains('"%s"' % id):
				_refs(B.marks.defs[m].pieces, m, list)
				rest.erase(m)
		var offer := JSON.stringify(q.offer)     # behind the lake the first pass of the wind is open
		await _on_land(id, list, B.people.home_of(str(q.giver)), seen, ALL if id == "fog_post" or offer.contains("wind_ok") else [0] if offer.contains("mages.wilds") else [])
		for n in q.nodes:
			for o in q.nodes[n].get("all", []) + q.nodes[n].get("any", []):
				if o.get("path") is Array and o.k == "trail" and not o.path.any(func(x): return x is Dictionary and x.get("top", false)):
					await _clear_way(o.path.map(func(x): return Places.at(x)), "%s %s" % [id, n])
				if o.k == "race":
					await _clear_air([o.start] + o.gates, "%s %s" % [id, n])
	for m in rest:
		var list: Array = []
		_refs(B.marks.defs[m].pieces, m, list)
		await _on_land("marks", list, Places.at(B.marks.defs[m].at), seen, ALL)
	B.marks.wake()


## Every place of the list [[place, what, a person stands here], …]: dry, free, with room to stand, in no closed pass (`open`: the
## passes that are open by then).
func _on_land(id: String, list: Array, home: Vector3, seen: Dictionary, open: Array) -> void:
	var bells = g.sys("windbells")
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
			at = Places.at(row[0])      # the roof it lies on is in the world only now
		var free: bool = row[0].get("abs", false) or row[0].get("top", false) or row[0].get("water", false) or float(row[0].get("y", 0.0)) > 1.0
		var h: float = W.height_at(at.x, at.z)
		if not free:
			t.ok(W.water_level_at(at.x, at.z) < h + 0.15, "%s: %s is on dry land (%s)" % [id, row[1], at.snapped(Vector3.ONE)])
		if bells:
			t.ok(bells.locked_at(at) < 0 or bells.locked_at(at) in open, "%s: %s lies in no closed pass of the wind (%s)" % [id, row[1], at.snapped(Vector3.ONE)])
		if row[0].get("water", false):
			t.ok(W.water_level_at(at.x, at.z) > h + 0.2, "%s: %s is on the water (%s)" % [id, row[1], at.snapped(Vector3.ONE)])
		if row[0].get("top", false):
			t.ok(at.y > h + 3.0, "%s: %s is on a roof (%s, %.1f m up)" % [id, row[1], at.snapped(Vector3.ONE), at.y - h])
		if row[2]:
			_room_for_her(at, "%s: %s has room at %s" % [id, row[1], at.snapped(Vector3.ONE)])
		elif not free:
			var top := _top(at, h)
			t.ok(top < 0.75, "%s: nothing stands on %s (%s, %.1f m high)" % [id, row[1], at.snapped(Vector3.ONE), top])
			t.ok(not _tall(at, h), "%s: no trunk and no wall on %s (%s)" % [id, row[1], at.snapped(Vector3.ONE)])


## Nobody has to walk through a tree to follow it.
func _clear_way(way: Array, what: String) -> void:
	for i in range(1, way.size()):
		var n := ceili(Places.flat(way[i], way[i - 1]))
		for j in n:
			var p: Vector3 = way[i - 1].lerp(way[i], float(j) / n)
			W.settle(p)
			t.ok(not _tall(p, W.height_at(p.x, p.z)), "%s: the way is free at %s" % [what, p.snapped(Vector3.ONE)])
	await t.physics_frame


## From ring to ring there is no wall, neither on her line (as wide as she is on her broom) nor on the other one's curve.
func _clear_air(places: Array, what: String) -> void:
	P.teleport(Places.at(places[0]) + Vector3(0, 6, 0), true)
	W.settle(P.pos)               # what stands under the start gives it its height
	await t.physics_frame
	await t.physics_frame
	var pts: Array = places.map(func(x): return Places.at(x))
	var way: Curve3D = Race.course(pts)
	for j in range(1, pts.size()):
		var a: Vector3 = pts[j - 1]
		var b: Vector3 = pts[j]
		P.teleport(b + Vector3(0, 6, 0), true)
		W.settle(b)
		await t.physics_frame
		await t.physics_frame
		var side := (b - a).cross(Vector3.UP).normalized() * 0.9
		var walls: Array = []
		var s := way.get_closest_offset(a) + (2.0 if j == 1 else 0.0)        # the first metres are the take-off from a roof
		if j == 1:
			a += Vector3(0, 1.5, 0)
		for off in [Vector3.ZERO, side, -side, Vector3(0, 1.4, 0), Vector3(0, -0.6, 0)]:
			var hit: Dictionary = P.ray(a + off, b + off)
			if not hit.is_empty():
				walls.append(hit.position.snapped(Vector3.ONE * 0.1))
		while s < way.get_closest_offset(b):
			var hit: Dictionary = P.ray(way.sample_baked(s), way.sample_baked(s + 2.0))
			if not hit.is_empty():
				walls.append(hit.position.snapped(Vector3.ONE * 0.1))
			s += 2.0
		t.ok(walls.is_empty(), "%s: the air before ring %d is free %s" % [what, j, walls.slice(0, 4)])


## Something higher than a garden wall within half a metre of p.
func _tall(p: Vector3, h: float) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = 0.5
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = ball
	ask.collision_mask = 1
	ask.transform = Transform3D(Basis(), Vector3(p.x, h + 1.75, p.z))
	return not W.root.get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty()


## Every place named in the rows of o.
func _refs(o, name: String, out: Array) -> void:
	if o is Array:
		for v in o:
			_refs(v, name, out)
	elif o is Dictionary:
		if o.get("p") is Array or o.has("lm") or o.get("shore") is Array or o.has("way") and o.has("x"):
			out.append([o, name, false])
			return
		for k in o:
			if not k in ["near", "rain", "cue", "when", "only", "area", "pen", "cloud_at", "gusts", "target", "eye", "look"]:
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
	var hits: Array = W.root.get_world_3d().direct_space_state.intersect_shape(ask, 4).map(func(x): return str(x.collider.name) if x.collider else "wall")
	t.ok(hits.all(func(x): return x.contains("errain")), "%s %s" % [what, hits])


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
			B.marks._build(id)
			var pieces: Array = B.marks.live.get(id, [])
			t.ok(pieces.size() > 0, "%s %s: built" % [id, v])
			await H.R.f(3)
			for p in pieces:
				if p.d.k == "prop" and not (p.d.get("at") is Dictionary and p.d.at.has("run")):      # (that one lies where a running byway has put it)
					t.ok(p._node != null and p._node.global_basis.get_scale().length() > 0.3 and _span(p._node) > 0.08, "%s %s: its %s can be seen" % [id, v, p.d.get("fn", p.d.get("file", ""))])
			var roots: Array = pieces.map(func(p): return p.root)
			B.marks.drop(id)
			t.ok(roots.all(func(n): return n.is_queued_for_deletion()) and pieces.all(func(p): return p._hots.is_empty() and p._held.is_empty() and p._winds.is_empty()), "%s %s: gone again" % [id, v])


## The longest side of everything that is drawn under n.
func _span(n: Node3D) -> float:
	var s := 0.0
	for m in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
		if m.mesh:
			s = maxf(s, (m.global_transform * m.get_aabb()).get_longest_axis_size())
	for m in ([n] if n is MultiMeshInstance3D else []) + n.find_children("*", "MultiMeshInstance3D", true, false):
		if m.multimesh and m.multimesh.mesh and m.multimesh.instance_count > 1:
			s = maxf(s, (m.global_transform * m.custom_aabb).get_longest_axis_size())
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
	t.eq(sv.item_count("stardust") - dust, (B.jobs.FIRST if row.get("clear", true) else B.jobs.AGAIN) if q.has("job") else int(row.get("reward", {}).get("dust", 0)), trail + ": paid")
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
	await H.R.f(6)
	var S = g.sys("story").dialogue
	t.ok(g.mode == "play" and not B.talking and not S.active, "no words of a quest that is gone are still on the screen (%s, %s)" % [g.mode, S.cur.id if S.active else ""])


## What the byways hold on to while no mark stands: nodes, hotspots, things on the thread's list, winds.
func _count() -> Dictionary:
	var C = g.sys("craft")
	var el = g.sys("elements")
	B.marks.reset()
	var foes: Array = g.sys("combat").enemies.filter(func(e): return not e.dead and e.camp is Dictionary and str(e.camp.get("id", "")) == "byway")
	return {"nodes": Play.built(B), "hotspots": g.sys("interact").list.filter(_ours).size(), "foes": foes.size(),
		"things": C.parts.size() if C and C.get("parts") is Array else 0,
		"winds": el.winds.filter(func(w): return not w.get("dead", false)).size() if el and el.get("winds") is Array else 0}


## Is it one of the byways' own hotspots (or one nobody owns any more)? Those of the world come and go as it streams.
func _ours(h: Dictionary) -> bool:
	var f = h.get("on_interact")
	if not (f is Callable) or not f.is_valid():
		return true
	var o = f.get_object()
	var s = o if o is Script else o.get_script()
	return s != null and str(s.resource_path).begins_with("res://systems/byways/")


func _same(a: Dictionary, b: Dictionary, what: String) -> void:
	for k in a:
		t.ok(b[k] <= a[k], "%s: nothing left behind (%s: %d, before %d; %s)" % [what, k, b[k], a[k], Play.hanging(B).map(func(n): return "%s %s" % [n.name, n.get_children().map(func(c): return str(c.name))])])


# ---- following -------------------------------------------------------------------------------------------------------

func _follow() -> void:
	await _fresh()
	var Q = g.sys("quests")
	var ui = g.sys("ui")
	g.sys("story")._providers()    # as a journey's start hands them over
	var main = Q.tracked_id()
	t.eq(B.pinned(), "", "nothing is followed at first")
	B.accept("mill_song")
	t.eq(B.pinned(), "mill_song", "what she takes up is followed")
	t.eq(Q.tracked_id(), main, "the main quest is still the tracked one")
	Q._sync_ui(1.0)
	t.eq(str(B.tracker().title), B.title("mill_song"), "the tracker has its title")
	t.ok(str(B.tracker().objective) != "" and not str(B.tracker().objective).begins_with("byways."), "… and what to do")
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
	B.rumour("fog_post", Vector3(-560.0, 0.0, -295.0), 90.0)
	await H.R.f(3)
	t.ok(B.markers().any(func(m): return float(m.get("area", 0.0)) == 90.0), "a rumour is a circle, not a pin")
	if ui and ui.has_method("open_menu"):
		ui.open_menu("journal")
		await H.R.f(4)
		var page = ui.screens.menu.panes.get("journal")
		t.ok(page != null and page.data.any(func(q): return str(q.get("byway", "")) == "more_sheep"), "the journal page lists it")
		ui.open_menu("map")
		var map = ui.screens.menu.panes.get("map")
		t.ok(map != null and await H.R.until(func(): return map.marks.any(func(m): return m.area == 90.0), 3.0), "the map draws the circle (%s)" % [map.marks.map(func(m): return [m.title, m.area])])
		ui.close_menu()
		await H.R.f(30)


func _page() -> void:
	await _fresh()
	var ui = g.sys("ui")
	B.accept("mill_song")
	B.accept("more_sheep")
	await _key("KeyJ")
	await H.R.f(30)
	var page = ui.screens.menu.panes.get("journal")
	t.ok(ui.menu_open and ui.screens.menu.cur == "journal", "J opens the journal")
	t.eq(_entry(page), "more_sheep", "it opens on what she follows")
	t.ok(page.scroller.get_global_rect().grow(2.0).encloses(page.nav.rows[page.nav.i].get_global_rect()), "… and that row is in view")
	for i in page.data.size():
		if _entry(page) != "mill_song":
			await _key("ArrowDown")
	t.eq(_entry(page), "mill_song", "the arrows go through the list")
	await _key("Enter")
	t.eq(B.pinned(), "mill_song", "Enter follows the one she looks at")
	t.eq(_entry(page), "mill_song", "… and the page stays on it")
	await _key("Enter")
	t.eq(B.pinned(), "", "once more lets the game choose")
	await _key("KeyX")
	t.eq(str(B.rec("mill_song").s), "aside", "X sets it aside")
	t.eq(_entry(page), "mill_song", "… it stays in the journal")
	await _key("KeyX")
	t.ok(B.runs.has("mill_song") and B.pinned() == "mill_song", "X takes it up again")
	ui.close_menu()
	await H.R.f(30)
	await _fresh()
	B.accept("walking_stones")
	B.runs.walking_stones.enter("think")
	B.runs.walking_stones.objs[0].think()
	await H.R.f(3)
	var board = ui.screens.get("board")
	t.ok(board != null and board.is_open, "the thinking board opens with a byway's cards")
	B.leave("walking_stones")
	await H.R.f(3)
	t.ok(not board.is_open and g.mode == "play" and not B.talking, "… and goes with its quest (%s)" % g.mode)


func _entry(page) -> String:
	return str(page.data[page.nav.i].get("byway", "")) if page and page.nav else ""


func _key(code: String) -> void:
	var ui = g.sys("ui")
	var e = MvInput.code_to_event(code)
	e.pressed = true
	ui._input(e)
	e.pressed = false
	ui._input(e)
	await H.R.f(3)


# ---- rules of the engine no quest leans on yet -----------------------------------------------------------------------

func _rules() -> void:
	await _fresh()
	var kept: Array = [sv.state.spells.duplicate(), sv.state.upgrades.duplicate()]
	sv.state.spells["wind"] = 2.0
	sv.state.upgrades["broom"] = 1.0
	t.ok(Cond.test({"level": {"k": "wind", "n": 2}}) and not Cond.test({"level": {"k": "wind", "n": 3}}), "the level of an element")
	t.ok(Cond.test({"level": {"k": "broom", "n": 1}}) and not Cond.test({"level": {"k": "broom", "n": 2}}), "the level of an upgrade")
	sv.state.spells = kept[0]
	sv.state.upgrades = kept[1]
	var row := [{"k": "visit", "at": {"p": [0, 0]}}]
	B.quests["probe"] = {"id": "probe", "giver": "bw_lucie", "offer": {"start": "a"}, "ends": {"x": {}}, "nodes": {
		"a": {"all": row, "fail": {"to": "b", "after_h": 2}, "next": [{"to": "b"}]}, "b": {"all": row, "next": [{"to": "end:x"}]}}}
	g._text["byways.probe.title"] = "probe"
	B.accept("probe")
	B.runs.probe.fail()
	t.ok(B.runs.probe.node == "b" and B.runs.probe.waiting == "since" and B.runs.probe.objs.is_empty(), "a failure can cost hours")
	_near(B.runs.probe.hours_to_go(), 2.0, 0.1, "two of them")
	sv.state["byways"] = JSON.parse_string(JSON.stringify(sv.state.byways))
	B.start()
	t.eq(B.runs.probe.waiting, "since", "… also after a load")
	await B.rest(2.05)
	B.runs.probe.tick(1.0, false)
	t.ok(B.runs.probe.waiting == "" and B.runs.probe.objs.size() == 1, "and then it goes on")
	B.leave("probe")
	B.quests.erase("probe")
	g._text.erase("byways.probe.title")
	# the ovens have a tune of their own while she is by them
	var A = g.sys("audio")
	sv.state["byways"] = {"pinned": "loose_pages", "list": {"loose_pages": {"s": "active", "n": "bake", "vars": {}, "t": 0.0, "runs": 1}}}
	P.teleport(Places.at(B.quests.loose_pages.nodes.bake.all[0].ovens[0].at) + Vector3(3, 1, 3), true)
	B.start()
	t.ok(await H.R.until(func(): return A.override_mood == "home", 3.0), "a node's own tune plays while she is at it")
	B.follow("main")
	t.ok(await H.R.until(func(): return not A.override_set, 3.0), "… and the country has its music back when she turns to something else")
	B.follow("loose_pages")
	await H.R.until(func(): return A.override_set, 3.0)
	await _fresh()
	t.ok(not A.override_set, "… or when the quest is gone")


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


# ---- a close look ----------------------------------------------------------------------------------------------------

func _bent() -> void:
	g.sys("quests").debug_skip_to("flowers", "woods")
	await _fresh()
	H.dry()
	for row in [["crossroad_soup", "cook", 12.0], ["tide_choir", "first", 12.0], ["borrowed_sun", "yard", 12.0], ["good_night", "first", 22.0], ["yesterday_fish", "line", 12.0]]:
		var id: String = row[0]
		await H.set_hour(row[2])
		B.accept(id)
		if id == "borrowed_sun":                # the yard has no sun but the one the mirror on the rim sends down
			Effects.do([{"world": {"id": "rim_turned", "v": "on"}}], B.runs[id])
		B.runs[id].go(row[1])
		await H.R.f(3)
		if B.runs[id].objs.is_empty():
			t.fail("%s: %s waits for %s at %.1f" % [id, row[1], B.runs[id].waiting, B.hour()])
			B.leave(id)
			continue
		var at: Vector3 = B.runs[id].objs[0].targets()[0]
		for how in ["hit", "carried off", "dead"]:
			P.teleport(at + Vector3(0, 0.3, 0), true)
			W.settle(at)
			await H.R.f(45)                     # (whatever stands on a roof is begun once more when the roof is there)
			var o = B.runs[id].objs[0]
			var sit: Callable = o._sit if o.has_method("_sit") else func(): if o._piece(): o._piece()._start()
			await H.R.until(func():
				B._queue.clear()
				if B.can_talk() and not Lens.open() and (not o.has_method("_mirror") or o._mirror() and o._mirror().sunny()):
					sit.call()
				return Lens.open() and o.live(), 6.0)
			t.ok(Lens.open() and o.live() and not P.control, "%s: she is bent over it" % id)
			match how:
				"hit":
					g.emit("player:damaged", {"amount": 1.0})
				"carried off":
					P.teleport(at + Vector3(420, 90, 0), false)
				"dead":
					P.dead = true
			await H.R.f(40)
			P.dead = false
			await H.R.f(10)
			t.ok(not Lens.open() and P.control and not o.live(), "%s: %s, and she is up again (lens %s, hands %s, at it %s)" % [id, how, Lens.open(), P.control, o.live()])
		B.leave(id)
		await H.R.f(3)


# ---- day work --------------------------------------------------------------------------------------------------------

func _work() -> void:
	g.sys("quests").debug_skip_to("flowers", "woods")
	await _fresh()
	await H.set_hour(9.0)
	var J = B.jobs
	var seen := {}
	var paid := []
	var won := 0
	for n in 9:
		var inn: Array = J.on_board("board_inn")
		var up: Array = inn + J.on_board("board_home")
		t.ok(up.size() == 4 and up.all(func(id): return J.open(id)), "day %d: two slips on each board (%s)" % [n + 1, up])
		for id in up:
			var ways: Array = seen.get_or_add(id, [])
			ways.append(J.way(id))
		if n < 4:
			var dust: int = sv.item_count("stardust")
			for id in ["job_geckos", "job_lunch"]:
				t.ok(B.accept(id, J.way(id)), "%s, %s" % [id, J.way(id)])
				t.ok(not J.open(id), "… the slip is hers while she is at it")
				B.close(B.runs[id], str(B.quests[id].ends.keys()[0]))
				t.ok(not J.open(id), "… and gone for the day when it is done")
			paid.append(sv.item_count("stardust") - dust)
			if n == 0:
				dust = sv.item_count("stardust")
				B.accept(inn[0], J.way(inn[0]))
				B.close(B.runs[inn[0]], str(B.quests[inn[0]].ends.keys()[0]))
				t.ok(sv.item_count("stardust") == dust and int(B.rec(inn[0]).vars.paid) == 0, "the purse is empty after sixty")
		if J.open("job_roofs"):
			B.accept("job_roofs", J.way("job_roofs"))
			B.close(B.runs.job_roofs, "first")
		won += int(int(B.rec("job_roofs").get("day", -1)) == J.day())
		B._queue.clear()
		await B.rest(24.0)
	t.eq(paid, [60, 60, 60, 20], "forty for each new way, no more than sixty a day, ten for one she knows")
	t.eq(J.wins("job_roofs"), won, "it knows how often she came first")
	t.eq(seen.size(), 5, "five jobs on two boards")
	for id in seen:
		t.ok(seen[id].size() == (6 if id in ["job_trays", "job_roofs", "job_stones"] else 9) and B.quests[id].job.ways.all(func(w): return seen[id].has(w)), "%s: every way of it has its day (%s)" % [id, seen[id]])
	t.eq([J.pay("a:b", 0, false, false), J.pay("a:b", 0, true), J.pay("a:b")], [10, 40, 10], "a race lost pays ten, and the forty still wait for the first one won")
	# the papers on the board itself
	var at: Vector3 = Places.at(B.marks.defs.board_home.at)
	P.teleport(at + Vector3(2, 0.5, 2), true)
	W.settle(at)
	t.ok(await H.R.until(func(): return B.marks.piece("board_home", "board") != null, 5.0), "the board stands by the bakery")
	var board = B.marks.piece("board_home", "board")
	if board:
		board._t = 0.0
		await H.R.f(3)
		t.eq(board._papers.filter(func(p): return p.visible).size(), J.on_board("board_home").filter(func(id): return J.open(id)).size(), "a slip for each job that is open")
		B.accept("job_geckos", J.way("job_geckos"))
		board._t = 0.0
		await H.R.f(3)
		t.eq(board._papers.filter(func(p): return p.visible).size(), 1, "the one she took is off it")


# ---- the story's afternoon -------------------------------------------------------------------------------------------

## Between episode one and the lake the story keeps the sun at a quarter past four.
func _roofs() -> void:
	# who stands on top of something has their place long before it is in the world: their height is right when she comes
	P.teleport(Vector3(196.0, 40.0, -220.0), true)
	W.settle(P.pos)
	g.sys("quests").debug_skip_to("flowers", "woods")
	await _fresh()
	await H.R.f(40)
	var at: Dictionary = B.people.defs.bw_yvonne.spots[0].at
	t.ok(not W.ground_ready(at.p[0], at.p[1]) and B.people.out.get("bw_yvonne", false), "Yvonne has her place, and the keep is not there yet")
	P.teleport(Vector3(at.p[0] + 330.0, 330.0, at.p[1]), true)
	await H.R.f(70)
	t.ok(B.marks.live.has("keep_lamp"), "her lamp is seen from far off")
	P.teleport(Vector3(at.p[0] + 12.0, 262.0, at.p[1]), true)
	W.settle(P.pos)
	await H.R.f(70)
	var lamp: Dictionary = B.marks.defs.keep_lamp.pieces[0].at
	_near(B.people.npcs.get_npc("bw_yvonne").pos.y, Places.at(at).y, 0.1, "she stands on its floor")
	_near(B.marks.live.keep_lamp[0]._n.global_position.y, Places.at(lamp).y, 0.1, "and so does the lamp")
	B.marks.put("evening_lamps", 1, "truth")
	_near(B.marks.live.evening_lamps[0]._n.global_position.y, Places.at(lamp).y, 0.1, "the lamp of the evenings after stands there too, not on top of the old one")
	t.ok(W.ground_ready(at.p[0], at.p[1]) and Places.at(at).y > W.height_at(at.p[0], at.p[1]) + 1.0, "(the floor is over the ground)")


func _sun() -> void:
	var sky = g.sys("sky")
	var w = g.sys("weather")
	g.sys("quests").debug_skip_to("mages", "lake")
	w._stage_t = 0.0
	await _fresh()
	P.teleport(Vector3(196.0, 40.0, -220.0), true)
	await H.R.f(70)
	t.ok(g.sys("story").current_id() == "lake" and sky.lake_scene, "the story holds its afternoon")
	_near(B.hour(), B.HELD, 0.01, "… and the byways know that hour")
	var seen: Vector3 = sky.sun_dir
	B.accept("walking_stones")
	await H.R.f(3)
	t.ok(not sky.lake_scene and w.day_runs, "somebody needs the night: the day goes on")
	_near(B.hour(), B.HELD, 0.05, "… from the hour it stood at")
	_near(rad_to_deg(seen.angle_to(sky.sun_dir)), 0.0, 1.5 + rad_to_deg(0.015), "… and the sun does not jump")    # the held sun sways by that much (sky.gd)
	await B.rest_until(22.5)
	await H.R.f(3)
	_near(B.hour(), 22.5, 0.05, "she waits until half past ten")
	t.ok(sky.sun_dir.y < -0.3, "it is night in the sky too (%.2f)" % sky.sun_dir.y)
	sv.state["byways"] = JSON.parse_string(JSON.stringify(sv.state.byways))
	B.start()
	await H.R.f(3)
	t.ok(not sky.lake_scene, "loaded in the night, it is still night")
	_near(B.hour(), 22.5, 0.05, "… at the same hour")
	var slept: float = B.bstate().slept
	P.teleport(B.LAKE + Vector3(-300.0, 60.0, 0.0), true)
	await H.R.f(70)
	t.ok(sky.lake_scene and not w.day_runs, "by the lake the story has its afternoon (%s)" % [[g.mode, P.dead, P.pos, w.day_runs, sky.lake_scene, B._late, B._offer_t, B.runs.size(), B.is_processing()]])
	_near(B.bstate().slept - slept, fposmod(B.HELD - 22.5, 24.0) * 60.0, 5.0, "… and the hours up to it have passed for everybody")
	P.teleport(Vector3(196.0, 40.0, -220.0), true)
	await H.R.f(70)
	t.ok(not sky.lake_scene, "away from it the day goes on once more")
	_near(B.hour(), B.HELD, 0.1, "… from there")
	g.sys("quests").debug_skip_to("mages", "wilds")
	w._stage_t = 0.0
	await H.R.f(70)
	t.ok(not w.day_runs and not B.bstate().has("day") and not sky.lake_scene, "past the lake nothing is held")


func _near(a: float, b: float, room: float, what: String) -> void:
	t.ok(absf(a - b) <= room, "%s (%.2f, %.2f)" % [what, a, b])
