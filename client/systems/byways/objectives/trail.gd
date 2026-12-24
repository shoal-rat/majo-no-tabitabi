extends "res://systems/byways/objective.gd"
## trail — follow what something left on the ground: {path: [place, …], marks = "steps" | "glints", r = 4, lost = 26 (m
## from the next point before the hint comes), prop? (one of these lies at each point: a feather on the slates), go?
## [mark, piece] (whoever left them is still on the way: that piece's go())}. Reaching a later point counts the ones before it; only the next few marks are to be seen.

const Trail := preload("res://systems/story/kit/trail.gd")
var _trail
var _pts: Array = []
var _off := false
var _things: Array = []        # `prop`: what lies at the points she has not come to yet
var _sent                      # the piece that has been sent off (a mark is built anew each time she comes near)


func enter(_restore: bool) -> void:
	for p in d.path:
		var q := Places.at(p, run)
		if q != Vector3.INF:
			_pts.append(q)
	if not st.has("i"):
		st["i"] = 0
	if d.has("prop"):
		for i in _pts.size():
			var n: Node3D = Props.make(str(d.prop)) if i >= int(st.i) else null
			_things.append(n)
			if n:
				holder().add_child(n)
				n.global_position = _pts[i] + Vector3(0, 0.03, 0)
				n.rotation.y = i * 2.1
	_trail = Trail.new(G.sys("story"))
	holder().add_child(_trail)
	_show()


## The stones set out when she is there to see it.
func _set_out() -> void:
	var q = B.marks.piece(str(d.go[0]), str(d.go[1]))
	if q and not is_same(q, _sent):
		q.go()
		_sent = q


func _show() -> void:
	var i := int(st.i)
	var next := PackedVector3Array()
	for j in range(i, mini(i + 3, _pts.size())):
		next.append(_pts[j])
	if next.size():
		_trail.show_path(next, _pts[i - 1] if i > 0 else _pts[0] - (_pts[mini(1, _pts.size() - 1)] - _pts[0]).normalized() * 2.0, str(d.get("marks", "steps")))


func tick(_dt: float, near: bool) -> int:
	if not near:
		return 0
	if d.has("go"):
		_set_out()
	var P = pl()
	var r := num("r", 4.0) * slack()
	for j in range(_pts.size() - 1, int(st.i) - 1, -1):
		if flat_to(_pts[j]) < r and absf(P.pos.y - _pts[j].y) < 7.0:
			B.sfx("sparkle", {"pos": _pts[j], "vol": 0.35, "pitch": 0.8 + 0.06 * j})
			for k in range(int(st.i), mini(j + 1, _things.size())):
				B.burst("sparkle_hang", _pts[k] + Vector3(0, 0.3, 0), {"scale": 0.6})
				_things[k].queue_free()
			if j == _pts.size() - 1:
				return 1
			store("i", j + 1)
			_show()
			break
	var away := flat_to(_pts[int(st.i)]) > num("lost", 26.0) and (int(st.i) == 0 or flat_to(_pts[int(st.i) - 1]) > num("lost", 26.0))
	if away and not _off and int(st.i) > 0:
		miss()
	_off = away
	return 0


func targets() -> Array:
	return [_pts[int(st.get("i", 0))]] if _pts.size() and int(st.get("i", 0)) == 0 else []


func area() -> Dictionary:
	var i := int(st.get("i", 0))
	return {"p": _pts[i], "r": 30.0} if _pts.size() and i > 0 else {}


func progress() -> String:
	return count_text(int(st.get("i", 0)), _pts.size())
