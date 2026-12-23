extends "res://systems/byways/objective.gd"
## tray — cups on a tray under her broom, round after round: {from: place (the hatch: there the tray hangs itself under her), to: [place, …],
## said? [text key per place] (what is heard behind each window), wind = 0 (m/s² the day's gusts pull at it; a variable's name counts too),
## var? (cups that arrived)}. The tray, its thread and the grip of the cups are the ones of the inn's bill in chapter two
## (story/client/ep2_trays.gd: a hard turn or a hard stop, and they slide). At every window the cups that are left are handed in and
## the pot fills three new ones. Nobody fails: after three lost cups the thread holds stiller, after five none falls any more.

const Trays := preload("res://systems/story/client/ep2_trays.gd")
const OFF := 5.0               # s on foot after which the tray is back at the hatch

var _t := {}                   # the tray's nodes, empty while it stands at the hatch
var _cups := {}                # its state (see ep2_trays._tick)
var _i := 0                    # the window it goes to now
var _off := 0.0
var _hatch
var _door


func enter(_restore: bool) -> void:
	_i = int(st.get("i", 0))
	_hatch = hot(place("from") + Vector3(0, 0.9, 0), "tray", _take, {"radius": 3.0, "enabled": func(): return B.can_talk() and _t.is_empty()})
	_door = hot(func(_o): return Places.at(d.to[_i], run) if _i < d.to.size() else null, "deliver", _hand_in, {"radius": 3.4,
		"enabled": func(): return B.can_talk() and not _t.is_empty()})


func _take() -> void:
	_t = Trays._tray()
	_cups = {"cups": [], "fell": int(st.get("fell", 0)), "prev": Vector3.INF, "acc": Vector3.ZERO, "tp": Vector3.INF, "tv": Vector3.ZERO, "slid": 0.0}
	_fill()
	_off = 0.0
	B.sfx("glass", {"vol": 0.6, "pitch": 1.1})
	B.dirty()


func _fill() -> void:
	_cups.cups = []
	for k in Trays.CUPS:
		var a := TAU * k / Trays.CUPS + 0.5
		_t.cups[k].visible = true
		_cups.cups.append({"o": Vector2(cos(a), sin(a)) * 0.15, "v": Vector2.ZERO, "on": true, "node": _t.cups[k]})


func _left() -> int:
	var n := 0
	for c in _cups.get("cups", []):
		n += int(c.on)
	return n


func _hand_in() -> void:
	var said: Array = d.get("said", [])
	st["kept"] = int(st.get("kept", 0)) + _left()
	st["fell"] = int(_cups.fell)
	B.sfx("glass", {"pos": Places.at(d.to[_i], run), "vol": 0.7, "pitch": 1.3})
	if _i < said.size():
		B.note(str(said[_i]), run)
	_i += 1
	store("i", _i)
	if _i < d.to.size():
		_fill()


func _back() -> void:
	if not _t.is_empty():
		st["fell"] = int(_cups.fell)
		_t.root.queue_free()
		_t = {}
		B.dirty()


## The day's wind: gusts that come and go, each day from another side.
func _gust() -> Vector3:
	var w = d.get("wind", 0.0)
	var k := float(run.vars.get(w, 0.0)) if w is String else float(w)
	var s := maxf(0.0, sin(B.time * 0.83) + 0.45 * sin(B.time * 2.1 + 1.0) - 0.25)
	return Vector3(cos(index + k), 0.0, sin(index + k)) * k * s


func tick(dt: float, near: bool) -> int:
	if _i >= d.to.size():
		give(int(st.get("kept", 0)))
		return 1
	if _t.is_empty():
		return 0
	var P = pl()
	_off = 0.0 if P.on_broom else _off + dt
	if not near or _off > OFF or not is_instance_valid(_t.root):
		if _off > OFF:
			miss()
		_back()
		return 0
	_cups.tv = (_cups.tv as Vector3) + _gust() * dt
	Trays._tick(_cups, _t, P, dt)
	return 0


func exit(_how: String) -> void:
	_back()


func targets() -> Array:
	if _i >= d.to.size():
		return []
	return [place("from")] if _t.is_empty() else [Places.at(d.to[_i], run)]


func progress() -> String:
	return "" if _t.is_empty() else count_text(_left(), Trays.CUPS)


func live() -> bool:
	return not _t.is_empty()
