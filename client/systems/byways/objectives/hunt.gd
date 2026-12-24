extends "res://systems/byways/objective.gd"
## hunt — a wild thing that is in pain, and strong: {at, foe: {t, hp}, body (beast.gd kind it goes on as), thorn: {fn, bone,
## at: [x, y, z]} (what hurts it), under = 0.4 (of its strength: then it lets fire at the thorn), need = 3 (fires that melt it),
## sleep = [from, to] (hours it lies asleep: go up to it softly and warm the thorn by hand), hold = 5 s, gone: place (where it
## goes afterwards), shown? (a line when the thorn is to be seen), soft? (a line when it sleeps), var ("calm" | "felled"), left?
## (a variable: where it stood)}. Beaten down it breaks off what the thorn sits in and limps away; that is an end too.

const Beast := preload("res://systems/byways/beast.gd")
const Cond := preload("res://systems/byways/cond.gd")
const West := preload("res://systems/byways/props_west.gd")
const WAKE := 72.0
const REACH := 2.8

var _e = null                  # the foe
var _thorn: Node3D
var _hook: Node3D
var _tame = null               # afterwards: the animal itself
var _open := false
var _asleep := false
var _warm := 0.0
var _hands := false
var _cool := 0.0
var _hour := 0.0
var _bow := 0.0
var _loud := 0.0               # s she has been heard
var _soft := false             # she is on tiptoe


func enter(restore: bool) -> void:
	if restore and st.has("how"):
		_out(place("at"), 0.0)
	hot(func(_o): return _e.head_pos(0.7) if _e != null and _asleep else null, "warm", func(): _hands = true, {"radius": REACH, "priority": 6, "broom": false,
		"enabled": func(): return _asleep and not _hands and B.can_talk()})


func tick(dt: float, near: bool) -> int:
	var at := place("at")
	_cool = maxf(0.0, _cool - dt)
	if _tame != null:
		return _leave(dt)
	var dist := flat_to(at)
	if _e == null:
		if near and dist < WAKE:
			_come(at)
		return 0
	if dist > 130.0 or _e.dead:
		_away()
		return 0
	if _asleep:
		_sleep(dt)
	elif not _open and _e.hp <= _e.max_hp * num("under", 0.4) + 1.0:
		_show()
	if _thorn:
		West.set_thorn(_thorn, float(st.get("melt", 0)) / num("need", 3.0) + _warm, (1.0 if _open or _asleep else 0.25) * (0.75 + 0.25 * sin(B.time * 3.1)))
	return 0


func _come(at: Vector3) -> void:
	var C = G.sys("combat")
	if C == null:
		return
	var o: Dictionary = d.foe
	var base: Dictionary = C.TYPES[str(o.t)]
	var def := base.duplicate()
	def["on_damage_filter"] = _struck
	def["think"] = _think.bind(base.think)
	def["drops"] = {}
	def["clips"] = (base.clips as Dictionary).duplicate()
	def.clips["low"] = "Idle_Headlow"
	_hour = B.hour()
	_asleep = d.has("sleep") and not st.has("woken") and Cond.test({"hour": d.sleep})
	_e = C.spawn(str(o.t), at, {"def": def, "persistent": true, "hp_mul": float(o.get("hp", 1.0)), "yaw": Places.yaw(d.at, float(d.get("face", 0.0))),
		"camp": {"id": "byway", "x": at.x, "z": at.z, "r": 7.0, "alive": []}})
	_e.on_zero = func(_info): _end("felled")
	_thorn = Props.make(str(d.thorn.fn))
	var p: Array = d.thorn.at
	_hook = Beast.hang(_e.body, _thorn, str(d.thorn.bone), Transform3D(Basis(), Vector3(p[0], p[1], p[2])))
	if _asleep:
		if _e.ward != null:
			_e.ward.hp = 0.0
			_e.ward.down_t = 9999.0
			_e.ward.shell.mi.visible = false
		if d.has("soft"):
			B.toast(str(d.soft), run)


## Its brain: asleep it breathes, otherwise it is what it always was.
func _think(e, dt: float, wild: Callable) -> void:
	if _asleep:
		e.move = Vector3.ZERO
		e.aggro = false
		e.play("low", {"speed": 0.55})
		return
	wild.call(e, dt)


## Every blow goes through here: it never falls past the point where the thorn shows in one stroke, and from there on
## fire goes to the thorn alone.
func _struck(e, n: float, info: Dictionary) -> float:
	if _asleep:
		_wake()
	var line: float = e.max_hp * num("under", 0.4)
	if e.hp > line and e.hp - n < line:
		return e.hp - line
	if _open and str(info.get("element", "")) == "fire":
		if _cool <= 0.0 and not info.get("dot", false):
			_cool = 0.5
			store("melt", int(st.get("melt", 0)) + 1)
			B.burst("steam", _thorn.global_position, {"scale": 0.9})
			B.sfx("melt", {"pos": e.pos, "vol": 1.0, "pitch": 0.9 + 0.15 * float(st.melt)})
			e.stun(1.6)
			if int(st.melt) >= int(num("need", 3.0)):
				_end.call_deferred("calm")
		return 0.0
	return n


