extends "res://systems/byways/objective.gd"
## signal — talk with the lamp across the valley: {mark (hers, marks/beacon.gd), far (the other's), send?: [word, …], hear?:
## [word, …] ("" = a silence) (flash.gd), first = "send" | "hear", stand: place, show? (his words are written beside his lights)}. The key
## opens the shutter for as long as it is held: under half a second is a short light, longer a long one. A word that went
## wrong is begun again; the slip of paper shows the word she wants to say and, mark by mark, what comes back.

const Flash := preload("res://systems/byways/flash.gd")
const Strip := preload("res://systems/byways/strip.gd")
const Lens := preload("res://systems/byways/lens.gd")
const LONG := 0.48

var _phase := ""               # "" away from the lamp · send · wait · hear · rest
var _t := 0.0
var _held := -1.0              # s the shutter has been open, -1 closed
var _armed := false
var _word := 0
var _mark := 0
var _strip
var _now := {}
var _heard := ""


func enter(_restore: bool) -> void:
	B.marks.need(str(d.mark))
	B.marks.need(str(d.far))
	hot(place("stand") + Vector3(0, 0.9, 0), "lamp", _sit, {"radius": 2.8, "priority": 6, "enabled": func(): return _phase == "" and B.can_talk() and not over})
	own_key("lampOn", func(): return _phase == "send")


func _lamp(key: String):
	return B.marks.piece(str(d[key]), "beacon")


func _sit() -> void:
	var a = _lamp("mark")
	var b = _lamp("far")
	if a == null or b == null:
		return
	var way: Vector3 = (b.glass - a.glass).normalized()
	var side := way.cross(Vector3.UP).normalized()
	if not Lens.on(a.glass - way * 2.7 - side * 0.72 + Vector3(0, 0.42, 0), a.glass + way * 60.0 + Vector3(0, 0.3, 0), place("stand")):
		return
	_t = 0.0
	_armed = false
	_phase = "hear" if str(d.get("first", "send")) == "hear" or not d.has("send") or int(st.get("sent", 0)) >= d.send.size() else "send"
	_word = int(st.get("sent", 0))
	_mark = 0
	_heard = ""
	_strip = Strip.new()
	B.root.add_child(_strip)


func _rise() -> void:
	_phase = ""
	_held = -1.0
	for k in ["mark", "far"]:
		var l = _lamp(k)
		if l:
			l.hold = -1.0
	if _strip:
		_strip.fold()
		_strip = null
	Lens.off()


func tick(dt: float, _near: bool) -> int:
	if _phase == "":
		return 0
	var a = _lamp("mark")
	var b = _lamp("far")
	if a == null or b == null or not Lens.open():
		_rise()
		return 0
	_t += dt
	if Lens.asked(dt, false):
		_rise()
		return 0
	match _phase:
		"send":
			b.hold = 0.0
			_send(dt, a)
		"wait":
			a.hold = 0.0
			b.hold = 0.0
			if _t > 1.7:
				_t = 0.0
				_phase = "hear" if d.has("hear") and not (str(d.get("first", "send")) == "hear") else "rest"
		"hear":
			a.hold = 0.0
			return _hear(b)
		"rest":
			return _finish()
	return 0


func _finish() -> int:
	_rise()
	return 1


func _sign() -> String:
	return Flash.WORDS[str(d.send[_word])]


func _send(dt: float, lamp) -> void:
	var I = G.sys("input")
	var down: bool = I != null and I.held("interact")
	if not _armed:
		_armed = not down                 # the press that brought her here does not count
		down = false
	lamp.hold = 1.0 if down else 0.0
	if down:
		if _held < 0.0:
			B.sfx("door_open", {"pos": lamp.glass, "vol": 0.35, "pitch": 2.0})
		_held = maxf(0.0, _held) + dt
	elif _held >= 0.0:
		_give(_held)
		_held = -1.0
	_strip.signs(G.t("byways.sign." + str(d.send[_word])), _sign(), _mark, clampf(_held / (LONG * 1.6), 0.0, 1.0) if _held > 0.0 else 0.0)


## One light given: does it belong here?
func _give(sec: float) -> void:
	var wants_long := _sign()[_mark] == "-"
	var ok := sec >= LONG * (0.5 if slack() > 1.0 else 0.85) if wants_long else sec < LONG * (2.0 if slack() > 1.0 else 1.15)
	B.sfx("door_close", {"vol": 0.25, "pitch": 2.2})
	if not ok:
		_mark = 0
		_strip.shake()
		B.sfx("ui_error", {"vol": 0.35})
		miss()
		return
	_mark += 1
	if _mark < _sign().length():
		return
	_mark = 0
	_word += 1
	store("sent", _word)
	B.sfx("chime", {"vol": 0.7, "pitch": 0.9 + 0.1 * _word})
	if _word >= d.send.size():
		_word -= 1
		_mark = _sign().length()
		_t = 0.0
		_phase = "wait"


func _hear(lamp) -> int:
	var words: Array = d.hear
	var t := _t - 0.9
	Flash.at(words, t, _now)
	if _now.lit and lamp.hold < 1.0:
		B.sfx("chime", {"vol": 0.35, "pitch": 0.62})
	lamp.hold = 1.0 if _now.lit else 0.0
	if int(_now.word) >= 0:
		var w := str(words[int(_now.word)])
		_strip.signs(G.t("byways.sign." + w) if d.get("show", false) else "？", Flash.WORDS[w].substr(0, maxi(1, int(_now.n))), int(_now.n), 0.0, true)
	if t > Flash.span(words) + 0.4:
		if str(d.get("first", "send")) == "hear" and d.has("send") and int(st.get("sent", 0)) < d.send.size():
			_t = 0.0
			_armed = false
			_phase = "send"
			return 0
		return _finish()
	return 0


func exit(_how: String) -> void:
	if _phase != "":
		_rise()


func targets() -> Array:
	return [place("stand")]


func live() -> bool:
	return _phase != ""
