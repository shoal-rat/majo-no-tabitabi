extends "res://systems/byways/objective.gd"
## bake — loaves in several ovens at once: {ovens: [{at: place, face, t (s until the crust is right), name: text key}], open
## = 7 (s it stays right), mark (the ovens themselves), dough = 5 (loaves to try with), need = 3, var (the golden ones), pale?, burnt?, golden? (lines)}.
## One key puts a loaf in and takes it out. The oven says how far it is: white steam while it bakes, gold sparks and a
## singing crust while it is right, black smoke once it burns. Too early costs nothing but time, too late costs the loaf.
## Every golden loaf there, or no dough left: done. Saved: how long each loaf has been in (st.ovens, -1 for an empty oven).

const EMPTY := 0
const IN := 1
const LOOK := ["", "steam", "motes", "smoke"]

var _ovens: Array = []         # {at, yaw, t, s (what the smoke says), age, loaf, em, name}
var _need := 3
var _sing := 0.0


func enter(_restore: bool) -> void:
	if d.has("mark"):
		B.marks.need(str(d.mark))
	_need = int(num("need", 3.0))
	if not st.has("dough"):
		st["dough"] = int(num("dough", 5.0))
		st["got"] = 0
	if not (st.get("ovens") is Array):
		var none := []
		none.resize(d.ovens.size())
		none.fill(-1.0)
		st["ovens"] = none
	for o in d.ovens:
		var at := Places.at(o.at, run)
		var yaw := Places.yaw(o.at, float(o.get("face", 0.0)))
		var row := {"i": _ovens.size(), "at": at, "b": Basis(Vector3.UP, yaw), "t": float(o.t), "s": EMPTY, "age": 0.0, "loaf": null, "em": null, "name": G.t(str(o.name))}
		_ovens.append(row)
		if float(st.ovens[row.i]) >= 0.0:
			row.age = float(st.ovens[row.i])
			_look(row, _state(row))
		mow(at + row.b * Vector3(0, 0, 0.5), 1.7)
		hot(at + row.b * Vector3(0, 0.6, 0.75), "bakeIn", _hand.bind(row), {"radius": 2.4,
			"enabled": func(): return B.can_talk() and not over and (row.s != EMPTY or int(st.dough) > 0),
			"prompt": func(): return B.tt("prompt.bakeIn" if row.s == EMPTY else "prompt.bakeOut", {"oven": row.name})})


## 1 baking · 2 right · 3 burnt
func _state(row: Dictionary) -> int:
	return 1 if row.age < row.t else (2 if row.age < row.t + num("open", 7.0) * slack() else 3)


func _hand(row: Dictionary) -> void:
	if row.s == EMPTY:
		st["dough"] = int(st.dough) - 1
		row.age = 0.0
		st.ovens[row.i] = 0.0
		_look(row, IN)
		B.sfx("steam_sizzle", {"pos": row.at, "vol": 0.5, "pitch": 1.2})
		B.dirty()
		return
	var s := _state(row)
	if s == 1:
		B.sfx("ui_error", {"vol": 0.3})
		miss()
		if d.has("pale"):
			B.toast(str(d.pale), run)
		return
	if s == 2:
		_board(row, int(st.got))
		store("got", int(st.got) + 1)
		B.sfx("pickup", {"pos": row.at, "vol": 0.8})
		B.sfx("chime", {"pos": row.at, "vol": 0.8, "pitch": 0.8 + 0.2 * int(st.got)})
		B.burst("sparkle_hang", row.at + row.b * Vector3(0, 0.6, 0.8), {"scale": 0.8, "color": Color("#ffd27a")})
	else:
		B.sfx("steam_sizzle", {"pos": row.at, "vol": 0.7, "pitch": 0.7})
		if d.has("burnt"):
			B.toast(str(d.burnt), run)
	_look(row, EMPTY)
	st.ovens[row.i] = -1.0
	give(float(st.got))
	B.save_quiet()


## What the oven shows: the loaf in its mouth and the smoke over the chimney.
func _look(row: Dictionary, s: int) -> void:
	if s == row.s:
		return
	row.s = s
	if row.loaf:
		row.loaf.queue_free()
		row.loaf = null
	if row.em:
		row.em.stop()
		row.em = null
	if s == EMPTY:
		return
	row.loaf = Props.make("loaf", s - 1)
	holder().add_child(row.loaf)
	row.loaf.global_transform = Transform3D(row.b, row.at + row.b * Vector3(0, 0.30, 0.56))
	var fx = G.sys("fx")
	if fx:
		row.em = fx.emitter(LOOK[s], {"pos": row.at + row.b * Vector3(0, 1.15, -0.22), "radius": 0.16, "height": 1.8, "scale": 0.55,
			"rate": [0.0, 0.7, 2.2, 1.3][s], "color": Color("#ffd27a") if s == 2 else null})


## A finished one lies on the slab beside its oven.
func _board(row: Dictionary, _n: int) -> void:
	var l: Node3D = Props.make("loaf", 1)
	holder().add_child(l)
	l.global_transform = Transform3D(row.b * Basis(Vector3.UP, 0.5), row.at + row.b * Vector3(0.60, 0.09, 0.60))


func tick(dt: float, near: bool) -> int:
	if int(st.got) >= _need:
		return 1
	if not near:
		return 0
	_sing -= dt
	var busy := false
	for row in _ovens:
		if row.s == EMPTY:
			continue
		busy = true
		row.age += dt
		st.ovens[row.i] = row.age
		var s := _state(row)
		if s != row.s:
			_look(row, s)
			if s == 2:
				B.sfx("wind_chime", {"pos": row.at, "vol": 0.9, "pitch": 1.3})
			B.dirty()
		if s == 2 and _sing <= 0.0:
			_sing = 0.55
			B.sfx("bottle_tap", {"pos": row.at, "vol": 0.35, "pitch": randf_range(1.5, 2.1)})
	if not busy and int(st.dough) <= 0:
		return 1
	return 0


func exit(_how: String) -> void:
	for row in _ovens:
		if row.em:
			row.em.stop()
		row.em = null


func targets() -> Array:
	return _ovens.map(func(o): return o.at + Vector3(0, 0.4, 0))


func progress() -> String:
	return B.tt("ui.bake", {"n": int(st.got), "of": _need, "k": int(st.dough)})


func live() -> bool:
	return _ovens.any(func(o): return o.s != EMPTY)