func _show() -> void:
	_open = true
	_e.stun(2.6)
	if _e.ward != null:
		_e.ward.hp = 0.0
		_e.ward.down_t = 9999.0
		_e.ward.shell.mi.visible = false
	B.burst("shatter_ice", _thorn.global_position, {"scale": 0.7})
	B.sfx("crystal", {"pos": _e.pos, "vol": 1.0, "pitch": 0.7})
	if d.has("shown"):
		B.toast(str(d.shown), run)


## At night: near it she goes on tiptoe by herself; it hears a run, a jump and a broom. Warm hands melt the thorn as well.
func _sleep(dt: float) -> void:
	var P = pl()
	var gap: float = P.pos.distance_to(_e.pos)
	var soft := smoothstep(4.0, 14.0, gap)
	_tiptoe(lerpf(0.26, 1.0, soft))
	if gap < 10.0 and (P.on_broom or P.sprinting or not P.grounded):
		_loud += dt
		if _loud > 0.35 * slack():
			_wake()
			return
	else:
		_loud = 0.0
	if not _hands:
		return
	if gap > REACH + 1.4 or P.speed > 0.6:
		_hands = false
		return
	var was := _warm
	_warm = minf(1.0, _warm + dt / (num("hold", 5.0) / slack()))
	if int(_warm * 5.0) != int(was * 5.0):
		B.burst("steam", _thorn.global_position, {"scale": 0.5})
		B.sfx("melt", {"pos": _e.pos, "vol": 0.5, "pitch": 0.9 + _warm * 0.4})
	if _warm >= 1.0:
		_end("calm")


func _tiptoe(k: float) -> void:
	var P = pl()
	_soft = k < 0.99
	if P and (_soft or P.move_mul < 1.0):
		P.move_mul = k if _soft else 1.0


func _wake() -> void:
	_asleep = false
	_tiptoe(1.0)
	_hands = false
	_warm = 0.0
	store("woken", 1)
	miss()
	B.sfx("growl", {"pos": _e.pos, "vol": 1.0, "pitch": 0.7})
	if _e.ward != null:
		_e.ward.down_t = 6.0
	_e.aggro = true


func _end(how: String) -> void:
	if _e == null or st.has("how"):
		return
	give(how)
	store("how", how)
	var at: Vector3 = _e.pos
	give(Places.pack(at), "left")
	if how == "calm":
		B.burst("petals", _thorn.global_position, {"scale": 1.0})
		B.sfx("ice_shatter", {"pos": at, "vol": 0.7, "pitch": 1.3})
		B.sfx("purify", {"pos": at, "vol": 0.9})
	else:
		B.burst("shatter_ice", _thorn.global_position, {"scale": 1.2})
		B.sfx("ice_shatter", {"pos": at, "vol": 1.0, "pitch": 0.8})
	var yaw: float = _e.yaw
	_away()
	_out(at, yaw)


## The same animal, and nobody's enemy any more.
func _out(at: Vector3, yaw: float) -> void:
	_tame = Beast.make(str(d.get("body", "stag")))
	holder().add_child(_tame)
	_tame.put(at, yaw)
	_tame.play("shake", 0.8, true)
	_bow = 0.0


## It shakes itself, looks at whoever that was, lowers its head (or does not), and goes.
func _leave(dt: float) -> int:
	_bow += dt
	var calm := str(st.how) == "calm"
	if _bow < 1.4:
		pass
	elif calm and _bow < 5.0:
		_tame.face(here())
		_tame.play("low" if _bow > 2.6 else "idle", 0.7)
	elif not _tame.moving and Places.flat(_tame.global_position, place("gone")) > 1.0:
		_tame.go(place("gone"), 1.5 if calm else 6.0, "walk" if calm else "run")
	_tame.tick(dt)
	if _bow > 6.0 and (Places.flat(_tame.global_position, place("gone")) < 1.0 or _tame.global_position.distance_to(here()) > 34.0):
		return 1
	return 0


func _away() -> void:
	if _soft:
		_tiptoe(1.0)
	if _hook and is_instance_valid(_hook):
		_hook.queue_free()
	_hook = null
	_thorn = null
	var C = G.sys("combat")
	if _e != null and C and not _e.dead:
		C.despawn(_e)
	_e = null
	_open = false
	_warm = 0.0
	_hands = false


func exit(_how: String) -> void:
	_away()
	_tame = null


func targets() -> Array:
	return [_e.pos if _e != null else place("at")]


func progress() -> String:
	if _asleep and _warm > 0.0:
		return count_text(int(_warm * 5.0), 5)
	return count_text(int(st.get("melt", 0)), int(num("need", 3.0))) if _open else ""


func live() -> bool:
	return _e != null
