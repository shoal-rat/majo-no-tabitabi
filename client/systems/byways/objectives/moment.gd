extends "res://systems/byways/objectives/sketch.gd"
## moment — draw something in the one instant that makes it: {from: {place, r = 7}, target: place, dist, when: cond (what it
## needs: an hour, rain), act: "birds" | "arc" | "leap" (props_sky.gd act_<name>), every = 13 s, open = 1.6 s, var? (+2 in
## time, +1 just after), call? (an element of hers cast at it makes what it needs: water → a shower of a minute)}.
## She stands and looks; the line that runs round the frame closes at the very instant, and then a key puts it on paper.
## Too early and the page is empty: it comes again.

const Acts := preload("res://systems/byways/props_sky.gd")
const LEAD := 3.2              # s the line needs to run round the frame

var _act: Node3D
var _age := 0.0                # s in this round; the instant is at `every`
var _cued := false
var _seen := false
var _pen


func enter(_restore: bool) -> void:
	_pen = hot(func(_o): return here() + Vector3(0, 0.9, 0) if _ready_now() else Vector3.INF, "draw", _press,
		{"radius": 4.0, "priority": 6, "enabled": func(): return _ready_now() and B.can_talk()})
	if d.get("when", {}).has("hour"):
		hot(place("from") + Vector3(0, 0.8, 0), "wait", _sit, {"radius": num_of("from", 7.0), "priority": 5,
			"enabled": func(): return not Cond.test(d.when, run) and B.can_talk()})


func num_of(key: String, def: float) -> float:
	return float(d[key].get("r", def))


## Wait at the place until it is time.
func _sit() -> void:
	await B.rest(fposmod(float(d.when.hour[0]) + 0.1 - B.hour(), 24.0))


func _ready_now() -> bool:
	return _ease_frame != null and _age > float(d.get("every", 13.0)) - LEAD


func tick(dt: float, near: bool) -> int:
	var at := place("target")
	var there: bool = near and G.mode == "play" and flat_to(place("from")) < num_of("from", 7.0) * slack()
	if not there or not Cond.test(d.get("when", {}), run):
		_age = 0.0
		_cued = false
		_drop()
		if _act:
			Acts.set_act(_act, str(d.act), -1.0, B.time)
		return 0
	if _act == null:
		_act = Props.make("act_" + str(d.act))
		holder().add_child(_act)
		_act.global_position = at
		_act.rotation.y = atan2(place("from").x - at.x, place("from").z - at.z)
	var every := num("every", 13.0)
	var open := num("open", 1.6) * slack()
	_age += dt
	# what happens, whether she looks or not
	Acts.set_act(_act, str(d.act), (_age - every + open * 0.4) / open, B.time)
	if not _cued and _age > every - 1.5:
		_cued = true
		B.sfx({"birds": "wing_flap", "arc": "wind_chime", "leap": "bubble"}.get(str(d.act), "chime"), {"pos": at, "vol": 0.9})
	if _age > every + open:
		if _seen:
			miss()
		_age = 0.0
		_cued = false
		_seen = false
	var off := _aim(at + Vector3(0, float(d.get("up", 0.0)), 0))
	if off > num("frame", 26.0) * slack():
		_drop()
		return 0
	if _ease_frame == null:
		_ease_frame = Easel.new()
		B.root.add_child(_ease_frame)
	_seen = _seen or _age > every - LEAD
	_ease_frame.show_state(clampf(1.0 - off / 26.0, 0.0, 1.0), clampf((_age - every + LEAD) / LEAD, 0.0, 1.0))
	return 1 if st.get("drawn", false) else 0


func _press() -> void:
	var late := _age - num("every", 13.0)
	if late < -0.45 * slack():
		B.sfx("paper", {"vol": 0.7})
		B.toast("byways.ui.tooSoon", run)
		miss()
		_age = minf(_age, num("every", 13.0) - LEAD - 1.0) if _age < num("every", 13.0) - 1.2 else _age
		_drop()
		return
	var good := late < 0.55 * slack()
	if d.has("var"):
		run.vars[str(d["var"])] = float(run.vars.get(str(d["var"]), 0.0)) + (2.0 if good else 1.0)
	if _ease_frame:
		_ease_frame.take(B.fill(G.t(str(d.caption)), run.vars) if d.has("caption") else "")
	_ease_frame = null
	B.sfx("book_open", {"vol": 0.7})
	B.toast("byways.ui.inTime" if good else "byways.ui.justAfter", run)
	st["drawn"] = true
	run.settle(self)


func on_event(name: String, e: Dictionary) -> void:
	if name != "spell:cast" or str(e.get("spell", "")) != str(d.get("call", "")) or e.get("failed", false) or not (e.get("pos") is Vector3 and e.get("dir") is Vector3):
		return
	var at := place("target")
	var v: Vector3 = at - e.pos
	var along: float = v.dot((e.dir as Vector3).normalized())
	var el = G.sys("elements")
	if el and along > 0.0 and along < 60.0 and (v - (e.dir as Vector3).normalized() * along).length() < 9.0:
		var mid := at.lerp(place("from"), 0.6)
		el.add_rain(mid.x, mid.z, Places.flat(at, place("from")) + 12.0, 75.0)
		B.sfx("rain_start", {"pos": at, "vol": 0.8})


func progress() -> String:
	return ""


func live() -> bool:
	return _ease_frame != null
