extends "res://systems/byways/objective.gd"
## perform — conduct: {mark (marks/choir.gd), stand, eye, look, verse: [[beat, voice | [voices], pitch], …] | {variable's
## value: verse} with `by`, echo?: the same (these come by themselves), beat = 0.62 (s), need = 0.7 (the share of the
## beats she must hit), again (a line)}. The notes travel along the slip of paper; the key on the notch and the voice sings,
## beside it and that voice comes in small and sour. Too few of them and it is taken again from the top.

const Strip := preload("res://systems/byways/strip.gd")
const Lens := preload("res://systems/byways/lens.gd")
const LEAD := 2.4              # s before the first beat
const WIDE := 0.21

var _on := false
var _armed := false
var _t := 0.0
var _notes: Array = []
var _echoes: Array = []
var _due := PackedFloat32Array()   # s of each note, INF once it is sung
var _echo := 0
var _hit := 0
var _strip


func enter(_restore: bool) -> void:
	B.marks.need(str(d.mark))
	hot(place("stand") + Vector3(0, 0.9, 0), str(d.get("prompt", "baton")), _sit, {"radius": 2.8, "priority": 6, "enabled": func(): return not _on and B.can_talk() and not over})
	own_key("batonOn", func(): return _on)


func _choir():
	return B.marks.piece(str(d.mark), "choir")


func _sit() -> void:
	if _choir() == null or not Lens.on(place("eye"), place("look"), place("stand")):
		return
	_notes = _pick(d.verse)
	_echoes = _pick(d.get("echo", []))
	_on = true
	_armed = false
	_strip = Strip.new()
	B.root.add_child(_strip)
	_top()


func _pick(what) -> Array:
	return what.get(str(run.vars.get(str(d.by), "")), what.values()[0]) if what is Dictionary else what


func _top() -> void:
	_t = -LEAD
	_hit = 0
	_echo = 0
	_due.resize(_notes.size())
	for i in _notes.size():
		_due[i] = float(_notes[i][0]) * num("beat", 0.62)
	_strip.beats(_due.duplicate(), WIDE * slack())


func _rise() -> void:
	_on = false
	if _strip:
		_strip.fold()
		_strip = null
	Lens.off()


func tick(dt: float, near: bool) -> int:
	if not _on or not near:
		return 0
	var c = _choir()
	if c == null or not Lens.open() or Lens.asked(dt, false):
		_rise()
		return 0
	hear(place("stand"), 60.0)
	_t += dt
	var wide := WIDE * slack()
	var I = G.sys("input")
	var press: bool = _armed and I != null and I.pressed("interact")
	_armed = true
	var best := -1
	var left := 0
	for i in _due.size():
		if _due[i] == INF:
			continue
		left += 1
		var gap := _due[i] - _t
		_strip.beat(i, gap)
		if gap < -wide:                    # nobody asked it: small and sour
			_sing(c, i, 0.35, 0.94)
			_strip.beat(i, INF)
			_due[i] = INF
		elif absf(gap) < wide and best < 0:
			best = i
	if press:
		if best >= 0:
			_hit += 1
			_sing(c, best, 1.0, 1.0)
			_strip.beat(best, INF)
			_due[best] = INF
		else:
			_strip.shake()
			B.sfx("hit_wood", {"pos": place("stand"), "vol": 0.3, "pitch": 1.8})
	while _echo < _echoes.size() and _t > float(_echoes[_echo][0]) * num("beat", 0.62):
		c.sing(_echoes[_echo][1], float(_echoes[_echo][2]), 0.9)
		_echo += 1
	if left > 0 or _t < float(_notes[-1][0]) * num("beat", 0.62) + 1.9:
		return 0
	if _hit >= ceili(num("need", 0.7) / (1.3 if slack() > 1.0 else 1.0) * _notes.size()):
		_rise()
		return 1
	miss()
	miss()
	B.toast(str(d.again), run)
	_top()
	return 0


func _sing(c, i: int, k: float, off: float) -> void:
	c.sing(_notes[i][1], float(_notes[i][2]) * off, k)


func exit(_how: String) -> void:
	if _on:
		_rise()


func targets() -> Array:
	return [place("stand")]


func live() -> bool:
	return _on
