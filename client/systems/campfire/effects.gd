extends RefCounted
## What a brew changes while it lasts, and what one sees of it. The rules sit where they belong (mana and footing in
## player.gd, cold in the elements, ears and beasts in combat/types.gd); here they are switched.
##   lamp    a light of 8 m goes with her after dark, moths come to it, and moths of the bad kind too
##   night   mana comes back by night at 4 a second
##   warm    neither frost nor cold takes hold of her
##   road    mud, frost and shallow water do not slow her
##   soft    her steps, jumps and landings make no sound
##   feed    wild beasts let her be until she strikes at them

const LAMP_R := 8.0
const MOTHS := 7
const NIGHT_MANA := 4.0

var F
var id := ""
var _lamp = null               # the light that counts for shades (elements.add_light)
var _glow = null               # the light one sees
var _moths: MultiMeshInstance3D
var _t := 0.0
var _x := Transform3D()


func _init(f) -> void:
	F = f


func changed(to: String) -> void:
	id = to
	var P = G.sys("player")
	if P:
		P.recalc_gifts()
	var E = G.sys("elements")
	if E and E.player_r:
		for k in ["frozen", "chilled"]:
			if to == "warm":
				E.player_r.immune[k] = true
			else:
				E.player_r.immune.erase(k)
	var C = G.sys("combat")
	if C:
		C.hush = to == "soft"
		C.fed_beasts = to == "feed"
	if to != "lamp":
		_dark()


func update(dt: float) -> void:
	if id != "lamp":
		return
	var P = G.sys("player")
	var sky = G.sys("sky")
	var E = G.sys("elements")
	if P == null or sky == null or E == null:
		return
	var night := float(sky.weather.get("night", 0.0))
	if night < 0.15:
		_dark()
		return
	var at: Vector3 = P.visual_pos + Vector3.UP * 1.5
	if _lamp == null:
		_lamp = E.add_light({"radius": LAMP_R, "intensity": 0.8})
		var fx = G.sys("fx")
		if fx:
			_glow = fx.light(at, Color("#9df5d0"), 0.0, LAMP_R)
	_lamp.pos = at
	_lamp.intensity = 0.8 * night
	if _glow:
		_glow.pos = at
		_glow.energy = 1.5 * night
	_flutter(dt, at, night)


func _dark() -> void:
	if _lamp != null:
		var E = G.sys("elements")
		if E:
			E.remove_light(_lamp)
		_lamp = null
	if _glow != null:
		_glow.remove()
		_glow = null
	if _moths:
		_moths.visible = false


## Pale moths about her shoulders: each on its own loop, a few floats a frame.
func _flutter(dt: float, at: Vector3, night: float) -> void:
	if _moths == null:
		_moths = preload("res://systems/campfire/moths.gd").make(MOTHS)
		G.world_root.add_child(_moths)
	_moths.visible = true
	_moths.global_position = at
	_t += dt
	var mm := _moths.multimesh
	for i in MOTHS:
		var a := _t * (0.7 + 0.13 * (i % 4)) * (1.0 if i % 2 else -1.0) + i * 2.4
		var r := 0.75 + 0.35 * sin(_t * 0.9 + i * 1.7)
		_x.origin = Vector3(cos(a) * r, 0.25 * sin(_t * 1.7 + i) + 0.1 * (i % 3), sin(a) * r)
		var fold := absf(sin(_t * 11.0 + i * 1.3))
		_x.basis = Basis(Vector3.UP, -a).scaled(Vector3(night * (0.35 + 0.65 * fold), night, night))
		mm.set_instance_transform(i, _x)
