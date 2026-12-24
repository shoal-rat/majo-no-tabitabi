extends "res://systems/byways/marks/piece.gd"
## board — the notice board with the day's work: {board (whose jobs), at, face}. The papers on it are the jobs that are open today; reading
## it lets her take one (systems/byways/jobs.gd). Once she has come by it, the map knows it.

const SLOTS := [Vector3(-0.42, 1.62, 0.075), Vector3(0.40, 1.56, 0.075), Vector3(-0.02, 1.22, 0.075), Vector3(0.50, 1.06, 0.075)]

var _papers: Array = []
var _shown := -1
var _t := 0.0


func build() -> void:
	var at := Places.at(d.at)
	var node := add(Props.make("day_board"), at, Places.yaw(d.at, float(d.get("face", 0.0))))
	Props.WP.collider(root, at, 0.5, at.y - 0.3, at.y + 2.0, id)
	for i in SLOTS.size():
		var n := Props.make("day_paper", float(i))
		node.add_child(n)
		n.position = SLOTS[i]
		n.rotation.z = [0.05, -0.07, 0.03, 0.09][i]
		_papers.append(n)
	# read from its own side only: the inn's board hangs on the outside of the wall that bears the story's notice inside
	var front: Vector3 = node.global_basis.z
	hot(at + front * 0.5 + Vector3(0, 0.6, 0), "papers", _read, {"enabled": func():
		var P = G.sys("player")
		return B.can_talk() and P != null and (P.pos - at).dot(front) > 0.1})
	_refresh()


func _ids() -> Array:
	return B.jobs.on_board(str(d.board)).filter(func(id): return B.jobs.open(id))


func _refresh() -> void:
	var n := _ids().size()
	if n == _shown:
		return
	_shown = n
	for i in _papers.size():
		_papers[i].visible = i < n


func _met() -> void:
	if not B.bstate().seen.has(d.board):
		B.bstate().seen[str(d.board)] = 1
		B.dirty()


func tick(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 2.0
		_refresh()
		var P = G.sys("player")
		if _shown > 0 and not B.bstate().seen.has(d.board) and P and P.pos.distance_to(Places.at(d.at)) < 11.0 and B.can_talk():
			_met()
			B.note("byways.%s.met" % d.board)


func _read() -> void:
	var ids := _ids()
	_met()
	var lines: Array = [{"who": "narrator", "text": G.t("byways.%s.%s" % [d.board, "today" if ids.size() else "none"])}]
	if ids.size():
		var picks: Array = []
		for id in ids:
			picks.append({"text": G.t("byways.%s.paper.%s" % [id, B.jobs.way(id)]), "do": "result:" + id, "goto": "end"})
		picks.append({"text": G.t("byways.board.leave"), "goto": "end"})
		lines[0]["choices"] = picks
	B.sfx("paper", {"pos": Places.at(d.at), "vol": 0.6})
	B.talking = true
	var res: Dictionary = await B.say(lines, "", null, {"id": "byways.board"})
	B.talking = false
	var id := str(res.get("result", ""))
	if ids.has(id) and B.jobs.open(id) and await B._make_room():
		B.accept(id, B.jobs.way(id))
	_refresh()
