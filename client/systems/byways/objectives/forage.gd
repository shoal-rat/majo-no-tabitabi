extends "res://systems/byways/objective.gd"
## forage — things to eat that do not show themselves: {beds: [{at, fn (a bed: its child "Up" is what comes out of it), by:
## "water" | "wind" | "fire", got (a line), r = 24 (m, the circle on the map)}, …]}. A bed comes up for the one element it
## likes (rain does for water), then a key picks it. Close by, it gives itself away: a glint, a sound of its own.

const VOICE := {"water": ["bubble", 1.3], "wind": ["wind_chime", 1.2], "fire": ["rock_crumble", 1.8]}

var _n: Array = []
var _k := PackedFloat32Array()     # how far each one has come up
var _call := 0.0


func enter(_restore: bool) -> void:
	for key in ["up", "got"]:
		if not (st.get(key) is Array):
			st[key] = []
	for i in d.beds.size():
		var p := Places.at(d.beds[i].at, run)
		var n: Node3D = Props.make(str(d.beds[i].fn))
		holder().add_child(n)
		n.global_position = p
		n.rotation.y = i * 2.1
		n.visible = not _has("got", i)
		mow(p, 1.3)
		_n.append(n)
		_k.append(1.0 if _has("up", i) else 0.0)
		_show(i)
		hot(p + Vector3(0, 0.6, 0), "forage", _pick.bind(i), {"radius": 2.3, "enabled": func(): return B.can_talk() and not over and _k[i] > 0.6 and not _has("got", i)})


func _has(key: String, i: int) -> bool:
	for x in st[key]:
		if int(x) == i:
			return true
	return false


func _show(i: int) -> void:
	var u: Node3D = _n[i].get_node("Up")
	var k := _k[i]
	u.visible = k > 0.02
	u.scale = Vector3.ONE * maxf(0.03, k * (1.0 + 0.18 * sin(k * PI)))


func _rise(i: int) -> void:
	st.up.append(i)
	store("up", st.up)
	var p: Vector3 = _n[i].global_position
	B.burst("sparkle_hang", p + Vector3(0, 0.4, 0), {"scale": 0.8, "color": Color("#ffe2a0")})
	B.sfx("bounce", {"pos": p, "vol": 0.6, "pitch": 1.3})


func _pick(i: int) -> void:
	st.got.append(i)
	store("got", st.got)
	_n[i].visible = false
	B.sfx("pickup", {"vol": 0.8})
	B.toast(str(d.beds[i].got), run)
	if st.got.size() >= d.beds.size():
		run.settle(self)


func tick(dt: float, near: bool) -> int:
	if not near:
		return 0
	_call -= dt
	var close := -1
	var least := 15.0
	for i in _n.size():
		if _has("up", i):
			if _k[i] < 1.0:
				_k[i] = minf(1.0, _k[i] + dt * 1.5)
				_show(i)
			continue
		var gap := flat_to(_n[i].global_position)
		if gap < least:
			least = gap
			close = i
		if str(d.beds[i].by) == "water" and gap < 60.0 and _call <= 0.0:
			var W = G.sys("weather")
			if W and float(W.rain_at(_n[i].global_position)) > 0.35:
				_rise(i)
	if _call <= 0.0:
		_call = 2.2
		if close >= 0:
			var v: Array = VOICE[str(d.beds[close].by)]
			var p: Vector3 = _n[close].global_position + Vector3(0, 0.3, 0)
			B.sfx(v[0], {"pos": p, "vol": 0.45, "pitch": v[1]})
			B.burst("sparkle_hang", p, {"scale": 0.4, "color": Color("#fff0b8")})
			if str(d.beds[close].by) == "fire":
				damp(p, 9.0)
	return 0


func on_event(name: String, e: Dictionary) -> void:
	if name != "spell:cast" or e.get("failed", false):
		return
	var astray := false
	for i in _n.size():
		if _has("up", i):
			continue
		var p: Vector3 = _n[i].global_position + Vector3(0, 0.4, 0)
		var by := str(d.beds[i].by)
		if gust_hits(e, p, 3.0 * slack()) if by == "wind" else struck(e, by, p, 2.6 * slack()):
			_rise(i)
			return
		astray = astray or flat_to(p) < 9.0
	if astray:
		miss()


func area() -> Dictionary:
	var best := {}
	var least := INF
	for i in _n.size():
		if _has("got", i):
			continue
		var gap := flat_to(_n[i].global_position)
		if gap < least:
			least = gap
			var r := float(d.beds[i].get("r", 24.0))
			best = {"p": _n[i].global_position + Vector3(sin(i * 2.4 + 1.0), 0, cos(i * 2.4 + 1.0)) * r * 0.4, "r": r}
	return best


func progress() -> String:
	return count_text(st.got.size(), d.beds.size())
