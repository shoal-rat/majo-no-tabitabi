extends RefCounted
## loader — reads the byways (data/byways/index.json {packs} → data/byways/<pack>.json, a list of quests) and checks each
## one before it may be offered: every link leads to a node or an end, every node and every end can be reached, every
## node leads on to an end, every objective kind exists and every one that can fail says where that leads. A quest with
## a fault is left out with a warning, so one bad row never stops the rest.
##   Loader.load_all() → {quests: {id: row}, order: [id], problems: [String]} · Loader.check(row) → [String]

const Score := preload("res://systems/audio/score.gd")
const DIR := "res://systems/byways/objectives/"
const KINDS := ["talk", "search", "put", "carry", "escort", "chase", "tend", "build", "restore", "sneak", "defend", "listen",
	"herd", "meet", "sketch", "deduce", "visit", "combo", "stones", "spin", "trail", "settle", "fight", "load", "cast", "bake",
	"rise", "call", "guide", "tally", "cross", "race", "moment", "ferry", "shy", "hunt", "dance", "follow", "signal", "fish",
	"forage", "trade", "cook", "perform", "scene", "fetch", "beam", "tray", "geckos"]
## Kinds that can end in failure: they need an `else` (another thing to do in their place) or their node a `fail`, unless
## the row says it is `safe`.
const CAN_FAIL := ["carry", "escort", "chase", "sneak", "defend", "spin", "load"]

static var _scripts: Dictionary = {}


static func load_all() -> Dictionary:
	var out := {"quests": {}, "order": [], "problems": []}
	for pack in G.data("byways/index", {}).get("packs", []):
		var rows = G.data("byways/" + str(pack), [])
		for q in (rows if rows is Array else []):
			var bad := check(q)
			if bad.is_empty() and out.quests.has(str(q.id)):
				bad.append("id used twice")
			if bad.is_empty():
				out.quests[str(q.id)] = q
				out.order.append(str(q.id))
			for b in bad:
				out.problems.append("%s: %s" % [str(q.get("id", "?")) if q is Dictionary else "?", b])
				push_warning("[byways] %s left out: %s" % [str(q.get("id", "?")) if q is Dictionary else "?", b])
	return out


static func script(kind: String):
	if not _scripts.has(kind):
		_scripts[kind] = load(DIR + kind + ".gd") if KINDS.has(kind) else null
	return _scripts[kind]


static func objectives(node: Dictionary) -> Array:
	var l = node.get("all", node.get("any", []))
	return l if l is Array else []


## Every place a node can lead to: [to, why].
static func links(node: Dictionary) -> Array:
	var out: Array = []
	for n in node.get("next", []):
		out.append([str(n.get("to", "")), "next"])
	for k in ["fail", "timeout"]:
		if node.get(k) is Dictionary:
			out.append([str(node[k].get("to", "")), k])
	return out


static func check(q) -> Array:
	var bad: Array = []
	if not (q is Dictionary) or not (q.get("nodes") is Dictionary) or not (q.get("ends") is Dictionary) or str(q.get("id", "")) == "":
		return ["no id, nodes or ends"]
	var nodes: Dictionary = q.nodes
	var ends: Dictionary = q.ends
	var offer: Dictionary = q.get("offer", {})
	if str(q.get("giver", "")) == "":
		bad.append("no giver")
	for row in q.get("keeps", []):
		for n in row.nodes:
			if not nodes.has(str(n)):
				bad.append("keeps: unknown node %s" % n)
	var starts: Array = [str(offer.get("start", ""))] + offer.get("starts", {}).values()
	for s in starts:
		if not nodes.has(str(s)):
			bad.append("the offer starts at an unknown node %s" % s)
	for id in nodes:
		var nd: Dictionary = nodes[id]
		var objs := objectives(nd)
		if objs.is_empty():
			bad.append("node %s has nothing to do" % id)
		if nd.has("music") and not Score.EXPLORE.has(str(nd.music)):
			bad.append("node %s: no music called %s" % [id, nd.music])
		if objs.all(func(o): return o.has("if") or o.has("only")):
			bad.append("node %s: every row has a condition, it may have nothing to do" % id)
		for o in objs:
			var k := str(o.get("k", ""))
			if script(k) == null:
				bad.append("node %s: unknown kind %s" % [id, k])
			elif o.has("else") and script(str(o["else"].get("k", ""))) == null:
				bad.append("node %s: unknown kind behind else" % id)
			elif CAN_FAIL.has(k) and not (o.get("safe", false) or o.has("else") or nd.has("fail") or nd.has("timeout")):
				bad.append("node %s: %s can fail but leads nowhere" % [id, k])
		var nx: Array = nd.get("next", [])
		if nx.is_empty() or nx.back().has("if"):
			bad.append("node %s: the last way on must be unconditional" % id)
		for n in nx:
			if n.has("if"):
				for e in (n["if"] if n["if"] is Array else [n["if"]]):
					if not load("res://systems/byways/cond.gd").valid(str(e)):
						bad.append("node %s: cannot read %s" % [id, e])
		for l in links(nd):
			var to: String = l[0]
			if not (nodes.has(to) or (to.begins_with("end:") and ends.has(to.substr(4)))):
				bad.append("node %s: %s leads to unknown %s" % [id, l[1], to])
	if not bad.is_empty():
		return bad
	var seen := {}
	for s in starts:
		seen.merge(_reach(nodes, str(s)))
	for id in nodes:
		if not seen.has(id):
			bad.append("node %s cannot be reached" % id)
		elif not _reach(nodes, id).keys().any(func(x): return str(x).begins_with("end:")):
			bad.append("node %s leads to no end" % id)
	for e in ends:
		if not seen.has("end:" + str(e)):
			bad.append("end %s cannot be reached" % e)
	return bad


static func _reach(nodes: Dictionary, from: String) -> Dictionary:
	var seen := {from: true}
	var todo := [from]
	while not todo.is_empty():
		var id: String = todo.pop_back()
		if not nodes.has(id):
			continue
		for l in links(nodes[id]):
			if not seen.has(l[0]):
				seen[l[0]] = true
				todo.append(l[0])
	return seen
