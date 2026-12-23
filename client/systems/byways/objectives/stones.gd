extends "res://systems/byways/objective.gd"
## stones — a tray of cut stones is tried with the elements in the order the row's line tells in words (how that kind of stone came
## into the world): {at (the foot of its stand), face, tint, order: ["fire", "water", …], glass (which of the five is none), done (a line)}.
## What has been given stands on a slip of paper; the same element once more does no harm, any other takes the last step back. At the
## last one the true stones shine and the glass cracks.
## Fail forward: from the third miss the next sign can be read on the paper, from the fifth all of them.

const Strip := preload("res://systems/byways/strip.gd")
const Town := preload("res://systems/byways/props_town.gd")
const FX_LAYER := preload("res://systems/fx/ground.gd").FX_LAYER
const LIKE := {"sun": "fire"}      # what does for another
const NEAR := 7.0                  # m from the tray at which the paper is out
const END := 3.0                   # s from the last step to the end of it

var _n: Node3D
var _p := Vector3.INF
var _order: Array = []
var _i := 0
var _end := 0.0
var _crack := 0.0
var _look := PackedFloat32Array([0, 0, 0, 0, 0, 0])      # heat, wet, frost, dust, spark, gleam: as they are drawn …
var _goal := PackedFloat32Array([0, 0, 0, 0, 0, 0])      # … and where they are going
var _strip


func enter(_restore: bool) -> void:
	var sp = G.sys("spells")
	for el in d.order:                 # an element she has not learnt yet is left out
		if (sp == null or sp.knows(el)) and (_order.is_empty() or _order[-1] != el):
			_order.append(el)
	_i = clampi(int(st.get("i", 0)), 0, _order.size())
	_n = Props.make("stone_tray", str(d.tint))
	holder().add_child(_n)
	var at := place("at")
	_n.global_position = at
	_n.rotation.y = num("face", 0.0)
	for m in _n.find_children("*", "MeshInstance3D", true, false):
		m.layers = FX_LAYER            # what the elements leave on the ground is not painted over the tray
	_p = at + Vector3(0, Town.TRAY + 0.1, 0)
	Props.WP.collider(holder(), at, 0.45, at.y - 0.3, at.y + Town.TRAY, run.id)


func on_event(name: String, e: Dictionary) -> void:
	if name != "spell:cast" or _i >= _order.size():
		return
	var s := str(e.get("spell", ""))
	var el: String = LIKE.get(s, s)
	if not Town.TEMPER.has(el) or not struck(e, s, _p, 0.9 * slack()) or _i > 0 and el == _order[_i - 1]:
		return
	_feel(el)
	if el == _order[_i]:
		_i += 1
		B.sfx("crystal", {"pos": _p, "vol": 0.6, "pitch": pow(2.0, [0, 2, 4, 7, 9, 12, 14][_i - 1] / 12.0)})
	else:
		_i = maxi(0, _i - 1)
		B.sfx("glass", {"pos": _p, "vol": 0.4, "pitch": 0.8})
		if _strip:
			_strip.shake()
		miss()
	store("i", _i)


## What an element does to them all, whether it was its turn or not.
func _feel(el: String) -> void:
	var t: Array = Town.TEMPER[el]
	for j in 5:
		_goal[j] = t[j]
	if el == "thunder":
		_look[4] = 1.6
	B.burst(str(t[5]), _p, {"scale": 0.45})


func tick(dt: float, near: bool) -> int:
	if not near:
		_fold()
		return 0
	for j in 6:
		_look[j] = lerpf(_look[j], _goal[j], 1.0 - exp(-dt * (4.0 if j < 4 else 2.2)))
	_goal[0] = maxf(minf(_goal[0], 0.30), _goal[0] - dt * 0.05)      # hot stones cool, not all the way
	var last := _i >= _order.size()
	if last:
		var was := _end
		_end += dt
		_goal[5] = 1.0 if _end < 1.8 else 0.25
		if was < 0.7 and _end >= 0.7:
			B.sfx("shatter_crystal", {"pos": _p, "vol": 0.5, "pitch": 1.5})
			B.burst("shatter_ice", _n.to_global(Vector3(-0.40 + 0.20 * int(d.glass), Town.TRAY + 0.12, -0.04)), {"scale": 0.12})
			B.toast(str(d.done), run)
		_crack = clampf((_end - 0.7) * 5.0, 0.0, 1.0)
	var gap := flat_to(_p)
	if gap < 40.0:
		Town.set_stones(_n, _look, int(d.glass), _crack)
	if gap > NEAR or last and _end > 1.4:
		_fold()
	else:
		if _strip == null:
			_strip = Strip.new()
			B.root.add_child(_strip)
		var n := int(st.get("miss", 0))
		_strip.order(_order, _i, _order.size() if n >= EASE_AT else (1 if n >= HINT_AT else 0))
	return 1 if last and _end > END else 0


func _fold() -> void:
	if _strip:
		_strip.fold()
		_strip = null


func exit(_how: String) -> void:
	_fold()


func live() -> bool:
	return _strip != null


func targets() -> Array:
	return [_p]


func progress() -> String:
	return count_text(_i, _order.size())
