extends "res://systems/byways/objective.gd"
## cook — a pot over a fire, by feel: {mark (whose stall or prop is the pot, props_table.gd), stand, eye, look, steps: [{fn (what
## goes in), say, lo, hi, secs}, …], over (a line: it boils over)}. The key fans the fire for as long as it is held, without it
## the fire sinks. Between the two ticks what is in the pot gets done; too cold and nothing happens, too hot and it boils
## over. The last step may want the fire left alone (lo 0): the heat of the step before does not count against her while it sinks.

const Table := preload("res://systems/byways/props_table.gd")
const Strip := preload("res://systems/byways/strip.gd")
const Lens := preload("res://systems/byways/lens.gd")

var _on := false
var _armed := false
var _heat := 0.2
var _way := 0.0
var _boil := 0.0
var _down := false             # the heat has been under the upper tick in this step
var _t := 0.0
var _hiss := 0.0
var _strip
var _in: Node3D                # on its way into the pot
var _fall := 1.0


func enter(_restore: bool) -> void:
	B.marks.need(str(d.mark))
	hot(place("stand") + Vector3(0, 0.9, 0), str(d.get("prompt", "cook")), _sit, {"radius": 2.8, "priority": 6, "enabled": func(): return not _on and B.can_talk() and not over})
	own_key("cookOn", func(): return _on)


func _pot() -> Node3D:
	for k in ["stall", "prop"]:
		var p = B.marks.piece(str(d.mark), k)
		if p and p._node:
			return p._node
	return null


func _step() -> int:
	return int(st.get("step", 0))


func _sit() -> void:
	if _pot() == null or not Lens.on(place("eye"), place("look"), place("stand")):
		return
	_on = true
	_armed = false
	_t = 0.0
	_strip = Strip.new()
	B.root.add_child(_strip)
	_begin()


func _begin() -> void:
	var s: Dictionary = d.steps[_step()]
	_way = 0.0
	_boil = 0.0
	_down = false
	B.toast(str(s.say), run)
	_in = Props.make(str(s.fn))
	holder().add_child(_in)
	_fall = 0.0


func _rise() -> void:
	_on = false
	if _strip:
		_strip.fold()
		_strip = null
	if _in:
		_in.queue_free()
		_in = null
	Lens.off()


func tick(dt: float, near: bool) -> int:
	var pot := _pot() if near else null
	if _on and (pot == null or not Lens.open() or Lens.asked(dt, false)):
		_rise()
	if pot == null:
		return 0
	Table.set_pot(pot, (_step() + _way) / d.steps.size(), _heat if _on else 0.3)
	if not _on:
		return 0
	_t += dt
	var I = G.sys("input")
	var hold: bool = I != null and I.held("interact")
	if not _armed:
		_armed = not hold              # the press that brought her here does not count
		hold = false
	if _in:
		_fall += dt * 1.3
		var from := place("stand") + Vector3(0, 1.3, 0)
		_in.global_position = from.lerp(pot.global_position + Vector3(0, 0.9, 0), minf(1.0, _fall)) + Vector3(0, 0.9 * sin(minf(1.0, _fall) * PI), 0)
		_in.rotation.y += dt * 5.0
		if _fall >= 1.0:
			_in.queue_free()
			_in = null
			B.sfx("splash", {"pos": pot.global_position, "vol": 0.6, "pitch": 1.3})
		return 0
	var s: Dictionary = d.steps[_step()]
	var wide := 0.07 if slack() > 1.0 else 0.0
	var lo := maxf(0.0, float(s.lo) - wide)
	var hi := float(s.hi) + wide
	_heat = clampf(_heat + dt * ((0.52 if hold else -0.36) + 0.10 * sin(_t * 1.7)), 0.02, 1.0)
	_hiss -= dt
	if hold and _hiss <= 0.0:
		_hiss = 0.42
		B.sfx("whoosh", {"pos": pot.global_position, "vol": 0.22, "pitch": 1.7})
	_down = _down or _heat <= hi
	if _heat >= lo and _heat <= hi:
		_way += dt / float(s.secs)
		_boil = maxf(0.0, _boil - dt)
	elif _heat > hi and (hold or _down):
		_boil += dt
		if _boil > 1.1:
			_boil = 0.0
			_way = maxf(0.0, _way - 0.25)
			_heat = maxf(0.0, _heat - 0.25)
			B.sfx("steam_sizzle", {"pos": pot.global_position, "vol": 0.8})
			B.burst("steam", pot.global_position + Vector3(0, 1.0, 0), {"scale": 0.5})
			B.toast(str(d.over), run)
			_strip.shake()
			miss()
	_strip.pull(_heat, lo, hi, _way)
	if _way < 1.0:
		return 0
	store("step", _step() + 1)
	B.sfx("chime", {"pos": pot.global_position, "vol": 0.8, "pitch": 0.9 + 0.12 * _step()})
	if _step() < d.steps.size():
		_begin()
		return 0
	st["step"] = d.steps.size() - 1
	_way = 1.0
	_rise()
	return 1


func exit(_how: String) -> void:
	if _on:
		_rise()


func targets() -> Array:
	return [place("stand")]


func progress() -> String:
	return count_text(_step(), d.steps.size())


func live() -> bool:
	return _on
